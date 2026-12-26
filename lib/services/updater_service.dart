import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_widgets.dart';
import 'app_cache_service.dart';
import 'desktop_window_service.dart';
import 'notification_service.dart';

enum WindowsUpdatePackageKind { installerExe, portableZip }

class ReleaseUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final String downloadUrl;
  final String releaseNotes;
  final int? apkSizeBytes;
  final String? expectedSha256;
  final String? assetName;
  final bool isWindowsPortable;

  const ReleaseUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.downloadUrl,
    required this.releaseNotes,
    this.apkSizeBytes,
    this.expectedSha256,
    this.assetName,
    this.isWindowsPortable = false,
  });
}

class _UpdateCheckResult {
  final ReleaseUpdateInfo? info;
  final String? message;

  const _UpdateCheckResult({this.info, this.message});
}

class UpdaterService {
  static const String repoOwner = 'OscarAcosta17';
  static const String repoName = 'notas';

  static bool _startupCheckDone = false;

  @visibleForTesting
  static void resetStartupCheck() {
    _startupCheckDone = false;
  }

  /// Validates that an OTA asset download URL uses HTTPS on trusted GitHub hosts.
  static bool isTrustedDownloadUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.toLowerCase();
    return host == 'github.com' ||
        host.endsWith('.github.com') ||
        host == 'githubusercontent.com' ||
        host.endsWith('.githubusercontent.com');
  }

  static String? parseSha256ForAsset(String sumsBody, String assetFileName) {
    final targetLower = assetFileName.toLowerCase();
    for (final rawLine in sumsBody.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final match = RegExp(r'^([a-fA-F0-9]{64})\s+[* ]?(.+)$').firstMatch(line);
      if (match != null) {
        final hash = match.group(1)!.toLowerCase();
        final file = p.basename(match.group(2)!.trim()).toLowerCase();
        if (file == targetLower) {
          return hash;
        }
      }
    }
    return null;
  }

  static String _sanitizeNotes(String? rawBody) {
    if (rawBody == null || rawBody.trim().isEmpty) {
      return 'Mejoras de rendimiento, correcciones y nuevas funciones disponibles.';
    }
    final filtered = rawBody
        .split('\n')
        .where((line) => !line.contains('Enlace de Descarga:'))
        .map((line) => line.replaceAll('**', '').trimRight())
        .join('\n')
        .trim();
    return filtered.isEmpty
        ? 'Mejoras de rendimiento, correcciones y nuevas funciones disponibles.'
        : filtered;
  }

  static String _psQuote(String value) => value.replaceAll("'", "''");

  /// Encodes [text] as UTF-16LE with BOM so Windows Script Host (`wscript.exe`)
  /// handles accented Windows user profile paths reliably.
  static List<int> encodeUtf16LeWithBom(String text) {
    final out = <int>[0xFF, 0xFE];
    for (final unit in text.codeUnits) {
      out.add(unit & 0xFF);
      out.add((unit >> 8) & 0xFF);
    }
    return out;
  }

  /// Builds a silent VBScript wrapper that launches PowerShell via
  /// `WScript.Shell.Run ..., 0, False`, surviving Dart `exit(0)` cleanly
  /// without flashing a console window.
  static String buildWindowsVbsLauncher({
    required String powerShellExePath,
    required String scriptPath,
  }) {
    String vbsEscape(String s) => s.replaceAll('"', '""');
    final cmd =
        '""${vbsEscape(powerShellExePath)}"" -NoProfile -ExecutionPolicy Bypass -File ""${vbsEscape(scriptPath)}""';
    return 'Dim sh\r\n'
        'Set sh = CreateObject("WScript.Shell")\r\n'
        'sh.Run "$cmd", 0, False\r\n';
  }

  /// Launches a detached Windows PowerShell update script that survives parent
  /// `exit(0)`. Prefers native Win32 `ShellExecuteExW(..., SW_HIDE)` and falls
  /// back to `wscript.exe //B //Nologo <vbs>` when the native channel is unavailable
  /// (e.g. older runners or standalone Dart processes).
  static Future<void> launchDetachedPowerShellScript({
    required File psFile,
    required File vbsFile,
    bool preferNativeChannel = true,
  }) async {
    final sysRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    final psCandidate = p.join(
      sysRoot,
      'System32',
      'WindowsPowerShell',
      'v1.0',
      'powershell.exe',
    );
    final wscriptCandidate = p.join(sysRoot, 'System32', 'wscript.exe');
    final psExe = File(psCandidate).existsSync() ? psCandidate : 'powershell.exe';
    final wscriptExe =
        File(wscriptCandidate).existsSync() ? wscriptCandidate : 'wscript.exe';

    final vbsContent = buildWindowsVbsLauncher(
      powerShellExePath: psExe,
      scriptPath: psFile.path,
    );
    await vbsFile.writeAsBytes(
      encodeUtf16LeWithBom(vbsContent),
      flush: true,
    );

    if (preferNativeChannel) {
      final launchedNative =
          await DesktopWindowService.launchDetachedHiddenProcess(
        executable: psExe,
        arguments: '-NoProfile -ExecutionPolicy Bypass -File "${psFile.path}"',
        workingDirectory: psFile.parent.path,
      );
      if (launchedNative) {
        try {
          if (await vbsFile.exists()) {
            await vbsFile.delete();
          }
        } catch (_) {}
        return;
      }
    }

    await Process.start(
      wscriptExe,
      ['//B', '//Nologo', vbsFile.path],
      mode: ProcessStartMode.detached,
    );
  }

  /// Detects whether NotasApp was installed via Inno Setup (presence of unins*.exe).
  static bool isInnoSetupInstallation(String appDir) {
    try {
      final dir = Directory(appDir);
      if (!dir.existsSync()) return false;
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is File) {
          final lower = p.basename(entity.path).toLowerCase();
          if (lower.startsWith('unins') && lower.endsWith('.exe')) {
            return true;
          }
        }
      }
    } catch (_) {}
    return false;
  }

  /// Checks whether [dirPath] allows file writes without UAC elevation.
  static bool isDirectoryWritable(String dirPath) {
    File? probe;
    try {
      probe = File(p.join(dirPath, '.notas_write_probe_$pid'));
      probe.writeAsStringSync('ok', flush: true);
      return true;
    } catch (_) {
      return false;
    } finally {
      try {
        if (probe != null && probe.existsSync()) {
          probe.deleteSync();
        }
      } catch (_) {}
    }
  }

  /// Selects the best Windows asset from GitHub Releases according to install mode.
  static Map<String, dynamic>? selectWindowsReleaseAsset(
    List<dynamic> assets, {
    required bool preferInstaller,
  }) {
    Map<String, dynamic>? exeAsset;
    Map<String, dynamic>? zipAsset;
    for (final raw in assets) {
      if (raw is! Map<String, dynamic>) continue;
      final name = (raw['name'] ?? '').toString().toLowerCase();
      if (name == 'sha256sums.txt') continue;
      if (name.endsWith('.exe') && exeAsset == null) {
        exeAsset = raw;
      } else if (name.endsWith('.zip') && zipAsset == null) {
        zipAsset = raw;
      }
    }
    return preferInstaller ? (exeAsset ?? zipAsset) : (zipAsset ?? exeAsset);
  }

  /// Builds a resilient PowerShell 5.1 update script for both Inno Setup (.exe)
  /// and portable (.zip) installations, complete with logging, unblocking,
  /// lock-wait retries, elevation support, and interactive fallback.
  static String buildWindowsUpdateScript({
    required int currentPid,
    required String packagePath,
    required String currentExePath,
    required String appDir,
    required String extractDir,
    required String logPath,
    required String innoLogPath,
    required bool isExeInstaller,
    required bool needsElevation,
    String? vbsLauncherPath,
  }) {
    return '''
\$ErrorActionPreference = 'Stop'
\$currentPid = $currentPid
\$packagePath = '${_psQuote(packagePath)}'
\$currentExe = '${_psQuote(currentExePath)}'
\$appDir = '${_psQuote(appDir)}'
\$extractDir = '${_psQuote(extractDir)}'
\$logPath = '${_psQuote(logPath)}'
\$innoLogPath = '${_psQuote(innoLogPath)}'
\$vbsPath = '${_psQuote(vbsLauncherPath ?? '')}'
\$isExe = ${isExeInstaller ? r'$true' : r'$false'}
\$needsElevation = ${needsElevation ? r'$true' : r'$false'}

function Write-UpdateLog([string]\$Message) {
  try {
    if ((Test-Path -LiteralPath \$logPath) -and ((Get-Item -LiteralPath \$logPath).Length -gt 262144)) {
      \$trimmed = Get-Content -LiteralPath \$logPath -Tail 200 -ErrorAction SilentlyContinue
      if (\$trimmed) {
        Set-Content -LiteralPath \$logPath -Value \$trimmed -Encoding UTF8
      }
    }
    \$ts = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    Add-Content -LiteralPath \$logPath -Value "[\$ts] \$Message" -Encoding UTF8
  } catch {}
}

function Show-UpdatePopup([string]\$Message, [string]\$Title = 'NotasApp - Actualización') {
  try {
    \$wshell = New-Object -ComObject WScript.Shell
    [void]\$wshell.Popup(\$Message, 0, \$Title, 48)
  } catch {}
}

function Wait-FilesUnlocked([string]\$DirPath, [int]\$MaxSeconds = 15) {
  \$deadline = (Get-Date).AddSeconds(\$MaxSeconds)
  \$targets = @('notas.exe', 'flutter_windows.dll')
  while ((Get-Date) -lt \$deadline) {
    \$locked = \$false
    foreach (\$name in \$targets) {
      \$candidate = Join-Path \$DirPath \$name
      if (Test-Path -LiteralPath \$candidate) {
        try {
          \$stream = [System.IO.File]::Open(\$candidate, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
          \$stream.Close()
        } catch {
          \$locked = \$true
          break
        }
      }
    }
    if (-not \$locked) { return }
    Start-Sleep -Milliseconds 350
  }
  Write-UpdateLog 'Aviso: algunos archivos siguieron bloqueados tras esperar.'
}

function Resolve-InstalledExe([string]\$PreferredDir, [string]\$FallbackExe) {
  \$direct = Join-Path \$PreferredDir 'notas.exe'
  if (Test-Path -LiteralPath \$direct) { return \$direct }
  foreach (\$regPath in @(
    'HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\{8E7D9A4C-5F2B-4B9E-A6D1-20260705C0DE}_is1',
    'HKLM:\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\{8E7D9A4C-5F2B-4B9E-A6D1-20260705C0DE}_is1'
  )) {
    if (Test-Path \$regPath) {
      \$loc = (Get-ItemProperty -LiteralPath \$regPath -ErrorAction SilentlyContinue).InstallLocation
      if (\$loc) {
        \$candidate = Join-Path \$loc 'notas.exe'
        if (Test-Path -LiteralPath \$candidate) { return \$candidate }
      }
    }
  }
  \$defaultExe = Join-Path \$env:LOCALAPPDATA 'Programs\\NotasApp\\notas.exe'
  if (Test-Path -LiteralPath \$defaultExe) { return \$defaultExe }
  return \$FallbackExe
}

try {
  Write-UpdateLog "Inicio de actualización. PID=\$currentPid IsExe=\$isExe NeedsElevation=\$needsElevation AppDir=\$appDir"
  if (-not (Test-Path -LiteralPath \$packagePath)) {
    throw "No se encontró el paquete descargado: \$packagePath"
  }

  Unblock-File -LiteralPath \$packagePath -ErrorAction SilentlyContinue
  Wait-Process -Id \$currentPid -Timeout 25 -ErrorAction SilentlyContinue
  if (Get-Process -Id \$currentPid -ErrorAction SilentlyContinue) {
    Write-UpdateLog "PID \$currentPid aún activo tras esperar; forzando cierre."
    Stop-Process -Id \$currentPid -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 350
  }
  Start-Sleep -Milliseconds 400
  Wait-FilesUnlocked -DirPath \$appDir -MaxSeconds 15

  if (\$isExe) {
    \$scopeArg = if (\$needsElevation) { '/ALLUSERS' } else { '/CURRENTUSER' }
    \$innoArgs = @(
      '/SP-',
      '/SILENT',
      '/SUPPRESSMSGBOXES',
      '/NORESTART',
      '/CLOSEAPPLICATIONS',
      '/FORCECLOSEAPPLICATIONS',
      \$scopeArg,
      "/DIR=`"\$appDir`"",
      "/LOG=`"\$innoLogPath`""
    )
    \$innoArgsLine = (\$innoArgs -join ' ')
    Write-UpdateLog ("Ejecutando instalador Inno Setup: " + \$innoArgsLine)
    if (\$needsElevation) {
      \$proc = Start-Process -FilePath \$packagePath -ArgumentList \$innoArgsLine -Verb RunAs -Wait -PassThru
    } else {
      \$proc = Start-Process -FilePath \$packagePath -ArgumentList \$innoArgsLine -Wait -PassThru
    }
    Write-UpdateLog "ExitCode instalador: \$(\$proc.ExitCode)"

    if (\$proc.ExitCode -eq 0) {
      \$targetExe = Resolve-InstalledExe -PreferredDir \$appDir -FallbackExe \$currentExe
      Write-UpdateLog "Relanzando aplicación: \$targetExe"
      if (Test-Path -LiteralPath \$targetExe) {
        Start-Process -FilePath \$targetExe -WorkingDirectory ([System.IO.Path]::GetDirectoryName(\$targetExe))
      }
    } else {
      Write-UpdateLog "Fallo silencioso (ExitCode=\$(\$proc.ExitCode)). Abriendo instalador interactivo."
      Show-UpdatePopup "La actualización automática no pudo completarse (código \$(\$proc.ExitCode)). Se abrirá el instalador para que puedas completarla manualmente.`n`nLog: \$logPath"
      Start-Process -FilePath \$packagePath
    }
  } else {
    Write-UpdateLog "Extrayendo paquete portable en \$extractDir"
    if (Test-Path -LiteralPath \$extractDir) {
      Remove-Item -LiteralPath \$extractDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    Expand-Archive -LiteralPath \$packagePath -DestinationPath \$extractDir -Force

    \$sourceRoot = \$extractDir
    if (-not (Test-Path -LiteralPath (Join-Path \$sourceRoot 'notas.exe'))) {
      \$subDirs = Get-ChildItem -LiteralPath \$extractDir -Directory
      if (\$subDirs.Count -eq 1 -and (Test-Path -LiteralPath (Join-Path \$subDirs[0].FullName 'notas.exe'))) {
        \$sourceRoot = \$subDirs[0].FullName
      } else {
        throw "El archivo ZIP no contiene notas.exe en su raíz."
      }
    }

    \$copied = \$false
    \$lastErr = \$null
    for (\$attempt = 1; \$attempt -le 6; \$attempt++) {
      try {
        Copy-Item -Path (Join-Path \$sourceRoot '*') -Destination \$appDir -Recurse -Force
        \$copied = \$true
        break
      } catch {
        \$lastErr = \$_
        Write-UpdateLog "Reintento \$attempt/6 de copia portable falló: \$(\$_.Exception.Message)"
        Start-Sleep -Milliseconds 500
      }
    }
    if (-not \$copied) {
      throw "No se pudieron reemplazar los archivos tras 6 intentos: \$lastErr"
    }

    Remove-Item -LiteralPath \$extractDir -Recurse -Force -ErrorAction SilentlyContinue
    Write-UpdateLog "Actualización portable completada. Relanzando \$currentExe"
    if (Test-Path -LiteralPath \$currentExe) {
      Start-Process -FilePath \$currentExe -WorkingDirectory \$appDir
    }
  }
} catch {
  \$errMsg = \$_.Exception.Message
  Write-UpdateLog "ERROR CRÍTICO: \$errMsg"
  Show-UpdatePopup "No se pudo completar la actualización de NotasApp.`n`nDetalle: \$errMsg`nLog: \$logPath"
  try {
    if (Test-Path -LiteralPath \$packagePath) {
      Start-Process -FilePath 'explorer.exe' -ArgumentList "/select,`"\$packagePath`""
    }
  } catch {}
} finally {
  if (\$vbsPath -and (Test-Path -LiteralPath \$vbsPath)) {
    Remove-Item -LiteralPath \$vbsPath -Force -ErrorAction SilentlyContinue
  }
  Remove-Item -LiteralPath \$MyInvocation.MyCommand.Path -Force -ErrorAction SilentlyContinue
}
''';
  }

  static Future<_UpdateCheckResult> _fetchLatestUpdateResult() async {
    final client = http.Client();
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = packageInfo.version.split('+').first.split('-').first.trim();

      final url = Uri.parse('https://api.github.com/repos/$repoOwner/$repoName/releases/latest');
      final response = await client.get(
        url,
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'NotasApp-Updater',
        },
      ).timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) {
        return const _UpdateCheckResult(
          message: 'Error al consultar versiones. Revisa tu conexión a internet.',
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      String latestTag = (data['tag_name'] ?? '').toString().trim();
      if (latestTag.startsWith('v') || latestTag.startsWith('V')) {
        latestTag = latestTag.substring(1);
      }
      // Strip optional pre-release/build suffix when comparing X.Y.Z
      final cleanLatest = latestTag.split('+').first.split('-').first.trim();

      if (cleanLatest != currentVersion && _isNewer(currentVersion, cleanLatest)) {
        if (!Platform.isAndroid && !Platform.isWindows) {
          return const _UpdateCheckResult(
            message: 'Las actualizaciones automáticas están disponibles solo para Android y Windows.',
          );
        }

        final assets = (data['assets'] as List<dynamic>? ?? const []);
        final isWindows = Platform.isWindows;
        String? downloadUrl;
        String? selectedAssetName;
        int? apkSize;
        String? checksumsUrl;
        bool isWindowsPortable = false;

        for (final rawAsset in assets) {
          if (rawAsset is Map<String, dynamic>) {
            final name = (rawAsset['name'] ?? '').toString().toLowerCase();
            if (name == 'sha256sums.txt') {
              checksumsUrl = rawAsset['browser_download_url']?.toString();
              break;
            }
          }
        }

        if (isWindows) {
          final appDir = File(Platform.resolvedExecutable).parent.path;
          final preferInstaller = isInnoSetupInstallation(appDir);
          final selected = selectWindowsReleaseAsset(
            assets,
            preferInstaller: preferInstaller,
          );
          if (selected != null) {
            selectedAssetName = (selected['name'] ?? '').toString();
            downloadUrl = selected['browser_download_url']?.toString();
            final sizeVal = selected['size'];
            apkSize = sizeVal is int ? sizeVal : (sizeVal is num ? sizeVal.toInt() : null);
            isWindowsPortable = selectedAssetName.toLowerCase().endsWith('.zip');
          }
        } else {
          for (final rawAsset in assets) {
            if (rawAsset is Map<String, dynamic>) {
              final originalName = (rawAsset['name'] ?? '').toString();
              if (originalName.toLowerCase().endsWith('.apk')) {
                downloadUrl = rawAsset['browser_download_url']?.toString();
                selectedAssetName = originalName;
                final sizeVal = rawAsset['size'];
                apkSize = sizeVal is int ? sizeVal : (sizeVal is num ? sizeVal.toInt() : null);
                break;
              }
            }
          }
        }

        if (downloadUrl != null &&
            downloadUrl.isNotEmpty &&
            isTrustedDownloadUrl(downloadUrl)) {
          String? expectedSha256;
          if (checksumsUrl != null &&
              selectedAssetName != null &&
              isTrustedDownloadUrl(checksumsUrl)) {
            try {
              final sumRes = await client
                  .get(Uri.parse(checksumsUrl))
                  .timeout(const Duration(seconds: 10));
              if (sumRes.statusCode == 200) {
                expectedSha256 = parseSha256ForAsset(sumRes.body, selectedAssetName);
              }
            } catch (_) {
              // Optional on releases published before SHA256SUMS.txt existed.
            }
          }

          return _UpdateCheckResult(
            info: ReleaseUpdateInfo(
              currentVersion: currentVersion,
              latestVersion: latestTag,
              downloadUrl: downloadUrl,
              releaseNotes: _sanitizeNotes(data['body']?.toString()),
              apkSizeBytes: apkSize,
              expectedSha256: expectedSha256,
              assetName: selectedAssetName,
              isWindowsPortable: isWindowsPortable,
            ),
          );
        }

        return _UpdateCheckResult(
          message: isWindows
              ? 'Nueva versión detectada, pero aún no hay paquete válido de Windows adjunto en GitHub.'
              : 'Nueva versión detectada, pero no hay APK válido adjunto en GitHub.',
        );
      }

      return _UpdateCheckResult(
        message: 'Ya tienes la última versión instalada ($currentVersion).',
      );
    } catch (e) {
      return _UpdateCheckResult(
        message: 'Error buscando actualizaciones: $e',
      );
    } finally {
      client.close();
    }
  }

  static Future<void> checkForUpdatesOnStartup(BuildContext context) async {
    if (_startupCheckDone) return;
    _startupCheckDone = true;

    try {
      final result = await _fetchLatestUpdateResult();
      final info = result.info;
      if (info == null) return;

      try {
        await NotificationService.showInstantNotification(
          'Nueva Actualización',
          'La versión v${info.latestVersion} está disponible para instalar.',
        );
      } catch (_) {
        // Ignore notification errors in headless/test or restricted environments
      }

      if (context.mounted) {
        await _openUpdateScreen(context, info);
      }
    } catch (_) {
      // Startup update check must never crash app startup
    }
  }

  static Future<void> checkForUpdates(BuildContext context) async {
    final result = await _fetchLatestUpdateResult();
    if (!context.mounted) return;

    if (result.info != null) {
      await _openUpdateScreen(context, result.info!);
    } else {
      _showNoUpdateDialog(
        context,
        result.message ?? 'Error al consultar versiones. Revisa tu conexión a internet.',
      );
    }
  }

  static Future<void> checkForUpdatesSilently() async {
    try {
      final result = await _fetchLatestUpdateResult();
      final info = result.info;
      if (info != null) {
        await NotificationService.showInstantNotification(
          'Nueva Actualización',
          'La versión v${info.latestVersion} está disponible. Ve a configuración para instalarla.',
        );
      }
    } catch (_) {
      // Do nothing on silent fail
    }
  }

  static Future<void> _openUpdateScreen(BuildContext context, ReleaseUpdateInfo info) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => UpdateScreen(info: info),
      ),
    );
  }

  static bool _isNewer(String current, String latest) {
    final currParts = current.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final latestParts = latest.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final maxLength = currParts.length > latestParts.length ? currParts.length : latestParts.length;

    for (int i = 0; i < maxLength; i++) {
      final c = i < currParts.length ? currParts[i] : 0;
      final l = i < latestParts.length ? latestParts[i] : 0;
      if (l > c) return true;
      if (l < c) return false;
    }
    return false;
  }

  static void _showNoUpdateDialog(BuildContext context, String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Actualizaciones'),
        content: Text(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

class UpdateScreen extends StatefulWidget {
  final ReleaseUpdateInfo info;

  const UpdateScreen({super.key, required this.info});

  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
  bool _isDownloading = false;
  bool _isPaused = false;
  bool _isCompleted = false;
  bool _hasError = false;

  int _downloadedBytes = 0;
  int _totalBytes = 0;
  double _progress = 0.0;
  String _status = 'Hay una nueva versión disponible lista para descargar.';

  http.Client? _client;
  StreamSubscription<List<int>>? _subscription;
  IOSink? _sink;
  int _sessionId = 0;

  @override
  void initState() {
    super.initState();
    _totalBytes = widget.info.apkSizeBytes ?? 0;
    _inspectExistingFiles();
  }

  @override
  void dispose() {
    _sessionId++;
    _subscription?.cancel();
    _subscription = null;
    _closeSinkSyncSafe();
    _client?.close();
    _client = null;
    super.dispose();
  }

  void _closeSinkSyncSafe() {
    final sink = _sink;
    _sink = null;
    if (sink != null) {
      unawaited(
        sink.flush().catchError((_) {}).whenComplete(() => sink.close().catchError((_) {})),
      );
    }
  }

  Future<(File partFile, File finalFile)> _resolveApkFiles() async {
    final dir = await AppCacheService.getCacheDirectory();
    final safeVersion = widget.info.latestVersion.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final lowerUrl = widget.info.downloadUrl.toLowerCase();
    final ext = Platform.isWindows ? (lowerUrl.contains('.exe') ? 'exe' : 'zip') : 'apk';
    return (
      File(p.join(dir.path, 'update_v$safeVersion.$ext.part')),
      File(p.join(dir.path, 'update_v$safeVersion.$ext')),
    );
  }

  Future<void> _inspectExistingFiles() async {
    try {
      final (partFile, finalFile) = await _resolveApkFiles();
      if (!mounted) return;

      if (await finalFile.exists()) {
        final len = await finalFile.length();
        final expectedSize = widget.info.apkSizeBytes;
        if (len > 0 && (expectedSize == null || len == expectedSize)) {
          if (!mounted) return;
          setState(() {
            _isCompleted = true;
            _downloadedBytes = len;
            _totalBytes = expectedSize ?? len;
            _progress = 1.0;
            _status = 'Actualización descargada y lista para instalar.';
          });
          return;
        }
        await finalFile.delete();
      }

      if (await partFile.exists()) {
        final partLen = await partFile.length();
        if (partLen > 0 && mounted) {
          final total = widget.info.apkSizeBytes ?? 0;
          setState(() {
            _isPaused = true;
            _downloadedBytes = partLen;
            _totalBytes = total;
            _progress = total > 0 ? (partLen / total).clamp(0.0, 1.0) : 0.0;
            _status = 'Descarga en pausa (${_formatBytes(partLen)} descargados).';
          });
        }
      }
    } catch (_) {
      // Headless VM widget tests or uninitialized path_provider fall back cleanly to idle
    }
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _startOrResumeDownload({bool isRetry = false}) async {
    if (_isDownloading) return;

    if (!UpdaterService.isTrustedDownloadUrl(widget.info.downloadUrl)) {
      setState(() {
        _hasError = true;
        _status = 'URL de descarga no confiable.';
      });
      return;
    }

    AppHaptics.light(context);
    final currentSession = ++_sessionId;

    setState(() {
      _isDownloading = true;
      _isPaused = false;
      _hasError = false;
      _status = _downloadedBytes > 0 ? 'Reanudando descarga...' : 'Conectando con GitHub...';
    });

    try {
      final (partFile, finalFile) = await _resolveApkFiles();
      if (!mounted || currentSession != _sessionId) return;

      int existingBytes = 0;
      if (await partFile.exists()) {
        existingBytes = await partFile.length();
      }

      if (widget.info.apkSizeBytes != null &&
          existingBytes > 0 &&
          existingBytes == widget.info.apkSizeBytes) {
        if (await finalFile.exists()) await finalFile.delete();
        await partFile.rename(finalFile.path);
        if (!mounted || currentSession != _sessionId) return;
        setState(() {
          _isDownloading = false;
          _isPaused = false;
          _isCompleted = true;
          _downloadedBytes = existingBytes;
          _totalBytes = existingBytes;
          _progress = 1.0;
          _status = 'Descarga completada. Verificando integridad...';
        });
        await _installApk();
        return;
      }

      final client = http.Client();
      _client = client;

      final request = http.Request('GET', Uri.parse(widget.info.downloadUrl));
      if (existingBytes > 0) {
        request.headers['Range'] = 'bytes=$existingBytes-';
      }

      final response = await client.send(request);
      if (!mounted || currentSession != _sessionId) {
        client.close();
        return;
      }

      if (response.statusCode == 416) {
        if (await partFile.exists()) await partFile.delete();
        client.close();
        _client = null;
        if (isRetry) {
          throw const HttpException('HTTP 416');
        }
        setState(() {
          _downloadedBytes = 0;
          _progress = 0.0;
          _isDownloading = false;
        });
        await _startOrResumeDownload(isRetry: true);
        return;
      }

      if (response.statusCode != 200 && response.statusCode != 206) {
        throw HttpException('HTTP ${response.statusCode}');
      }

      final isResumed = response.statusCode == 206 && existingBytes > 0;
      final sink = partFile.openWrite(mode: isResumed ? FileMode.append : FileMode.write);
      _sink = sink;

      final contentLen = response.contentLength ?? 0;
      int startBytes = isResumed ? existingBytes : 0;
      int totalBytes = isResumed
          ? (contentLen > 0 ? existingBytes + contentLen : (widget.info.apkSizeBytes ?? 0))
          : (contentLen > 0 ? contentLen : (widget.info.apkSizeBytes ?? 0));

      setState(() {
        _downloadedBytes = startBytes;
        _totalBytes = totalBytes;
        _progress = totalBytes > 0 ? (startBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
        _status = isResumed ? 'Descarga reanudada...' : 'Descargando actualización...';
      });

      var lastUiTick = DateTime.fromMillisecondsSinceEpoch(0);
      _subscription = response.stream.listen(
        (List<int> chunk) {
          if (currentSession != _sessionId) return;
          sink.add(chunk);
          _downloadedBytes += chunk.length;
          final now = DateTime.now();
          if (mounted && now.difference(lastUiTick).inMilliseconds >= 100) {
            lastUiTick = now;
            setState(() {
              if (_totalBytes > 0) {
                _progress = (_downloadedBytes / _totalBytes).clamp(0.0, 1.0);
              }
              _status = 'Descargando actualización...';
            });
          }
        },
        onDone: () async {
          if (currentSession != _sessionId || _isPaused) return;
          try {
            await sink.flush();
            await sink.close();
            if (_sink == sink) _sink = null;
            if (_client == client) {
              client.close();
              _client = null;
            }
            if (await finalFile.exists()) await finalFile.delete();
            await partFile.rename(finalFile.path);
            if (!mounted || currentSession != _sessionId) return;
            setState(() {
              _isDownloading = false;
              _isPaused = false;
              _isCompleted = true;
              _progress = 1.0;
              _status = 'Descarga completada. Verificando integridad...';
            });
            await _installApk();
          } catch (e) {
            if (!mounted || currentSession != _sessionId) return;
            setState(() {
              _isDownloading = false;
              _hasError = true;
              _status = 'Error preparando el archivo de instalación: $e';
            });
          }
        },
        onError: (Object error) async {
          if (currentSession != _sessionId || _isPaused) return;
          await sink.flush().catchError((_) {});
          await sink.close().catchError((_) {});
          if (_sink == sink) _sink = null;
          if (_client == client) {
            client.close();
            _client = null;
          }
          if (!mounted) return;
          setState(() {
            _isDownloading = false;
            _hasError = true;
            _isPaused = _downloadedBytes > 0;
            _status = _downloadedBytes > 0
                ? 'Conexión interrumpida (${_formatBytes(_downloadedBytes)} guardados). Pulsa Reanudar.'
                : 'Error en la descarga. Revisa tu conexión e intenta de nuevo.';
          });
        },
        cancelOnError: true,
      );
    } catch (e) {
      _client?.close();
      _client = null;
      if (!mounted || currentSession != _sessionId) return;
      setState(() {
        _isDownloading = false;
        _hasError = true;
        _isPaused = _downloadedBytes > 0;
        _status = _downloadedBytes > 0
            ? 'No se pudo continuar (${_formatBytes(_downloadedBytes)} guardados). Intenta Reanudar.'
            : 'Error iniciando la descarga: $e';
      });
    }
  }

  Future<void> _pauseDownload() async {
    AppHaptics.selection(context);
    _sessionId++;
    final sub = _subscription;
    _subscription = null;
    final sink = _sink;
    _sink = null;
    final client = _client;
    _client = null;

    setState(() {
      _isDownloading = false;
      _isPaused = _downloadedBytes > 0;
      _status = _downloadedBytes > 0
          ? 'Descarga pausada (${_formatBytes(_downloadedBytes)} guardados).'
          : 'Descarga detenida.';
    });

    await sub?.cancel();
    if (sink != null) {
      await sink.flush().catchError((_) {});
      await sink.close().catchError((_) {});
    }
    client?.close();
  }

  Future<void> _cancelDownload() async {
    AppHaptics.selection(context);
    await _pauseDownload();
    try {
      final (partFile, finalFile) = await _resolveApkFiles();
      if (await partFile.exists()) await partFile.delete();
      if (await finalFile.exists()) await finalFile.delete();
    } catch (_) {
      // Ignore cleanup errors
    }
    if (!mounted) return;
    setState(() {
      _isDownloading = false;
      _isPaused = false;
      _isCompleted = false;
      _hasError = false;
      _downloadedBytes = 0;
      _progress = 0.0;
      _status = 'Descarga cancelada.';
    });
  }

  Future<void> _installApk() async {
    AppHaptics.light(context);
    try {
      final (_, finalFile) = await _resolveApkFiles();
      if (!await finalFile.exists()) {
        if (!mounted) return;
        setState(() {
          _isCompleted = false;
          _downloadedBytes = 0;
          _progress = 0.0;
          _hasError = true;
          _status = 'El archivo APK no se encuentra en caché. Descárgalo nuevamente.';
        });
        return;
      }

      final expectedSha = widget.info.expectedSha256;
      if (expectedSha != null && expectedSha.isNotEmpty) {
        final digest = await sha256.bind(finalFile.openRead()).first;
        final actualSha = digest.toString().toLowerCase();
        if (actualSha != expectedSha.toLowerCase()) {
          await finalFile.delete();
          if (!mounted) return;
          setState(() {
            _isCompleted = false;
            _downloadedBytes = 0;
            _progress = 0.0;
            _hasError = true;
            _status =
                'Verificación SHA-256 fallida: el archivo descargado está corrupto o alterado. Descárgalo nuevamente.';
          });
          return;
        }
      }

      if (Platform.isAndroid) {
        var permStatus = await Permission.requestInstallPackages.status;
        if (!permStatus.isGranted) {
          permStatus = await Permission.requestInstallPackages.request();
        }
        if (!mounted) return;
        if (!permStatus.isGranted) {
          setState(() {
            _hasError = true;
            _status =
                'Permiso requerido: habilita "Instalar apps desconocidas" para NotasApp y vuelve a pulsar Instalar Ahora.';
          });
          return;
        }
      }

      if (Platform.isWindows) {
        await _installWindowsUpdate(finalFile);
        return;
      }
      if (Platform.isAndroid) {
        try {
          const updaterChannel = MethodChannel('com.example.notas/updater');
          final launched = await updaterChannel.invokeMethod<bool>(
            'installApk',
            {'path': finalFile.path},
          );
          if (launched == true) {
            if (!mounted) return;
            setState(() {
              _hasError = false;
              _status =
                  'Instalador abierto. Si cancelaste la ventana de Android, puedes pulsar Instalar Ahora de nuevo.';
            });
            return;
          }
        } on MissingPluginException {
          // Fall back to OpenFilex below
        } catch (_) {
          // Fall back to OpenFilex below
        }
      }
      final result = await OpenFilex.open(
        finalFile.path,
        type: Platform.isAndroid ? 'application/vnd.android.package-archive' : null,
      );
      if (!mounted) return;

      if (result.type != ResultType.done) {
        setState(() {
          _hasError = true;
          _status = 'No se pudo abrir el instalador (${result.message}). Pulsa Instalar Ahora para reintentar.';
        });
      } else {
        setState(() {
          _hasError = false;
          _status = 'Instalador abierto. Si cancelaste la ventana de Android, puedes pulsar Instalar Ahora de nuevo.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hasError = true;
        _status = 'Error al lanzar el instalador: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.visualTokens;
    final topInset = MediaQuery.paddingOf(context).top + kToolbarHeight;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final percentText = '${(_progress * 100).clamp(0, 100).toStringAsFixed(1)}%';
    final sizeLabel = widget.info.apkSizeBytes != null ? _formatBytes(widget.info.apkSizeBytes!) : null;
    final progressCounter = _totalBytes > 0
        ? '${_formatBytes(_downloadedBytes)} / ${_formatBytes(_totalBytes)}'
        : _formatBytes(_downloadedBytes);

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: scheme.surface,
      appBar: const FrostedAppBar(
        title: Text('Actualización Disponible'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, topInset + 12, 16, 28 + bottomInset),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(tokens.cardRadius),
                  border: Border.all(color: tokens.accentColor.withValues(alpha: 0.35)),
                ),
                child: Column(
                  children: [
                    TonalIconBadge(
                      icon: Icons.system_update_rounded,
                      color: tokens.accentColor,
                      size: 64,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Nueva versión v${widget.info.latestVersion}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: tokens.accentContainer,
                            borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                          ),
                          child: Text(
                            'v${widget.info.currentVersion}  ➔  v${widget.info.latestVersion}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: tokens.onAccentContainer,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        if (sizeLabel != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                            ),
                            child: Text(
                              sizeLabel,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurfaceVariant,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        if (Platform.isWindows)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                            ),
                            child: Text(
                              widget.info.isWindowsPortable
                                  ? 'Portable (.zip)'
                                  : 'Instalador (.exe)',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(tokens.cardRadius),
              border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.new_releases_rounded, size: 19, color: tokens.accentColor),
                    const SizedBox(width: 8),
                    Text(
                      'Novedades de la versión',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  widget.info.releaseNotes,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(tokens.cardRadius),
              border: Border.all(
                color: _hasError
                    ? scheme.error.withValues(alpha: 0.45)
                    : scheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _status,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: _hasError ? scheme.error : scheme.onSurface,
                  ),
                ),
                if (_isDownloading || _isPaused || _isCompleted) ...[
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                    child: LinearProgressIndicator(
                      value: (_isDownloading && _totalBytes == 0) ? null : _progress,
                      minHeight: 8,
                      backgroundColor: scheme.surfaceContainerHighest,
                      color: tokens.accentColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        progressCounter,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        percentText,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: tokens.accentColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: _buildActionButtons(context),
                ),
              ],
            ),
          ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openDownloadedPackageFolder() async {
    try {
      final (_, finalFile) = await _resolveApkFiles();
      if (await finalFile.exists()) {
        await Process.start('explorer.exe', ['/select,${finalFile.path}']);
      } else {
        await Process.start('explorer.exe', [finalFile.parent.path]);
      }
    } catch (_) {}
  }

  List<Widget> _buildActionButtons(BuildContext context) {
    if (_isDownloading) {
      return [
        TextButton(
          onPressed: _cancelDownload,
          child: const Text('Cancelar'),
        ),
        const Spacer(),
        FilledButton.tonalIcon(
          onPressed: _pauseDownload,
          icon: const Icon(Icons.pause_rounded),
          label: const Text('Pausar'),
        ),
      ];
    }

    if (_isCompleted) {
      return [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
        if (_hasError && Platform.isWindows)
          TextButton.icon(
            onPressed: _openDownloadedPackageFolder,
            icon: const Icon(Icons.folder_open_rounded, size: 17),
            label: const Text('Abrir carpeta'),
          ),
        const Spacer(),
        FilledButton.icon(
          onPressed: _installApk,
          icon: Icon(Platform.isWindows ? Icons.system_update_alt_rounded : Icons.install_mobile_rounded),
          label: Text(Platform.isWindows ? 'Instalar y Reiniciar' : 'Instalar Ahora'),
        ),
      ];
    }

    if (_isPaused) {
      return [
        TextButton(
          onPressed: _cancelDownload,
          child: const Text('Cancelar'),
        ),
        const Spacer(),
        FilledButton.icon(
          onPressed: _startOrResumeDownload,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Reanudar'),
        ),
      ];
    }

    return [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Más tarde'),
      ),
      const Spacer(),
      FilledButton.icon(
        onPressed: _startOrResumeDownload,
        icon: const Icon(Icons.download_rounded),
        label: const Text('Actualizar Ahora'),
      ),
    ];
  }

  Future<void> _installWindowsUpdate(File packageFile) async {
    if (!await packageFile.exists()) {
      throw const FileSystemException('Paquete de actualización no encontrado.');
    }
    final currentExePath = Platform.resolvedExecutable;
    final appDir = File(currentExePath).parent.path;
    final packagePath = packageFile.path;
    final isExeInstaller = packagePath.toLowerCase().endsWith('.exe');
    final needsElevation = isExeInstaller && !UpdaterService.isDirectoryWritable(appDir);
    final tempDir = await AppCacheService.getCacheDirectory();
    final psFile = File(p.join(tempDir.path, 'notas_auto_update_$pid.ps1'));
    final vbsFile = File(p.join(tempDir.path, 'notas_launch_update_$pid.vbs'));
    final extractDir = p.join(tempDir.path, 'notas_update_extract_$pid');
    final logPath = p.join(tempDir.path, 'windows_update.log');
    final innoLogPath = p.join(tempDir.path, 'inno_setup_update.log');

    final psScript = UpdaterService.buildWindowsUpdateScript(
      currentPid: pid,
      packagePath: packagePath,
      currentExePath: currentExePath,
      appDir: appDir,
      extractDir: extractDir,
      logPath: logPath,
      innoLogPath: innoLogPath,
      isExeInstaller: isExeInstaller,
      needsElevation: needsElevation,
      vbsLauncherPath: vbsFile.path,
    );

    // Write UTF-8 with BOM so Windows PowerShell 5.1 parses accented paths correctly.
    await psFile.writeAsBytes(
      <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(psScript)],
      flush: true,
    );

    if (mounted) {
      setState(() {
        _status = isExeInstaller
            ? 'Instalando actualización y reiniciando NotasApp...'
            : 'Extrayendo archivos y reiniciando NotasApp...';
      });
    }

    await UpdaterService.launchDetachedPowerShellScript(
      psFile: psFile,
      vbsFile: vbsFile,
    );

    await Future<void>.delayed(const Duration(milliseconds: 350));
    exit(0);
  }
}

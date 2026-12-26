import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'aula_settings_service.dart' as aula_settings;
import 'database_helper.dart';
import 'secure_credential_store.dart';

class DriveRemoteUpdateInfo {
  final String fileId;
  final DateTime remoteModifiedTime;
  final String folderName;

  const DriveRemoteUpdateInfo({
    required this.fileId,
    required this.remoteModifiedTime,
    required this.folderName,
  });
}

class DriveBackupEntry {
  final String id;
  final String name;
  final DateTime? modifiedTime;
  final int sizeBytes;

  const DriveBackupEntry({
    required this.id,
    required this.name,
    this.modifiedTime,
    this.sizeBytes = 0,
  });
}

class UnifiedSyncResult {
  final bool bundleUploaded;
  final bool backupCreated;
  final int aulaFilesUploaded;
  final int aulaFilesSkipped;
  final String summary;

  const UnifiedSyncResult({
    this.bundleUploaded = false,
    this.backupCreated = false,
    this.aulaFilesUploaded = 0,
    this.aulaFilesSkipped = 0,
    this.summary = '',
  });
}

enum DriveSyncState {
  unconfigured,
  syncing,
  synced,
  tokenExpired,
  error,
}

class DriveSyncStatus {
  final DriveSyncState state;
  final String? lastSyncIso;
  final String? message;

  const DriveSyncStatus({
    this.state = DriveSyncState.unconfigured,
    this.lastSyncIso,
    this.message,
  });

  bool get isConfigured => state != DriveSyncState.unconfigured;
  bool get isExpired => state == DriveSyncState.tokenExpired;
  bool get isError => state == DriveSyncState.error;
}

class GoogleDriveTokenExpiredException implements Exception {
  final String message;
  const GoogleDriveTokenExpiredException(this.message);
  @override
  String toString() => message;
}

class CloudSyncConfig {
  final String? folderPath;
  final String? githubToken;
  final String? gistId;
  final String? googleDriveRefreshToken;
  final String? googleDriveFolderId;
  final String? googleDriveFileId;
  final String? googleDriveClientId;
  final String? googleDriveClientSecret;
  final String? googleDriveTokenUrl;
  final String? googleDriveUserEmail;
  final String googleDriveFolderName;
  final String? googleDriveAuthMode;
  final bool syncAulaFiles;
  final bool autoSyncEnabled;
  final String? lastSyncIso;

  const CloudSyncConfig({
    this.folderPath,
    this.githubToken,
    this.gistId,
    this.googleDriveRefreshToken,
    this.googleDriveFolderId,
    this.googleDriveFileId,
    this.googleDriveClientId,
    this.googleDriveClientSecret,
    this.googleDriveTokenUrl,
    this.googleDriveUserEmail,
    this.googleDriveFolderName = CloudSyncService.driveVaultName,
    this.googleDriveAuthMode,
    this.syncAulaFiles = true,
    this.autoSyncEnabled = false,
    this.lastSyncIso,
  });

  bool get hasFolder => folderPath != null && folderPath!.trim().isNotEmpty;
  bool get hasGistAuth => githubToken != null && githubToken!.trim().isNotEmpty;
  bool get hasGoogleDriveAuth =>
      (googleDriveRefreshToken != null &&
          googleDriveRefreshToken!.trim().isNotEmpty) ||
      googleDriveAuthMode == 'android_play_services';
}

/// Obsidian-style multi-device synchronization service.
///
/// Packages SQLite academic data plus visual/app preferences into a portable
/// `notas_sync_bundle.json` file that syncs cleanly across Android and Desktop
/// via Google Drive (Obsidian-Google-Drive protocol), a private GitHub Gist, or
/// a linked Cloud Folder.
class CloudSyncService {
  static const String bundleFileName = 'notas_sync_bundle.json';
  static const int bundleFormatVersion = 1;
  static const String ogdAuthPortalUrl = 'https://ogd.richardxiong.com';
  static const String ogdDefaultTokenServerUrl =
      'https://ogd-server.richardxiong.com/api/access';
  static const String driveVaultName = 'NotasApp';
  static const String backupsFolderName = 'Respaldos';
  static const String aulaFolderName = 'Aula USM';
  static const int maxAulaDriveFileBytes = 25 * 1024 * 1024;
  static const int maxRetainedBackups = 10;

  /// Optional compile-time Google Cloud Console OAuth Desktop credentials.
  static const String defaultGoogleOAuthClientId =
      String.fromEnvironment('GOOGLE_OAUTH_CLIENT_ID');
  static const String defaultGoogleOAuthClientSecret =
      String.fromEnvironment('GOOGLE_OAUTH_CLIENT_SECRET');

  static const _folderPathKey = 'sync_folder_path';
  static const _githubTokenKey = 'sync_github_token';
  static const _gistIdKey = 'sync_gist_id';
  static const _gdriveRefreshTokenKey = 'sync_gdrive_refresh_token';
  static const _gdriveFolderIdKey = 'sync_gdrive_folder_id';
  static const _gdriveBackupsFolderIdKey = 'sync_gdrive_backups_folder_id';
  static const _gdriveAulaFolderIdKey = 'sync_gdrive_aula_folder_id';
  static const _gdriveFileIdKey = 'sync_gdrive_file_id';
  static const _gdriveRemoteModifiedTimeKey = 'sync_gdrive_remote_modified_time';
  static const _gdriveDismissedRemoteMtimeKey =
      'sync_gdrive_dismissed_remote_mtime';
  static const _gdriveClientIdKey = 'sync_gdrive_client_id';
  static const _gdriveClientSecretKey = 'sync_gdrive_client_secret';
  static const _gdriveTokenUrlKey = 'sync_gdrive_token_url';
  static const _gdriveUserEmailKey = 'sync_gdrive_user_email';
  static const _gdriveVaultNameKey = 'sync_gdrive_vault_name';
  static const _gdriveAuthModeKey = 'sync_gdrive_auth_mode';
  static const _syncAulaFilesKey = 'sync_gdrive_include_aula';
  static const _gdriveTokenExpiredKey = 'sync_gdrive_token_expired';
  static const _gdriveLastErrorKey = 'sync_gdrive_last_error';
  static const _autoSyncKey = 'sync_auto_enabled';
  static const _lastSyncKey = 'sync_last_time';

  static const MethodChannel _androidDriveAuthChannel =
      MethodChannel('com.example.notas/google_drive_auth');

  static final ValueNotifier<DriveSyncStatus> driveStatusNotifier =
      ValueNotifier<DriveSyncStatus>(const DriveSyncStatus());

  static String? _cachedDriveAccessToken;
  static int _cachedDriveTokenExpiresAtMs = 0;

  static Future<DriveSyncStatus> refreshStatusNotifier({
    DriveSyncState? overrideState,
    String? overrideMessage,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final cfg = await getConfig();
    final expired = prefs.getBool(_gdriveTokenExpiredKey) ?? false;
    final lastError = prefs.getString(_gdriveLastErrorKey);

    late DriveSyncStatus status;
    if (!cfg.hasGoogleDriveAuth) {
      status = const DriveSyncStatus(state: DriveSyncState.unconfigured);
    } else if (overrideState != null) {
      status = DriveSyncStatus(
        state: overrideState,
        lastSyncIso: cfg.lastSyncIso,
        message: overrideMessage,
      );
    } else if (expired) {
      status = DriveSyncStatus(
        state: DriveSyncState.tokenExpired,
        lastSyncIso: cfg.lastSyncIso,
        message: lastError ??
            'Tu token de Google Drive expiró. Toca para renovarlo.',
      );
    } else if (lastError != null && lastError.isNotEmpty) {
      status = DriveSyncStatus(
        state: DriveSyncState.error,
        lastSyncIso: cfg.lastSyncIso,
        message: lastError,
      );
    } else {
      status = DriveSyncStatus(
        state: DriveSyncState.synced,
        lastSyncIso: cfg.lastSyncIso,
        message: cfg.lastSyncIso != null
            ? 'Sincronizado con Google Drive'
            : 'Conectado a Google Drive',
      );
    }

    driveStatusNotifier.value = status;
    return status;
  }

  static Future<void> markDriveTokenExpired(String reason) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_gdriveTokenExpiredKey, true);
    await prefs.setString(_gdriveLastErrorKey, reason);
    await refreshStatusNotifier();
  }

  static Future<void> _clearDriveError() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_gdriveTokenExpiredKey);
    await prefs.remove(_gdriveLastErrorKey);
  }

  static final List<String> _syncedPrefKeys = [
    'isDarkMode',
    'useDynamicColor',
    'frostedGlassIntensity',
    'bottomNavStyle',
    'navLabelMode',
    'semesterSelectorStyle',
    'enableHorizontalSwipe',
    'surfaceStyle',
    'cardRadiusStyle',
    'subjectColorStyle',
    'hapticsEnabled',
    'escalaNotas',
    'notificationsEnabled',
    'minutosAntesClase',
    'horasAntesEvaluacion',
    'subjectViewMode',
    'isCompactList',
    'gridCrossAxisCount',
    'tertiaryColor',
    'last_semester_id',
    'sync_gdrive_vault_name',
    ...aula_settings.SettingsService.syncedPrefKeys,
  ];

  static Timer? _autoSyncTimer;
  static bool _isAutoSyncing = false;

  static bool get isAutoSyncHookAttached =>
      DatabaseHelper.onDatabaseMutated != null;

  static void initAutoSyncHook() {
    DatabaseHelper.onDatabaseMutated = scheduleAutoSync;
  }

  static void scheduleAutoSync() {
    _autoSyncTimer?.cancel();
    _autoSyncTimer = Timer(const Duration(seconds: 2), () {
      runAutoSyncIfEnabled();
    });
  }

  static Future<void> runAutoSyncIfEnabled() async {
    if (_isAutoSyncing) return;
    _isAutoSyncing = true;
    try {
      final config = await getConfig();
      if (!config.autoSyncEnabled) return;
      if (config.hasFolder) {
        await syncToFolder(config.folderPath);
      }
      if (config.hasGoogleDriveAuth) {
        await uploadToGoogleDrive();
      }
      if (config.hasGistAuth) {
        await uploadToGist();
      }
    } catch (e) {
      debugPrint('AutoSync omitido por error: $e');
    } finally {
      _isAutoSyncing = false;
    }
  }

  static Future<CloudSyncConfig> getConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final githubToken = await SecureCredentialStore.read(_githubTokenKey);
    final refreshToken = await SecureCredentialStore.read(_gdriveRefreshTokenKey);
    final clientSecret = await SecureCredentialStore.read(_gdriveClientSecretKey);
    return CloudSyncConfig(
      folderPath: prefs.getString(_folderPathKey),
      githubToken: githubToken,
      gistId: prefs.getString(_gistIdKey),
      googleDriveRefreshToken: refreshToken,
      googleDriveFolderId: prefs.getString(_gdriveFolderIdKey),
      googleDriveFileId: prefs.getString(_gdriveFileIdKey),
      googleDriveClientId: prefs.getString(_gdriveClientIdKey),
      googleDriveClientSecret: clientSecret,
      googleDriveTokenUrl: prefs.getString(_gdriveTokenUrlKey),
      googleDriveUserEmail: prefs.getString(_gdriveUserEmailKey),
      googleDriveFolderName: sanitizeDriveFolderName(
        prefs.getString(_gdriveVaultNameKey) ?? driveVaultName,
      ),
      googleDriveAuthMode: prefs.getString(_gdriveAuthModeKey),
      syncAulaFiles: prefs.getBool(_syncAulaFilesKey) ?? true,
      autoSyncEnabled: prefs.getBool(_autoSyncKey) ?? false,
      lastSyncIso: prefs.getString(_lastSyncKey),
    );
  }

  /// Normalizes a user-chosen Google Drive folder name so it is valid on both
  /// Google Drive and local filesystems without path separators or control chars.
  static String sanitizeDriveFolderName(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.isEmpty ? driveVaultName : cleaned;
  }

  static Future<String> getDriveFolderName() async {
    final prefs = await SharedPreferences.getInstance();
    return sanitizeDriveFolderName(
      prefs.getString(_gdriveVaultNameKey) ?? driveVaultName,
    );
  }

  /// Updates the Google Drive root folder name and clears cached Drive folder
  /// and bundle IDs when the name changes so the next sync uses the new folder.
  static Future<String> setDriveFolderName(String rawName) async {
    final prefs = await SharedPreferences.getInstance();
    final previous = sanitizeDriveFolderName(
      prefs.getString(_gdriveVaultNameKey) ?? driveVaultName,
    );
    final sanitized = sanitizeDriveFolderName(rawName);
    await prefs.setString(_gdriveVaultNameKey, sanitized);
    if (previous != sanitized) {
      await prefs.remove(_gdriveFolderIdKey);
      await prefs.remove(_gdriveBackupsFolderIdKey);
      await prefs.remove(_gdriveAulaFolderIdKey);
      await prefs.remove(_gdriveFileIdKey);
    }
    return sanitized;
  }

  static Future<bool> getSyncAulaFilesEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_syncAulaFilesKey) ?? true;
  }

  static Future<void> setSyncAulaFilesEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_syncAulaFilesKey, enabled);
  }

  static Future<void> setFolderPath(String? path) async {
    final prefs = await SharedPreferences.getInstance();
    if (path == null || path.trim().isEmpty) {
      await prefs.remove(_folderPathKey);
    } else {
      await prefs.setString(_folderPathKey, path.trim());
    }
  }

  static Future<void> setGoogleDriveCredentials({
    required String? refreshToken,
    String? clientId,
    String? clientSecret,
    String? tokenUrl,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    _cachedDriveAccessToken = null;
    _cachedDriveTokenExpiresAtMs = 0;

    if (refreshToken == null || refreshToken.trim().isEmpty) {
      await SecureCredentialStore.delete(_gdriveRefreshTokenKey);
      await prefs.remove(_gdriveFolderIdKey);
      await prefs.remove(_gdriveBackupsFolderIdKey);
      await prefs.remove(_gdriveAulaFolderIdKey);
      await prefs.remove(_gdriveFileIdKey);
      await prefs.remove(_gdriveRemoteModifiedTimeKey);
      await prefs.remove(_gdriveDismissedRemoteMtimeKey);
      await prefs.remove(_gdriveUserEmailKey);
    } else {
      await SecureCredentialStore.write(_gdriveRefreshTokenKey, refreshToken.trim());
    }

    if (clientId != null) {
      if (clientId.trim().isEmpty) {
        await prefs.remove(_gdriveClientIdKey);
      } else {
        await prefs.setString(_gdriveClientIdKey, clientId.trim());
      }
    }

    if (clientSecret != null) {
      if (clientSecret.trim().isEmpty) {
        await SecureCredentialStore.delete(_gdriveClientSecretKey);
      } else {
        await SecureCredentialStore.write(_gdriveClientSecretKey, clientSecret.trim());
      }
    }

    if (tokenUrl != null) {
      if (tokenUrl.trim().isEmpty) {
        await prefs.remove(_gdriveTokenUrlKey);
      } else {
        await prefs.setString(_gdriveTokenUrlKey, tokenUrl.trim());
      }
    }

    await _clearDriveError();
    await refreshStatusNotifier();
  }

  static Future<void> setGithubCredentials({
    required String? token,
    String? gistId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (token == null || token.trim().isEmpty) {
      await SecureCredentialStore.delete(_githubTokenKey);
    } else {
      await SecureCredentialStore.write(_githubTokenKey, token.trim());
    }
    if (gistId != null && gistId.trim().isNotEmpty) {
      await prefs.setString(_gistIdKey, gistId.trim());
    } else if (gistId != null) {
      await prefs.remove(_gistIdKey);
    }
  }

  static Future<void> setAutoSyncEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoSyncKey, enabled);
  }

  static Future<void> _recordLastSync() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastSyncKey, DateTime.now().toIso8601String());
  }

  static Future<Map<String, dynamic>> buildSyncBundle({
    Map<String, dynamic>? databaseOverride,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final Map<String, dynamic> settingsMap = {};
    for (final key in _syncedPrefKeys) {
      final val = prefs.get(key);
      if (val != null) {
        settingsMap[key] = val;
      }
    }

    final dbSnapshot =
        databaseOverride ?? await DatabaseHelper.instance.exportFullSnapshot();

    return {
      'formatVersion': bundleFormatVersion,
      'app': 'NotasApp',
      'platform': Platform.operatingSystem,
      'updatedAt': DateTime.now().toIso8601String(),
      'settings': settingsMap,
      'database': dbSnapshot,
    };
  }

  static Future<void> applySyncBundle(
    Map<String, dynamic> bundle, {
    bool restoreDatabase = true,
  }) async {
    if (!bundle.containsKey('database') && !bundle.containsKey('settings')) {
      throw const FormatException('El archivo no es un paquete válido de NotasApp.');
    }

    if (restoreDatabase && bundle['database'] is Map) {
      final dbMap = Map<String, dynamic>.from(bundle['database'] as Map);
      await DatabaseHelper.instance.restoreFullSnapshot(dbMap);
    }

    final prefs = await SharedPreferences.getInstance();
    final rawSettings = bundle['settings'];
    if (rawSettings is Map) {
      for (final key in _syncedPrefKeys) {
        if (!rawSettings.containsKey(key)) {
          if (key == 'tertiaryColor') {
            await prefs.remove(key);
          }
          continue;
        }
        final val = rawSettings[key];
        if (val is bool) {
          await prefs.setBool(key, val);
        } else if (val is int) {
          await prefs.setInt(key, val);
        } else if (val is double) {
          await prefs.setDouble(key, val);
        } else if (val is String) {
          await prefs.setString(key, val);
        }
      }
    }

    await _recordLastSync();
  }

  // --- Method 1: Local Synced Folder (Google Drive Desktop / OneDrive / Local) ---

  static Future<File> syncToFolder([String? customFolderPath]) async {
    final config = await getConfig();
    final folderPath = (customFolderPath ?? config.folderPath)?.trim();
    if (folderPath == null || folderPath.isEmpty) {
      throw Exception('No hay ninguna carpeta sincronizada configurada.');
    }

    final dir = Directory(folderPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final bundle = await buildSyncBundle();
    const encoder = JsonEncoder.withIndent('  ');
    final targetFile = File(p.join(dir.path, bundleFileName));
    await targetFile.writeAsString(encoder.convert(bundle), encoding: utf8);
    await _recordLastSync();
    return targetFile;
  }

  static Future<Map<String, dynamic>> restoreFromFolder([
    String? customFolderPath,
  ]) async {
    final config = await getConfig();
    final folderPath = (customFolderPath ?? config.folderPath)?.trim();
    if (folderPath == null || folderPath.isEmpty) {
      throw Exception('No hay ninguna carpeta sincronizada configurada.');
    }

    final targetFile = File(p.join(folderPath, bundleFileName));
    if (!await targetFile.exists()) {
      throw Exception('No se encontró $bundleFileName en la carpeta seleccionada.');
    }

    final raw = await targetFile.readAsString(encoding: utf8);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    await applySyncBundle(decoded);
    return decoded;
  }

  // --- Method 2: GitHub Private Secret Gist (Obsidian Git style) ---

  static Map<String, String> _githubHeaders(String token) => {
        'Authorization': 'Bearer $token',
        'Accept': 'application/vnd.github+json',
        'Content-Type': 'application/json',
        'X-GitHub-Api-Version': '2022-11-28',
      };

  static Future<String?> discoverExistingGistId(String token) async {
    final client = http.Client();
    try {
      final uri = Uri.parse('https://api.github.com/gists?per_page=100');
      final res = await client
          .get(uri, headers: _githubHeaders(token))
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 401 || res.statusCode == 403) {
        throw Exception('Token de GitHub inválido o sin permiso "gist".');
      }
      if (res.statusCode != 200) {
        throw Exception('Error consultando Gists (HTTP ${res.statusCode}).');
      }

      final list = jsonDecode(res.body) as List<dynamic>;
      for (final item in list) {
        if (item is Map<String, dynamic>) {
          final files = item['files'];
          if (files is Map && files.containsKey(bundleFileName)) {
            final id = item['id']?.toString();
            if (id != null && id.isNotEmpty) {
              return id;
            }
          }
        }
      }
      return null;
    } finally {
      client.close();
    }
  }

  static Future<String> uploadToGist({bool allowRecreate = true}) async {
    final config = await getConfig();
    final token = config.githubToken?.trim();
    if (token == null || token.isEmpty) {
      throw Exception('Configura primero tu Token de GitHub (con permiso gist).');
    }

    String? gistId = config.gistId?.trim();
    if (gistId == null || gistId.isEmpty) {
      gistId = await discoverExistingGistId(token);
      if (gistId != null) {
        await setGithubCredentials(token: token, gistId: gistId);
      }
    }

    final bundle = await buildSyncBundle();
    const encoder = JsonEncoder.withIndent('  ');
    final content = encoder.convert(bundle);

    final client = http.Client();
    try {
      final payload = jsonEncode({
        'description': 'NotasApp Cloud Sync (Privado)',
        'public': false,
        'files': {
          bundleFileName: {'content': content},
        },
      });

      final http.Response res;
      if (gistId != null && gistId.isNotEmpty) {
        res = await client
            .patch(
              Uri.parse('https://api.github.com/gists/$gistId'),
              headers: _githubHeaders(token),
              body: payload,
            )
            .timeout(const Duration(seconds: 20));
      } else {
        res = await client
            .post(
              Uri.parse('https://api.github.com/gists'),
              headers: _githubHeaders(token),
              body: payload,
            )
            .timeout(const Duration(seconds: 20));
      }

      if (res.statusCode == 401 || res.statusCode == 403) {
        throw Exception('Token sin permisos para escribir Gists (HTTP ${res.statusCode}).');
      }
      if (res.statusCode == 404 && gistId != null && gistId.isNotEmpty && allowRecreate) {
        // Stored Gist ID no longer exists; recreate cleanly once
        await setGithubCredentials(token: token, gistId: '');
        return await uploadToGist(allowRecreate: false);
      }
      if (res.statusCode != 200 && res.statusCode != 201) {
        throw Exception('Error al subir a GitHub Gist (HTTP ${res.statusCode}).');
      }

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final savedId = data['id']?.toString() ?? gistId ?? '';
      if (savedId.isNotEmpty) {
        await setGithubCredentials(token: token, gistId: savedId);
      }
      await _recordLastSync();
      return savedId;
    } finally {
      client.close();
    }
  }

  static Future<Map<String, dynamic>> downloadFromGist() async {
    final config = await getConfig();
    final token = config.githubToken?.trim();
    if (token == null || token.isEmpty) {
      throw Exception('Configura primero tu Token de GitHub (con permiso gist).');
    }

    String? gistId = config.gistId?.trim();
    if (gistId == null || gistId.isEmpty) {
      gistId = await discoverExistingGistId(token);
      if (gistId != null) {
        await setGithubCredentials(token: token, gistId: gistId);
      }
    }

    if (gistId == null || gistId.isEmpty) {
      throw Exception('No existe todavía ninguna copia en tu cuenta de GitHub Gist.');
    }

    final client = http.Client();
    try {
      final res = await client
          .get(
            Uri.parse('https://api.github.com/gists/$gistId'),
            headers: _githubHeaders(token),
          )
          .timeout(const Duration(seconds: 20));

      if (res.statusCode == 401 || res.statusCode == 403) {
        throw Exception('Token de GitHub inválido o expirado.');
      }
      if (res.statusCode != 200) {
        throw Exception('No se pudo leer el Gist (HTTP ${res.statusCode}).');
      }

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final files = data['files'] as Map<String, dynamic>?;
      final entry = files?[bundleFileName] as Map<String, dynamic>?;
      if (entry == null) {
        throw Exception('El Gist no contiene $bundleFileName.');
      }

      String? rawJson = entry['content']?.toString();
      if (entry['truncated'] == true && entry['raw_url'] != null) {
        final rawRes = await client
            .get(Uri.parse(entry['raw_url'].toString()), headers: _githubHeaders(token))
            .timeout(const Duration(seconds: 20));
        if (rawRes.statusCode != 200) {
          throw Exception(
            'No se pudo descargar el contenido completo del Gist (HTTP ${rawRes.statusCode}).',
          );
        }
        rawJson = utf8.decode(rawRes.bodyBytes);
      }

      if (rawJson == null || rawJson.trim().isEmpty) {
        throw Exception('La copia en la nube está vacía.');
      }

      final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
      await applySyncBundle(decoded);
      return decoded;
    } finally {
      client.close();
    }
  }

  // --- Method 3: Google Drive Direct Sync (Obsidian-Google-Drive protocol) ---

  static String _escapeDriveQuery(String value) =>
      value.replaceAll('\\', '\\\\').replaceAll("'", "\\'");

  static Future<String> refreshGoogleDriveAccessToken([
    String? customRefreshToken,
  ]) async {
    if (customRefreshToken == null &&
        _cachedDriveAccessToken != null &&
        DateTime.now().millisecondsSinceEpoch <
            _cachedDriveTokenExpiresAtMs - 60000) {
      return _cachedDriveAccessToken!;
    }

    final prefs = await SharedPreferences.getInstance();
    final authMode = prefs.getString(_gdriveAuthModeKey);
    if (Platform.isAndroid &&
        customRefreshToken == null &&
        authMode == 'android_play_services') {
      try {
        final result = await _androidDriveAuthChannel
            .invokeMapMethod<String, dynamic>('silentAuthorizeDrive');
        final token = result?['accessToken']?.toString() ?? '';
        if (token.isNotEmpty) {
          _cachedDriveAccessToken = token;
          _cachedDriveTokenExpiresAtMs =
              DateTime.now().millisecondsSinceEpoch + (55 * 60 * 1000);
          return token;
        }
        const msg =
            'Tu sesión de Google Drive requiere volver a conectar tu cuenta.';
        await markDriveTokenExpired(msg);
        throw const GoogleDriveTokenExpiredException(msg);
      } on GoogleDriveTokenExpiredException {
        rethrow;
      } catch (e) {
        final msg =
            'Tu sesión de Google Drive expiró (${e.toString().replaceFirst('Exception: ', '')}). Vuelve a conectar tu cuenta.';
        await markDriveTokenExpired(msg);
        throw GoogleDriveTokenExpiredException(msg);
      }
    }

    final config = await getConfig();
    final refreshToken =
        (customRefreshToken ?? config.googleDriveRefreshToken)?.trim() ?? '';
    if (refreshToken.isEmpty) {
      throw Exception(
        'Conecta primero tu cuenta de Google en Datos y Almacenamiento.',
      );
    }

    final clientId = (config.googleDriveClientId?.trim().isNotEmpty == true)
        ? config.googleDriveClientId!.trim()
        : defaultGoogleOAuthClientId.trim();
    final clientSecret =
        (config.googleDriveClientSecret?.trim().isNotEmpty == true)
            ? config.googleDriveClientSecret!.trim()
            : defaultGoogleOAuthClientSecret.trim();
    final hasOAuthClient = clientId.isNotEmpty;

    final client = http.Client();
    try {
      final http.Response res;
      if (hasOAuthClient) {
        final body = <String, String>{
          'client_id': clientId,
          'grant_type': 'refresh_token',
          'refresh_token': refreshToken,
        };
        if (clientSecret.isNotEmpty) {
          body['client_secret'] = clientSecret;
        }
        res = await client
            .post(
              Uri.parse('https://oauth2.googleapis.com/token'),
              headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
              },
              body: body,
            )
            .timeout(const Duration(seconds: 20));
      } else {
        final serverUrl = config.googleDriveTokenUrl?.trim().isNotEmpty == true
            ? config.googleDriveTokenUrl!.trim()
            : ogdDefaultTokenServerUrl;
        res = await client
            .post(
              Uri.parse(serverUrl),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'refresh_token': refreshToken,
                'clientId': clientId,
                'clientSecret': clientSecret,
              }),
            )
            .timeout(const Duration(seconds: 20));
      }

      if (res.statusCode == 400 || res.statusCode == 401 || res.statusCode == 403) {
        _cachedDriveAccessToken = null;
        _cachedDriveTokenExpiresAtMs = 0;
        final bodyLower = res.body.toLowerCase();
        final isRevokedOrExpired = res.statusCode == 401 ||
            res.statusCode == 403 ||
            bodyLower.contains('invalid_grant') ||
            bodyLower.contains('expired') ||
            bodyLower.contains('revoked') ||
            bodyLower.contains('token');
        final msg =
            'Tu sesión de Google Drive expiró o fue revocada. Presiona "Conectar con Google" para elegir tu cuenta nuevamente.';
        await markDriveTokenExpired(msg);
        if (isRevokedOrExpired) {
          throw GoogleDriveTokenExpiredException(msg);
        }
        throw Exception(msg);
      }

      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception(
          'No se pudo obtener acceso a Google Drive (HTTP ${res.statusCode}).',
        );
      }

      final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final accessToken = data['access_token']?.toString() ?? '';
      if (accessToken.isEmpty) {
        throw Exception('El servidor no devolvió un access_token válido.');
      }

      final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 3600;
      _cachedDriveAccessToken = accessToken;
      _cachedDriveTokenExpiresAtMs =
          DateTime.now().millisecondsSinceEpoch + (expiresIn * 1000);
      return accessToken;
    } finally {
      client.close();
    }
  }

  static Future<String> getOrCreateDriveVaultFolderId(
    String accessToken, {
    bool verify = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final vaultName = await getDriveFolderName();
    final cachedId = prefs.getString(_gdriveFolderIdKey);
    if (!verify && cachedId != null && cachedId.trim().isNotEmpty) {
      return cachedId.trim();
    }

    final client = http.Client();
    try {
      final escapedVault = _escapeDriveQuery(vaultName);

      Future<String?> searchFolder(String query) async {
        final searchUri = Uri.https('www.googleapis.com', '/drive/v3/files', {
          'q': query,
          'fields': 'files(id,name)',
          'pageSize': '10',
        });
        final searchRes = await client
            .get(searchUri, headers: {'Authorization': 'Bearer $accessToken'})
            .timeout(const Duration(seconds: 20));
        if (searchRes.statusCode >= 200 && searchRes.statusCode < 300) {
          final decoded = jsonDecode(utf8.decode(searchRes.bodyBytes))
              as Map<String, dynamic>;
          final files = (decoded['files'] as List?) ?? const [];
          if (files.isNotEmpty) {
            final existingId = (files.first as Map)['id']?.toString() ?? '';
            if (existingId.isNotEmpty) return existingId;
          }
        }
        return null;
      }

      // 1. Match by vault property first.
      final propId = await searchFolder(
        "mimeType='application/vnd.google-apps.folder' and trashed=false and "
        "properties has { key='obsidian' and value='vault' } and "
        "properties has { key='vault' and value='$escapedVault' }",
      );
      if (propId != null) {
        await prefs.setString(_gdriveFolderIdKey, propId);
        return propId;
      }

      // 2. Fallback: match by exact folder name in Drive root so Android and PC converge.
      final nameId = await searchFolder(
        "mimeType='application/vnd.google-apps.folder' and name='$escapedVault' and 'root' in parents and trashed=false",
      );
      if (nameId != null) {
        await prefs.setString(_gdriveFolderIdKey, nameId);
        return nameId;
      }

      // 3. Create the folder in Drive root.
      final createRes = await client
          .post(
            Uri.parse('https://www.googleapis.com/drive/v3/files'),
            headers: {
              'Authorization': 'Bearer $accessToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'name': vaultName,
              'mimeType': 'application/vnd.google-apps.folder',
              'description': 'NotasApp Sync Folder: $vaultName',
              'properties': {
                'obsidian': 'vault',
                'vault': vaultName,
              },
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (createRes.statusCode < 200 || createRes.statusCode >= 300) {
        throw Exception(
          'No se pudo crear la carpeta $vaultName en Google Drive (HTTP ${createRes.statusCode}).',
        );
      }

      final created =
          jsonDecode(utf8.decode(createRes.bodyBytes)) as Map<String, dynamic>;
      final newId = created['id']?.toString() ?? '';
      if (newId.isEmpty) {
        throw Exception(
            'Google Drive no devolvió el ID de la carpeta $vaultName.');
      }
      await prefs.setString(_gdriveFolderIdKey, newId);
      return newId;
    } finally {
      client.close();
    }
  }

  static Future<String?> findDriveBundleFileId(
    String accessToken, {
    String? folderId,
  }) async {
    final vaultName = await getDriveFolderName();
    final client = http.Client();
    try {
      final escapedName = _escapeDriveQuery(bundleFileName);
      final escapedVault = _escapeDriveQuery(vaultName);

      Future<String?> runQuery(String q) async {
        final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
          'q': q,
          'orderBy': 'modifiedTime desc',
          'fields': 'files(id,name,modifiedTime)',
          'pageSize': '5',
        });
        final res = await client
            .get(uri, headers: {'Authorization': 'Bearer $accessToken'})
            .timeout(const Duration(seconds: 20));
        if (res.statusCode < 200 || res.statusCode >= 300) return null;
        final decoded =
            jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final files = (decoded['files'] as List?) ?? const [];
        if (files.isEmpty) return null;
        final id = (files.first as Map)['id']?.toString();
        return (id != null && id.isNotEmpty) ? id : null;
      }

      final primaryQ =
          "name='$escapedName' and trashed=false and "
          "properties has { key='vault' and value='$escapedVault' }";
      final primaryId = await runQuery(primaryQ);
      if (primaryId != null) return primaryId;

      if (folderId != null && folderId.isNotEmpty) {
        final escapedParent = _escapeDriveQuery(folderId);
        return await runQuery(
          "name='$escapedName' and '$escapedParent' in parents and trashed=false",
        );
      }
      return null;
    } finally {
      client.close();
    }
  }

  static Future<String> uploadToGoogleDrive() async {
    await refreshStatusNotifier(
      overrideState: DriveSyncState.syncing,
      overrideMessage: 'Subiendo respaldo a Google Drive...',
    );
    try {
      var accessToken = await refreshGoogleDriveAccessToken();
      final prefs = await SharedPreferences.getInstance();
      final vaultName = await getDriveFolderName();
      var folderId = await getOrCreateDriveVaultFolderId(accessToken);
      var fileId = prefs.getString(_gdriveFileIdKey)?.trim();
      if (fileId == null || fileId.isEmpty) {
        fileId = await findDriveBundleFileId(accessToken, folderId: folderId);
      }

      final bundle = await buildSyncBundle();
      const encoder = JsonEncoder.withIndent('  ');
      final jsonContent = encoder.convert(bundle);

      final driveClient = http.Client();
      try {
        Future<http.Response> sendMultipart({
          required String? targetFileId,
          required String parentFolderId,
          required String bearerToken,
        }) {
          final boundary = 'notas_drive_${DateTime.now().millisecondsSinceEpoch}';
          final metadata = <String, dynamic>{
            'name': bundleFileName,
            'mimeType': 'application/json',
            'properties': {
              'vault': vaultName,
              'path': bundleFileName,
            },
          };
          if (targetFileId == null) {
            metadata['parents'] = [parentFolderId];
          }

          final payload = StringBuffer()
            ..write('--$boundary\r\n')
            ..write('Content-Type: application/json; charset=UTF-8\r\n\r\n')
            ..write(jsonEncode(metadata))
            ..write('\r\n--$boundary\r\n')
            ..write('Content-Type: application/json; charset=UTF-8\r\n\r\n')
            ..write(jsonContent)
            ..write('\r\n--$boundary--');

          final headers = {
            'Authorization': 'Bearer $bearerToken',
            'Content-Type': 'multipart/related; boundary=$boundary',
          };

          final bodyBytes = utf8.encode(payload.toString());
          if (targetFileId != null) {
            return driveClient
                .patch(
                  Uri.parse(
                    'https://www.googleapis.com/upload/drive/v3/files/$targetFileId?uploadType=multipart&fields=id,modifiedTime',
                  ),
                  headers: headers,
                  body: bodyBytes,
                )
                .timeout(const Duration(seconds: 25));
          }
          return driveClient
              .post(
                Uri.parse(
                  'https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart&fields=id,modifiedTime',
                ),
                headers: headers,
                body: bodyBytes,
              )
              .timeout(const Duration(seconds: 25));
        }

        var res = await sendMultipart(
          targetFileId: fileId,
          parentFolderId: folderId,
          bearerToken: accessToken,
        );

        // Retry once if cached access token just expired
        if (res.statusCode == 401) {
          _cachedDriveAccessToken = null;
          _cachedDriveTokenExpiresAtMs = 0;
          accessToken = await refreshGoogleDriveAccessToken();
          res = await sendMultipart(
            targetFileId: fileId,
            parentFolderId: folderId,
            bearerToken: accessToken,
          );
        }

        // If cached fileId or folderId was deleted manually in Drive, re-verify and recreate cleanly
        if (res.statusCode == 404) {
          await prefs.remove(_gdriveFileIdKey);
          folderId = await getOrCreateDriveVaultFolderId(accessToken, verify: true);
          res = await sendMultipart(
            targetFileId: null,
            parentFolderId: folderId,
            bearerToken: accessToken,
          );
        }

        if (res.statusCode == 401 || res.statusCode == 403) {
          _cachedDriveAccessToken = null;
          _cachedDriveTokenExpiresAtMs = 0;
          final msg =
              'Sin permisos o sesión expirada en Google Drive (HTTP ${res.statusCode}). Renueva tu token.';
          await markDriveTokenExpired(msg);
          throw GoogleDriveTokenExpiredException(msg);
        }
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw Exception(
            'Error al subir copia a Google Drive (HTTP ${res.statusCode}).',
          );
        }

        final decoded =
            jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final savedFileId = decoded['id']?.toString() ?? fileId ?? '';
        if (savedFileId.isNotEmpty) {
          await prefs.setString(_gdriveFileIdKey, savedFileId);
        }
        final uploadedMtime = decoded['modifiedTime']?.toString();
        if (uploadedMtime != null && uploadedMtime.isNotEmpty) {
          await prefs.setString(_gdriveRemoteModifiedTimeKey, uploadedMtime);
        } else {
          await prefs.setString(
            _gdriveRemoteModifiedTimeKey,
            DateTime.now().toUtc().toIso8601String(),
          );
        }
        await prefs.remove(_gdriveDismissedRemoteMtimeKey);
        await _clearDriveError();
        await _recordLastSync();
        await refreshStatusNotifier();
        return savedFileId;
      } finally {
        driveClient.close();
      }
    } on GoogleDriveTokenExpiredException {
      rethrow;
    } catch (e) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_gdriveLastErrorKey, e.toString());
      await refreshStatusNotifier();
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> downloadFromGoogleDrive() async {
    await refreshStatusNotifier(
      overrideState: DriveSyncState.syncing,
      overrideMessage: 'Descargando respaldo de Google Drive...',
    );
    try {
      var accessToken = await refreshGoogleDriveAccessToken();
      final prefs = await SharedPreferences.getInstance();
      final vaultName = await getDriveFolderName();
      final folderId = await getOrCreateDriveVaultFolderId(accessToken);
      final fileId = await findDriveBundleFileId(accessToken, folderId: folderId);

      if (fileId == null || fileId.isEmpty) {
        throw Exception(
          'No se encontró "$bundleFileName" en tu carpeta "$vaultName" de Google Drive. Sube primero desde tu otro dispositivo.',
        );
      }

      final driveClient = http.Client();
      try {
        var res = await driveClient
            .get(
              Uri.parse(
                'https://www.googleapis.com/drive/v3/files/$fileId?alt=media',
              ),
              headers: {'Authorization': 'Bearer $accessToken'},
            )
            .timeout(const Duration(seconds: 25));

        if (res.statusCode == 401) {
          _cachedDriveAccessToken = null;
          _cachedDriveTokenExpiresAtMs = 0;
          accessToken = await refreshGoogleDriveAccessToken();
          res = await driveClient
              .get(
                Uri.parse(
                  'https://www.googleapis.com/drive/v3/files/$fileId?alt=media',
                ),
                headers: {'Authorization': 'Bearer $accessToken'},
              )
              .timeout(const Duration(seconds: 25));
        }

        if (res.statusCode == 401 || res.statusCode == 403) {
          _cachedDriveAccessToken = null;
          _cachedDriveTokenExpiresAtMs = 0;
          final msg =
              'Sesión de Google Drive expirada (HTTP ${res.statusCode}). Renueva tu Refresh Token.';
          await markDriveTokenExpired(msg);
          throw GoogleDriveTokenExpiredException(msg);
        }
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw Exception(
            'No se pudo descargar de Google Drive (HTTP ${res.statusCode}).',
          );
        }

        final rawJson = utf8.decode(res.bodyBytes);
        if (rawJson.trim().isEmpty) {
          throw Exception('El archivo en Google Drive está vacío.');
        }

        final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
        await prefs.setString(_gdriveFileIdKey, fileId);
        try {
          final metaRes = await driveClient
              .get(
                Uri.parse(
                  'https://www.googleapis.com/drive/v3/files/$fileId?fields=modifiedTime',
                ),
                headers: {'Authorization': 'Bearer $accessToken'},
              )
              .timeout(const Duration(seconds: 8));
          if (metaRes.statusCode >= 200 && metaRes.statusCode < 300) {
            final meta = jsonDecode(utf8.decode(metaRes.bodyBytes))
                as Map<String, dynamic>;
            final mtime = meta['modifiedTime']?.toString();
            if (mtime != null && mtime.isNotEmpty) {
              await prefs.setString(_gdriveRemoteModifiedTimeKey, mtime);
            }
          }
        } catch (_) {}
        await prefs.remove(_gdriveDismissedRemoteMtimeKey);
        await applySyncBundle(decoded);
        await _clearDriveError();
        await refreshStatusNotifier();
        return decoded;
      } finally {
        driveClient.close();
      }
    } on GoogleDriveTokenExpiredException {
      rethrow;
    } catch (e) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_gdriveLastErrorKey, e.toString());
      await refreshStatusNotifier();
      rethrow;
    }
  }

  // --- Method 4: Google Cloud Console OAuth 2.0 + PKCE (S256) & Unified Workspace ---

  static String _base64UrlNoPad(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  static String _generatePkceVerifier() {
    final rng = Random.secure();
    final bytes = List<int>.generate(48, (_) => rng.nextInt(256));
    return _base64UrlNoPad(bytes);
  }

  /// Builds a standard Google OAuth 2.0 + PKCE authorization URL scoped to `drive.file`.
  static String buildGoogleOAuthAuthorizeUrl({
    required String clientId,
    required String redirectUri,
    required String codeChallenge,
    required String state,
    String prompt = 'consent',
  }) {
    final uri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': clientId.trim(),
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': 'https://www.googleapis.com/auth/drive.file',
      'access_type': 'offline',
      'prompt': prompt,
      'code_challenge': codeChallenge,
      'code_challenge_method': 'S256',
      'state': state,
    });
    return uri.toString();
  }

  static Future<String> _fetchDriveUserEmail(String accessToken) async {
    final client = http.Client();
    try {
      final aboutRes = await client
          .get(
            Uri.parse(
              'https://www.googleapis.com/drive/v3/about?fields=user(emailAddress,displayName)',
            ),
            headers: {'Authorization': 'Bearer $accessToken'},
          )
          .timeout(const Duration(seconds: 12));
      if (aboutRes.statusCode >= 200 && aboutRes.statusCode < 300) {
        final aboutJson =
            jsonDecode(utf8.decode(aboutRes.bodyBytes)) as Map<String, dynamic>;
        final user = aboutJson['user'] as Map<String, dynamic>?;
        return user?['emailAddress']?.toString() ?? '';
      }
    } catch (_) {
    } finally {
      client.close();
    }
    return '';
  }

  /// End-user 1-click Google Drive sign-in using the app developer's own OAuth
  /// configuration. Opens Google's native account chooser on Android and the
  /// browser account selector on Windows Desktop.
  static Future<String> connectGoogleAccount({String? folderName}) async {
    if (folderName != null) {
      await setDriveFolderName(folderName);
    }

    if (Platform.isAndroid) {
      try {
        final result = await _androidDriveAuthChannel
            .invokeMapMethod<String, dynamic>('authorizeDrive');
        final accessToken = result?['accessToken']?.toString() ?? '';
        if (accessToken.isEmpty) {
          throw Exception('Google no devolvió acceso a Google Drive.');
        }

        final prefs = await SharedPreferences.getInstance();
        _cachedDriveAccessToken = accessToken;
        _cachedDriveTokenExpiresAtMs =
            DateTime.now().millisecondsSinceEpoch + (55 * 60 * 1000);
        await prefs.setString(_gdriveAuthModeKey, 'android_play_services');

        final email = await _fetchDriveUserEmail(accessToken);
        if (email.isNotEmpty) {
          await prefs.setString(_gdriveUserEmailKey, email);
        }

        await ensureDriveWorkspaceFolders(accessToken);
        await _clearDriveError();
        await refreshStatusNotifier();
        return email;
      } on PlatformException catch (e) {
        throw Exception(
          e.message ?? 'No se pudo conectar con Google Drive en Android.',
        );
      }
    }

    final clientId = defaultGoogleOAuthClientId.trim();
    final clientSecret = defaultGoogleOAuthClientSecret.trim();
    if (clientId.isEmpty) {
      throw Exception(
        'Esta compilación aún no incluye las credenciales OAuth de Google Cloud del proyecto (GOOGLE_OAUTH_CLIENT_ID).',
      );
    }

    final email = await startGoogleCloudOAuthLogin(
      clientId: clientId,
      clientSecret: clientSecret,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_gdriveAuthModeKey, 'desktop_oauth');
    return email;
  }

  /// Disconnects the active Google Drive account and clears cached tokens/folders.
  static Future<void> disconnectGoogleAccount() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_gdriveAuthModeKey);
    if (Platform.isAndroid) {
      try {
        await _androidDriveAuthChannel.invokeMethod<bool>('clearDriveAuth');
      } catch (_) {}
    }
    await setGoogleDriveCredentials(
      refreshToken: null,
      clientId: '',
      clientSecret: '',
      tokenUrl: '',
    );
  }

  /// Runs a loopback OAuth 2.0 + PKCE flow via the user's system browser.
  /// Returns the connected account email (if returned by Drive `about`).
  static Future<String> startGoogleCloudOAuthLogin({
    required String clientId,
    String? clientSecret,
  }) async {
    final cleanClientId = clientId.trim();
    if (cleanClientId.isEmpty) {
      throw Exception('Ingresa tu Client ID de Google Cloud Console.');
    }
    final cleanSecret = clientSecret?.trim() ?? '';

    final verifier = _generatePkceVerifier();
    final challenge = _base64UrlNoPad(sha256.convert(utf8.encode(verifier)).bytes);
    final state = _base64UrlNoPad(
      List<int>.generate(16, (_) => Random.secure().nextInt(256)),
    );

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirectUri = 'http://127.0.0.1:${server.port}/callback';
    final authUrl = buildGoogleOAuthAuthorizeUrl(
      clientId: cleanClientId,
      redirectUri: redirectUri,
      codeChallenge: challenge,
      state: state,
      prompt: 'select_account consent',
    );

    try {
      final launched = await launchUrl(
        Uri.parse(authUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw Exception('No se pudo abrir el navegador para iniciar sesión en Google.');
      }

      String? authCode;
      String? authError;

      await for (final req in server.timeout(const Duration(minutes: 3))) {
        if (req.uri.path != '/callback') {
          req.response.statusCode = 404;
          await req.response.close();
          continue;
        }
        final params = req.uri.queryParameters;
        final receivedState = params['state'];
        if (receivedState != state) {
          req.response.statusCode = 400;
          req.response.headers.contentType = ContentType.html;
          req.response.write('<h2>Estado inválido. Cierra esta pestaña e inténtalo de nuevo.</h2>');
          await req.response.close();
          authError = 'Validación de seguridad OAuth fallida (state).';
          break;
        }
        if (params.containsKey('error')) {
          authError = params['error_description'] ?? params['error'];
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.html;
          req.response.write(
            '<!doctype html><meta charset="utf-8"><body style="font-family:system-ui;text-align:center;padding:48px;">'
            '<h2>Autorización cancelada</h2><p>Puedes cerrar esta pestaña y volver a NotasApp.</p></body>',
          );
          await req.response.close();
          break;
        }
        authCode = params['code'];
        req.response.statusCode = 200;
        req.response.headers.contentType = ContentType.html;
        req.response.write(
          '<!doctype html><meta charset="utf-8"><body style="font-family:system-ui;text-align:center;padding:48px;background:#0b111b;color:#f1f5fa;">'
          '<h2>¡Google Drive conectado con NotasApp!</h2>'
          '<p>Ya puedes cerrar esta ventana y volver a la aplicación.</p></body>',
        );
        await req.response.close();
        break;
      }

      if (authError != null) {
        throw Exception(authError);
      }
      if (authCode == null || authCode.isEmpty) {
        throw Exception('No se recibió el código de autorización de Google.');
      }

      final client = http.Client();
      try {
        final body = <String, String>{
          'client_id': cleanClientId,
          'code': authCode,
          'code_verifier': verifier,
          'grant_type': 'authorization_code',
          'redirect_uri': redirectUri,
        };
        if (cleanSecret.isNotEmpty) {
          body['client_secret'] = cleanSecret;
        }

        final tokenRes = await client
            .post(
              Uri.parse('https://oauth2.googleapis.com/token'),
              headers: {'Content-Type': 'application/x-www-form-urlencoded'},
              body: body,
            )
            .timeout(const Duration(seconds: 20));

        if (tokenRes.statusCode < 200 || tokenRes.statusCode >= 300) {
          throw Exception(
            'Google rechazó el intercambio OAuth (HTTP ${tokenRes.statusCode}). Verifica el Client ID de tipo "App de escritorio".',
          );
        }

        final tokenData =
            jsonDecode(utf8.decode(tokenRes.bodyBytes)) as Map<String, dynamic>;
        final refreshToken = tokenData['refresh_token']?.toString() ?? '';
        final accessToken = tokenData['access_token']?.toString() ?? '';
        if (refreshToken.isEmpty || accessToken.isEmpty) {
          throw Exception(
            'Google no entregó un token persistente. Revoca permisos previos e intenta nuevamente.',
          );
        }

        await setGoogleDriveCredentials(
          refreshToken: refreshToken,
          clientId: cleanClientId,
          clientSecret: cleanSecret,
          tokenUrl: '',
        );

        final expiresIn = (tokenData['expires_in'] as num?)?.toInt() ?? 3600;
        _cachedDriveAccessToken = accessToken;
        _cachedDriveTokenExpiresAtMs =
            DateTime.now().millisecondsSinceEpoch + (expiresIn * 1000);

        final email = await _fetchDriveUserEmail(accessToken);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_gdriveAuthModeKey, 'desktop_oauth');
        if (email.isNotEmpty) {
          await prefs.setString(_gdriveUserEmailKey, email);
        }

        await ensureDriveWorkspaceFolders(accessToken);
        await _clearDriveError();
        await refreshStatusNotifier();
        return email;
      } finally {
        client.close();
      }
    } finally {
      await server.close(force: true);
    }
  }

  static Future<String> _getOrCreateSubfolderId(
    String accessToken, {
    required String parentId,
    required String name,
    String? prefCacheKey,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefCacheKey != null) {
      final cached = prefs.getString(prefCacheKey);
      if (cached != null && cached.trim().isNotEmpty) {
        return cached.trim();
      }
    }

    final escapedName = _escapeDriveQuery(name);
    final escapedParent = _escapeDriveQuery(parentId);
    final client = http.Client();
    try {
      final searchUri = Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q': "name='$escapedName' and '$escapedParent' in parents and mimeType='application/vnd.google-apps.folder' and trashed=false",
        'fields': 'files(id,name)',
        'pageSize': '5',
      });
      final res = await client
          .get(searchUri, headers: {'Authorization': 'Bearer $accessToken'})
          .timeout(const Duration(seconds: 15));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded =
            jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final files = (decoded['files'] as List?) ?? const [];
        if (files.isNotEmpty) {
          final id = (files.first as Map)['id']?.toString() ?? '';
          if (id.isNotEmpty) {
            if (prefCacheKey != null) await prefs.setString(prefCacheKey, id);
            return id;
          }
        }
      }

      final createRes = await client
          .post(
            Uri.parse('https://www.googleapis.com/drive/v3/files'),
            headers: {
              'Authorization': 'Bearer $accessToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'name': name,
              'mimeType': 'application/vnd.google-apps.folder',
              'parents': [parentId],
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (createRes.statusCode < 200 || createRes.statusCode >= 300) {
        throw Exception(
          'No se pudo crear la carpeta "$name" en Google Drive (HTTP ${createRes.statusCode}).',
        );
      }
      final created =
          jsonDecode(utf8.decode(createRes.bodyBytes)) as Map<String, dynamic>;
      final newId = created['id']?.toString() ?? '';
      if (newId.isEmpty) {
        throw Exception('Google Drive no devolvió ID para la carpeta "$name".');
      }
      if (prefCacheKey != null) await prefs.setString(prefCacheKey, newId);
      return newId;
    } finally {
      client.close();
    }
  }

  /// Ensures `NotasApp/`, `NotasApp/Respaldos/`, and `NotasApp/Aula USM/` exist.
  static Future<({String rootId, String backupsId, String aulaId})>
      ensureDriveWorkspaceFolders(String accessToken) async {
    final rootId = await getOrCreateDriveVaultFolderId(accessToken);
    final backupsId = await _getOrCreateSubfolderId(
      accessToken,
      parentId: rootId,
      name: backupsFolderName,
      prefCacheKey: _gdriveBackupsFolderIdKey,
    );
    final aulaId = await _getOrCreateSubfolderId(
      accessToken,
      parentId: rootId,
      name: aulaFolderName,
      prefCacheKey: _gdriveAulaFolderIdKey,
    );
    return (rootId: rootId, backupsId: backupsId, aulaId: aulaId);
  }

  static Future<void> _uploadJsonFileToFolder(
    String accessToken, {
    required String folderId,
    required String fileName,
    required String jsonContent,
  }) async {
    final vaultName = await getDriveFolderName();
    final client = http.Client();
    try {
      final boundary = 'notas_bkp_${DateTime.now().millisecondsSinceEpoch}';
      final metadata = <String, dynamic>{
        'name': fileName,
        'mimeType': 'application/json',
        'parents': [folderId],
        'properties': {'vault': vaultName, 'kind': 'backup'},
      };
      final payload = StringBuffer()
        ..write('--$boundary\r\n')
        ..write('Content-Type: application/json; charset=UTF-8\r\n\r\n')
        ..write(jsonEncode(metadata))
        ..write('\r\n--$boundary\r\n')
        ..write('Content-Type: application/json; charset=UTF-8\r\n\r\n')
        ..write(jsonContent)
        ..write('\r\n--$boundary--');

      await client
          .post(
            Uri.parse(
              'https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart&fields=id',
            ),
            headers: {
              'Authorization': 'Bearer $accessToken',
              'Content-Type': 'multipart/related; boundary=$boundary',
            },
            body: utf8.encode(payload.toString()),
          )
          .timeout(const Duration(seconds: 25));
    } finally {
      client.close();
    }
  }

  static Future<void> _pruneOldBackups(
    String accessToken,
    String backupsFolderId,
  ) async {
    final entries = await _listBackupsInFolder(accessToken, backupsFolderId);
    if (entries.length <= maxRetainedBackups) return;
    final client = http.Client();
    try {
      for (final old in entries.skip(maxRetainedBackups)) {
        await client
            .delete(
              Uri.parse('https://www.googleapis.com/drive/v3/files/${old.id}'),
              headers: {'Authorization': 'Bearer $accessToken'},
            )
            .timeout(const Duration(seconds: 12));
      }
    } catch (_) {
    } finally {
      client.close();
    }
  }

  static Future<List<DriveBackupEntry>> _listBackupsInFolder(
    String accessToken,
    String backupsFolderId,
  ) async {
    final escapedParent = _escapeDriveQuery(backupsFolderId);
    final client = http.Client();
    try {
      final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q': "'$escapedParent' in parents and trashed=false and mimeType!='application/vnd.google-apps.folder'",
        'orderBy': 'modifiedTime desc',
        'fields': 'files(id,name,modifiedTime,size)',
        'pageSize': '30',
      });
      final res = await client
          .get(uri, headers: {'Authorization': 'Bearer $accessToken'})
          .timeout(const Duration(seconds: 15));
      if (res.statusCode < 200 || res.statusCode >= 300) return const [];
      final decoded =
          jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final rawFiles = (decoded['files'] as List?) ?? const [];
      return rawFiles.whereType<Map<String, dynamic>>().map((f) {
        final sizeRaw = f['size'];
        final size = sizeRaw is int
            ? sizeRaw
            : (int.tryParse(sizeRaw?.toString() ?? '') ?? 0);
        return DriveBackupEntry(
          id: (f['id'] ?? '').toString(),
          name: (f['name'] ?? '').toString(),
          modifiedTime: DateTime.tryParse((f['modifiedTime'] ?? '').toString()),
          sizeBytes: size,
        );
      }).toList();
    } finally {
      client.close();
    }
  }

  static Future<List<DriveBackupEntry>> listDriveBackups() async {
    final accessToken = await refreshGoogleDriveAccessToken();
    final folders = await ensureDriveWorkspaceFolders(accessToken);
    return _listBackupsInFolder(accessToken, folders.backupsId);
  }

  /// Pure helper that compares a remote Drive `modifiedTime` against the last
  /// synced baseline and any dismissed revision timestamp.
  static bool isRemoteTimestampNewer({
    required DateTime remoteModifiedTime,
    DateTime? localBaseline,
    DateTime? dismissedRemoteTime,
    Duration clockSkewTolerance = const Duration(seconds: 10),
  }) {
    final remoteUtc = remoteModifiedTime.toUtc();
    if (dismissedRemoteTime != null &&
        !remoteUtc.isAfter(
          dismissedRemoteTime.toUtc().add(const Duration(seconds: 1)),
        )) {
      return false;
    }
    if (localBaseline == null) {
      return true;
    }
    return remoteUtc.isAfter(localBaseline.toUtc().add(clockSkewTolerance));
  }

  /// Marks a remote Drive revision as dismissed so the startup mini-alert does
  /// not reappear until a newer revision is uploaded from another device.
  static Future<void> dismissRemoteDriveChange(
    DateTime remoteModifiedTime,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _gdriveDismissedRemoteMtimeKey,
      remoteModifiedTime.toUtc().toIso8601String(),
    );
  }

  /// Lightweight metadata-only startup check for newer changes in Google Drive.
  /// Silently returns `null` when offline, unconfigured, or in tests.
  static Future<DriveRemoteUpdateInfo?> checkForRemoteDriveChanges() async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return null;
    }
    try {
      final config = await getConfig();
      if (!config.hasGoogleDriveAuth) return null;

      final prefs = await SharedPreferences.getInstance();
      final accessToken = await refreshGoogleDriveAccessToken()
          .timeout(const Duration(seconds: 8));
      var fileId = prefs.getString(_gdriveFileIdKey)?.trim();
      if (fileId == null || fileId.isEmpty) {
        final folderId = prefs.getString(_gdriveFolderIdKey)?.trim();
        fileId = await findDriveBundleFileId(
          accessToken,
          folderId: (folderId != null && folderId.isNotEmpty) ? folderId : null,
        ).timeout(const Duration(seconds: 8));
      }
      if (fileId == null || fileId.isEmpty) return null;

      final client = http.Client();
      try {
        final res = await client
            .get(
              Uri.parse(
                'https://www.googleapis.com/drive/v3/files/$fileId?fields=id,modifiedTime,trashed',
              ),
              headers: {'Authorization': 'Bearer $accessToken'},
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode < 200 || res.statusCode >= 300) return null;
        final meta =
            jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        if (meta['trashed'] == true) return null;
        final remoteMtime =
            DateTime.tryParse(meta['modifiedTime']?.toString() ?? '');
        if (remoteMtime == null) return null;

        final baseline = DateTime.tryParse(
          prefs.getString(_gdriveRemoteModifiedTimeKey) ??
              prefs.getString(_lastSyncKey) ??
              '',
        );
        final dismissed = DateTime.tryParse(
          prefs.getString(_gdriveDismissedRemoteMtimeKey) ?? '',
        );

        if (!isRemoteTimestampNewer(
          remoteModifiedTime: remoteMtime,
          localBaseline: baseline,
          dismissedRemoteTime: dismissed,
        )) {
          return null;
        }

        return DriveRemoteUpdateInfo(
          fileId: fileId,
          remoteModifiedTime: remoteMtime,
          folderName: config.googleDriveFolderName,
        );
      } finally {
        client.close();
      }
    } catch (_) {
      return null;
    }
  }

  static Future<void> restoreDriveBackup(String fileId) async {
    final accessToken = await refreshGoogleDriveAccessToken();
    final client = http.Client();
    try {
      final res = await client
          .get(
            Uri.parse(
              'https://www.googleapis.com/drive/v3/files/$fileId?alt=media',
            ),
            headers: {'Authorization': 'Bearer $accessToken'},
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('No se pudo restaurar la copia (HTTP ${res.statusCode}).');
      }
      final decoded =
          jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      await applySyncBundle(decoded);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _gdriveRemoteModifiedTimeKey,
        DateTime.now().toUtc().toIso8601String(),
      );
      await prefs.remove(_gdriveDismissedRemoteMtimeKey);
      await _clearDriveError();
      await refreshStatusNotifier();
    } finally {
      client.close();
    }
  }

  static Future<({int uploaded, int skipped})> _uploadAulaFolderRecursive(
    String accessToken, {
    required String localRootPath,
    required String driveAulaRootId,
  }) async {
    final localRoot = Directory(localRootPath);
    if (!await localRoot.exists()) return (uploaded: 0, skipped: 0);

    final folderCache = <String, String>{'': driveAulaRootId};
    Future<String> ensureRelFolder(String relDir) async {
      final normalized = relDir.replaceAll('\\', '/').trim();
      if (normalized.isEmpty || normalized == '.') return driveAulaRootId;
      if (folderCache.containsKey(normalized)) return folderCache[normalized]!;
      final parts = normalized.split('/').where((s) => s.isNotEmpty).toList();
      var currentParent = driveAulaRootId;
      var currentRel = '';
      for (final part in parts) {
        currentRel = currentRel.isEmpty ? part : '$currentRel/$part';
        if (folderCache.containsKey(currentRel)) {
          currentParent = folderCache[currentRel]!;
        } else {
          currentParent = await _getOrCreateSubfolderId(
            accessToken,
            parentId: currentParent,
            name: part,
          );
          folderCache[currentRel] = currentParent;
        }
      }
      return currentParent;
    }

    var uploaded = 0;
    var skipped = 0;
    final client = http.Client();
    try {
      await for (final entity
          in localRoot.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        final base = p.basename(entity.path);
        if (base.startsWith('.') || base.endsWith('.part')) {
          skipped++;
          continue;
        }
        final len = await entity.length();
        if (len <= 0 || len > maxAulaDriveFileBytes) {
          skipped++;
          continue;
        }

        final relDir = p.relative(entity.parent.path, from: localRoot.path);
        final parentId = await ensureRelFolder(relDir);
        final escapedName = _escapeDriveQuery(base);
        final escapedParent = _escapeDriveQuery(parentId);
        final existingUri = Uri.https('www.googleapis.com', '/drive/v3/files', {
          'q': "name='$escapedName' and '$escapedParent' in parents and trashed=false",
          'fields': 'files(id,size)',
          'pageSize': '3',
        });
        final existingRes = await client
            .get(existingUri, headers: {'Authorization': 'Bearer $accessToken'})
            .timeout(const Duration(seconds: 15));
        if (existingRes.statusCode >= 200 && existingRes.statusCode < 300) {
          final existingJson = jsonDecode(utf8.decode(existingRes.bodyBytes))
              as Map<String, dynamic>;
          final existingFiles = (existingJson['files'] as List?) ?? const [];
          if (existingFiles.isNotEmpty) {
            final existingSize =
                int.tryParse((existingFiles.first as Map)['size']?.toString() ?? '');
            if (existingSize == len) {
              skipped++;
              continue;
            }
          }
        }

        final boundary = 'notas_aula_${DateTime.now().microsecondsSinceEpoch}';
        final metadata = jsonEncode({
          'name': base,
          'parents': [parentId],
        });
        final fileBytes = await entity.readAsBytes();
        final header = utf8.encode(
          '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$metadata\r\n'
          '--$boundary\r\nContent-Type: application/octet-stream\r\n\r\n',
        );
        final footer = utf8.encode('\r\n--$boundary--');
        final body = <int>[...header, ...fileBytes, ...footer];

        final uploadRes = await client
            .post(
              Uri.parse(
                'https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart&fields=id',
              ),
              headers: {
                'Authorization': 'Bearer $accessToken',
                'Content-Type': 'multipart/related; boundary=$boundary',
              },
              body: body,
            )
            .timeout(const Duration(seconds: 40));
        if (uploadRes.statusCode >= 200 && uploadRes.statusCode < 300) {
          uploaded++;
        } else {
          skipped++;
        }
      }
    } finally {
      client.close();
    }
    return (uploaded: uploaded, skipped: skipped);
  }

  /// Unified 1-button sync: pushes Ramos/grades/schedule/settings bundle,
  /// creates a timestamped snapshot in `NotasApp/Respaldos/`, and optionally
  /// mirrors local Aula USM downloads into `NotasApp/Aula USM/`.
  static Future<UnifiedSyncResult> syncAllWithGoogleDrive({
    bool? includeAulaFiles,
    bool createBackup = true,
  }) async {
    await uploadToGoogleDrive();
    final accessToken = await refreshGoogleDriveAccessToken();
    final folders = await ensureDriveWorkspaceFolders(accessToken);

    var backupCreated = false;
    if (createBackup) {
      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final stamp =
          '${now.year}-${two(now.month)}-${two(now.day)}_${two(now.hour)}${two(now.minute)}';
      final bundle = await buildSyncBundle();
      await _uploadJsonFileToFolder(
        accessToken,
        folderId: folders.backupsId,
        fileName: 'backup_$stamp.json',
        jsonContent: const JsonEncoder.withIndent('  ').convert(bundle),
      );
      await _pruneOldBackups(accessToken, folders.backupsId);
      backupCreated = true;
    }

    final shouldSyncAula =
        includeAulaFiles ?? await getSyncAulaFilesEnabled();
    var aulaUploaded = 0;
    var aulaSkipped = 0;
    if (shouldSyncAula) {
      try {
        final aulaRoot = await aula_settings.SettingsService.instance
            .getDownloadRoot();
        if (aulaRoot.trim().isNotEmpty) {
          final res = await _uploadAulaFolderRecursive(
            accessToken,
            localRootPath: aulaRoot,
            driveAulaRootId: folders.aulaId,
          );
          aulaUploaded = res.uploaded;
          aulaSkipped = res.skipped;
        }
      } catch (_) {
        // Never fail academic sync if optional Aula folder mirror hits a transient error.
      }
    }

    final parts = <String>[
      'Ramos y ajustes sincronizados',
      if (backupCreated) 'copia guardada',
      if (shouldSyncAula && aulaUploaded > 0)
        '$aulaUploaded archivo(s) de Aula subido(s)',
    ];
    return UnifiedSyncResult(
      bundleUploaded: true,
      backupCreated: backupCreated,
      aulaFilesUploaded: aulaUploaded,
      aulaFilesSkipped: aulaSkipped,
      summary: '${parts.join(' · ')}.',
    );
  }
}

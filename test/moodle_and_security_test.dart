import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notas/models/aula_course.dart';
import 'package:notas/services/aula_moodle_service.dart';
import 'package:notas/services/aula_settings_service.dart';
import 'package:notas/services/bug_report_service.dart';
import 'package:notas/services/cloud_sync_service.dart';
import 'package:notas/services/secure_credential_store.dart';
import 'package:notas/services/updater_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('MoodleItem & MoodleCourse hardening', () {
    test('generates deterministic SHA-256 fallback ID and ignores php/aspx extensions', () {
      final a = MoodleItem(
        courseId: 42,
        title: 'Certamen 1 Pauta',
        url: 'https://aula.usm.cl/mod/resource/view.php?id=999',
      );
      final b = MoodleItem(
        courseId: 42,
        title: 'Certamen 1 Pauta',
        url: 'https://aula.usm.cl/mod/resource/view.php?id=999',
      );

      expect(a.id, equals(b.id));
      expect(a.id, startsWith('42_'));
      expect(a.effectiveExt, isEmpty);

      final pdfItem = MoodleItem(
        courseId: 42,
        title: 'Guía 1',
        fileName: 'Guia_1.PDF',
        url: 'https://aula.usm.cl/pluginfile.php/123/mod_resource/content/1/Guia_1.PDF',
      );
      expect(pdfItem.effectiveExt, 'pdf');
    });

    test('sanitizeFileName blocks path traversal, reserved Windows names, and overlong stems', () {
      expect(MoodleCourse.sanitizeFileName('...'), 'archivo');
      expect(MoodleCourse.sanitizeFileName('..'), 'archivo');
      expect(MoodleCourse.sanitizeFileName('CON.txt'), '_CON.txt');
      expect(MoodleCourse.sanitizeFileName('lpt1.pdf'), '_lpt1.pdf');
      expect(MoodleCourse.sanitizeFileName('nul'), '_nul');

      final longStem = 'A' * 150;
      final sanitized = MoodleCourse.sanitizeFileName('$longStem.pdf');
      expect(sanitized.length, lessThanOrEqualTo(120));
      expect(sanitized.endsWith('.pdf'), isTrue);
      expect(sanitized.contains('..pdf'), isFalse);
    });

    test('fromJson tolerates string and double numeric fields safely', () {
      final course = MoodleCourse.fromJson({
        'id': '305',
        'fullname': '[INF-253] Lenguajes de Programación (2026-1)',
        'linkedRamoId': '12',
        'items': [
          {
            'courseId': '305',
            'title': 'Tarea 1',
            'sizeBytes': 4096.0,
            'dueTimestamp': '1775000000',
          },
        ],
      });

      expect(course.id, 305);
      expect(course.linkedRamoId, 12);
      expect(course.items.single.sizeBytes, 4096);
      expect(course.items.single.dueTimestamp, 1775000000);
    });
  });

  group('MoodleService & SettingsService security boundaries', () {
    test('isTrustedAulaUri enforces HTTPS and strict aula.usm.cl host matching', () {
      expect(MoodleService.isTrustedAulaUri(Uri.parse('https://aula.usm.cl/my/')), isTrue);
      expect(MoodleService.isTrustedAulaUri(Uri.parse('https://api.aula.usm.cl/login')), isTrue);
      expect(MoodleService.isTrustedAulaUri(Uri.parse('http://aula.usm.cl/my/')), isFalse);
      expect(MoodleService.isTrustedAulaUri(Uri.parse('https://evil-aula.usm.cl/my/')), isFalse);
      expect(MoodleService.isTrustedAulaUri(Uri.parse('https://attacker.com/aula.usm.cl')), isFalse);
    });

    test('stripSensitiveQueryParams removes token, wstoken, and sesskey from URLs', () {
      const raw =
          'https://aula.usm.cl/webservice/pluginfile.php/10/mod_resource/content/1/doc.pdf?token=secret123&forcedownload=1&wstoken=abc&sesskey=xyz#page=2';
      final stripped = MoodleService.stripSensitiveQueryParams(raw);

      expect(stripped, isNot(contains('secret123')));
      expect(stripped, isNot(contains('token=')));
      expect(stripped, isNot(contains('sesskey=')));
      expect(stripped, contains('forcedownload=1'));
      expect(stripped, endsWith('#page=2'));
    });

    test('SettingsService flags dangerous executable extensions and persists unlinked Ramo sentinel', () async {
      expect(SettingsService.isDangerousFile('script.ps1'), isTrue);
      expect(SettingsService.isDangerousFile('payload.EXE'), isTrue);
      expect(SettingsService.isDangerousFile('installer.apk'), isTrue);
      expect(SettingsService.isDangerousFile('apuntes.pdf'), isFalse);
      expect(SettingsService.isDangerousFile('resumen.md'), isFalse);

      SharedPreferences.setMockInitialValues({});
      final settings = SettingsService();
      await settings.setCourseRamoLink(777, null);
      final links = await settings.getCourseRamoLinks();
      expect(links[777], SettingsService.unlinkedRamoSentinel);
    });
  });

  group('BugReportService, UpdaterService & SecureCredentialStore', () {
    test('BugReportService.redactSensitiveText scrubs tokens, cookies, and OS user paths', () {
      const sample =
          'Error calling https://aula.usm.cl/api?wstoken=my_secret_ws&sesskey=sess_999 '
          'Cookie: MoodleSession=cookie_abc123; Authorization: Bearer eyJhbGciOi.test '
          'ghp_1234567890abcdefghijklmnopqrstuvwx 1//0gabcdef1234567890 '
          'GOCSPX-abcdef1234567890_SECRET ya29.a0ARrdaM_exampleAccessToken '
          r'at C:\Users\oscar\OneDrive\Documentos\notas and /home/oscar/vault/note.md';

      final redacted = BugReportService.redactSensitiveText(sample);

      expect(redacted, isNot(contains('my_secret_ws')));
      expect(redacted, isNot(contains('sess_999')));
      expect(redacted, isNot(contains('cookie_abc123')));
      expect(redacted, isNot(contains('eyJhbGciOi.test')));
      expect(redacted, isNot(contains('ghp_1234567890')));
      expect(redacted, isNot(contains('1//0gabcdef1234567890')));
      expect(redacted, isNot(contains('GOCSPX-abcdef1234567890_SECRET')));
      expect(redacted, isNot(contains('ya29.a0ARrdaM_exampleAccessToken')));
      expect(redacted, isNot(contains(r'C:\Users\oscar')));
      expect(redacted, isNot(contains('/home/oscar')));
      expect(redacted, contains('wstoken=[REDACTED]'));
      expect(redacted, contains('MoodleSession=[REDACTED]'));
      expect(redacted, contains('[GOOGLE_SECRET_REDACTED]'));
      expect(redacted, contains('[GOOGLE_ACCESS_TOKEN_REDACTED]'));
      expect(redacted, contains(r'C:\Users\<USER>'));
      expect(redacted, contains('/home/<USER>'));
    });

    test('UpdaterService validates trusted GitHub HTTPS hosts and parses SHA256SUMS.txt', () {
      expect(
        UpdaterService.isTrustedDownloadUrl(
          'https://github.com/OscarAcosta17/notas/releases/download/v1.3.0/app-release.apk',
        ),
        isTrue,
      );
      expect(
        UpdaterService.isTrustedDownloadUrl(
          'https://objects.githubusercontent.com/github-production-release-asset/app.apk',
        ),
        isTrue,
      );
      expect(
        UpdaterService.isTrustedDownloadUrl('http://github.com/OscarAcosta17/notas/app.apk'),
        isFalse,
      );
      expect(
        UpdaterService.isTrustedDownloadUrl('https://evil-github.com/app.apk'),
        isFalse,
      );

      const sums = '''
e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  *app-release.apk
0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef  dist/Notas-Setup.exe
''';
      expect(
        UpdaterService.parseSha256ForAsset(sums, 'app-release.apk'),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        UpdaterService.parseSha256ForAsset(sums, 'Notas-Setup.exe'),
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      );
      expect(UpdaterService.parseSha256ForAsset(sums, 'missing.zip'), isNull);
    });

    test('SecureCredentialStore migrates plaintext and roundtrips encrypted credentials', () async {
      SharedPreferences.setMockInitialValues({
        'legacy_token_key': 'legacy_secret_value',
      });

      final migrated = await SecureCredentialStore.read('legacy_token_key');
      expect(migrated, 'legacy_secret_value');

      await SecureCredentialStore.write('aula_token', 'super_secret_token');
      expect(await SecureCredentialStore.read('aula_token'), 'super_secret_token');

      await SecureCredentialStore.delete('aula_token');
      expect(await SecureCredentialStore.read('aula_token'), isNull);

      if (Platform.isWindows) {
        SecureCredentialStore.allowDpapiInTests = true;
        addTearDown(() => SecureCredentialStore.allowDpapiInTests = false);

        await SecureCredentialStore.write('dpapi_key', 'windows_dpapi_secret_123');
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('dpapi_key'), startsWith('dpapi_v1:'));
        expect(await SecureCredentialStore.read('dpapi_key'), 'windows_dpapi_secret_123');
      }
    });

    test('UpdaterService Windows helpers select right asset, detect Inno Setup, and generate safe PowerShell scripts', () async {
      const assets = [
        {
          'name': 'NotasApp-Setup-v1.4.0.exe',
          'browser_download_url': 'https://github.com/OscarAcosta17/notas/releases/download/v1.4.0/NotasApp-Setup-v1.4.0.exe',
          'size': 15000000,
        },
        {
          'name': 'NotasApp-Windows-v1.4.0.zip',
          'browser_download_url': 'https://github.com/OscarAcosta17/notas/releases/download/v1.4.0/NotasApp-Windows-v1.4.0.zip',
          'size': 17000000,
        },
        {
          'name': 'SHA256SUMS.txt',
          'browser_download_url': 'https://github.com/OscarAcosta17/notas/releases/download/v1.4.0/SHA256SUMS.txt',
          'size': 250,
        },
      ];

      expect(
        UpdaterService.selectWindowsReleaseAsset(assets, preferInstaller: true)?['name'],
        'NotasApp-Setup-v1.4.0.exe',
      );
      expect(
        UpdaterService.selectWindowsReleaseAsset(assets, preferInstaller: false)?['name'],
        'NotasApp-Windows-v1.4.0.zip',
      );
      expect(
        UpdaterService.selectWindowsReleaseAsset([assets[1]], preferInstaller: true)?['name'],
        'NotasApp-Windows-v1.4.0.zip',
      );

      final tmp = await Directory.systemTemp.createTemp('notas_inno_detect_');
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete(recursive: true);
      });
      expect(UpdaterService.isInnoSetupInstallation(tmp.path), isFalse);
      expect(UpdaterService.isDirectoryWritable(tmp.path), isTrue);
      await File('${tmp.path}${Platform.pathSeparator}unins000.exe').writeAsString('stub');
      expect(UpdaterService.isInnoSetupInstallation(tmp.path), isTrue);

      final userExeScript = UpdaterService.buildWindowsUpdateScript(
        currentPid: 1234,
        packagePath: r'C:\Temp\NotasApp-Setup-v1.4.0.exe',
        currentExePath: r'C:\Users\Test\AppData\Local\Programs\NotasApp\notas.exe',
        appDir: r'C:\Users\Test\AppData\Local\Programs\NotasApp',
        extractDir: r'C:\Temp\extract',
        logPath: r'C:\Temp\windows_update.log',
        innoLogPath: r'C:\Temp\inno.log',
        isExeInstaller: true,
        needsElevation: false,
      );
      expect(userExeScript, contains('Unblock-File'));
      expect(userExeScript, contains('/CURRENTUSER'));
      expect(userExeScript, contains('/DIR='));
      expect(userExeScript, contains('/LOG='));
      expect(userExeScript, contains(r'$needsElevation = $false'));

      final adminExeScript = UpdaterService.buildWindowsUpdateScript(
        currentPid: 1234,
        packagePath: r'C:\Temp\NotasApp-Setup-v1.4.0.exe',
        currentExePath: r'C:\Program Files\NotasApp\notas.exe',
        appDir: r'C:\Program Files\NotasApp',
        extractDir: r'C:\Temp\extract',
        logPath: r'C:\Temp\windows_update.log',
        innoLogPath: r'C:\Temp\inno.log',
        isExeInstaller: true,
        needsElevation: true,
      );
      expect(adminExeScript, contains(r'$needsElevation = $true'));
      expect(adminExeScript, contains('/ALLUSERS'));
      expect(adminExeScript, contains('-Verb RunAs'));

      final portableZipScript = UpdaterService.buildWindowsUpdateScript(
        currentPid: 1234,
        packagePath: r'C:\Temp\NotasApp-Windows-v1.4.0.zip',
        currentExePath: r'D:\Apps\NotasApp\notas.exe',
        appDir: r'D:\Apps\NotasApp',
        extractDir: r'C:\Temp\extract',
        logPath: r'C:\Temp\windows_update.log',
        innoLogPath: r'C:\Temp\inno.log',
        isExeInstaller: false,
        needsElevation: false,
      );
      expect(portableZipScript, contains('Expand-Archive'));
      expect(portableZipScript, contains('Reintento'));
      expect(portableZipScript, contains('Start-Process -FilePath \$currentExe'));
    });

    test('CloudSyncService.buildGoogleOAuthAuthorizeUrl builds PKCE S256 drive.file consent URL', () {
      final url = CloudSyncService.buildGoogleOAuthAuthorizeUrl(
        clientId: '12345.apps.googleusercontent.com',
        redirectUri: 'http://127.0.0.1:54321/callback',
        codeChallenge: 'abc123challenge',
        state: 'state_xyz',
      );
      final uri = Uri.parse(url);
      expect(uri.scheme, 'https');
      expect(uri.host, 'accounts.google.com');
      expect(uri.path, '/o/oauth2/v2/auth');
      expect(uri.queryParameters['client_id'], '12345.apps.googleusercontent.com');
      expect(uri.queryParameters['scope'], 'https://www.googleapis.com/auth/drive.file');
      expect(uri.queryParameters['access_type'], 'offline');
      expect(uri.queryParameters['prompt'], 'consent');
      expect(uri.queryParameters['code_challenge'], 'abc123challenge');
      expect(uri.queryParameters['code_challenge_method'], 'S256');
      expect(uri.queryParameters['state'], 'state_xyz');
    });

    test('CloudSyncService sanitizes custom Drive folder name and clears cached IDs on rename', () async {
      expect(CloudSyncService.sanitizeDriveFolderName('  '), 'NotasApp');
      expect(
        CloudSyncService.sanitizeDriveFolderName(r'Mi/Universidad:Notas*2026'),
        'Mi Universidad Notas 2026',
      );

      SharedPreferences.setMockInitialValues({
        'sync_gdrive_vault_name': 'NotasApp',
        'sync_gdrive_folder_id': 'old_root',
        'sync_gdrive_backups_folder_id': 'old_bkp',
        'sync_gdrive_aula_folder_id': 'old_aula',
        'sync_gdrive_file_id': 'old_file',
      });

      // Keeping the same name preserves cached IDs.
      expect(await CloudSyncService.setDriveFolderName('NotasApp'), 'NotasApp');
      var prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('sync_gdrive_folder_id'), 'old_root');

      // Renaming clears cached IDs so Drive resolves/creates the new folder.
      expect(await CloudSyncService.setDriveFolderName('Universidad/USM'), 'Universidad USM');
      expect(await CloudSyncService.getDriveFolderName(), 'Universidad USM');
      prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('sync_gdrive_folder_id'), isNull);
      expect(prefs.getString('sync_gdrive_backups_folder_id'), isNull);
      expect(prefs.getString('sync_gdrive_aula_folder_id'), isNull);
      expect(prefs.getString('sync_gdrive_file_id'), isNull);
    });

    test('UpdaterService builds valid UTF-16LE VBS launcher and parses Windows update script in PowerShell', () {
      final vbs = UpdaterService.buildWindowsVbsLauncher(
        powerShellExePath: r'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe',
        scriptPath: r'C:\Users\Óscar\AppData\Local\Temp\NotasApp_cache\update.ps1',
      );
      expect(vbs, contains('CreateObject("WScript.Shell")'));
      expect(vbs, contains('0, False'));
      expect(
        vbs,
        contains(r'""C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe""'),
      );

      final encoded = UpdaterService.encodeUtf16LeWithBom('Óscar');
      expect(encoded.sublist(0, 2), equals([0xFF, 0xFE]));
      expect(encoded.length, equals(2 + ('Óscar'.codeUnits.length * 2)));

      final script = UpdaterService.buildWindowsUpdateScript(
        currentPid: 9999,
        packagePath: r'C:\Temp\update_v1.4.2.exe',
        currentExePath: r'C:\Users\Óscar\AppData\Local\Programs\NotasApp\notas.exe',
        appDir: r'C:\Users\Óscar\AppData\Local\Programs\NotasApp',
        extractDir: r'C:\Temp\extract',
        logPath: r'C:\Temp\windows_update.log',
        innoLogPath: r'C:\Temp\inno.log',
        isExeInstaller: true,
        needsElevation: false,
        vbsLauncherPath: r'C:\Temp\launch.vbs',
      );
      expect(script, contains(r'$vbsPath = '));
      expect(script, contains(r'$innoArgsLine = ($innoArgs -join '));
      expect(script, contains('Stop-Process -Id \$currentPid -Force'));
      expect(script, contains('[System.IO.Path]::GetDirectoryName('));
      expect(script, isNot(contains('Split-Path -LiteralPath')));
      expect(script, contains('262144'));
      expect(script, contains('-Tail 200'));

      if (Platform.isWindows) {
        final tmp = Directory.systemTemp.createTempSync('notas_ps_ast_');
        try {
          final psFile = File('${tmp.path}\\update.ps1')..writeAsStringSync(script);
          final res = Process.runSync('powershell.exe', [
            '-NoProfile',
            '-NonInteractive',
            '-Command',
            "\$e=\$null;\$t=\$null;[void][System.Management.Automation.Language.Parser]::ParseFile('${psFile.path.replaceAll("'", "''")}',[ref]\$t,[ref]\$e);Write-Output \$e.Count",
          ]);
          expect(res.exitCode, 0);
          expect(res.stdout.toString().trim(), '0');
        } finally {
          tmp.deleteSync(recursive: true);
        }
      }
    });

    test('SecureCredentialStore fails closed when native encryption fails', () async {
      SharedPreferences.setMockInitialValues({});
      SecureCredentialStore.forceFailClosedInTests = true;
      SecureCredentialStore.dpapiEncryptOverride = (_) => null;
      SecureCredentialStore.androidEncryptOverride = (_) async => null;
      try {
        await expectLater(
          SecureCredentialStore.write('fail_closed_key', 'top_secret'),
          throwsA(isA<SecureStorageException>()),
        );
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('fail_closed_key'), isNull);
        expect(prefs.getString('sec_plain_fail_closed_key'), isNull);
      } finally {
        SecureCredentialStore.forceFailClosedInTests = false;
        SecureCredentialStore.dpapiEncryptOverride = null;
        SecureCredentialStore.androidEncryptOverride = null;
      }
    });

    test('CloudSyncService.isRemoteTimestampNewer respects baseline, skew tolerance, and dismissed revision', () {
      final base = DateTime.utc(2026, 12, 26, 12, 0, 0);

      expect(
        CloudSyncService.isRemoteTimestampNewer(
          remoteModifiedTime: base.add(const Duration(seconds: 5)),
          localBaseline: base,
        ),
        isFalse,
      );

      final newer = base.add(const Duration(minutes: 2));
      expect(
        CloudSyncService.isRemoteTimestampNewer(
          remoteModifiedTime: newer,
          localBaseline: base,
        ),
        isTrue,
      );

      expect(
        CloudSyncService.isRemoteTimestampNewer(
          remoteModifiedTime: newer,
          localBaseline: base,
          dismissedRemoteTime: newer,
        ),
        isFalse,
      );

      expect(
        CloudSyncService.isRemoteTimestampNewer(
          remoteModifiedTime: newer.add(const Duration(minutes: 3)),
          localBaseline: base,
          dismissedRemoteTime: newer,
        ),
        isTrue,
      );

      expect(
        CloudSyncService.isRemoteTimestampNewer(
          remoteModifiedTime: newer,
          localBaseline: null,
        ),
        isTrue,
      );
    });
  });
}

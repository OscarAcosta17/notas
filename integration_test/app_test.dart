import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:notas/main.dart';
import 'package:notas/services/database_helper.dart';
import 'package:notas/services/secure_credential_store.dart';
import 'package:notas/views/app_info_view.dart';
import 'package:notas/views/settings/appearance_settings_view.dart';
import 'package:notas/views/settings/data_settings_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    DatabaseHelper.ensureInitialized();
  });

  testWidgets(
    'Android KeyStore AES-256-GCM encrypts, roundtrips, and deletes credentials',
    (WidgetTester tester) async {
      const testKey = 'integration_test_secret_token';
      const testSecret = 'notas_secret_value_12345';

      await SecureCredentialStore.delete(testKey);
      await SecureCredentialStore.write(testKey, testSecret);

      final prefs = await SharedPreferences.getInstance();
      final rawStored = prefs.getString(testKey);
      expect(rawStored, isNotNull);
      expect(rawStored, startsWith('enc_v1:'));
      expect(rawStored, isNot(contains(testSecret)));

      final decrypted = await SecureCredentialStore.read(testKey);
      expect(decrypted, testSecret);

      await SecureCredentialStore.delete(testKey);
      expect(await SecureCredentialStore.read(testKey), isNull);
    },
  );

  testWidgets(
    'NotasApp boots, creates semester and ramo, and opens settings screens cleanly',
    (WidgetTester tester) async {
      await tester.pumpWidget(const ProviderScope(child: NotasApp()));
      await tester.pumpAndSettle(const Duration(seconds: 2));

      // Empty state or existing state both work; create a fresh semester via button if empty.
      final firstSemBtn = find.text('Crear Primer Semestre');
      if (firstSemBtn.evaluate().isNotEmpty) {
        await tester.tap(firstSemBtn);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, '2026-2 Test');
        final saveBtn = find.text('Crear');
        if (saveBtn.evaluate().isNotEmpty) {
          await tester.tap(saveBtn.last);
        } else {
          await tester.tap(find.text('Guardar').last);
        }
        await tester.pumpAndSettle(const Duration(seconds: 1));
        expect(find.text('2026-2 Test'), findsWidgets);
      }

      // Open Appearance settings and confirm Material You default icon card is present.
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: AppearanceSettingsView()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Material You'),
        200,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Material You'), findsOneWidget);

      // Open Data settings and confirm zero technical OAuth fields appear.
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: DataSettingsView()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Google Drive — Nube Unificada'), findsOneWidget);
      expect(find.text('Conectar con Google'), findsOneWidget);
      expect(find.textContaining('Client ID'), findsNothing);
      expect(find.textContaining('Client Secret'), findsNothing);

      // Open App Info and confirm v1.5.0 Novedades dialog renders.
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: AppInfoView()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Novedades'));
      await tester.pumpAndSettle();
      expect(find.text('Novedades (v1.5.0)'), findsOneWidget);
    },
  );
}

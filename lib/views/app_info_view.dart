import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../services/updater_service.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_widgets.dart';
import '../viewmodels/settings_provider.dart';
import 'bug_report_sheet.dart';

class AppInfoView extends StatefulWidget {
  final bool embeddedInDesktop;

  const AppInfoView({
    super.key,
    this.embeddedInDesktop = false,
  });

  @override
  State<AppInfoView> createState() => _AppInfoViewState();
}

class _AppInfoViewState extends State<AppInfoView> {
  String _version = 'Cargando...';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) {
      setState(() {
        _version = 'v${info.version}+${info.buildNumber}';
      });
    }
  }

  void _showNovedades() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Novedades (v1.4.1)'),
        content: const SingleChildScrollView(
          child: Text(
            '• 🎨 Android 17 más coherente: Botones en cápsula, chips y controles más limpios sin dobles marcos ni bordes pesados.\n'
            '• 🖥️ Configuraciones reales de PC: Windows oculta opciones exclusivas de Android, elimina encabezados repetidos y muestra solo lo esencial.\n'
            '• ✨ Nuevo ícono de PC nítido y editable en vivo: Ícono de alta resolución con esquinas redondeadas y cambio instantáneo desde Apariencia (6 diseños).\n'
            '• ☁️ Google Drive unificado (3 botones): Conecta tu cuenta con Google Cloud o token rápido, sincroniza Ramos, copias de seguridad fechadas y archivos de Aula USM en una sola carpeta NotasApp/.\n'
            '• 🔄 Actualizaciones mejoradas en Android y Windows: Instalador nativo más confiable en Android y corrección del título de ventana en Windows.',
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  void _showPrivacyPolicy() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Política de Privacidad'),
        content: const SingleChildScrollView(
          child: Text(
            'Todos tus datos (notas, ramos y configuraciones) se guardan de manera estrictamente local en tu dispositivo.\n\n'
            'La aplicación se conecta a internet únicamente para buscar y descargar nuevas versiones desde GitHub.\n\n'
            'Ninguna de tu información académica o personal es recopilada ni transmitida a servidores externos.',
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final topInset = widget.embeddedInDesktop
        ? 12.0
        : MediaQuery.paddingOf(context).top + kToolbarHeight + 12;
    final bottomInset =
        widget.embeddedInDesktop ? 24.0 : MediaQuery.viewPaddingOf(context).bottom + 28;

    final listView = ListView(
      padding: EdgeInsets.fromLTRB(0, topInset, 0, bottomInset),
      children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppTheme.radiusExtraLarge),
                border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.45)),
              ),
              child: Column(
                children: [
                  Consumer(
                    builder: (context, ref, _) {
                      final appIcon = ref.watch(settingsProvider).appIcon;
                      final assetPath = switch (appIcon) {
                        'classic' => 'assets/icon.jpg',
                        'icon2' => 'assets/icon2.png',
                        'icon3' => 'assets/icon_a17_cristal.png',
                        'icon4' => 'assets/icon_a17_capsulas.png',
                        'icon5' => 'assets/icon_a17_libreta.png',
                        'icon6' => 'assets/icon_a17_tonal.png',
                        _ => 'assets/icon_a17_tonal.png',
                      };
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset(
                          assetPath,
                          width: 72,
                          height: 72,
                          fit: BoxFit.cover,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'NotasApp',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                    ),
                    child: Text(
                      _version,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const ExpressiveSectionHeader(title: 'Información y Actualizaciones'),
          ExpressiveGroupedSection(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: const TonalIconBadge(icon: Icons.system_update_rounded),
                title: const Text('Buscar Actualizaciones', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Verifica si hay una nueva versión disponible'),
                onTap: () {
                  UpdaterService.checkForUpdates(context);
                },
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: const TonalIconBadge(icon: Icons.new_releases_rounded),
                title: const Text('Novedades', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Descubre qué ha cambiado en esta versión'),
                onTap: _showNovedades,
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: const TonalIconBadge(icon: Icons.bug_report_rounded),
                title: const Text('Reportar un Fallo o Sugerencia', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Levanta un ticket en GitHub con diagnóstico automático'),
                onTap: () => showBugReportSheet(context),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: const TonalIconBadge(icon: Icons.privacy_tip_rounded),
                title: const Text('Política de Privacidad', style: TextStyle(fontWeight: FontWeight.w600)),
                onTap: _showPrivacyPolicy,
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: const TonalIconBadge(icon: Icons.article_rounded),
                title: const Text('Licencias', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Software de terceros y dependencias'),
                onTap: () {
                  showLicensePage(
                    context: context,
                    applicationName: 'NotasApp',
                    applicationVersion: _version,
                    applicationIcon: const Padding(
                      padding: EdgeInsets.all(8.0),
                      child: TonalIconBadge(icon: Icons.book_rounded, size: 56),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      );

    if (widget.embeddedInDesktop) {
      return listView;
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: scheme.surface,
      appBar: const FrostedAppBar(title: Text('Acerca de Notas')),
      body: listView,
    );
  }
}

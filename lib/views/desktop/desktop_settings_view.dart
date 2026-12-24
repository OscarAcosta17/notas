import 'package:flutter/material.dart';

import '../../theme/desktop_glass.dart';
import '../app_info_view.dart';
import '../bug_report_sheet.dart';
import '../settings/appearance_settings_view.dart';
import '../settings/data_settings_view.dart';
import '../settings/notifications_settings_view.dart';

/// Split-pane desktop settings panel with PC-native options and no duplicate AppBars.
class DesktopSettingsView extends StatefulWidget {
  final int initialSection;
  const DesktopSettingsView({super.key, this.initialSection = 0});

  @override
  State<DesktopSettingsView> createState() => _DesktopSettingsViewState();
}

class _DesktopSettingsViewState extends State<DesktopSettingsView> {
  late int _section = widget.initialSection;

  static const _sections = [
    (
      icon: Icons.palette_rounded,
      label: 'Apariencia',
      subtitle: 'Tema, color e ícono de PC'
    ),
    (
      icon: Icons.notifications_rounded,
      label: 'Notificaciones',
      subtitle: 'Alertas y recordatorios'
    ),
    (
      icon: Icons.add_to_drive_rounded,
      label: 'Datos y Drive',
      subtitle: 'Nube unificada y copias'
    ),
    (
      icon: Icons.info_rounded,
      label: 'Acerca de Notas',
      subtitle: 'Versión y actualizaciones'
    ),
    (
      icon: Icons.bug_report_rounded,
      label: 'Reportar Fallo',
      subtitle: 'Diagnóstico y tickets'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final glass = DesktopGlassPalette.of(context);
    final active = _sections[_section.clamp(0, _sections.length - 1)];

    Widget detailPane;
    switch (_section) {
      case 0:
        detailPane = const AppearanceSettingsView(embeddedInDesktop: true);
        break;
      case 1:
        detailPane = const NotificationsSettingsView(embeddedInDesktop: true);
        break;
      case 2:
        detailPane = const DataSettingsView(embeddedInDesktop: true);
        break;
      case 3:
        detailPane = const AppInfoView(embeddedInDesktop: true);
        break;
      case 4:
      default:
        detailPane = const SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: BugReportSheet(),
        );
        break;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 248,
            child: GlassPanel(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
                    child: Text(
                      'Configuración',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: glass.textPrimary,
                      ),
                    ),
                  ),
                  Divider(height: 1, color: glass.glassBorder),
                  const SizedBox(height: 8),
                  for (int i = 0; i < _sections.length; i++)
                    GlassSidebarTile(
                      icon: _sections[i].icon,
                      label: _sections[i].label,
                      subtitle: _sections[i].subtitle,
                      selected: _section == i,
                      height: 48,
                      onTap: () => setState(() => _section = i),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 14),
                    child: Row(
                      children: [
                        Icon(active.icon, size: 22, color: glass.accent),
                        const SizedBox(width: 10),
                        Text(
                          active.label,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: glass.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: glass.glassBorder),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 880),
                        child: detailPane,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

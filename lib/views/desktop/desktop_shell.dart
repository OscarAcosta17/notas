import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../models/ramo.dart';
import '../../models/semestre.dart';
import '../../services/cloud_sync_service.dart';
import '../../services/database_helper.dart';
import '../../services/updater_service.dart';
import '../../theme/desktop_glass.dart';
import '../../viewmodels/ramo_provider.dart';
import '../../viewmodels/semestre_provider.dart';
import '../../viewmodels/settings_provider.dart';
import '../agenda_view.dart';
import '../aula_view.dart';
import '../horario_view.dart';
import '../ramo_detail_view.dart';
import '../semestre_detail_view.dart';
import 'desktop_settings_view.dart';

typedef _NavEntry = ({int tab, int? ramoId});

/// Limusic-inspired Windows/desktop glass shell:
/// slim top bar + fixed glass sidebar with quick subject list + main stage + status bar.
class DesktopShell extends ConsumerStatefulWidget {
  final List<Semestre> semestres;
  final Semestre? activeSemestre;
  final int currentTab;
  final ValueChanged<int> onSelectTab;
  final ValueChanged<int?> onSelectSemester;
  final VoidCallback onAddSemester;
  final ValueChanged<Semestre> onSemesterOptions;
  final int horarioRefreshTick;
  final int agendaRefreshTick;
  final int aulaRefreshTick;
  final VoidCallback onAcademicDataChanged;
  final Widget? driveUpdateBanner;

  const DesktopShell({
    super.key,
    required this.semestres,
    required this.activeSemestre,
    required this.currentTab,
    required this.onSelectTab,
    required this.onSelectSemester,
    required this.onAddSemester,
    required this.onSemesterOptions,
    required this.horarioRefreshTick,
    required this.agendaRefreshTick,
    required this.aulaRefreshTick,
    required this.onAcademicDataChanged,
    this.driveUpdateBanner,
  });

  @override
  ConsumerState<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends ConsumerState<DesktopShell> {
  final GlobalKey<SemestreDetailViewState> _semestreKey =
      GlobalKey<SemestreDetailViewState>();
  final GlobalKey<HorarioViewState> _horarioKey = GlobalKey<HorarioViewState>();
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  int? _selectedRamoId;
  int _settingsInitialSection = 0;
  String _searchQuery = '';
  String _appVersion = '';
  String? _nextEvalSummary;

  final List<_NavEntry> _history = [(tab: 0, ramoId: null)];
  int _historyIndex = 0;
  final Set<int> _visitedTabs = {0};

  @override
  void initState() {
    super.initState();
    _visitedTabs.add(widget.currentTab);
    _loadFooterMetadata();
  }

  @override
  void didUpdateWidget(covariant DesktopShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeSemestre?.id != widget.activeSemestre?.id) {
      _selectedRamoId = null;
      _loadNextEvaluationSummary();
    }
    if (oldWidget.currentTab != widget.currentTab) {
      _visitedTabs.add(widget.currentTab);
    }
    if (oldWidget.agendaRefreshTick != widget.agendaRefreshTick) {
      _loadNextEvaluationSummary();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _loadFooterMetadata() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() => _appVersion = 'v${info.version}');
      }
    } catch (_) {}
    await _loadNextEvaluationSummary();
  }

  Future<void> _loadNextEvaluationSummary() async {
    try {
      final rows =
          await DatabaseHelper.instance.queryAllScheduledEvaluationsWithSubject();
      final now = DateTime.now();
      DateTime? soonest;
      String? summary;
      for (final row in rows) {
        final dateStr = row['due_date']?.toString();
        if (dateStr == null || dateStr.isEmpty) continue;
        final dt = DateTime.tryParse(dateStr);
        if (dt == null || dt.isBefore(now)) continue;
        if (soonest == null || dt.isBefore(soonest)) {
          soonest = dt;
          final name = (row['name'] ?? '').toString();
          final subj = (row['subject_name'] ?? '').toString();
          summary =
              'Próxima: $name · $subj (${dt.day}/${dt.month})';
        }
      }
      if (mounted) {
        setState(() => _nextEvalSummary = summary);
      }
    } catch (_) {}
  }

  void _navigateTo(int tab, {int? ramoId, int? settingsSection, bool pushHistory = true}) {
    setState(() {
      _visitedTabs.add(tab);
      _selectedRamoId = ramoId;
      if (settingsSection != null) _settingsInitialSection = settingsSection;
    });
    widget.onSelectTab(tab);

    if (pushHistory) {
      final current = _history[_historyIndex];
      if (current.tab != tab || current.ramoId != ramoId) {
        if (_historyIndex < _history.length - 1) {
          _history.removeRange(_historyIndex + 1, _history.length);
        }
        _history.add((tab: tab, ramoId: ramoId));
        if (_history.length > 30) {
          _history.removeAt(0);
        }
        _historyIndex = _history.length - 1;
      }
    }
  }

  void _goBack() {
    if (_historyIndex <= 0) return;
    _historyIndex--;
    final entry = _history[_historyIndex];
    _navigateTo(entry.tab, ramoId: entry.ramoId, pushHistory: false);
  }

  void _goForward() {
    if (_historyIndex >= _history.length - 1) return;
    _historyIndex++;
    final entry = _history[_historyIndex];
    _navigateTo(entry.tab, ramoId: entry.ramoId, pushHistory: false);
  }

  void _handlePrimaryNewAction() {
    if (widget.activeSemestre == null) {
      widget.onAddSemester();
      return;
    }
    if (widget.currentTab == 0 && _selectedRamoId == null) {
      _semestreKey.currentState?.openAddRamoDialog();
      return;
    }
    if (widget.currentTab == 1) {
      _horarioKey.currentState?.openAddDialogForCurrentDay();
      return;
    }
    _navigateTo(0, ramoId: null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _semestreKey.currentState?.openAddRamoDialog();
    });
  }

  @override
  Widget build(BuildContext context) {
    final glass = DesktopGlassPalette.of(context);
    final settings = ref.watch(settingsProvider.select((s) => (
          isDarkMode: s.isDarkMode,
          escalaNotas: s.escalaNotas,
          appIcon: s.appIcon,
        )));

    final activeSem = widget.activeSemestre;
    final ramos = activeSem?.id != null
        ? ref.watch(ramoProvider(activeSem!.id!))
        : const <Ramo>[];

    Ramo? selectedRamo;
    if (_selectedRamoId != null && ramos.isNotEmpty) {
      final idx = ramos.indexWhere((r) => r.id == _selectedRamoId);
      if (idx != -1) {
        selectedRamo = ramos[idx];
      }
    }

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
            _navigateTo(0, ramoId: null),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
            _navigateTo(1, ramoId: null),
        const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
            _navigateTo(2, ramoId: null),
        const SingleActivator(LogicalKeyboardKey.digit4, control: true): () =>
            _navigateTo(3, ramoId: null),
        const SingleActivator(LogicalKeyboardKey.digit5, control: true): () =>
            _navigateTo(4, ramoId: null),
        const SingleActivator(LogicalKeyboardKey.keyN, control: true):
            _handlePrimaryNewAction,
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            _searchFocus.requestFocus(),
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
            _searchFocus.requestFocus(),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_searchQuery.isNotEmpty) {
            _searchCtrl.clear();
            setState(() => _searchQuery = '');
            _searchFocus.unfocus();
          } else if (widget.currentTab == 0 && _selectedRamoId != null) {
            _navigateTo(0, ramoId: null);
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: glass.windowBg,
          body: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.35, -0.85),
                radius: 1.45,
                colors: [
                  glass.accent.withValues(alpha: glass.isDark ? 0.14 : 0.08),
                  glass.windowBg,
                ],
              ),
            ),
            child: Column(
              children: [
                _buildTopBar(context, glass, settings.isDarkMode, activeSem, selectedRamo),
                Divider(height: 1, color: glass.glassBorder),
                if (widget.driveUpdateBanner != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: widget.driveUpdateBanner!,
                  ),
                Expanded(
                  child: Row(
                    children: [
                      RepaintBoundary(
                        child: _buildSidebar(
                          context,
                          glass,
                          activeSem,
                          ramos,
                          settings.appIcon,
                        ),
                      ),
                      VerticalDivider(width: 1, color: glass.glassBorder),
                      Expanded(
                        child: RepaintBoundary(
                          child: Container(
                            color: glass.stageBg.withValues(alpha: glass.isDark ? 0.45 : 0.60),
                            child: _buildStage(
                              context,
                              glass,
                              activeSem,
                              selectedRamo,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: glass.glassBorder),
                _buildBottomStatusBar(
                  context,
                  glass,
                  activeSem,
                  ramos.length,
                  settings.escalaNotas,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    DesktopGlassPalette glass,
    bool isDarkMode,
    Semestre? activeSem,
    Ramo? selectedRamo,
  ) {
    final tabLabel = switch (widget.currentTab) {
      0 => selectedRamo != null ? selectedRamo.nombre : (activeSem?.nombre ?? 'Ramos'),
      1 => 'Horario Semanal',
      2 => 'Agenda de Evaluaciones',
      3 => 'Aula USM',
      _ => 'Configuración',
    };

    return Container(
      height: 46,
      color: glass.topBarBg,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Atrás',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.chevron_left_rounded,
              size: 20,
              color: _historyIndex > 0
                  ? glass.textPrimary
                  : glass.textSecondary.withValues(alpha: 0.35),
            ),
            onPressed: _historyIndex > 0 ? _goBack : null,
          ),
          IconButton(
            tooltip: 'Adelante',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: _historyIndex < _history.length - 1
                  ? glass.textPrimary
                  : glass.textSecondary.withValues(alpha: 0.35),
            ),
            onPressed: _historyIndex < _history.length - 1 ? _goForward : null,
          ),
          const SizedBox(width: 8),
          if (widget.currentTab == 0 && selectedRamo != null) ...[
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => _navigateTo(0, ramoId: null),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(
                  activeSem?.nombre ?? 'Ramos',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: glass.textSecondary,
                  ),
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 16, color: glass.textSecondary),
          ],
          Flexible(
            child: Text(
              tabLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: glass.textPrimary,
              ),
            ),
          ),
          const Spacer(),
          Container(
            width: 240,
            height: 30,
            decoration: BoxDecoration(
              color: glass.isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.045),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: glass.glassBorder),
            ),
            child: Row(
              children: [
                const SizedBox(width: 10),
                Icon(Icons.search_rounded, size: 15, color: glass.textSecondary),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    focusNode: _searchFocus,
                    onChanged: (v) {
                      setState(() => _searchQuery = v);
                      if (widget.currentTab != 0 && v.isNotEmpty) {
                        _navigateTo(0, ramoId: null);
                      }
                    },
                    style: TextStyle(fontSize: 12.5, color: glass.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Buscar ramos (Ctrl+K)',
                      hintStyle: TextStyle(fontSize: 12, color: glass.textSecondary),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 6),
                    ),
                  ),
                ),
                if (_searchQuery.isNotEmpty)
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () {
                      _searchCtrl.clear();
                      setState(() => _searchQuery = '');
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(Icons.close_rounded, size: 14, color: glass.textSecondary),
                    ),
                  )
                else
                  const SizedBox(width: 6),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _buildDriveBadge(context, glass),
          IconButton(
            tooltip: 'Buscar actualizaciones',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.system_update_alt_rounded, size: 18, color: glass.textSecondary),
            onPressed: () => UpdaterService.checkForUpdates(context),
          ),
          IconButton(
            tooltip: isDarkMode ? 'Cambiar a modo claro' : 'Cambiar a modo oscuro',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              size: 18,
              color: glass.textSecondary,
            ),
            onPressed: () => ref.read(settingsProvider.notifier).toggleDarkMode(),
          ),
        ],
      ),
    );
  }

  Widget _buildDriveBadge(BuildContext context, DesktopGlassPalette glass) {
    return ValueListenableBuilder<DriveSyncStatus>(
      valueListenable: CloudSyncService.driveStatusNotifier,
      builder: (context, status, _) {
        if (status.state == DriveSyncState.unconfigured) {
          return const SizedBox.shrink();
        }
        final Color color;
        final IconData icon;
        final String tip;
        switch (status.state) {
          case DriveSyncState.syncing:
            return const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          case DriveSyncState.tokenExpired:
            color = Colors.redAccent;
            icon = Icons.cloud_off_rounded;
            tip = 'Google Drive expiró — haz clic para renovar';
            break;
          case DriveSyncState.error:
            color = Colors.amber;
            icon = Icons.cloud_sync_rounded;
            tip = 'Error de sincronización en Google Drive';
            break;
          case DriveSyncState.synced:
          case DriveSyncState.unconfigured:
            color = Colors.greenAccent.shade400;
            icon = Icons.cloud_done_rounded;
            tip = 'Google Drive conectado';
            break;
        }
        return IconButton(
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          icon: Icon(icon, size: 18, color: color),
          onPressed: () => _navigateTo(4, settingsSection: 2),
        );
      },
    );
  }

  Widget _buildSidebar(
    BuildContext context,
    DesktopGlassPalette glass,
    Semestre? activeSem,
    List<Ramo> ramos,
    String appIcon,
  ) {
    final iconAsset = switch (appIcon) {
      'classic' => 'assets/icon.jpg',
      'icon2' => 'assets/icon2.png',
      'icon3' => 'assets/icon_a17_cristal.png',
      'icon4' => 'assets/icon_a17_capsulas.png',
      'icon5' => 'assets/icon_a17_libreta.png',
      'icon6' => 'assets/icon_a17_tonal.png',
      _ => 'assets/icon_a17_tonal.png',
    };

    return Container(
      width: 248,
      color: glass.sidebarBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Image.asset(
                    iconAsset,
                    width: 28,
                    height: 28,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        Icon(Icons.school_rounded, color: glass.accent),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'NotasApp',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: glass.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Crear semestre',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.add_circle_outline_rounded, size: 18, color: glass.textSecondary),
                  onPressed: widget.onAddSemester,
                ),
              ],
            ),
          ),
          if (widget.semestres.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: glass.isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.black.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: glass.glassBorder),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          isExpanded: true,
                          value: activeSem?.id,
                          dropdownColor: glass.isDark ? const Color(0xFF131B29) : Colors.white,
                          icon: Icon(Icons.expand_more_rounded, size: 18, color: glass.textSecondary),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: glass.textPrimary,
                          ),
                          items: widget.semestres.map((s) {
                            return DropdownMenuItem<int>(
                              value: s.id,
                              child: Text(s.nombre, maxLines: 1, overflow: TextOverflow.ellipsis),
                            );
                          }).toList(),
                          onChanged: (id) {
                            if (id != null) {
                              widget.onSelectSemester(id);
                            }
                          },
                        ),
                      ),
                    ),
                    if (activeSem != null)
                      InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => widget.onSemesterOptions(activeSem),
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(Icons.more_horiz_rounded, size: 16, color: glass.textSecondary),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          GlassSidebarTile(
            icon: Icons.school_rounded,
            label: 'Ramos',
            selected: widget.currentTab == 0 && _selectedRamoId == null,
            onTap: () => _navigateTo(0, ramoId: null),
          ),
          GlassSidebarTile(
            icon: Icons.calendar_view_week_rounded,
            label: 'Horario',
            selected: widget.currentTab == 1,
            onTap: () => _navigateTo(1, ramoId: null),
          ),
          GlassSidebarTile(
            icon: Icons.event_note_rounded,
            label: 'Agenda',
            selected: widget.currentTab == 2,
            onTap: () => _navigateTo(2, ramoId: null),
          ),
          GlassSidebarTile(
            icon: Icons.cloud_download_rounded,
            label: 'Aula',
            selected: widget.currentTab == 3,
            onTap: () => _navigateTo(3, ramoId: null),
          ),
          GlassSidebarTile(
            icon: Icons.settings_rounded,
            label: 'Configuración',
            selected: widget.currentTab == 4,
            onTap: () => _navigateTo(4, ramoId: null),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: glass.textPrimary,
                side: BorderSide(color: glass.glassBorder),
                backgroundColor: glass.isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.03),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                padding: const EdgeInsets.symmetric(vertical: 10),
              ),
              onPressed: _handlePrimaryNewAction,
              icon: const Icon(Icons.add_rounded, size: 17),
              label: Text(
                activeSem == null ? 'Nuevo Semestre' : 'Nuevo Ramo',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          Divider(height: 1, indent: 14, endIndent: 14, color: glass.glassBorder),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Text(
              'RAMOS DEL SEMESTRE',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.9,
                color: glass.textSecondary.withValues(alpha: 0.8),
              ),
            ),
          ),
          Expanded(
            child: ramos.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Text(
                      activeSem == null
                          ? 'Crea un semestre para empezar.'
                          : 'Aún no hay ramos.',
                      style: TextStyle(fontSize: 12, color: glass.textSecondary),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 12),
                    itemCount: ramos.length,
                    itemBuilder: (context, index) {
                      final r = ramos[index];
                      final color = r.color != null ? Color(r.color!) : glass.accent;
                      return GlassSidebarTile(
                        leading: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            r.nombre.isNotEmpty ? r.nombre[0].toUpperCase() : 'R',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: ThemeData.estimateBrightnessForColor(color) ==
                                      Brightness.dark
                                  ? Colors.white
                                  : const Color(0xFF0A0F18),
                            ),
                          ),
                        ),
                        label: r.nombre,
                        subtitle: '${r.tipoPromedio} · ${r.notaAprobacion}',
                        selected: widget.currentTab == 0 && _selectedRamoId == r.id,
                        accentColor: color,
                        height: 44,
                        onTap: () => _navigateTo(0, ramoId: r.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildStage(
    BuildContext context,
    DesktopGlassPalette glass,
    Semestre? activeSem,
    Ramo? selectedRamo,
  ) {
    Widget content;
    switch (widget.currentTab) {
      case 0:
        if (activeSem == null) {
          content = _buildEmptySemestersDesktop(glass);
        } else if (selectedRamo != null) {
          content = RamoDetailView(
            key: ValueKey('desktop_ramo_${selectedRamo.id}'),
            ramo: selectedRamo,
            embeddedInDesktop: true,
            onBack: () => _navigateTo(0, ramoId: null),
          );
        } else {
          content = SemestreDetailView(
            key: _semestreKey,
            semestre: activeSem,
            embeddedInDesktop: true,
            selectedRamoId: _selectedRamoId,
            externalSearchQuery: _searchQuery,
            onSelectRamo: (r) => _navigateTo(0, ramoId: r.id),
          );
        }
        break;
      case 1:
        content = activeSem?.id != null
            ? HorarioView(
                key: _horarioKey,
                semesterId: activeSem!.id!,
                embeddedInDesktop: true,
                refreshTick: widget.horarioRefreshTick,
              )
            : _buildEmptySemestersDesktop(glass);
        break;
      case 2:
        content = AgendaView(
          refreshTick: widget.agendaRefreshTick,
          embeddedInDesktop: true,
        );
        break;
      case 3:
        content = AulaView(
          refreshTick: widget.aulaRefreshTick,
          selectedSemesterId: activeSem?.id,
          embeddedInDesktop: true,
          onAcademicDataChanged: () {
            ref.read(semestreProvider.notifier).cargarSemestres();
            widget.onAcademicDataChanged();
          },
        );
        break;
      case 4:
      default:
        content = DesktopSettingsView(
          key: ValueKey('desktop_settings_$_settingsInitialSection'),
          initialSection: _settingsInitialSection,
        );
        break;
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 120),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: KeyedSubtree(
        key: ValueKey('stage_${widget.currentTab}_${activeSem?.id}_${selectedRamo?.id}'),
        child: content,
      ),
    );
  }

  Widget _buildEmptySemestersDesktop(DesktopGlassPalette glass) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: GlassPanel(
          padding: const EdgeInsets.all(34),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.school_outlined, size: 54, color: glass.accent),
              const SizedBox(height: 16),
              Text(
                'No hay semestres creados',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: glass.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Crea tu primer semestre para organizar tus ramos, horario semanal y evaluaciones.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, color: glass.textSecondary),
              ),
              const SizedBox(height: 22),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: glass.accent,
                  foregroundColor: glass.onAccent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                ),
                onPressed: widget.onAddSemester,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Crear Primer Semestre'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomStatusBar(
    BuildContext context,
    DesktopGlassPalette glass,
    Semestre? activeSem,
    int ramoCount,
    String escala,
  ) {
    return Container(
      height: 40,
      color: glass.bottomBarBg,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Icon(Icons.schedule_rounded, size: 14, color: glass.accent),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              _nextEvalSummary ?? 'Todo al día · Sin evaluaciones próximas',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: glass.textSecondary),
            ),
          ),
          Text(
            activeSem != null
                ? '${activeSem.nombre}  ·  $ramoCount ramo(s)  ·  Escala $escala'
                : 'Sin semestre activo',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: glass.textPrimary.withValues(alpha: 0.8),
            ),
          ),
          const Spacer(),
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: glass.textSecondary,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () => UpdaterService.checkForUpdates(context),
            icon: const Icon(Icons.verified_rounded, size: 14),
            label: Text(
              _appVersion.isEmpty ? 'Actualizaciones' : 'NotasApp $_appVersion',
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }
}

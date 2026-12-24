import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import '../models/clase_horario.dart';
import '../services/database_helper.dart';
import '../services/ics_export_service.dart';
import '../services/notification_service.dart';
import '../services/schedule_image_exporter.dart';
import '../services/widget_service.dart';
import '../theme/app_theme.dart';
import '../theme/desktop_glass.dart';
import '../theme/expressive_widgets.dart';
import '../utils/schedule_blocks.dart';

class HorarioView extends StatefulWidget {
  final int semesterId;
  final bool showInternalFab;
  final String bottomNavStyle;
  final bool disableDaySwipe;
  final int refreshTick;
  final bool embeddedInDesktop;

  const HorarioView({
    super.key,
    required this.semesterId,
    this.showInternalFab = true,
    this.bottomNavStyle = 'floating_fab',
    this.disableDaySwipe = false,
    this.refreshTick = 0,
    this.embeddedInDesktop = false,
  });

  @override
  HorarioViewState createState() => HorarioViewState();
}

class HorarioViewState extends State<HorarioView> with SingleTickerProviderStateMixin {
  bool _isLoading = true;
  List<ClaseHorario> _clases = [];
  bool _notificationsEnabled = true;
  String _semesterName = '';
  List<Map<String, dynamic>> _subjects = [];
  late final TabController _tabController;

  final List<String> _dias = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes'];

  @override
  void initState() {
    super.initState();
    final weekday = DateTime.now().weekday;
    _tabController = TabController(
      length: 5,
      vsync: this,
      initialIndex: weekday <= 5 ? weekday - 1 : 0,
    );
    _loadHorario();
    NotificationService.requestPermissions();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(HorarioView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.semesterId != widget.semesterId || oldWidget.refreshTick != widget.refreshTick) {
      _loadHorario();
    }
  }

  void openAddDialogForCurrentDay() {
    _showAddEditDialog(_tabController.index + 1);
  }

  Future<void> _loadHorario() async {
    try {
      final db = DatabaseHelper.instance;
      final maps = await db.queryHorariosBySemester(widget.semesterId);

      final semesters = await db.queryAllSemesters();
      final currentSem = semesters.firstWhere(
        (s) => s['id'] == widget.semesterId,
        orElse: () => {'name': ''},
      );

      final subjects = await db.querySubjectsBySemester(widget.semesterId);

      if (mounted) {
        setState(() {
          _clases = maps.map((e) => ClaseHorario.fromMap(e)).toList();
          _semesterName = currentSem['name'] as String;
          _subjects = subjects;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading horario: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _saveClase(
    String subjectName,
    int diaSemana,
    int bloque,
    String sala,
    String paralelo, [
    int? existingId,
  ]) async {
    final nueva = ClaseHorario(
      id: existingId,
      semesterId: widget.semesterId,
      subjectName: subjectName,
      diaSemana: diaSemana,
      bloque: bloque,
      sala: sala,
      paralelo: paralelo,
    );
    if (existingId == null) {
      final id = await DatabaseHelper.instance.insertHorario(nueva.toMap());
      nueva.id = id;
    } else {
      await DatabaseHelper.instance.updateHorario(nueva.toMap());
      await NotificationService.cancelClassReminder(existingId);
    }

    if (_notificationsEnabled) {
      await NotificationService.scheduleClassReminder(nueva);
    }
    WidgetService.updateHorarioWidget();
    if (!mounted) return;
    _loadHorario();
  }

  Future<void> _deleteClase(ClaseHorario clase) async {
    await DatabaseHelper.instance.deleteHorario(clase.id!);
    await NotificationService.cancelClassReminder(clase.id!);
    WidgetService.updateHorarioWidget();
    if (!mounted) return;
    _loadHorario();
  }

  void _showAddEditDialog(int diaSemana, [ClaseHorario? existingClase, int? initialBloque]) {
    if (_subjects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Crea al menos un ramo en este semestre primero.')),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (_) => _HorarioClassDialog(
        diaSemana: diaSemana,
        dayName: _dias[diaSemana - 1],
        subjects: _subjects,
        existingClase: existingClase,
        initialBloque: initialBloque,
        onSave: _saveClase,
      ),
    );
  }

  void _toggleNotifications() async {
    if (!_notificationsEnabled) {
      final granted = await NotificationService.requestPermissions();
      if (!granted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Permiso denegado. Habilítalo en ajustes.')),
          );
        }
        return;
      }
    }

    setState(() {
      _notificationsEnabled = !_notificationsEnabled;
    });

    for (var c in _clases) {
      if (_notificationsEnabled) {
        await NotificationService.scheduleClassReminder(c);
      } else {
        await NotificationService.cancelClassReminder(c.id!);
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_notificationsEnabled ? 'Notificaciones activadas' : 'Notificaciones desactivadas')),
      );
    }
  }

  Future<void> _exportHorario() async {
    if (_clases.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay clases para exportar.')),
      );
      return;
    }

    showExpressiveModalSheet(
      context: context,
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Opciones de Exportación',
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 6),
              ExpressiveGroupedSection(
                margin: EdgeInsets.zero,
                children: [
                  ListTile(
                    leading: const TonalIconBadge(icon: Icons.image_rounded, color: Colors.blue),
                    title: const Text('Compartir como Imagen', style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text('Genera una cuadrícula visual de tu horario'),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      await ScheduleImageExporter.exportHorarioImage(_clases, _semesterName);
                    },
                  ),
                  ListTile(
                    leading: const TonalIconBadge(icon: Icons.share_rounded, color: Colors.green),
                    title: const Text('Enviar archivo .ics', style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text('Comparte el archivo para importar en otro dispositivo'),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      await _exportIcs(false);
                    },
                  ),
                  ListTile(
                    leading: const TonalIconBadge(icon: Icons.calendar_month_rounded, color: Colors.orange),
                    title: const Text('Exportar a otra app (Calendario)', style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text('Abre el archivo con Google Calendar o Outlook'),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      await _exportIcs(true);
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _exportIcs(bool openWithExternalApp) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: DateTimeRange(
        start: DateTime.now(),
        end: DateTime.now().add(const Duration(days: 120)),
      ),
      helpText: 'Selecciona la duración del semestre',
      saveText: 'Continuar',
    );

    if (!mounted || picked == null) return;
    if (openWithExternalApp) {
      final filePath = await IcsExportService.generateHorarioIcsPath(
        _clases,
        picked.start,
        picked.end,
      );
      if (!mounted) return;
      await OpenFilex.open(filePath);
    } else {
      await IcsExportService.exportHorario(_clases, picked.start, picked.end);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embeddedInDesktop) {
      return _buildDesktopWeeklyGrid(context);
    }

    if (_isLoading) return const Center(child: CircularProgressIndicator());

    final scheme = Theme.of(context).colorScheme;
    final tokens = context.visualTokens;
    final topInset = MediaQuery.paddingOf(context).top + kToolbarHeight + 56;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final double fabBottom = (widget.bottomNavStyle == 'dock' ? 76 : 92) + bottomInset;

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: scheme.surface,
      appBar: FrostedAppBar(
        title: Text(
          'Horario · $_semesterName',
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 19),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.file_upload_outlined),
            tooltip: 'Exportar Horario',
            onPressed: _exportHorario,
          ),
          IconButton(
            icon: Icon(_notificationsEnabled ? Icons.notifications_active_rounded : Icons.notifications_off_outlined),
            color: _notificationsEnabled ? tokens.accentColor : scheme.onSurfaceVariant,
            tooltip: _notificationsEnabled ? 'Silenciar horario' : 'Activar alertas',
            onPressed: _toggleNotifications,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: ExpressivePillTabBar(
            controller: _tabController,
            labels: const ['Lun', 'Mar', 'Mié', 'Jue', 'Vie'],
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        physics: widget.disableDaySwipe ? const NeverScrollableScrollPhysics() : null,
        children: List.generate(5, (index) {
          final dia = index + 1; // 1 to 5
          final clasesDia = _clases.where((c) => c.diaSemana == dia).toList()
            ..sort((a, b) => a.bloque.compareTo(b.bloque));

          return Stack(
            children: [
              if (clasesDia.isEmpty)
                Center(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(24, topInset, 24, 96 + bottomInset),
                    child: Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(tokens.cardRadius),
                        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const TonalIconBadge(icon: Icons.calendar_today_rounded, size: 48),
                          const SizedBox(height: 12),
                          Text(
                            'No hay clases este día.',
                            style: TextStyle(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                ListView.builder(
                  padding: EdgeInsets.fromLTRB(16, topInset + 10, 16, 128 + bottomInset),
                  itemCount: clasesDia.length,
                  itemBuilder: (context, i) {
                    final c = clasesDia[i];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(tokens.cardRadius),
                        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.45)),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(tokens.cardRadius),
                        onLongPress: () {
                          AppHaptics.selection(context);
                          _showAddEditDialog(dia, c);
                        },
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: tokens.accentContainer,
                                        borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                                      ),
                                      child: Text(
                                        'Bloque ${c.bloque}-${c.bloque + 1} · ${ScheduleBlocks.formatBlockRange(c.bloque)}',
                                        style: TextStyle(
                                          color: tokens.onAccentContainer,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                          fontFeatures: const [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      c.subjectName,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 17,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Sala: ${c.sala.isEmpty ? '-' : c.sala}  ·  Paralelo: ${c.paralelo.isEmpty ? '-' : c.paralelo}',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: Icon(Icons.delete_outline_rounded, color: tokens.failingColor),
                                onPressed: () => _deleteClase(c),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              if (widget.showInternalFab)
                Positioned(
                  bottom: fabBottom,
                  right: 20,
                  child: FloatingActionButton(
                    heroTag: 'fab_add_clase_$dia',
                    onPressed: () => _showAddEditDialog(dia),
                    child: const Icon(Icons.add_rounded),
                  ),
                ),
            ],
          );
        }),
      ),
    );
  }

  Color _subjectColorFor(String subjectName, Color fallback) {
    for (final s in _subjects) {
      if ((s['name'] ?? '').toString() == subjectName) {
        final raw = s['color'];
        if (raw is int) return Color(raw);
      }
    }
    return fallback;
  }

  /// Desktop full-week schedule grid (Mon-Fri × USM blocks).
  Widget _buildDesktopWeeklyGrid(BuildContext context) {
    final glass = DesktopGlassPalette.of(context);
    final tokens = context.visualTokens;
    final dayLabels = const ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes'];
    final todayWeekday = DateTime.now().weekday;

    final slotMap = <String, List<ClaseHorario>>{};
    for (final c in _clases) {
      final key = '${c.diaSemana}_${c.bloque}';
      slotMap.putIfAbsent(key, () => []).add(c);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 20, 26, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AtmosphericHeroBanner(
            tintColor: glass.accent,
            eyebrow: 'Horario Semanal USM',
            title: _semesterName.isEmpty ? 'Mi Horario' : _semesterName,
            subtitle: '${_clases.length} bloque(s) programado(s) · Haz clic en una celda para añadir o editar',
            icon: Icons.calendar_view_week_rounded,
            actions: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: glass.accent,
                  foregroundColor: glass.onAccent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                onPressed: () => _showAddEditDialog(todayWeekday <= 5 ? todayWeekday : 1),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Añadir Bloque', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: glass.textPrimary,
                  side: BorderSide(color: glass.glassBorder),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                onPressed: _exportHorario,
                icon: const Icon(Icons.file_upload_outlined, size: 17),
                label: const Text('Exportar'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _notificationsEnabled ? glass.accent : glass.textSecondary,
                  side: BorderSide(
                    color: _notificationsEnabled
                        ? glass.accent.withValues(alpha: 0.45)
                        : glass.glassBorder,
                  ),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                onPressed: _toggleNotifications,
                icon: Icon(
                  _notificationsEnabled
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_off_outlined,
                  size: 17,
                ),
                label: Text(_notificationsEnabled ? 'Alertas activas' : 'Silenciado'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: GlassPanel(
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
                    decoration: BoxDecoration(
                      color: glass.isDark
                          ? Colors.white.withValues(alpha: 0.03)
                          : Colors.black.withValues(alpha: 0.025),
                      border: Border(bottom: BorderSide(color: glass.glassBorder)),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 108,
                          child: Text(
                            'BLOQUE',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                              color: glass.textSecondary,
                            ),
                          ),
                        ),
                        for (int d = 0; d < 5; d++)
                          Expanded(
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              decoration: (d + 1) == todayWeekday
                                  ? BoxDecoration(
                                      color: glass.accentSoft,
                                      borderRadius: BorderRadius.circular(999),
                                    )
                                  : null,
                              child: Text(
                                dayLabels[d],
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: (d + 1) == todayWeekday
                                      ? glass.accent
                                      : glass.textPrimary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        children: ScheduleBlocks.validBlocks.map((bloque) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 74),
                              child: IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    SizedBox(
                                      width: 108,
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            '$bloque - ${bloque + 1}',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              color: glass.accent,
                                              fontFeatures: const [FontFeature.tabularFigures()],
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            ScheduleBlocks.formatBlockRange(bloque),
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              color: glass.textSecondary,
                                              fontFeatures: const [FontFeature.tabularFigures()],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    for (int dia = 1; dia <= 5; dia++)
                                      Expanded(
                                        child: _buildDesktopScheduleCell(
                                          dia: dia,
                                          bloque: bloque,
                                          classes: slotMap['${dia}_$bloque'] ?? const [],
                                          glass: glass,
                                          tokens: tokens,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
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

  Widget _buildDesktopScheduleCell({
    required int dia,
    required int bloque,
    required List<ClaseHorario> classes,
    required DesktopGlassPalette glass,
    required NotasVisualTokens tokens,
  }) {
    if (classes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            hoverColor: glass.accentSoft.withValues(alpha: 0.45),
            onTap: () => _showAddEditDialog(dia, null, bloque),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: glass.glassBorder.withValues(alpha: 0.45),
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.add_rounded,
                size: 16,
                color: glass.textSecondary.withValues(alpha: 0.25),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: classes.map((c) {
          final color = _subjectColorFor(c.subjectName, glass.accent);
          return Container(
            margin: const EdgeInsets.only(bottom: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  color.withValues(alpha: glass.isDark ? 0.34 : 0.22),
                  color.withValues(alpha: glass.isDark ? 0.16 : 0.10),
                ],
              ),
              border: Border.all(
                color: color.withValues(alpha: glass.isDark ? 0.55 : 0.45),
                width: 1,
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _showAddEditDialog(dia, c),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.subjectName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: glass.textPrimary,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              if (c.sala.isNotEmpty) 'Sala ${c.sala}',
                              if (c.paralelo.isNotEmpty) 'P.${c.paralelo}',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: glass.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _deleteClase(c),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          Icons.close_rounded,
                          size: 14,
                          color: tokens.failingColor.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _HorarioClassDialog extends StatefulWidget {
  final int diaSemana;
  final String dayName;
  final List<Map<String, dynamic>> subjects;
  final ClaseHorario? existingClase;
  final int? initialBloque;
  final Future<void> Function(
    String subjectName,
    int diaSemana,
    int bloque,
    String sala,
    String paralelo, [
    int? existingId,
  ]) onSave;

  const _HorarioClassDialog({
    required this.diaSemana,
    required this.dayName,
    required this.subjects,
    required this.onSave,
    this.existingClase,
    this.initialBloque,
  });

  @override
  State<_HorarioClassDialog> createState() => _HorarioClassDialogState();
}

class _HorarioClassDialogState extends State<_HorarioClassDialog> {
  late String _selectedSubjectName;
  late int _selectedBloque;
  late final TextEditingController _salaCtrl;
  late final TextEditingController _paraleloCtrl;

  @override
  void initState() {
    super.initState();
    final candidateSubject =
        widget.existingClase?.subjectName ?? widget.subjects.first['name'] as String;
    _selectedSubjectName = widget.subjects.any((s) => s['name'] == candidateSubject)
        ? candidateSubject
        : widget.subjects.first['name'] as String;
    final candidateBloque = widget.existingClase?.bloque ??
        widget.initialBloque ??
        ScheduleBlocks.validBlocks.first;
    _selectedBloque = ScheduleBlocks.validBlocks.contains(candidateBloque)
        ? candidateBloque
        : ScheduleBlocks.validBlocks.first;
    _salaCtrl = TextEditingController(text: widget.existingClase?.sala ?? '');
    _paraleloCtrl =
        TextEditingController(text: widget.existingClase?.paralelo ?? '');
  }

  @override
  void dispose() {
    _salaCtrl.dispose();
    _paraleloCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existingClase == null
            ? 'Añadir clase al ${widget.dayName}'
            : 'Editar clase',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _selectedSubjectName,
              decoration: const InputDecoration(labelText: 'Ramo'),
              items: widget.subjects.map((s) {
                final name = s['name'] as String;
                return DropdownMenuItem<String>(
                  value: name,
                  child: Text(name),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) setState(() => _selectedSubjectName = val);
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              initialValue: _selectedBloque,
              decoration: const InputDecoration(labelText: 'Bloque'),
              items: ScheduleBlocks.validBlocks.map((b) {
                return DropdownMenuItem(
                  value: b,
                  child: Text(
                    'Bloque $b-${b + 1} (${ScheduleBlocks.formatBlockRange(b)})',
                  ),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) setState(() => _selectedBloque = val);
              },
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _salaCtrl,
              decoration: const InputDecoration(labelText: 'Sala'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _paraleloCtrl,
              decoration: const InputDecoration(labelText: 'Paralelo'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            widget.onSave(
              _selectedSubjectName,
              widget.diaSemana,
              _selectedBloque,
              _salaCtrl.text.trim(),
              _paraleloCtrl.text.trim(),
              widget.existingClase?.id,
            );
            Navigator.pop(context);
          },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

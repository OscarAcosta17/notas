import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reorderable_grid_view/reorderable_grid_view.dart';
import '../models/ramo.dart';
import '../models/semestre.dart';
import '../theme/app_theme.dart';
import '../theme/desktop_glass.dart';
import '../theme/expressive_widgets.dart';
import '../viewmodels/ramo_provider.dart';
import '../viewmodels/settings_provider.dart';
import 'add_ramo_dialog.dart';
import 'edit_ramo_dialog.dart';
import 'ramo_detail_view.dart';

class SemestreDetailView extends ConsumerStatefulWidget {
  final Semestre semestre;
  final Widget? titleWidget;
  final Widget? headerWidget;
  final List<Widget>? actions;
  final bool showBackButton;
  final bool showInternalFab;
  final ValueChanged<bool>? onSelectionModeChanged;
  final bool embeddedInDesktop;
  final ValueChanged<Ramo>? onSelectRamo;
  final int? selectedRamoId;
  final String externalSearchQuery;

  const SemestreDetailView({
    super.key,
    required this.semestre,
    this.titleWidget,
    this.headerWidget,
    this.actions,
    this.showBackButton = true,
    this.showInternalFab = true,
    this.onSelectionModeChanged,
    this.embeddedInDesktop = false,
    this.onSelectRamo,
    this.selectedRamoId,
    this.externalSearchQuery = '',
  });

  @override
  SemestreDetailViewState createState() => SemestreDetailViewState();
}

class SemestreDetailViewState extends ConsumerState<SemestreDetailView> {
  final Set<int> _selectedIds = {};
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  int? _hoveredRamoId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String get _effectiveQuery => widget.embeddedInDesktop
      ? widget.externalSearchQuery.trim().toLowerCase()
      : _searchQuery.trim().toLowerCase();

  List<Ramo> _filterRamos(List<Ramo> ramos) {
    final q = _effectiveQuery;
    if (q.isEmpty) return ramos;
    return ramos
        .where((r) =>
            r.nombre.toLowerCase().contains(q) ||
            r.tipoPromedio.toLowerCase().contains(q))
        .toList();
  }

  void openAddRamoDialog() {
    showDialog(
      context: context,
      builder: (context) => AddRamoDialog(semestreId: widget.semestre.id!),
    );
  }

  void _toggleSelection(int id) {
    final wasSelecting = _selectedIds.isNotEmpty;
    AppHaptics.selection(context);
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
    final nowSelecting = _selectedIds.isNotEmpty;
    if (wasSelecting != nowSelecting) {
      widget.onSelectionModeChanged?.call(nowSelecting);
    }
  }

  void _clearSelection() {
    final wasSelecting = _selectedIds.isNotEmpty;
    setState(() {
      _selectedIds.clear();
    });
    if (wasSelecting) {
      widget.onSelectionModeChanged?.call(false);
    }
  }

  void _deleteSelected() {
    for (final id in _selectedIds) {
      ref.read(ramoProvider(widget.semestre.id!).notifier).eliminarRamo(id);
    }
    _clearSelection();
  }

  void _editSelected() {
    if (_selectedIds.length != 1) return;
    final id = _selectedIds.first;
    final ramos = ref.read(ramoProvider(widget.semestre.id!));
    final ramo = ramos.firstWhere((r) => r.id == id);

    showDialog(
      context: context,
      builder: (context) => EditRamoDialog(ramo: ramo),
    ).then((_) => _clearSelection());
  }

  @override
  Widget build(BuildContext context) {
    final ramos = ref.watch(ramoProvider(widget.semestre.id!));
    final viewCfg = ref.watch(settingsProvider.select((s) => (
          subjectViewMode: s.subjectViewMode,
          isCompactList: s.isCompactList,
          gridCrossAxisCount: s.gridCrossAxisCount,
          bottomNavStyle: s.bottomNavStyle,
          escalaNotas: s.escalaNotas,
        )));
    final filteredRamos = _filterRamos(ramos);

    if (widget.embeddedInDesktop) {
      return _buildDesktopView(context, ramos, filteredRamos, viewCfg);
    }

    final isSelectionMode = _selectedIds.isNotEmpty;
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.visualTokens;
    final topInset = MediaQuery.paddingOf(context).top + kToolbarHeight;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    final double fabBottomPadding = viewCfg.bottomNavStyle == 'dock'
        ? 76 + bottomInset
        : 84 + bottomInset;

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: scheme.surface,
      appBar: isSelectionMode
          ? FrostedAppBar(
              tintColor: tokens.accentContainer,
              foregroundColor: tokens.onAccentContainer,
              leading: IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: _clearSelection,
                color: tokens.onAccentContainer,
              ),
              title: Text(
                '${_selectedIds.length} seleccionado(s)',
                style: TextStyle(
                  color: tokens.onAccentContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
              actions: [
                if (_selectedIds.length == 1)
                  IconButton(
                    icon: const Icon(Icons.edit_rounded),
                    color: tokens.onAccentContainer,
                    onPressed: _editSelected,
                  ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded),
                  color: tokens.onAccentContainer,
                  onPressed: _deleteSelected,
                ),
              ],
            )
          : FrostedAppBar(
              title: widget.titleWidget ??
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.semestre.nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                      ),
                      if (ramos.isNotEmpty)
                        Text(
                          '${ramos.length} ramo(s)',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
              automaticallyImplyLeading: widget.showBackButton,
              actions: [
                if (widget.actions != null) ...widget.actions!,
              ],
            ),
      body: Column(
        children: [
          if (widget.headerWidget != null) ...[
            SizedBox(height: topInset),
            widget.headerWidget!,
          ] else
            SizedBox(height: topInset),
          if (ramos.isNotEmpty && !isSelectionMode)
            _buildLensControlStrip(context, viewCfg),
          Expanded(
            child: ramos.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        24,
                        0,
                        24,
                        96 + bottomInset,
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(AppTheme.radiusExtraLarge),
                          border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const TonalIconBadge(icon: Icons.menu_book_rounded, size: 56),
                            const SizedBox(height: 14),
                            Text(
                              'No hay ramos configurados',
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Usa el botón + para añadir tu primera asignatura.',
                              style: TextStyle(color: scheme.onSurfaceVariant),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : filteredRamos.isEmpty
                    ? Center(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(24, 0, 24, 96 + bottomInset),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.search_off_rounded, size: 44, color: scheme.outline),
                              const SizedBox(height: 10),
                              Text(
                                'Sin resultados para "$_searchQuery"',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _buildRamosList(
                        context,
                        filteredRamos,
                        viewCfg.subjectViewMode,
                        viewCfg.isCompactList,
                        viewCfg.gridCrossAxisCount,
                        isSelectionMode,
                        6.0,
                        bottomInset,
                        allowReorder: _effectiveQuery.isEmpty,
                      ),
          ),
        ],
      ),
      floatingActionButton: isSelectionMode || !widget.showInternalFab
          ? null
          : Padding(
              padding: EdgeInsets.only(bottom: fabBottomPadding),
              child: FloatingActionButton(
                onPressed: openAddRamoDialog,
                child: const Icon(Icons.add_rounded),
              ),
            ),
    );
  }

  /// Lens-inspired search pill + circular quick toggles for mobile Android.
  Widget _buildLensControlStrip(
    BuildContext context,
    ({
      String subjectViewMode,
      bool isCompactList,
      int gridCrossAxisCount,
      String bottomNavStyle,
      String escalaNotas,
    }) viewCfg,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.visualTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isGrid = viewCfg.subjectViewMode == 'cuadricula';
    final notifier = ref.read(settingsProvider.notifier);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: isDark
                    ? scheme.surfaceContainerLow
                    : scheme.surfaceContainerHigh.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.55),
                ),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 14),
                  Icon(Icons.search_rounded, size: 19, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: TextStyle(fontSize: 14, color: scheme.onSurface),
                      decoration: InputDecoration(
                        hintText: 'Buscar ramo...',
                        hintStyle: TextStyle(
                          fontSize: 14,
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                  if (_searchQuery.isNotEmpty)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.close_rounded, size: 18, color: scheme.onSurfaceVariant),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  else
                    const SizedBox(width: 8),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: viewCfg.isCompactList ? 'Vista estándar' : 'Vista compacta',
            child: Material(
              color: viewCfg.isCompactList
                  ? tokens.accentContainer
                  : (isDark ? scheme.surfaceContainerLow : scheme.surfaceContainerHigh.withValues(alpha: 0.72)),
              shape: CircleBorder(
                side: BorderSide(
                  color: viewCfg.isCompactList
                      ? tokens.accentColor.withValues(alpha: 0.45)
                      : scheme.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.55),
                ),
              ),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  AppHaptics.selection(context);
                  notifier.setIsCompactList(!viewCfg.isCompactList);
                },
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(
                    Icons.density_small_rounded,
                    size: 20,
                    color: viewCfg.isCompactList ? tokens.onAccentContainer : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: isGrid ? 'Cambiar a lista' : 'Cambiar a cuadrícula',
            child: Material(
              color: isGrid
                  ? tokens.accentContainer
                  : (isDark ? scheme.surfaceContainerLow : scheme.surfaceContainerHigh.withValues(alpha: 0.72)),
              shape: CircleBorder(
                side: BorderSide(
                  color: isGrid
                      ? tokens.accentColor.withValues(alpha: 0.45)
                      : scheme.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.55),
                ),
              ),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  AppHaptics.selection(context);
                  notifier.setSubjectViewMode(isGrid ? 'lista' : 'cuadricula');
                },
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(
                    isGrid ? Icons.view_agenda_rounded : Icons.grid_view_rounded,
                    size: 20,
                    color: isGrid ? tokens.onAccentContainer : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Limusic-inspired desktop semester stage with atmospheric hero and sleek rows/grid.
  Widget _buildDesktopView(
    BuildContext context,
    List<Ramo> allRamos,
    List<Ramo> filteredRamos,
    ({
      String subjectViewMode,
      bool isCompactList,
      int gridCrossAxisCount,
      String bottomNavStyle,
      String escalaNotas,
    }) viewCfg,
  ) {
    final glass = DesktopGlassPalette.of(context);
    final isGrid = viewCfg.subjectViewMode == 'cuadricula';
    final notifier = ref.read(settingsProvider.notifier);

    return ListView(
      padding: const EdgeInsets.fromLTRB(26, 20, 26, 28),
      children: [
        AtmosphericHeroBanner(
          tintColor: glass.accent,
          eyebrow: 'Semestre Activo',
          title: widget.semestre.nombre,
          subtitle:
              '${allRamos.length} ramo(s) · Escala ${viewCfg.escalaNotas}',
          icon: Icons.school_rounded,
          actions: [
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: glass.accent,
                foregroundColor: glass.onAccent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              ),
              onPressed: openAddRamoDialog,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Nuevo Ramo', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            SegmentedButton<String>(
              showSelectedIcon: false,
              style: ButtonStyle(
                visualDensity: VisualDensity.compact,
                side: WidgetStatePropertyAll(BorderSide(color: glass.glassBorder)),
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) return glass.accentSoft;
                  return glass.panelBg;
                }),
              ),
              segments: const [
                ButtonSegment(value: 'lista', icon: Icon(Icons.view_list_rounded, size: 16), label: Text('Lista')),
                ButtonSegment(value: 'cuadricula', icon: Icon(Icons.grid_view_rounded, size: 16), label: Text('Tarjetas')),
              ],
              selected: {isGrid ? 'cuadricula' : 'lista'},
              onSelectionChanged: (sel) => notifier.setSubjectViewMode(sel.first),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (allRamos.isEmpty)
          GlassPanel(
            padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 28),
            child: Column(
              children: [
                Icon(Icons.menu_book_rounded, size: 48, color: glass.textSecondary),
                const SizedBox(height: 14),
                Text(
                  'No hay ramos configurados',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: glass.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Crea tu primera asignatura o presiona Ctrl+N para empezar.',
                  style: TextStyle(fontSize: 13.5, color: glass.textSecondary),
                ),
              ],
            ),
          )
        else if (filteredRamos.isEmpty)
          GlassPanel(
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
            child: Center(
              child: Text(
                'Sin ramos que coincidan con "${widget.externalSearchQuery}".',
                style: TextStyle(color: glass.textSecondary, fontSize: 14),
              ),
            ),
          )
        else if (isGrid)
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 980
                  ? 4
                  : (constraints.maxWidth >= 680 ? 3 : 2);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filteredRamos.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  childAspectRatio: 1.48,
                ),
                itemBuilder: (context, index) {
                  return _buildDesktopGridCard(context, filteredRamos[index], glass);
                },
              );
            },
          )
        else
          GlassPanel(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 32,
                        child: Text('#', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: glass.textSecondary)),
                      ),
                      const Expanded(
                        flex: 4,
                        child: Text('RAMO', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.7)),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text('PROMEDIO', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.7, color: glass.textSecondary)),
                      ),
                      SizedBox(
                        width: 110,
                        child: Text('APROBACIÓN', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.7, color: glass.textSecondary)),
                      ),
                      const SizedBox(width: 84),
                    ],
                  ),
                ),
                Divider(height: 1, color: glass.glassBorder),
                for (int i = 0; i < filteredRamos.length; i++)
                  _buildDesktopTableRow(context, i, filteredRamos[i], glass),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildDesktopTableRow(
    BuildContext context,
    int index,
    Ramo ramo,
    DesktopGlassPalette glass,
  ) {
    final color = ramo.color != null ? Color(ramo.color!) : glass.accent;
    final isHovered = _hoveredRamoId == ramo.id;
    final isSelected = widget.selectedRamoId == ramo.id;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hoveredRamoId = ramo.id),
      onExit: (_) {
        if (_hoveredRamoId == ramo.id) setState(() => _hoveredRamoId = null);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openRamo(ramo),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          decoration: BoxDecoration(
            color: isSelected
                ? glass.rowSelectedBg
                : (isHovered
                    ? glass.isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : Colors.black.withValues(alpha: 0.03)
                    : Colors.transparent),
            border: Border(
              bottom: BorderSide(color: glass.glassBorder.withValues(alpha: 0.45)),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 32,
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isHovered ? glass.accent : glass.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            color.withValues(alpha: 0.90),
                            color.withValues(alpha: 0.55),
                          ],
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        ramo.nombre.isNotEmpty ? ramo.nombre[0].toUpperCase() : 'R',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: ThemeData.estimateBrightnessForColor(color) == Brightness.dark
                              ? Colors.white
                              : const Color(0xFF0A0F18),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        ramo.nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: isSelected ? glass.accent : glass.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  ramo.tipoPromedio,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: glass.textSecondary),
                ),
              ),
              SizedBox(
                width: 110,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: glass.isDark ? 0.16 : 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      ramo.notaAprobacion.toString(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: glass.isDark
                            ? Color.lerp(color, Colors.white, 0.35)
                            : color,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 84,
                child: Opacity(
                  opacity: isHovered ? 1.0 : 0.0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        tooltip: 'Editar ramo',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.edit_outlined, size: 18, color: glass.textSecondary),
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (_) => EditRamoDialog(ramo: ramo),
                          );
                        },
                      ),
                      IconButton(
                        tooltip: 'Eliminar ramo',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.delete_outline_rounded, size: 18, color: context.visualTokens.failingColor),
                        onPressed: () {
                          if (ramo.id != null) {
                            ref.read(ramoProvider(widget.semestre.id!).notifier).eliminarRamo(ramo.id!);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopGridCard(
    BuildContext context,
    Ramo ramo,
    DesktopGlassPalette glass,
  ) {
    final color = ramo.color != null ? Color(ramo.color!) : glass.accent;
    final isHovered = _hoveredRamoId == ramo.id;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hoveredRamoId = ramo.id),
      onExit: (_) {
        if (_hoveredRamoId == ramo.id) setState(() => _hoveredRamoId = null);
      },
      child: GestureDetector(
        onTap: () => _openRamo(ramo),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                color.withValues(alpha: isHovered ? 0.28 : 0.18),
                glass.panelBg,
              ],
            ),
            border: Border.all(
              color: isHovered
                  ? color.withValues(alpha: 0.65)
                  : glass.glassBorder,
              width: isHovered ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      ramo.nombre.isNotEmpty ? ramo.nombre[0].toUpperCase() : 'R',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: ThemeData.estimateBrightnessForColor(color) == Brightness.dark
                            ? Colors.white
                            : const Color(0xFF0A0F18),
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (isHovered)
                    IconButton(
                      tooltip: 'Editar',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.edit_outlined, size: 17, color: glass.textSecondary),
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (_) => EditRamoDialog(ramo: ramo),
                        );
                      },
                    ),
                ],
              ),
              const Spacer(),
              Text(
                ramo.nombre,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: glass.textPrimary,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${ramo.tipoPromedio} · Aprob. ${ramo.notaAprobacion}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: glass.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openRamo(Ramo ramo) {
    if (widget.onSelectRamo != null) {
      widget.onSelectRamo!(ramo);
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => RamoDetailView(ramo: ramo)),
      );
    }
  }

  Widget _buildRamosList(
    BuildContext context,
    List<Ramo> ramos,
    String mode,
    bool isCompactList,
    int gridCols,
    bool isSelectionMode,
    double topPadding,
    double bottomInset, {
    bool allowReorder = true,
  }) {
    final bottomPadding = 110.0 + bottomInset;

    if (mode == 'cuadricula') {
      if (!allowReorder) {
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: gridCols,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: isCompactList ? (gridCols == 3 ? 1.5 : 2.0) : (gridCols == 3 ? 1.0 : 1.2),
          ),
          itemCount: ramos.length,
          itemBuilder: (context, index) => _buildCard(
            context,
            ramos[index],
            isSelectionMode,
            true,
            Key('grid_${ramos[index].id}'),
            index,
            isCompact: isCompactList,
            gridCols: gridCols,
          ),
        );
      }
      return ReorderableGridView.builder(
        padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: gridCols,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: isCompactList ? (gridCols == 3 ? 1.5 : 2.0) : (gridCols == 3 ? 1.0 : 1.2),
        ),
        itemCount: ramos.length,
        onReorder: (oldIndex, newIndex) {
          ref
              .read(ramoProvider(widget.semestre.id!).notifier)
              .reordenarRamos(oldIndex, newIndex, adjustNewIndex: false);
        },
        itemBuilder: (context, index) {
          final ramo = ramos[index];
          return _buildCard(
            context,
            ramo,
            isSelectionMode,
            true,
            Key('grid_${ramo.id}'),
            index,
            isCompact: isCompactList,
            gridCols: gridCols,
          );
        },
      );
    } else {
      final isCompact = isCompactList;
      if (!allowReorder) {
        return ListView.builder(
          padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
          itemCount: ramos.length,
          itemBuilder: (context, index) => Padding(
            key: Key('list_${ramos[index].id}'),
            padding: EdgeInsets.only(bottom: isCompact ? 8.0 : 12.0),
            child: _buildCard(
              context,
              ramos[index],
              isSelectionMode,
              false,
              null,
              index,
              isCompact: isCompact,
              gridCols: gridCols,
              showDragHandle: false,
            ),
          ),
        );
      }
      return ReorderableListView.builder(
        padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
        itemCount: ramos.length,
        proxyDecorator: (child, index, animation) {
          return Material(
            color: Colors.transparent,
            elevation: 6,
            shadowColor: Colors.black.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(context.visualTokens.cardRadius),
            child: child,
          );
        },
        onReorder: (oldIndex, newIndex) {
          ref
              .read(ramoProvider(widget.semestre.id!).notifier)
              .reordenarRamos(oldIndex, newIndex);
        },
        itemBuilder: (context, index) {
          final ramo = ramos[index];
          return Padding(
            key: Key('list_${ramo.id}'),
            padding: EdgeInsets.only(bottom: isCompact ? 8.0 : 12.0),
            child: _buildCard(
              context,
              ramo,
              isSelectionMode,
              false,
              null,
              index,
              isCompact: isCompact,
              gridCols: gridCols,
            ),
          );
        },
      );
    }
  }

  Widget _buildCard(
    BuildContext context,
    Ramo ramo,
    bool isSelectionMode,
    bool isGrid,
    Key? key,
    int index, {
    bool isCompact = false,
    int gridCols = 2,
    bool showDragHandle = true,
  }) {
    final isSelected = _selectedIds.contains(ramo.id);
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.visualTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasCustomColor = ramo.color != null;
    final Color? customColor = hasCustomColor ? Color(ramo.color!) : null;
    final colorStyle = tokens.subjectColorStyle;

    final bool showLeftStrip = customColor != null &&
        (colorStyle == 'mixto' || colorStyle == 'franja' || colorStyle == 'degradado' || colorStyle == 'neon');
    final bool showTopStrip = customColor != null && colorStyle == 'encabezado';
    final bool showTint = customColor != null && (colorStyle == 'mixto' || colorStyle == 'tinte');
    final bool showBorderColor = customColor != null && (colorStyle == 'borde' || colorStyle == 'neon');
    final bool showColorDot = customColor != null && (colorStyle == 'borde' || colorStyle == 'resplandor');

    final Color baseSurface = isDark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest;
    final double tintAlpha = colorStyle == 'tinte' ? (isDark ? 0.16 : 0.10) : (isDark ? 0.08 : 0.05);
    final Color unselectedColor = showTint
        ? Color.alphaBlend(customColor.withValues(alpha: tintAlpha), baseSurface)
        : baseSurface;

    Gradient? cardGradient;
    List<BoxShadow>? cardShadows;
    if (!isSelected && customColor != null) {
      switch (colorStyle) {
        case 'degradado':
          cardGradient = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            stops: const [0.0, 0.34, 0.76, 1.0],
            colors: [
              customColor.withValues(alpha: isDark ? 0.50 : 0.34),
              customColor.withValues(alpha: isDark ? 0.24 : 0.16),
              customColor.withValues(alpha: isDark ? 0.06 : 0.03),
              baseSurface,
            ],
          );
          break;
        case 'resplandor':
          cardGradient = RadialGradient(
            center: Alignment.centerLeft,
            radius: isGrid ? 1.35 : 1.75,
            stops: const [0.0, 0.52, 1.0],
            colors: [
              customColor.withValues(alpha: isDark ? 0.48 : 0.32),
              customColor.withValues(alpha: isDark ? 0.15 : 0.09),
              baseSurface,
            ],
          );
          break;
        case 'neon':
          cardGradient = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              customColor.withValues(alpha: isDark ? 0.22 : 0.13),
              baseSurface,
            ],
          );
          cardShadows = [
            BoxShadow(
              color: customColor.withValues(alpha: isDark ? 0.24 : 0.16),
              blurRadius: 14,
              offset: const Offset(0, 3),
            ),
          ];
          break;
        case 'encabezado':
          cardGradient = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: const [0.0, 0.45, 1.0],
            colors: [
              customColor.withValues(alpha: isDark ? 0.34 : 0.22),
              customColor.withValues(alpha: isDark ? 0.10 : 0.05),
              baseSurface,
            ],
          );
          break;
      }
    }

    final Color cardColor = isSelected
        ? tokens.accentContainer.withValues(alpha: 0.8)
        : unselectedColor;

    final BorderSide borderSide = isSelected
        ? BorderSide(color: tokens.accentColor, width: 2)
        : BorderSide(
            color: showBorderColor
                ? customColor.withValues(alpha: isDark ? 0.82 : 0.72)
                : (customColor != null && colorStyle != 'franja'
                    ? customColor.withValues(alpha: isDark ? 0.35 : 0.25)
                    : scheme.outlineVariant.withValues(alpha: isDark ? 0.5 : 0.6)),
            width: showBorderColor ? 1.7 : 1,
          );

    final double cardRadius = isGrid && isCompact
        ? (tokens.cardRadius - 4).clamp(10.0, 18.0)
        : tokens.cardRadius;
    final double stripWidth = (colorStyle == 'degradado' || colorStyle == 'neon')
        ? (isGrid ? 5.0 : 6.0)
        : (isGrid ? (gridCols == 3 ? 16 : 22) : 26);

    Widget content;
    if (isGrid) {
      content = Padding(
        padding: EdgeInsets.symmetric(horizontal: isCompact ? 8 : 12, vertical: isCompact ? 8 : 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showColorDot) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: customColor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    ramo.nombre,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: isCompact ? 13.5 : 15.5,
                      color: scheme.onSurface,
                      height: 1.2,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            if (!isCompact) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                ),
                child: Text(
                  'Aprob: ${ramo.notaAprobacion}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            if (isSelectionMode) ...[
              const SizedBox(height: 6),
              Icon(
                isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                size: 20,
                color: isSelected ? tokens.accentColor : scheme.onSurfaceVariant,
              ),
            ],
          ],
        ),
      );
    } else {
      content = ListTile(
        contentPadding: EdgeInsets.symmetric(
          horizontal: isCompact ? 14 : 18,
          vertical: isCompact ? 2 : 8,
        ),
        title: Row(
          children: [
            if (showColorDot) ...[
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: customColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                ramo.nombre,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: isCompact ? 15.5 : 17,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ],
        ),
        subtitle: isCompact
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Promedio: ${ramo.tipoPromedio} · Aprobación: ${ramo.notaAprobacion}',
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
        trailing: isSelectionMode
            ? Icon(
                isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                color: isSelected ? tokens.accentColor : scheme.onSurfaceVariant,
              )
            : (showDragHandle
                ? ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.all(4.0),
                      child: Icon(
                        Icons.drag_indicator_rounded,
                        size: 20,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.55),
                      ),
                    ),
                  )
                : null),
      );
    }

    return AnimatedContainer(
      key: key,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: cardGradient == null ? cardColor : null,
        gradient: cardGradient,
        borderRadius: BorderRadius.circular(cardRadius),
        border: Border.fromBorderSide(borderSide),
        boxShadow: cardShadows,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            if (isSelectionMode) {
              _toggleSelection(ramo.id!);
            } else {
              _openRamo(ramo);
            }
          },
          onLongPress: () {
            _toggleSelection(ramo.id!);
          },
          child: Column(
            mainAxisSize: isGrid ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showTopStrip)
                Container(
                  height: 5,
                  color: customColor,
                ),
              if (isGrid)
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (showLeftStrip)
                        Container(
                          width: stripWidth,
                          color: customColor,
                        ),
                      Expanded(child: content),
                    ],
                  ),
                )
              else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (showLeftStrip)
                        Container(
                          width: stripWidth,
                          color: customColor,
                        ),
                      Expanded(child: content),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

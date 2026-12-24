import 'dart:io';
import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../services/desktop_window_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/desktop_glass.dart';
import '../../theme/expressive_widgets.dart';
import '../../viewmodels/settings_provider.dart';

class AppearanceSettingsView extends ConsumerStatefulWidget {
  final bool embeddedInDesktop;

  const AppearanceSettingsView({
    super.key,
    this.embeddedInDesktop = false,
  });

  @override
  ConsumerState<AppearanceSettingsView> createState() =>
      _AppearanceSettingsViewState();
}

class _AppearanceSettingsViewState
    extends ConsumerState<AppearanceSettingsView> {
  static const _appIconChannel = MethodChannel('com.example.notas/app_icon');

  static const _appIconOptions = <({
    String id,
    String title,
    String subtitle,
    String assetPath
  })>[
    (
      id: 'classic',
      title: 'Clásico',
      subtitle: 'Cuaderno original',
      assetPath: 'assets/icon.jpg'
    ),
    (
      id: 'icon2',
      title: 'Minimalista (Nuevo)',
      subtitle: 'Diseño limpio',
      assetPath: 'assets/icon2.png'
    ),
    (
      id: 'icon3',
      title: 'Cristal A+',
      subtitle: 'Vidrio oscuro',
      assetPath: 'assets/icon_a17_cristal.png'
    ),
    (
      id: 'icon4',
      title: 'Cápsulas M3',
      subtitle: 'Expressive',
      assetPath: 'assets/icon_a17_capsulas.png'
    ),
    (
      id: 'icon5',
      title: 'Libreta Glass',
      subtitle: 'Cristal translúcido',
      assetPath: 'assets/icon_a17_libreta.png'
    ),
    (
      id: 'icon6',
      title: 'Material You',
      subtitle: 'Dúotono tonal',
      assetPath: 'assets/icon_a17_tonal.png'
    ),
  ];

  static String _iconTitleFor(String id) {
    for (final opt in _appIconOptions) {
      if (opt.id == id) return opt.title;
    }
    return 'Material You';
  }

  static const _presetAccents = <({int? value, String label, Color? swatch})>[
    (value: null, label: 'Mono', swatch: null),
    (value: 0xFF2563EB, label: 'Azul', swatch: Color(0xFF2563EB)),
    (value: 0xFF0D9488, label: 'Teal', swatch: Color(0xFF0D9488)),
    (value: 0xFF16A34A, label: 'Verde', swatch: Color(0xFF16A34A)),
    (value: 0xFFD97706, label: 'Ámbar', swatch: Color(0xFFD97706)),
    (value: 0xFFE11D48, label: 'Coral', swatch: Color(0xFFE11D48)),
    (value: 0xFF7C3AED, label: 'Violeta', swatch: Color(0xFF7C3AED)),
  ];

  @override
  void initState() {
    super.initState();
    _syncNativeIcon();
  }

  Future<void> _syncNativeIcon() async {
    if (!Platform.isAndroid) return;
    try {
      final nativeIcon =
          await _appIconChannel.invokeMethod<String>('getAppIcon');
      if (nativeIcon != null && mounted) {
        final current = ref.read(settingsProvider).appIcon;
        if (nativeIcon != current) {
          await ref.read(settingsProvider.notifier).setAppIcon(nativeIcon);
        }
      }
    } catch (_) {
      // Ignored in tests or non-Android hosts
    }
  }

  Future<void> _changeIcon(String aliasKey) async {
    AppHaptics.selection(context);
    final notifier = ref.read(settingsProvider.notifier);

    if (Platform.isWindows) {
      final ok = await DesktopWindowService.setAppIcon(
        aliasKey,
        force: true,
        updateShortcuts: true,
      );
      await notifier.setAppIcon(aliasKey);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? 'Ícono de ventana, barra de tareas y accesos directos actualizado a ${_iconTitleFor(aliasKey)}.'
                  : 'Ícono ${_iconTitleFor(aliasKey)} seleccionado.',
            ),
          ),
        );
      }
      return;
    }

    if (!Platform.isAndroid) {
      await notifier.setAppIcon(aliasKey);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ícono cambiado a ${_iconTitleFor(aliasKey)}.'),
          ),
        );
      }
      return;
    }

    try {
      await _appIconChannel.invokeMethod('setAppIcon', {'alias': aliasKey});
      await notifier.setAppIcon(aliasKey);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Icono cambiado a ${_iconTitleFor(aliasKey)} (puede tardar unos segundos en reflejarse en el launcher)',
            ),
          ),
        );
      }
    } on MissingPluginException {
      await notifier.setAppIcon(aliasKey);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cambiar el icono: $e')),
        );
      }
    }
  }

  Future<void> _applyTertiaryColor(
      SettingsState settings, int? colorValue) async {
    final notifier = ref.read(settingsProvider.notifier);
    if (colorValue != null && settings.useDynamicColor) {
      await notifier.setUseDynamicColor(false);
    }
    await notifier.setTertiaryColor(colorValue);
  }

  Future<void> _openColorWheel(SettingsState settings) async {
    final scheme = Theme.of(context).colorScheme;
    Color pickedColor = settings.tertiaryColor != null
        ? Color(settings.tertiaryColor!)
        : scheme.primary;

    final confirmed = await ColorPicker(
      color: pickedColor,
      onColorChanged: (Color color) => pickedColor = color,
      width: 40,
      height: 40,
      borderRadius: 12,
      wheelDiameter: 165,
      enableOpacity: false,
      showColorCode: true,
      colorCodeHasColor: true,
      pickersEnabled: const <ColorPickerType, bool>{
        ColorPickerType.both: false,
        ColorPickerType.primary: false,
        ColorPickerType.accent: false,
        ColorPickerType.bw: false,
        ColorPickerType.custom: false,
        ColorPickerType.wheel: true,
      },
    ).showPickerDialog(
      context,
      title: Text('Color destacado',
          style: Theme.of(context).textTheme.titleLarge),
    );

    if (!confirmed || !mounted) return;
    await _applyTertiaryColor(settings, pickedColor.toARGB32());
  }

  String _frostedDescription(String intensity) {
    switch (intensity) {
      case 'solido':
        return 'Superficies opacas y menor consumo';
      case 'sutil':
        return 'Desenfoque suave y legible';
      case 'intenso':
      default:
        return 'Vidrio esmerilado profundo';
    }
  }

  String _radiusDescription(String style) {
    switch (style) {
      case 'compacto':
        return 'Bordes definidos (12 px)';
      case 'equilibrado':
        return 'Curvatura media (17 px)';
      case 'expresivo':
      default:
        return 'Bordes redondeados (22 px)';
    }
  }

  String _navStyleDescription(String style) {
    switch (style) {
      case 'm3_expressive':
        return 'Cápsula compacta centrada (Google M3)';
      case 'one_ui':
        return 'Cápsula elevada de alto contraste (One UI 7)';
      case 'ios_glass':
        return 'Barra cristal compacta con indicador luminoso';
      case 'dock':
        return 'Barra inferior clásica de borde a borde';
      case 'floating_fab':
      default:
        return 'Barra flotante acoplada con botón + lateral';
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.visualTokens;
    final isDesktop =
        widget.embeddedInDesktop || DesktopLayout.isDesktopShell(context);

    final topInset = widget.embeddedInDesktop
        ? 8.0
        : MediaQuery.paddingOf(context).top + kToolbarHeight + 8;
    final bottomInset =
        widget.embeddedInDesktop ? 24.0 : MediaQuery.viewPaddingOf(context).bottom + 32;

    final listContent = ListView(
      padding: EdgeInsets.fromLTRB(0, topInset, 0, bottomInset),
      children: [
        const ExpressiveSectionHeader(title: 'Tema y Color'),
        ExpressiveGroupedSection(
          children: [
            SwitchListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              secondary: TonalIconBadge(
                icon: settings.isDarkMode
                    ? Icons.dark_mode_rounded
                    : Icons.light_mode_rounded,
                color: tokens.accentColor,
              ),
              title: const Text('Modo Oscuro',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Paleta oscura para estudiar con menos brillo'),
              value: settings.isDarkMode,
              onChanged: (_) => notifier.toggleDarkMode(),
            ),
            if (!isDesktop)
              SwitchListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                secondary: TonalIconBadge(
                  icon: Icons.wallpaper_rounded,
                  color: tokens.accentColor,
                ),
                title: const Text('Colores del sistema (Material You)',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle:
                    const Text('Usa la paleta de tu fondo de pantalla en Android'),
                value: settings.useDynamicColor,
                onChanged: (bool value) => notifier.setUseDynamicColor(value),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      TonalIconBadge(
                          icon: Icons.contrast_rounded,
                          color: tokens.accentColor),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Estilo de Superficie',
                                style: TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 16)),
                            Text(
                              settings.surfaceStyle == 'oled'
                                  ? 'Negro puro (#000000) en modo oscuro'
                                  : 'Superficies tonales equilibradas',
                              style: TextStyle(
                                  fontSize: 13, color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment<String>(
                            value: 'tonal', label: Text('Tonal')),
                        ButtonSegment<String>(
                            value: 'oled', label: Text('OLED puro')),
                      ],
                      selected: {settings.surfaceStyle},
                      onSelectionChanged: (sel) {
                        AppHaptics.selection(context);
                        notifier.setSurfaceStyle(sel.first);
                      },
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      TonalIconBadge(
                        icon: Icons.color_lens_rounded,
                        color: settings.tertiaryColor != null
                            ? Color(settings.tertiaryColor!)
                            : tokens.accentColor,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Color Destacado (Terciario)',
                                style: TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 16)),
                            Text(
                              'Resalta botones, pestañas activas e indicadores',
                              style: TextStyle(
                                  fontSize: 13, color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      if (settings.tertiaryColor != null)
                        IconButton(
                          icon: const Icon(Icons.clear_rounded),
                          tooltip: 'Restablecer',
                          onPressed: () {
                            AppHaptics.selection(context);
                            notifier.setTertiaryColor(null);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ..._presetAccents.map((preset) {
                        final isSelected = !settings.useDynamicColor &&
                            settings.tertiaryColor == preset.value;
                        final displayColor = preset.swatch ??
                            (scheme.brightness == Brightness.dark
                                ? const Color(0xFFF3F4F6)
                                : const Color(0xFF0E0F13));
                        return Tooltip(
                          message: preset.label,
                          child: InkWell(
                            borderRadius:
                                BorderRadius.circular(AppTheme.radiusFull),
                            onTap: () {
                              AppHaptics.selection(context);
                              _applyTertiaryColor(settings, preset.value);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: displayColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected
                                      ? scheme.onSurface
                                      : scheme.outlineVariant
                                          .withValues(alpha: 0.5),
                                  width: isSelected ? 2.6 : 1,
                                ),
                              ),
                              child: isSelected
                                  ? Icon(
                                      preset.value == null
                                          ? Icons.auto_awesome_rounded
                                          : Icons.check_rounded,
                                      size: 17,
                                      color:
                                          ThemeData.estimateBrightnessForColor(
                                                      displayColor) ==
                                                  Brightness.dark
                                              ? Colors.white
                                              : const Color(0xFF0E0F12),
                                    )
                                  : preset.value == null
                                      ? Icon(
                                          Icons.block_rounded,
                                          size: 15,
                                          color: ThemeData
                                                      .estimateBrightnessForColor(
                                                          displayColor) ==
                                                  Brightness.dark
                                              ? Colors.white
                                              : const Color(0xFF0E0F12),
                                        )
                                      : null,
                            ),
                          ),
                        );
                      }),
                      ActionChip(
                        avatar: const Icon(Icons.colorize_rounded, size: 17),
                        label: const Text('Personalizado'),
                        onPressed: () => _openColorWheel(settings),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),

        const ExpressiveSectionHeader(title: 'Vista de Ramos'),
        ExpressiveGroupedSection(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Modo de Vista',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      segments: const [
                        ButtonSegment<String>(
                          value: 'lista',
                          icon: Icon(Icons.view_agenda_rounded),
                          label: Text('Lista'),
                        ),
                        ButtonSegment<String>(
                          value: 'cuadricula',
                          icon: Icon(Icons.grid_view_rounded),
                          label: Text('Cuadrícula'),
                        ),
                      ],
                      selected: {settings.subjectViewMode},
                      onSelectionChanged: (Set<String> newSelection) {
                        AppHaptics.selection(context);
                        notifier.setSubjectViewMode(newSelection.first);
                      },
                    ),
                  ),
                ],
              ),
            ),
            SwitchListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              secondary: TonalIconBadge(
                  icon: Icons.density_small_rounded, color: tokens.accentColor),
              title: const Text('Modo Compacto',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Muestra más ramos en pantalla'),
              value: settings.isCompactList,
              onChanged: (bool value) => notifier.setIsCompactList(value),
            ),
            if (isDesktop)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: _buildRadiusPicker(context, settings, notifier, tokens, scheme),
              ),
            if (!isDesktop) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Estilo de Color en Ramos',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 16)),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final opt in const [
                          (id: 'mixto', label: 'Mixto'),
                          (id: 'franja', label: 'Franja'),
                          (id: 'tinte', label: 'Tinte'),
                          (id: 'borde', label: 'Borde'),
                          (id: 'degradado', label: 'Degradado Izq ➔ Der'),
                          (id: 'resplandor', label: 'Resplandor'),
                          (id: 'neon', label: 'Neón / Doble'),
                          (id: 'encabezado', label: 'Banda Superior'),
                        ])
                          ChoiceChip(
                            label: Text(opt.label),
                            selected: settings.subjectColorStyle == opt.id,
                            onSelected: (_) {
                              AppHaptics.selection(context);
                              notifier.setSubjectColorStyle(opt.id);
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (settings.subjectViewMode == 'cuadricula') ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Columnas en Cuadrícula',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 16)),
                          SegmentedButton<int>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment<int>(value: 2, label: Text('2')),
                              ButtonSegment<int>(value: 3, label: Text('3')),
                            ],
                            selected: {settings.gridCrossAxisCount},
                            onSelectionChanged: (Set<int> newSelection) {
                              AppHaptics.selection(context);
                              notifier.setGridCrossAxisCount(newSelection.first);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    _buildSubjectPreview(settings, tokens, scheme),
                  ],
                ),
              ),
            ],
          ],
        ),

        ExpressiveSectionHeader(
          title: isDesktop ? 'Ícono de la App (Windows)' : 'Icono de la App',
        ),
        ExpressiveGroupedSection(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isDesktop
                        ? 'Cambia al instante el ícono de la ventana y barra de tareas en Windows'
                        : 'Elige el ícono para el launcher de Android y la vista Acerca de',
                    style:
                        TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 14),
                  for (int i = 0; i < _appIconOptions.length; i += (isDesktop ? 3 : 2)) ...[
                    if (i > 0) const SizedBox(height: 12),
                    Row(
                      children: [
                        for (int j = 0; j < (isDesktop ? 3 : 2); j++)
                          if (i + j < _appIconOptions.length) ...[
                            if (j > 0) const SizedBox(width: 12),
                            Expanded(
                              child: Builder(
                                builder: (context) {
                                  final opt = _appIconOptions[i + j];
                                  final isDefaultMaterialYou = opt.id == 'icon6' &&
                                      !_appIconOptions.any(
                                        (o) =>
                                            o.id != 'icon6' &&
                                            o.id == settings.appIcon,
                                      );
                                  return _buildIconOptionCard(
                                    context: context,
                                    tokens: tokens,
                                    scheme: scheme,
                                    title: opt.title,
                                    subtitle: opt.subtitle,
                                    assetPath: opt.assetPath,
                                    isSelected: settings.appIcon == opt.id ||
                                        isDefaultMaterialYou,
                                    onTap: () => _changeIcon(opt.id),
                                  );
                                },
                              ),
                            ),
                          ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),

        if (!isDesktop) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Material(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(tokens.cardRadius),
              clipBehavior: Clip.antiAlias,
              child: Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  leading: TonalIconBadge(
                    icon: Icons.tune_rounded,
                    color: tokens.accentColor,
                  ),
                  title: const Text(
                    'Personalización avanzada',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    'Barra inferior, desenfoque, bordes y vibración',
                    style: TextStyle(
                        fontSize: 12.5, color: scheme.onSurfaceVariant),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: _buildNavPreview(context, settings, tokens, scheme),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Barra de Navegación',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 15)),
                          const SizedBox(height: 2),
                          Text(
                            _navStyleDescription(settings.bottomNavStyle),
                            style: TextStyle(
                                fontSize: 12.5, color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final opt in const [
                                (id: 'm3_expressive', label: 'Google M3'),
                                (id: 'one_ui', label: 'One UI 7'),
                                (id: 'ios_glass', label: 'Cristal'),
                                (id: 'floating_fab', label: 'Flotante + FAB'),
                                (id: 'dock', label: 'Dock clásico'),
                              ])
                                ChoiceChip(
                                  label: Text(opt.label),
                                  selected: settings.bottomNavStyle == opt.id,
                                  onSelected: (_) {
                                    AppHaptics.selection(context);
                                    notifier.setBottomNavStyle(opt.id);
                                  },
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Etiquetas en la Barra',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 15)),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<String>(
                              showSelectedIcon: false,
                              segments: const [
                                ButtonSegment<String>(
                                    value: 'always', label: Text('Siempre')),
                                ButtonSegment<String>(
                                    value: 'selected', label: Text('Activa')),
                                ButtonSegment<String>(
                                    value: 'icon_only', label: Text('Íconos')),
                              ],
                              selected: {settings.navLabelMode},
                              onSelectionChanged: (sel) {
                                AppHaptics.selection(context);
                                notifier.setNavLabelMode(sel.first);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Selector de Semestre',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 15)),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<String>(
                              showSelectedIcon: false,
                              segments: const [
                                ButtonSegment<String>(
                                    value: 'header', label: Text('Cabecera')),
                                ButtonSegment<String>(
                                    value: 'chips', label: Text('Chips')),
                              ],
                              selected: {settings.semesterSelectorStyle},
                              onSelectionChanged: (sel) {
                                AppHaptics.selection(context);
                                notifier.setSemesterSelectorStyle(sel.first);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    SwitchListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                      title: const Text('Deslizar entre secciones',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      value: settings.enableHorizontalSwipe,
                      onChanged: (bool value) =>
                          notifier.setEnableHorizontalSwipe(value),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Intensidad de desenfoque',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 15)),
                          const SizedBox(height: 2),
                          Text(
                            _frostedDescription(settings.frostedGlassIntensity),
                            style: TextStyle(
                                fontSize: 12.5, color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<String>(
                              showSelectedIcon: false,
                              segments: const [
                                ButtonSegment<String>(
                                    value: 'solido', label: Text('Sólido')),
                                ButtonSegment<String>(
                                    value: 'sutil', label: Text('Sutil')),
                                ButtonSegment<String>(
                                    value: 'intenso', label: Text('Intenso')),
                              ],
                              selected: {settings.frostedGlassIntensity},
                              onSelectionChanged: (sel) {
                                AppHaptics.selection(context);
                                notifier.setFrostedGlassIntensity(sel.first);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: _buildRadiusPicker(
                          context, settings, notifier, tokens, scheme),
                    ),
                    SwitchListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                      title: const Text('Vibración háptica',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      value: settings.hapticsEnabled,
                      onChanged: (bool value) =>
                          notifier.setHapticsEnabled(value),
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );

    if (widget.embeddedInDesktop) {
      return listContent;
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: scheme.surface,
      appBar: const FrostedAppBar(title: Text('Apariencia')),
      body: listContent,
    );
  }

  Widget _buildRadiusPicker(
    BuildContext context,
    SettingsState settings,
    SettingsNotifier notifier,
    NotasVisualTokens tokens,
    ColorScheme scheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Radio de Tarjetas',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
        const SizedBox(height: 2),
        Text(
          _radiusDescription(settings.cardRadiusStyle),
          style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment<String>(value: 'compacto', label: Text('Compacto')),
              ButtonSegment<String>(value: 'equilibrado', label: Text('Medio')),
              ButtonSegment<String>(value: 'expresivo', label: Text('Expresivo')),
            ],
            selected: {settings.cardRadiusStyle},
            onSelectionChanged: (sel) {
              AppHaptics.selection(context);
              notifier.setCardRadiusStyle(sel.first);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildIconOptionCard({
    required BuildContext context,
    required NotasVisualTokens tokens,
    required ColorScheme scheme,
    required String title,
    required String subtitle,
    required String assetPath,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isDark = scheme.brightness == Brightness.dark;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: isSelected
            ? tokens.accentContainer.withValues(alpha: isDark ? 0.45 : 0.65)
            : scheme.surfaceContainerHigh.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        border: Border.all(
          color: isSelected
              ? tokens.accentColor
              : scheme.outlineVariant.withValues(alpha: 0.3),
          width: isSelected ? 1.8 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(tokens.cardRadius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: Image.asset(
                        assetPath,
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                      ),
                    ),
                    if (isSelected)
                      Positioned(
                        right: -4,
                        bottom: -4,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: tokens.accentColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: scheme.surface, width: 2),
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            size: 12,
                            color: tokens.onAccentColor,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavPreview(
    BuildContext context,
    SettingsState settings,
    NotasVisualTokens tokens,
    ColorScheme scheme,
  ) {
    final style = settings.bottomNavStyle;
    final isDock = style == 'dock';
    final isDark = scheme.brightness == Brightness.dark;
    final items = const [
      (Icons.school_rounded, 'Ramos'),
      (Icons.calendar_today_rounded, 'Horario'),
      (Icons.event_note_rounded, 'Agenda'),
      (Icons.cloud_download_rounded, 'Aula'),
    ];

    return Container(
      height: 68,
      padding: EdgeInsets.fromLTRB(isDock ? 0 : 12, 8, isDock ? 0 : 12, isDock ? 0 : 8),
      decoration: BoxDecoration(
        color: isDark
            ? scheme.surface
            : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(tokens.cardRadius),
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: isDock
                ? BorderRadius.vertical(
                    bottom: Radius.circular(tokens.cardRadius),
                  )
                : BorderRadius.circular(AppTheme.radiusFull),
          ),
          child: Row(
            children: List.generate(items.length, (i) {
              final active = i == 0;
              final showText = settings.navLabelMode == 'always' ||
                  (settings.navLabelMode == 'selected' && active);
              final fg = active
                  ? (style == 'one_ui'
                      ? tokens.onAccentColor
                      : tokens.accentColor)
                  : scheme.onSurfaceVariant;
              return Expanded(
                child: Container(
                  height: 36,
                  alignment: Alignment.center,
                  decoration: active
                      ? BoxDecoration(
                          color: style == 'one_ui'
                              ? tokens.accentColor
                              : tokens.accentContainer,
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusFull),
                        )
                      : null,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(items[i].$1, size: showText ? 14 : 17, color: fg),
                      if (showText)
                        Text(
                          items[i].$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 8.5,
                            height: 1.05,
                            fontWeight:
                                active ? FontWeight.w800 : FontWeight.w600,
                            color: fg,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildSubjectPreview(
    SettingsState settings,
    NotasVisualTokens tokens,
    ColorScheme scheme,
  ) {
    final isDark = scheme.brightness == Brightness.dark;
    final accentColors = [Colors.blueGrey, Colors.teal, Colors.indigo];

    Widget buildSampleCard(int index) {
      final accent = accentColors[index % accentColors.length];
      final style = settings.subjectColorStyle;
      final hasLeftStrip = style == 'mixto' ||
          style == 'franja' ||
          style == 'degradado' ||
          style == 'neon';
      final hasTopStrip = style == 'encabezado';
      final hasTint = style == 'mixto' || style == 'tinte';
      final hasStrongBorder = style == 'borde' || style == 'neon';
      final baseCard =
          isDark ? scheme.surfaceContainer : scheme.surfaceContainerLowest;
      final bg = hasTint
          ? Color.alphaBlend(
              accent.withValues(alpha: isDark ? 0.14 : 0.08), baseCard)
          : baseCard;

      return Container(
        margin: EdgeInsets.symmetric(
            horizontal: settings.subjectViewMode == 'cuadricula' ? 4 : 0,
            vertical: 3),
        height: settings.isCompactList ? 42 : 58,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(tokens.cardRadius),
          border: Border.all(
            color: hasStrongBorder
                ? accent.withValues(alpha: 0.78)
                : scheme.outlineVariant.withValues(alpha: 0.32),
            width: hasStrongBorder ? 1.6 : 1.0,
          ),
        ),
        child: Column(
          children: [
            if (hasTopStrip) Container(height: 4, color: accent),
            Expanded(
              child: Row(
                children: [
                  if (hasLeftStrip)
                    Container(
                      width: (style == 'degradado' || style == 'neon') ? 5 : 8,
                      color: accent,
                    ),
                  Expanded(
                    child: Center(
                      child: Text(
                        'Ramo ${index + 1}',
                        style: const TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (settings.subjectViewMode == 'lista') {
      return Column(children: [buildSampleCard(0), buildSampleCard(1)]);
    }

    return Row(
      children: List.generate(
        settings.gridCrossAxisCount,
        (index) => Expanded(child: buildSampleCard(index)),
      ),
    );
  }
}

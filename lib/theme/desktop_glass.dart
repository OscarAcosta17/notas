import 'dart:io';

import 'package:flutter/material.dart';
import 'app_theme.dart';

/// Platform and breakpoint helper for switching cleanly between mobile UI
/// and the Limusic-inspired desktop glass shell.
class DesktopLayout {
  static const double breakpoint = 900.0;

  @visibleForTesting
  static bool? forceDesktopShellForTest;

  static bool isDesktopPlatform() =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  static bool isDesktopShell(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (forceDesktopShellForTest != null) {
      return forceDesktopShellForTest! && width >= breakpoint;
    }
    return isDesktopPlatform() && width >= breakpoint;
  }
}

/// Cohesive Limusic-inspired glass palette for Windows/desktop surfaces.
@immutable
class DesktopGlassPalette {
  final bool isDark;
  final Color windowBg;
  final Color topBarBg;
  final Color sidebarBg;
  final Color stageBg;
  final Color panelBg;
  final Color panelHoverBg;
  final Color rowSelectedBg;
  final Color glassBorder;
  final Color glassHighlight;
  final Color bottomBarBg;
  final Color accent;
  final Color onAccent;
  final Color accentSoft;
  final Color textPrimary;
  final Color textSecondary;

  const DesktopGlassPalette({
    required this.isDark,
    required this.windowBg,
    required this.topBarBg,
    required this.sidebarBg,
    required this.stageBg,
    required this.panelBg,
    required this.panelHoverBg,
    required this.rowSelectedBg,
    required this.glassBorder,
    required this.glassHighlight,
    required this.bottomBarBg,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.textPrimary,
    required this.textSecondary,
  });

  factory DesktopGlassPalette.of(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = context.visualTokens;
    final isDark = theme.brightness == Brightness.dark;
    final isOled = tokens.surfaceStyle == 'oled';
    final resolvedAccent = tokens.accentColor;

    if (isDark) {
      final accentTint =
          (resolvedAccent == const Color(0xFFF5F6FA)) ? const Color(0xFF7C9CFF) : resolvedAccent;
      return DesktopGlassPalette(
        isDark: true,
        windowBg: isOled ? const Color(0xFF000000) : const Color(0xFF090E16),
        topBarBg: isOled ? const Color(0xFF05070B) : const Color(0xFF0A0F18),
        sidebarBg: (isOled ? const Color(0xFF07090F) : const Color(0xFF0C131E))
            .withValues(alpha: 0.92),
        stageBg: isOled ? const Color(0xFF030408) : const Color(0xFF0B111B),
        panelBg: (isOled ? const Color(0xFF0D111A) : const Color(0xFF121A27))
            .withValues(alpha: 0.82),
        panelHoverBg: const Color(0xFF1A2538).withValues(alpha: 0.92),
        rowSelectedBg: accentTint.withValues(alpha: 0.16),
        glassBorder: Colors.white.withValues(alpha: 0.09),
        glassHighlight: Colors.white.withValues(alpha: 0.14),
        bottomBarBg: isOled ? const Color(0xFF04060A) : const Color(0xFF080C14),
        accent: accentTint,
        onAccent: ThemeData.estimateBrightnessForColor(accentTint) == Brightness.dark
            ? Colors.white
            : const Color(0xFF0A0F18),
        accentSoft: accentTint.withValues(alpha: 0.20),
        textPrimary: const Color(0xFFF1F5FA),
        textSecondary: const Color(0xFF94A3B8),
      );
    }

    final accentTint =
        (resolvedAccent == const Color(0xFF0E0F13)) ? const Color(0xFF2563EB) : resolvedAccent;
    return DesktopGlassPalette(
      isDark: false,
      windowBg: const Color(0xFFEDF2F8),
      topBarBg: const Color(0xFFEBF0F7),
      sidebarBg: const Color(0xFFF4F7FC).withValues(alpha: 0.94),
      stageBg: const Color(0xFFF7F9FD),
      panelBg: Colors.white.withValues(alpha: 0.88),
      panelHoverBg: const Color(0xFFEBF0F9),
      rowSelectedBg: accentTint.withValues(alpha: 0.12),
      glassBorder: const Color(0xFF0F172A).withValues(alpha: 0.09),
      glassHighlight: Colors.white.withValues(alpha: 0.80),
      bottomBarBg: const Color(0xFFE8EEF7),
      accent: accentTint,
      onAccent: ThemeData.estimateBrightnessForColor(accentTint) == Brightness.dark
          ? Colors.white
          : const Color(0xFF0F172A),
      accentSoft: accentTint.withValues(alpha: 0.14),
      textPrimary: scheme.onSurface,
      textSecondary: const Color(0xFF475569),
    );
  }
}

/// High-FPS translucent glass container without expensive per-row BackdropFilter passes.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Color? color;
  final Color? borderColor;
  final List<BoxShadow>? boxShadow;

  const GlassPanel({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = 16,
    this.color,
    this.borderColor,
    this.boxShadow,
  });

  @override
  Widget build(BuildContext context) {
    final glass = DesktopGlassPalette.of(context);
    final baseColor = color ?? glass.panelBg;
    final resolvedBorder = borderColor ?? glass.glassBorder;

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              Colors.white.withValues(alpha: glass.isDark ? 0.045 : 0.35),
              baseColor,
            ),
            baseColor,
          ],
        ),
        border: Border.all(color: resolvedBorder, width: 1),
        boxShadow: boxShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: padding != null ? Padding(padding: padding!, child: child) : child,
    );
  }
}

/// Limusic-inspired atmospheric hero header tinted by the active semester or subject.
class AtmosphericHeroBanner extends StatelessWidget {
  final Color tintColor;
  final String eyebrow;
  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget? leading;
  final List<Widget> actions;
  final Widget? trailing;

  const AtmosphericHeroBanner({
    super.key,
    required this.tintColor,
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.icon = Icons.school_rounded,
    this.leading,
    this.actions = const [],
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final glass = DesktopGlassPalette.of(context);
    final effectiveTint = tintColor;

    return RepaintBoundary(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(28, 26, 28, 22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: const [0.0, 0.52, 1.0],
            colors: [
              effectiveTint.withValues(alpha: glass.isDark ? 0.30 : 0.18),
              effectiveTint.withValues(alpha: glass.isDark ? 0.10 : 0.06),
              glass.panelBg,
            ],
          ),
          border: Border.all(
            color: Color.alphaBlend(
              effectiveTint.withValues(alpha: glass.isDark ? 0.28 : 0.20),
              glass.glassBorder,
            ),
            width: 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            leading ??
                Container(
                  width: 78,
                  height: 78,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        effectiveTint.withValues(alpha: glass.isDark ? 0.85 : 0.90),
                        Color.lerp(effectiveTint, glass.windowBg, 0.35)!,
                      ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.22),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: effectiveTint.withValues(alpha: glass.isDark ? 0.32 : 0.22),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Icon(
                    icon,
                    size: 36,
                    color: ThemeData.estimateBrightnessForColor(effectiveTint) ==
                            Brightness.dark
                        ? Colors.white
                        : const Color(0xFF0A0F18),
                  ),
                ),
            const SizedBox(width: 22),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    eyebrow.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      color: glass.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      color: glass.textPrimary,
                      height: 1.12,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: glass.textSecondary,
                      ),
                    ),
                  ],
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: actions,
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 20),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Interactive desktop sidebar navigation row with subtle hover and active bar.
class GlassSidebarTile extends StatefulWidget {
  final IconData? icon;
  final Widget? leading;
  final String label;
  final String? subtitle;
  final bool selected;
  final Color? accentColor;
  final VoidCallback onTap;
  final Widget? trailing;
  final double height;

  const GlassSidebarTile({
    super.key,
    this.icon,
    this.leading,
    required this.label,
    this.subtitle,
    required this.selected,
    this.accentColor,
    required this.onTap,
    this.trailing,
    this.height = 38,
  });

  @override
  State<GlassSidebarTile> createState() => _GlassSidebarTileState();
}

class _GlassSidebarTileState extends State<GlassSidebarTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final glass = DesktopGlassPalette.of(context);
    final activeAccent = widget.accentColor ?? glass.accent;

    final Color bgColor;
    if (widget.selected) {
      bgColor = activeAccent.withValues(alpha: glass.isDark ? 0.16 : 0.12);
    } else if (_hovered) {
      bgColor = glass.isDark
          ? Colors.white.withValues(alpha: 0.06)
          : Colors.black.withValues(alpha: 0.045);
    } else {
      bgColor = Colors.transparent;
    }

    final fgColor = widget.selected
        ? (glass.isDark ? Colors.white : activeAccent)
        : (_hovered ? glass.textPrimary : glass.textSecondary);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          constraints: BoxConstraints(minHeight: widget.height),
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
            border: widget.selected
                ? Border.all(
                    color: activeAccent.withValues(alpha: glass.isDark ? 0.28 : 0.20),
                  )
                : null,
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 3,
                height: widget.selected ? 18 : 0,
                margin: EdgeInsets.only(right: widget.selected ? 8 : 0),
                decoration: BoxDecoration(
                  color: activeAccent,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              if (widget.leading != null) ...[
                widget.leading!,
                const SizedBox(width: 10),
              ] else if (widget.icon != null) ...[
                Icon(widget.icon, size: 18, color: fgColor),
                const SizedBox(width: 11),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            widget.selected ? FontWeight.w700 : FontWeight.w500,
                        color: fgColor,
                      ),
                    ),
                    if (widget.subtitle != null &&
                        widget.subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Text(
                        widget.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: glass.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.trailing != null) widget.trailing!,
            ],
          ),
        ),
      ),
    );
  }
}

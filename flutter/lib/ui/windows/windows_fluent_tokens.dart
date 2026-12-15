// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../windows_appearance.dart';

/// Windows 11 Fluent Design 2 color & geometry tokens.
///
/// Zero-Blur Fast Surface discipline:
/// - Zero `BackdropFilter` and zero per-frame `ImageFilter.blur`.
/// - Crisp solid/subtle layered elevation fills with 1px hairline strokes so
///   Flutter Windows (ANGLE/Direct3D) sustains locked 60/120/144fps scrolling
///   and 4K hardware playback.
@immutable
class WinFluentTokens {
  final bool dark;
  final Color shellCanvas;
  final Color stageCanvas;
  final Color cardSurface;
  final Color cardHover;
  final Color elevatedSurface;
  final Color controlFill;
  final Color controlHover;
  final Color strokeSubtle;
  final Color strokeStrong;
  final Color accent;
  final Color accentMuted;
  final Color accentForeground;
  final Color ctaFill;
  final Color ctaForeground;
  final Color inkPrimary;
  final Color inkSecondary;
  final Color inkTertiary;
  final Color success;
  final Color warning;
  final Color danger;

  const WinFluentTokens({
    required this.dark,
    required this.shellCanvas,
    required this.stageCanvas,
    required this.cardSurface,
    required this.cardHover,
    required this.elevatedSurface,
    required this.controlFill,
    required this.controlHover,
    required this.strokeSubtle,
    required this.strokeStrong,
    required this.accent,
    required this.accentMuted,
    required this.accentForeground,
    required this.ctaFill,
    required this.ctaForeground,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.success,
    required this.warning,
    required this.danger,
  });

  static const double radiusControl = 10.0;
  static const double radiusCard = 14.0;
  static const double radiusPoster = 12.0;
  static const double radiusPanel = 16.0;
  static const double radiusStage = 16.0;

  static const Duration fastMotion = Duration(milliseconds: 120);
  static const Duration standardMotion = Duration(milliseconds: 180);
  static const Curve crispCurve = Curves.easeOutCubic;

  /// Warm Obsidian Cinema Gallery palette — atmospheric, velvety dark charcoal
  /// with brushed champagne-gold accents and luminous warm ivory primary CTAs.
  static const WinFluentTokens darkTokens = WinFluentTokens(
    dark: true,
    shellCanvas: Color(0xFF0E0D0C),
    stageCanvas: Color(0xFF11100F),
    cardSurface: Color(0xFF181614),
    cardHover: Color(0xFF221F1C),
    elevatedSurface: Color(0xFF1E1B18),
    controlFill: Color(0xFF1D1A17),
    controlHover: Color(0xFF292521),
    strokeSubtle: Color(0x0EFFF7EB),
    strokeStrong: Color(0x1EFFF7EB),
    accent: Color(0xFFE2BD82),
    accentMuted: Color(0x22E2BD82),
    accentForeground: Color(0xFF161310),
    ctaFill: Color(0xFFF5F0E8),
    ctaForeground: Color(0xFF141210),
    inkPrimary: Color(0xFFF5F1EB),
    inkSecondary: Color(0xFFA89F94),
    inkTertiary: Color(0xFF746D64),
    success: Color(0xFF52C896),
    warning: Color(0xFFE5AD5B),
    danger: Color(0xFFE06C65),
  );

  /// Warm Alabaster Paper Gallery palette — editorial cream surfaces with
  /// antique bronze-gold highlights and espresso ink.
  static const WinFluentTokens lightTokens = WinFluentTokens(
    dark: false,
    shellCanvas: Color(0xFFF3EFE8),
    stageCanvas: Color(0xFFF8F5F0),
    cardSurface: Color(0xFFFDFBF8),
    cardHover: Color(0xFFF2ECE3),
    elevatedSurface: Color(0xFFFFFFFF),
    controlFill: Color(0xFFECE6DD),
    controlHover: Color(0xFFE2DACF),
    strokeSubtle: Color(0x121F1914),
    strokeStrong: Color(0x221F1914),
    accent: Color(0xFF9A6B2F),
    accentMuted: Color(0x1A9A6B2F),
    accentForeground: Color(0xFFFFFFFF),
    ctaFill: Color(0xFF1E1A17),
    ctaForeground: Color(0xFFFAF6F0),
    inkPrimary: Color(0xFF1E1A17),
    inkSecondary: Color(0xFF635A50),
    inkTertiary: Color(0xFF8F8579),
    success: Color(0xFF21875E),
    warning: Color(0xFFB8761A),
    danger: Color(0xFFC4453E),
  );

  static WinFluentTokens of(BuildContext context) {
    final isDark = winDark(context);
    return isDark ? darkTokens : lightTokens;
  }

  static double stagePadding(double width) {
    if (width >= 1440) return 28.0;
    if (width >= 1040) return 22.0;
    return 16.0;
  }
}

/// Crisp Fluent 2 elevated surface container with zero `BackdropFilter`.
class WinFluentSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool elevated;
  final Color? color;
  final Color? borderColor;

  const WinFluentSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = WinFluentTokens.radiusPanel,
    this.elevated = false,
    this.color,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final t = WinFluentTokens.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? (elevated ? t.elevatedSurface : t.cardSurface),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? t.strokeSubtle, width: 1),
        boxShadow: elevated
            ? <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: t.dark ? 0.34 : 0.08),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

/// WinUI 3 Fluent action button (primary accent, subtle control fill, or ghost).
class WinFluentButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary;
  final bool cinemaCta;
  final bool cinemaCtaOnDark;
  final bool selected;
  final bool compact;
  final bool danger;

  const WinFluentButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.icon,
    this.primary = false,
    this.cinemaCta = false,
    this.cinemaCtaOnDark = false,
    this.selected = false,
    this.compact = false,
    this.danger = false,
  });

  @override
  State<WinFluentButton> createState() => _WinFluentButtonState();
}

class _WinFluentButtonState extends State<WinFluentButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final t = WinFluentTokens.of(context);
    final enabled = widget.onPressed != null;

    Color bg;
    Color fg;
    Color border;

    if (!enabled) {
      bg = t.controlFill.withValues(alpha: 0.55);
      fg = t.inkTertiary;
      border = Colors.transparent;
    } else if (widget.cinemaCta) {
      final fill =
          widget.cinemaCtaOnDark ? const Color(0xFFF5F0E8) : t.ctaFill;
      final hoverFill =
          widget.cinemaCtaOnDark ? const Color(0xFFFFFFFF) : (t.dark ? const Color(0xFFFFFFFF) : const Color(0xFF2D2722));
      bg = _pressed
          ? fill.withValues(alpha: 0.86)
          : (_hovered ? hoverFill : fill);
      fg = widget.cinemaCtaOnDark ? const Color(0xFF141210) : t.ctaForeground;
      border = Colors.transparent;
    } else if (widget.primary) {
      bg = _pressed
          ? t.accent.withValues(alpha: 0.82)
          : (_hovered ? t.accent.withValues(alpha: 0.92) : t.accent);
      fg = t.accentForeground;
      border = Colors.transparent;
    } else if (widget.danger) {
      bg = _pressed
          ? t.danger.withValues(alpha: 0.26)
          : (_hovered
              ? t.danger.withValues(alpha: 0.18)
              : t.danger.withValues(alpha: 0.11));
      fg = t.danger;
      border = t.danger.withValues(alpha: 0.26);
    } else if (widget.selected) {
      bg = _hovered ? t.accentMuted.withValues(alpha: 0.28) : t.accentMuted;
      fg = t.accent;
      border = t.accent.withValues(alpha: 0.32);
    } else {
      bg = _pressed
          ? t.controlHover
          : (_hovered ? t.controlHover : t.controlFill);
      fg = t.inkPrimary;
      border = _hovered ? t.strokeStrong : t.strokeSubtle;
    }

    final radius = widget.cinemaCta
        ? 999.0
        : (widget.compact ? 8.0 : WinFluentTokens.radiusControl);

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: WinFluentTokens.fastMotion,
          curve: WinFluentTokens.crispCurve,
          height: widget.cinemaCta ? 40 : (widget.compact ? 30 : 36),
          padding: EdgeInsets.symmetric(
            horizontal: widget.cinemaCta ? 22 : (widget.compact ? 11 : 16),
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(radius),
            border: border == Colors.transparent
                ? null
                : Border.all(color: border, width: 1),
            boxShadow: (widget.cinemaCta && enabled)
                ? <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: _hovered ? 0.36 : 0.24,
                      ),
                      blurRadius: _hovered ? 18 : 12,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: widget.compact ? 14 : 15, color: fg),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: widget.compact ? 12.5 : 13,
                    fontWeight: (widget.primary || widget.selected)
                        ? FontWeight.w600
                        : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact Fluent metadata badge (year / rating / quality / source).
class WinFluentBadge extends StatelessWidget {
  final String label;
  final Color? color;
  final Color? backgroundColor;
  final IconData? icon;
  final double? maxWidth;

  const WinFluentBadge(
    this.label, {
    super.key,
    this.color,
    this.backgroundColor,
    this.icon,
    this.maxWidth,
  });

  @override
  Widget build(BuildContext context) {
    final t = WinFluentTokens.of(context);
    final fg = color ?? t.inkSecondary;
    final bg = backgroundColor ?? t.controlFill;
    return Container(
      constraints: maxWidth != null
          ? BoxConstraints(maxWidth: maxWidth!)
          : null,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Native Windows 11 Pivot bar (underline accent indicator, crisp hover, zero blur).
class WinFluentPivotBar extends StatelessWidget {
  final List<({String id, String label, IconData? icon, int? badge})> items;
  final String selectedId;
  final ValueChanged<String> onSelect;

  const WinFluentPivotBar({
    super.key,
    required this.items,
    required this.selectedId,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final t = WinFluentTokens.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.strokeSubtle, width: 1)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in items)
              _WinPivotTab(
                key: ValueKey<String>('win-pivot-${item.id}'),
                label: item.label,
                icon: item.icon,
                badge: item.badge,
                selected: item.id == selectedId,
                onTap: () => onSelect(item.id),
              ),
          ],
        ),
      ),
    );
  }
}

class _WinPivotTab extends StatefulWidget {
  final String label;
  final IconData? icon;
  final int? badge;
  final bool selected;
  final VoidCallback onTap;

  const _WinPivotTab({
    super.key,
    required this.label,
    required this.icon,
    required this.badge,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_WinPivotTab> createState() => _WinPivotTabState();
}

class _WinPivotTabState extends State<_WinPivotTab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = WinFluentTokens.of(context);
    final fg = widget.selected
        ? t.inkPrimary
        : (_hovered ? t.inkPrimary : t.inkSecondary);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          color: _hovered && !widget.selected
              ? t.controlFill.withValues(alpha: 0.45)
              : Colors.transparent,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[
                    Icon(
                      widget.icon,
                      size: 14,
                      color: widget.selected ? t.accent : fg,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    widget.label,
                    style: TextStyle(
                      color: fg,
                      fontSize: 13.5,
                      fontWeight:
                          widget.selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                  if ((widget.badge ?? 0) > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5.5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: widget.selected ? t.accent : t.controlHover,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${widget.badge}',
                        style: TextStyle(
                          color: widget.selected
                              ? t.accentForeground
                              : t.inkSecondary,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              AnimatedContainer(
                duration: WinFluentTokens.fastMotion,
                height: 2.5,
                width: widget.selected ? 28 : 0,
                decoration: BoxDecoration(
                  color: t.accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows a crisp, zero-blur Fluent 2 desktop modal dialog with Esc dismissal.
Future<T?> showWinFluentDialog<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  required Widget Function(BuildContext dialogContext) builder,
  Widget Function(BuildContext dialogContext)? footerBuilder,
  double maxWidth = 640,
  double maxHeight = 620,
}) {
  return showDialog<T>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.56),
    builder: (dialogCtx) {
      final t = WinFluentTokens.of(dialogCtx);
      return Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (_) {
                Navigator.of(dialogCtx).maybePop();
                return null;
              },
            ),
          },
          child: Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            insetPadding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: maxWidth,
                maxHeight: maxHeight,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: t.elevatedSurface,
                  borderRadius:
                      BorderRadius.circular(WinFluentTokens.radiusPanel),
                  border: Border.all(color: t.strokeStrong, width: 1),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x52000000),
                      blurRadius: 24,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: TextStyle(
                                    color: t.inkPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (subtitle != null &&
                                    subtitle.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    subtitle,
                                    style: TextStyle(
                                      color: t.inkSecondary,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: '关闭 (Esc)',
                            icon: Icon(
                              CupertinoIcons.xmark,
                              size: 16,
                              color: t.inkSecondary,
                            ),
                            onPressed: () => Navigator.of(dialogCtx).maybePop(),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: t.strokeSubtle),
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                        child: builder(dialogCtx),
                      ),
                    ),
                    if (footerBuilder != null) ...[
                      Divider(height: 1, color: t.strokeSubtle),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                        child: footerBuilder(dialogCtx),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

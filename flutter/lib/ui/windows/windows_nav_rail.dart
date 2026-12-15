// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../apple_theme.dart';
import 'windows_fluent_tokens.dart';

/// Concept D: Detached Floating Twin Smoked-Glass Vertical Islands for Windows.
///
/// Replaces the traditional attached left sidebar column with two sculpted,
/// freely floating glass capsules hovering directly over the edge-to-edge
/// cinema canvas (`x = 0, y = 0`):
/// - **Primary Island**: 5 core destinations (`首页 / 发现 / 直播 / 搜索 / 我的`),
///   with a warm champagne-ivory circular active pill & soft ambient aura.
/// - **Detached Utility Mini-Island**: Quick Source Switcher (with live health
///   status dot), Depot Switcher, Source Health Check, Appearance, Settings,
///   and an optional compact/expanded floating label toggle (`win-nav-toggle`).
/// - **Zero `BackdropFilter`**: Pure calibrated smoked-obsidian translucency,
///   warm champagne hairline rim, and layered cinema shadows for 120fps Windows
///   fluidity.
class WindowsFluentNavRail extends StatelessWidget {
  static const double expandedWidth = 176.0;
  static const double compactWidth = 56.0;
  static const double islandLeftMargin = 16.0;

  /// Horizontal clearance pages keep on the left so titles/grids align cleanly
  /// beside the floating island while Hero artwork bleeds full-width behind it.
  static double contentLeftClearance({required bool expanded}) =>
      islandLeftMargin + (expanded ? expandedWidth : compactWidth) + 16.0;

  final String activePage;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final ValueChanged<String> onSelectPage;
  final String activeSiteName;
  final bool activeSiteHealthy;
  final bool hasDepots;
  final int activeDownloadCount;
  final VoidCallback onOpenSourcePicker;
  final VoidCallback? onOpenDepotPicker;
  final VoidCallback onOpenSourceHealth;
  final VoidCallback onOpenAppearance;
  final bool showStandaloneBrand;
  final VoidCallback? onBrandTap;
  final bool floatingOverDarkHero;

  const WindowsFluentNavRail({
    super.key,
    required this.activePage,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onSelectPage,
    required this.activeSiteName,
    required this.activeSiteHealthy,
    required this.hasDepots,
    required this.activeDownloadCount,
    required this.onOpenSourcePicker,
    required this.onOpenDepotPicker,
    required this.onOpenSourceHealth,
    required this.onOpenAppearance,
    this.showStandaloneBrand = false,
    this.onBrandTap,
    this.floatingOverDarkHero = false,
  });

  static const List<
      ({
        String id,
        String label,
        String shortcut,
        IconData icon,
        IconData activeIcon,
      })> _primaryItems = [
    (
      id: 'home',
      label: '首页',
      shortcut: 'Alt+1',
      icon: CupertinoIcons.house,
      activeIcon: CupertinoIcons.house_fill,
    ),
    (
      id: 'discover',
      label: '发现',
      shortcut: 'Alt+2',
      icon: CupertinoIcons.compass,
      activeIcon: CupertinoIcons.compass_fill,
    ),
    (
      id: 'live',
      label: '直播',
      shortcut: 'Alt+3',
      icon: CupertinoIcons.tv,
      activeIcon: CupertinoIcons.tv_fill,
    ),
    (
      id: 'search',
      label: '搜索',
      shortcut: 'Ctrl+K',
      icon: CupertinoIcons.search,
      activeIcon: CupertinoIcons.search,
    ),
    (
      id: 'library',
      label: '我的',
      shortcut: 'Alt+5',
      icon: CupertinoIcons.bookmark,
      activeIcon: CupertinoIcons.bookmark_fill,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final t = WinFluentTokens.of(context);
    final useDarkCrystal = t.dark || floatingOverDarkHero;
    final capsuleWidth = expanded ? expandedWidth : compactWidth;
    final capsuleRadius = BorderRadius.circular(expanded ? 22.0 : 28.0);
    final capsuleBg = useDarkCrystal
        ? const Color(0xC8141210)
        : const Color(0xEAFBF8F2);
    final capsuleBorder = useDarkCrystal
        ? const Color(0x30FFF7EB)
        : const Color(0x1E1F1914);
    final capsuleShadows = <BoxShadow>[
      BoxShadow(
        color: Colors.black.withValues(alpha: useDarkCrystal ? 0.52 : 0.14),
        blurRadius: 28,
        offset: const Offset(0, 12),
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: useDarkCrystal ? 0.28 : 0.06),
        blurRadius: 6,
        offset: const Offset(0, 2),
      ),
    ];

    Widget buildCapsule({
      required List<Widget> children,
      EdgeInsetsGeometry? padding,
    }) {
      return AnimatedContainer(
        duration: WinFluentTokens.standardMotion,
        curve: WinFluentTokens.crispCurve,
        width: capsuleWidth,
        padding: padding ??
            EdgeInsets.symmetric(
              vertical: 8,
              horizontal: expanded ? 8 : 6,
            ),
        decoration: BoxDecoration(
          color: capsuleBg,
          borderRadius: capsuleRadius,
          border: Border.all(color: capsuleBorder, width: 1),
          boxShadow: capsuleShadows,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              expanded ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
          children: children,
        ),
      );
    }

    return AnimatedContainer(
      key: const ValueKey('windows-fluent-nav-rail'),
      duration: WinFluentTokens.standardMotion,
      curve: WinFluentTokens.crispCurve,
      width: capsuleWidth,
      child: LayoutBuilder(
        builder: (context, box) {
          final showLabels = expanded && box.maxWidth >= 132;
          return SingleChildScrollView(
            primary: false,
            clipBehavior: Clip.none,
            physics: const ClampingScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (showStandaloneBrand) ...[
                  buildCapsule(
                    padding: EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: showLabels ? 10 : 6,
                    ),
                    children: [
                      GestureDetector(
                        key: const ValueKey('home-brand-logo'),
                        behavior: HitTestBehavior.opaque,
                        onTap: onBrandTap,
                        child: Row(
                          mainAxisAlignment: showLabels
                              ? MainAxisAlignment.start
                              : MainAxisAlignment.center,
                          children: [
                            const MarcoBrandLogo(
                              iconSize: 22,
                              showWordmark: false,
                            ),
                            if (showLabels) ...[
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  'Marco Movie',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: useDarkCrystal
                                        ? const Color(0xFFFAF6F0)
                                        : t.inkPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],

                // Island 1: Sculpted 5-Destination Floating Glass Pill
                buildCapsule(
                  children: [
                    for (var i = 0; i < _primaryItems.length; i++) ...[
                      if (i > 0) SizedBox(height: showLabels ? 4 : 6),
                      _FloatingIslandButton(
                        key: ValueKey<String>('win-nav-${_primaryItems[i].id}'),
                        icon: activePage == _primaryItems[i].id
                            ? _primaryItems[i].activeIcon
                            : _primaryItems[i].icon,
                        label: _primaryItems[i].label,
                        tooltip: _primaryItems[i].id == 'search'
                            ? '搜索影片 · Ctrl+K'
                            : '${_primaryItems[i].label} · ${_primaryItems[i].shortcut}',
                        selected: activePage == _primaryItems[i].id,
                        expanded: showLabels,
                        darkCrystal: useDarkCrystal,
                        badgeCount: _primaryItems[i].id == 'library'
                            ? activeDownloadCount
                            : 0,
                        onTap: () => onSelectPage(_primaryItems[i].id),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 12),

                // Island 2: Detached Utility Mini-Capsule (Sources, Health,
                // Appearance, Settings, and compact label-expand toggle)
                buildCapsule(
                  padding: EdgeInsets.symmetric(
                    vertical: 7,
                    horizontal: showLabels ? 8 : 6,
                  ),
                  children: [
                    _FloatingIslandButton(
                      key: const ValueKey('win-nav-source-compact'),
                      icon: CupertinoIcons.slider_horizontal_3,
                      label: activeSiteName.isNotEmpty ? activeSiteName : '切换片源',
                      tooltip: activeSiteName.isNotEmpty
                          ? '切换片源 · $activeSiteName'
                          : '切换片源',
                      selected: false,
                      expanded: showLabels,
                      darkCrystal: useDarkCrystal,
                      statusDotColor: activeSiteName.isEmpty
                          ? null
                          : (activeSiteHealthy ? t.success : t.warning),
                      onTap: onOpenSourcePicker,
                    ),
                    if (hasDepots && onOpenDepotPicker != null) ...[
                      const SizedBox(height: 4),
                      _FloatingIslandButton(
                        key: const ValueKey('win-nav-depot-compact'),
                        icon: CupertinoIcons.archivebox,
                        label: '多仓切换',
                        tooltip: '切换多仓订阅',
                        selected: false,
                        expanded: showLabels,
                        darkCrystal: useDarkCrystal,
                        onTap: onOpenDepotPicker!,
                      ),
                    ],
                    const SizedBox(height: 4),
                    _FloatingIslandButton(
                      key: const ValueKey('win-nav-health-compact'),
                      icon: CupertinoIcons.waveform_path_ecg,
                      label: '片源体检',
                      tooltip: '片源体检与测速',
                      selected: false,
                      expanded: showLabels,
                      darkCrystal: useDarkCrystal,
                      onTap: onOpenSourceHealth,
                    ),
                    const SizedBox(height: 4),
                    _FloatingIslandButton(
                      key: const ValueKey('win-nav-appearance'),
                      icon: CupertinoIcons.paintbrush,
                      label: '氛围外观',
                      tooltip: '背景与外观',
                      selected: false,
                      expanded: showLabels,
                      darkCrystal: useDarkCrystal,
                      onTap: onOpenAppearance,
                    ),
                    const SizedBox(height: 4),
                    _FloatingIslandButton(
                      key: const ValueKey('win-nav-settings'),
                      icon: CupertinoIcons.gear_alt,
                      label: '设置',
                      tooltip: '设置',
                      selected: activePage == 'settings',
                      expanded: showLabels,
                      darkCrystal: useDarkCrystal,
                      onTap: () => onSelectPage('settings'),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: 5,
                        horizontal: showLabels ? 6 : 8,
                      ),
                      child: Divider(
                        height: 1,
                        color: useDarkCrystal
                            ? const Color(0x1EFFF7EB)
                            : const Color(0x181F1914),
                      ),
                    ),
                    _FloatingIslandToggleButton(
                      key: const ValueKey('win-nav-toggle'),
                      expanded: showLabels,
                      darkCrystal: useDarkCrystal,
                      onTap: onToggleExpanded,
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FloatingIslandButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final String tooltip;
  final bool selected;
  final bool expanded;
  final bool darkCrystal;
  final int badgeCount;
  final Color? statusDotColor;
  final VoidCallback onTap;

  const _FloatingIslandButton({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.selected,
    required this.expanded,
    required this.darkCrystal,
    this.badgeCount = 0,
    this.statusDotColor,
    required this.onTap,
  });

  @override
  State<_FloatingIslandButton> createState() => _FloatingIslandButtonState();
}

class _FloatingIslandButtonState extends State<_FloatingIslandButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = WinFluentTokens.of(context);
    final selectedBg = widget.darkCrystal
        ? const Color(0xFFF5E8D0)
        : const Color(0xFF1C1917);
    final selectedFg = widget.darkCrystal
        ? const Color(0xFF141210)
        : const Color(0xFFFAF6F0);
    final idleFg = widget.darkCrystal
        ? (_hovered ? const Color(0xFFFAF6F0) : const Color(0xBFEAE2D6))
        : (_hovered ? const Color(0xFF141210) : const Color(0xA61E1A17));
    final hoverBg = widget.darkCrystal
        ? const Color(0x1EFFF7EB)
        : const Color(0x121F1914);

    final iconWidget = Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(
          widget.icon,
          size: widget.expanded ? 17.5 : 19.0,
          color: widget.selected ? selectedFg : idleFg,
        ),
        if (widget.badgeCount > 0)
          Positioned(
            right: -6,
            top: -5,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: t.accent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                widget.badgeCount > 9 ? '9+' : '${widget.badgeCount}',
                style: const TextStyle(
                  color: Color(0xFF141210),
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          )
        else if (widget.statusDotColor != null)
          Positioned(
            right: -3,
            top: -2,
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: widget.statusDotColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: widget.darkCrystal
                      ? const Color(0xFF141210)
                      : const Color(0xFFFBF8F2),
                  width: 1.3,
                ),
              ),
            ),
          ),
      ],
    );

    final Widget pill = widget.expanded
        ? AnimatedContainer(
            key: const ValueKey('island-btn-expanded'),
            duration: WinFluentTokens.fastMotion,
            curve: WinFluentTokens.crispCurve,
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              color: widget.selected
                  ? selectedBg
                  : (_hovered ? hoverBg : Colors.transparent),
              borderRadius: BorderRadius.circular(999),
              boxShadow: widget.selected
                  ? <BoxShadow>[
                      BoxShadow(
                        color: selectedBg.withValues(
                          alpha: widget.darkCrystal ? 0.28 : 0.16,
                        ),
                        blurRadius: 12,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                iconWidget,
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: widget.selected ? selectedFg : idleFg,
                      fontSize: 13,
                      fontWeight:
                          widget.selected ? FontWeight.w700 : FontWeight.w500,
                      letterSpacing: 0.1,
                    ),
                  ),
                ),
              ],
            ),
          )
        : AnimatedContainer(
            key: const ValueKey('island-btn-compact'),
            duration: WinFluentTokens.fastMotion,
            curve: WinFluentTokens.crispCurve,
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: widget.selected
                  ? selectedBg
                  : (_hovered ? hoverBg : Colors.transparent),
              borderRadius: BorderRadius.circular(999),
              boxShadow: widget.selected
                  ? <BoxShadow>[
                      BoxShadow(
                        color: selectedBg.withValues(
                          alpha: widget.darkCrystal ? 0.34 : 0.18,
                        ),
                        blurRadius: 14,
                        spreadRadius: 0.5,
                      ),
                    ]
                  : null,
            ),
            child: iconWidget,
          );

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 220),
      preferBelow: false,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: pill,
        ),
      ),
    );
  }
}

class _FloatingIslandToggleButton extends StatefulWidget {
  final bool expanded;
  final bool darkCrystal;
  final VoidCallback onTap;

  const _FloatingIslandToggleButton({
    super.key,
    required this.expanded,
    required this.darkCrystal,
    required this.onTap,
  });

  @override
  State<_FloatingIslandToggleButton> createState() =>
      _FloatingIslandToggleButtonState();
}

class _FloatingIslandToggleButtonState
    extends State<_FloatingIslandToggleButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final fg = widget.darkCrystal
        ? (_hovered ? const Color(0xFFFAF6F0) : const Color(0x8CEAE2D6))
        : (_hovered ? const Color(0xFF141210) : const Color(0x781E1A17));
    final hoverBg = widget.darkCrystal
        ? const Color(0x1CFFF7EB)
        : const Color(0x101F1914);

    return Tooltip(
      message: widget.expanded ? '收起为悬浮图标岛' : '展开导航标签',
      waitDuration: const Duration(milliseconds: 260),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            key: ValueKey<bool>(widget.expanded),
            duration: WinFluentTokens.fastMotion,
            width: widget.expanded ? double.infinity : 36,
            height: 28,
            padding: EdgeInsets.symmetric(horizontal: widget.expanded ? 10 : 0),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hovered ? hoverBg : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisAlignment: widget.expanded
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  widget.expanded
                      ? CupertinoIcons.chevron_left_2
                      : CupertinoIcons.chevron_right_2,
                  size: 12.5,
                  color: fg,
                ),
                if (widget.expanded) ...[
                  const SizedBox(width: 6),
                  Text(
                    '收起图标岛',
                    style: TextStyle(
                      color: fg,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

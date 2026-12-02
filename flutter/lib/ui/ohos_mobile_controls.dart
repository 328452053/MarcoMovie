// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/ohos_runtime.dart';

bool ohosInteractiveMaterials(BuildContext context) =>
    OhosRuntime.supportsInteractiveMaterials &&
    !MediaQuery.disableAnimationsOf(context) &&
    !MediaQuery.highContrastOf(context);

const _harmonyFont = 'HarmonyOS Sans';
const _harmonyFallback = ['HarmonyOS Sans SC', 'sans-serif'];

String ohosPlayLabel(WatchHistoryEntry? bookmark) {
  if (bookmark == null || bookmark.resumePosition <= 0) return '播放';
  final episode = bookmark.episode.trim();
  if (episode.isEmpty || episode == '正片') return '继续观看';
  final number =
      RegExp(r'^(?:第\s*|EP\s*)?0*(\d+)\s*(?:集|话)?$', caseSensitive: false)
          .firstMatch(episode);
  return '继续观看 · ${number == null ? episode : '第${number[1]}集'}';
}

/// A single shared indicator moves between the four destinations. API 12 and
/// reduced motion use the same layout and switch selection immediately.
class OhosMobileNavigation extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onHomeReselect;
  final ValueChanged<int>? onLongPress;

  const OhosMobileNavigation({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
    required this.onHomeReselect,
    this.onLongPress,
  });

  static const _symbolKeys = ['home', 'live', 'library', 'settings'];
  static const destinations = [
    (Icons.home_outlined, Icons.home_rounded, '首页'),
    (Icons.live_tv_outlined, Icons.live_tv_rounded, '直播'),
    (Icons.video_library_outlined, Icons.video_library_rounded, '片库'),
    (Icons.settings_outlined, Icons.settings_rounded, '设置'),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final active = dark ? const Color(0xFFA5CCFF) : const Color(0xFF13569F);
    final normal = dark ? const Color(0xFFB6BBC4) : const Color(0xFF49525D);
    return Material(
      color: dark ? const Color(0xFF14171D) : const Color(0xFFF7F8FA),
      child: SafeArea(
          top: false,
          child: SizedBox(
            height: (48 + MediaQuery.textScalerOf(context).scale(12))
                .clamp(64, 100)
                .toDouble(),
            child: LayoutBuilder(builder: (context, box) {
              final slot = box.maxWidth / destinations.length;
              const pillWidth = 56.0;
              return Stack(children: [
                AnimatedPositionedDirectional(
                  key: const ValueKey('ohos-nav-indicator'),
                  start: selectedIndex * slot + (slot - pillWidth) / 2,
                  top: 6,
                  width: pillWidth,
                  height: 29,
                  duration: ohosInteractiveMaterials(context)
                      ? const Duration(milliseconds: 240)
                      : Duration.zero,
                  curve: Curves.easeOutCubic,
                  child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: dark
                              ? const Color(0xFF243C58)
                              : const Color(0xFFD8E9FC),
                          borderRadius: BorderRadius.circular(18))),
                ),
                Row(children: [
                  for (final (index, item) in destinations.indexed)
                    Expanded(
                        child: Semantics(
                      selected: index == selectedIndex,
                      button: true,
                      label: item.$3,
                      child: InkWell(
                        key: ValueKey('ohos-nav-$index'),
                        splashFactory: ohosInteractiveMaterials(context)
                            ? null
                            : NoSplash.splashFactory,
                        onTap: () {
                          if (index == 0 && selectedIndex == 0) {
                            onHomeReselect();
                          } else {
                            onSelect(index);
                          }
                        },
                        onLongPress: onLongPress == null
                            ? null
                            : () => onLongPress!(index),
                        borderRadius: BorderRadius.circular(14),
                        child: ExcludeSemantics(
                            child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                              if (OhosRuntime.deviceProfile
                                      .navigationSymbols[_symbolKeys[index]]
                                  case final int scalar)
                                Text(String.fromCharCode(scalar),
                                    style: TextStyle(
                                        fontFamily: 'HM Symbol',
                                        fontSize: 23,
                                        height: 1,
                                        color: index == selectedIndex
                                            ? active
                                            : normal))
                              else
                                Icon(index == selectedIndex ? item.$2 : item.$1,
                                    size: 23,
                                    color: index == selectedIndex
                                        ? active
                                        : normal),
                              const SizedBox(height: 3),
                              Text(item.$3,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontFamily: _harmonyFont,
                                      fontFamilyFallback: _harmonyFallback,
                                      fontWeight: index == selectedIndex
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      fontSize: 12,
                                      color: index == selectedIndex
                                          ? active
                                          : normal)),
                            ])),
                      ),
                    )),
                ]),
              ]);
            }),
          )),
    );
  }
}

/// Tap, keyboard activation and semantics all use the same button callback.
/// Only the bounded button surface repaints as the pointer moves.
class OhosPlayButton extends StatefulWidget {
  final String label;
  final String title;
  final VoidCallback onPressed;
  final bool expand;
  const OhosPlayButton(
      {super.key,
      required this.label,
      required this.title,
      required this.onPressed,
      this.expand = false});

  @override
  State<OhosPlayButton> createState() => _OhosPlayButtonState();
}

class _OhosPlayButtonState extends State<OhosPlayButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _light;
  final _anchor = ValueNotifier(Alignment.center);
  int? _pointer;

  @override
  void initState() {
    super.initState();
    _light = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 90),
        reverseDuration: const Duration(milliseconds: 190));
  }

  @override
  void dispose() {
    _anchor.dispose();
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = ohosInteractiveMaterials(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xFF121820) : Colors.white;
    final base = dark ? const Color(0xFFE9F2FF) : const Color(0xFF164F89);
    return RepaintBoundary(child: LayoutBuilder(builder: (context, box) {
      final body = TextButton.icon(
        onPressed: widget.onPressed,
        style: TextButton.styleFrom(
          foregroundColor: ink,
          splashFactory: motion ? null : NoSplash.splashFactory,
          backgroundColor: Colors.transparent,
          minimumSize: Size(
              widget.expand && box.maxWidth.isFinite ? box.maxWidth : 112, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const TextStyle(
              fontFamily: _harmonyFont,
              fontFamilyFallback: _harmonyFallback,
              fontSize: 16,
              fontWeight: FontWeight.w700),
        ),
        icon: const Icon(Icons.play_arrow_rounded, size: 23),
        label: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis),
      );
      return Semantics(
          label: widget.title,
          child: Listener(
            onPointerDown: motion
                ? (event) {
                    if (_pointer != null) return;
                    _pointer = event.pointer;
                    _move(event.localPosition);
                    _light.forward();
                  }
                : null,
            onPointerMove: motion
                ? (event) {
                    if (event.pointer == _pointer) _move(event.localPosition);
                  }
                : null,
            onPointerUp: (event) => _release(event.pointer),
            onPointerCancel: (event) => _release(event.pointer),
            child: ClipRRect(
                borderRadius: BorderRadius.circular(26),
                child: ColoredBox(
                    color: base,
                    child: Stack(alignment: Alignment.center, children: [
                      if (motion)
                        Positioned.fill(
                            child: AnimatedBuilder(
                          animation: Listenable.merge([_light, _anchor]),
                          builder: (context, _) => DecoratedBox(
                            key: const ValueKey('ohos-play-light'),
                            decoration: BoxDecoration(
                                gradient: RadialGradient(
                              center: Alignment.lerp(Alignment.center,
                                  _anchor.value, _light.value)!,
                              radius: .9,
                              colors: [
                                Color.lerp(
                                    Colors.transparent,
                                    dark
                                        ? const Color(0xAA87C9FF)
                                        : const Color(0x997BBBF6),
                                    _light.value)!,
                                Colors.transparent
                              ],
                            )),
                          ),
                        )),
                      body,
                    ]))),
          ));
    }));
  }

  void _move(Offset local) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || box.size.isEmpty) return;
    _anchor.value = Alignment(
        (local.dx / box.size.width * 2 - 1).clamp(-1, 1).toDouble(),
        (local.dy / box.size.height * 2 - 1).clamp(-1, 1).toDouble());
  }

  void _release(int pointer) {
    if (_pointer != pointer) return;
    _pointer = null;
    _light.reverse();
  }
}

/// The still and continue-watching row drift by different bounded distances.
/// Grid tiles live outside this listener and scroll at their natural speed.
class OhosScrollLayer extends StatelessWidget {
  final ValueListenable<double> offset;
  final double distance;
  final Widget child;
  const OhosScrollLayer(
      {super.key,
      required this.offset,
      required this.distance,
      required this.child});

  @override
  Widget build(BuildContext context) {
    if (!ohosInteractiveMaterials(context)) return child;
    return ValueListenableBuilder<double>(
        valueListenable: offset,
        child: child,
        builder: (_, y, content) => Transform.translate(
              offset: Offset(
                  0, ui.lerpDouble(0, distance, (y / 240).clamp(0.0, 1.0))!),
              child: content,
            ));
  }
}

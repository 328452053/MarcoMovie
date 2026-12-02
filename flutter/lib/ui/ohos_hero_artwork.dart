// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../core/curated_discovery.dart';
import '../core/models.dart';
import 'ohos_mobile_controls.dart';
import 'poster_image.dart';
import 'tv/tv_focus_widgets.dart';

const _canvas = Color(0xFF10151C);

/// Keep the slots scoped to the subscription and work even when two providers
/// use the same numeric ID, or a detail response corrects an artwork URL.
typedef _ArtKey = (
  String,
  String,
  String,
  String,
  String,
  String,
  String,
  bool
);

class OhosHeroArtwork extends StatefulWidget {
  final CmsSite site;
  final CmsVideo video;
  final bool logo;
  final ImageProvider? fallbackImage;
  final double titleSize;
  final Alignment alignment;

  const OhosHeroArtwork.backdrop({
    super.key,
    required this.site,
    required this.video,
    this.fallbackImage,
  })  : logo = false,
        titleSize = 0,
        alignment = Alignment.center;

  const OhosHeroArtwork.title({
    super.key,
    required this.site,
    required this.video,
    this.titleSize = 32,
    this.alignment = Alignment.centerLeft,
  }) : logo = true, fallbackImage = null;

  String get _sourceUrl {
    if (logo) return video.clearLogo;
    if (video.backdrop.isNotEmpty) return video.backdrop;
    if (CuratedDiscoveryService.isCuratedSite(site)) {
      final still = CuratedDiscoveryService.backdropFor(video);
      if (still != video.poster) return still;
    }
    return '';
  }

  _ArtKey get _identity => (
        site.subscriptionId,
        site.key,
        site.api,
        video.id,
        video.title,
        video.year,
        _sourceUrl,
        logo,
      );

  @override
  State<OhosHeroArtwork> createState() => _OhosHeroArtworkState();
}

class _OhosHeroArtworkState extends State<OhosHeroArtwork> {
  // Store only validated URLs here. PosterLoader owns compressed bytes, its
  // byte budget, request coalescing and the separate lockable private cache.
  static final _urls = LruMap<_ArtKey, String>(128);
  static final _pending = <_ArtKey, Future<Uint8List?>>{};
  static final _misses = LruMap<_ArtKey, DateTime>(128);
  Uint8List? _bytes;
  int _epoch = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(OhosHeroArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget._identity != oldWidget._identity ||
        widget.site.isEffectivelyPrivate !=
            oldWidget.site.isEffectivelyPrivate) {
      _load();
    }
  }

  void _load() {
    final epoch = ++_epoch;
    final art = widget;
    final key = art._identity;
    final private = art.site.isEffectivelyPrivate;
    final url = private ? null : _urls[key];
    _bytes = url == null ? null : PosterLoader.peekMemory(url);
    if (_bytes != null) return;
    final missed = private ? null : _misses[key];
    if (missed != null && DateTime.now().difference(missed).inMinutes < 5) {
      return;
    }
    final future = private
        ? _resolve(art)
        : _pending.putIfAbsent(
            key,
            () => _resolve(art).whenComplete(() {
              _pending.remove(key);
            }),
          );
    future.then((bytes) {
      if (mounted && epoch == _epoch && bytes != null) {
        setState(() => _bytes = bytes);
      }
    });
  }

  static Future<Uint8List?> _resolve(OhosHeroArtwork art) async {
    final private = art.site.isEffectivelyPrivate;
    final key = art._identity;
    Future<Uint8List?> tryUrl(String url) async {
      if (url.isEmpty) return null;
      try {
        final bytes = await PosterLoader.load(url, isPrivate: private);
        if (!await _valid(bytes, logo: art.logo)) return null;
        if (!private) _urls[key] = url;
        return bytes;
      } catch (_) {
        return null;
      }
    }

    final direct = await tryUrl(art._sourceUrl);
    if (direct != null) return direct;
    if (!private &&
        !art.site.isEmby &&
        !art.site.isExternalMediaLibrary &&
        art.video.title.trim().isNotEmpty) {
      try {
        final candidates = art.logo
            ? await PosterLoader.officialTitleLogoUrls(
                art.video.title, art.video.year)
            : await PosterLoader.officialStillUrls(
                art.video.title, art.video.year);
        for (final candidate in candidates.take(3)) {
          final bytes = await tryUrl(candidate);
          if (bytes != null) return bytes;
        }
      } catch (_) {}
    }
    if (!private) _misses[key] = DateTime.now();
    return null;
  }

  static Future<bool> _valid(Uint8List bytes, {required bool logo}) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final image = await ui.ImageDescriptor.encoded(buffer);
      try {
        if (image.height == 0) return false;
        final ratio = image.width / image.height;
        if (!logo) {
          return image.width >= 1280 &&
              image.height >= 720 &&
              ratio >= 1.70 &&
              ratio <= 1.86;
        }
        if (ratio < 1.12 || ratio > 14 || image.width < 96) return false;
        final codec = await image.instantiateCodec(targetWidth: 96);
        try {
          final frame = await codec.getNextFrame();
          try {
            final rgba = await frame.image
                .toByteData(format: ui.ImageByteFormat.rawRgba);
            if (rgba == null) return false;
            int transparent = 0, ink = 0;
            for (int i = 3; i < rgba.lengthInBytes; i += 4) {
              final alpha = rgba.getUint8(i);
              if (alpha < 16) transparent++;
              if (alpha > 128) ink++;
            }
            final pixels = rgba.lengthInBytes ~/ 4;
            return transparent > pixels * 0.03 && ink > pixels * 0.02;
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      } finally {
        image.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (widget.logo) {
      final title = widget.video.title;
      final fallback = Text(title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: widget.alignment == Alignment.center
              ? TextAlign.center
              : TextAlign.start,
          style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: widget.titleSize,
              height: 1.06,
              shadows: const [Shadow(color: Colors.black87, blurRadius: 6)]));
      if (bytes == null) return fallback;
      return ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: widget.titleSize * 2.25,
            maxWidth: widget.titleSize * 8.5),
        child: DecoratedBox(
          decoration: const BoxDecoration(
              gradient: RadialGradient(
            colors: [Color(0x8804080C), Color(0x5504080C), Colors.transparent],
            stops: [0, .54, 1],
            radius: .86,
          )),
          child: Image.memory(bytes,
              key: ValueKey(widget._identity),
              semanticLabel: title,
              cacheWidth: (widget.titleSize *
                      8.5 *
                      MediaQuery.devicePixelRatioOf(context))
                  .ceil()
                  .clamp(96, 1000),
              fit: BoxFit.contain,
              alignment: widget.alignment,
              gaplessPlayback: false,
              errorBuilder: (_, __, ___) => fallback),
        ),
      );
    }
    final fallback = ColoredBox(color: _canvas, child: widget.fallbackImage == null
        ? null
        : Image(image: widget.fallbackImage!, fit: BoxFit.contain, excludeFromSemantics: true,
            errorBuilder: (_, __, ___) => const SizedBox.expand()));
    if (bytes == null) return fallback;
    return LayoutBuilder(
        builder: (context, box) => Image.memory(
              bytes,
              key: ValueKey(widget._identity),
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              cacheWidth:
                  (box.maxWidth * MediaQuery.devicePixelRatioOf(context))
                      .ceil()
                      .clamp(1, 3840),
              gaplessPlayback: false,
              frameBuilder: (context, child, frame, sync) => sync || frame != null ? child : fallback,
              errorBuilder: (_, __, ___) => fallback,
            ));
  }
}

class OhosFeaturedHero extends StatelessWidget {
  final CmsSite site;
  final CmsVideo video;
  final bool tv;
  final bool autofocus;
  final bool resume;
  final String? playLabel;
  final ValueListenable<double>? scrollOffset;
  final bool showPlay;
  final VoidCallback onOpen;
  final VoidCallback onPlay;

  const OhosFeaturedHero({
    super.key,
    required this.site,
    required this.video,
    required this.onOpen,
    required this.onPlay,
    this.tv = false,
    this.autofocus = false,
    this.resume = false,
    this.playLabel,
    this.scrollOffset,
    this.showPlay = true,
  });

  @override
  Widget build(BuildContext context) {
    final label = playLabel ?? (resume ? '继续观看' : '播放');
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 600;
      final padding = tv
          ? 32.0
          : compact
              ? 16.0
              : 26.0;
      // Limit the hero on short landscape windows so the catalogue stays in reach.
      final height = math.min(
          constraints.maxWidth * 9 / 16,
          math.max(tv ? 220.0 : 160.0,
              MediaQuery.sizeOf(context).height * (tv ? .50 : .53)));
      final artwork = Align(
          alignment: Alignment.centerRight,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                  gradient: height * 16 / 9 < constraints.maxWidth - 1
                      ? const LinearGradient(colors: [
                          _canvas,
                          Color(0x8810151C),
                          Colors.transparent
                        ], stops: [
                          0,
                          .12,
                          .35
                        ])
                      : null),
              child: OhosHeroArtwork.backdrop(site: site, video: video),
            ),
          ));
      return ClipRRect(
        borderRadius: BorderRadius.circular(tv ? 18 : 20),
        child: SizedBox(
            height: height,
            child: Stack(fit: StackFit.expand, children: [
              const ColoredBox(color: _canvas),
              if (scrollOffset == null)
                artwork
              else
                OhosScrollLayer(
                    key: const ValueKey('ohos-hero-scroll-layer'),
                    offset: scrollOffset!,
                    distance: 12,
                    child: artwork),
              const DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  Colors.transparent,
                  Color(0x28000000),
                  Color(0xDD050A0F)
                ],
                stops: [0, .43, 1],
              ))),
              Padding(
                  padding: EdgeInsets.all(padding),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                          child: OhosHeroArtwork.title(
                              site: site,
                              video: video,
                              titleSize: tv
                                  ? 42
                                  : compact
                                      ? 26
                                      : 36)),
                      SizedBox(height: compact ? 6 : 14),
                      Row(children: [
                        if (showPlay) ...[
                          if (tv)
                            TvFocusPill(
                                prominent: true,
                                autofocus: autofocus,
                                onSelect: onPlay,
                                child: Text('▶  $label',
                                    style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w700)))
                          else
                            OhosPlayButton(
                                label: label,
                                title: video.title,
                                onPressed: onPlay),
                          const SizedBox(width: 12),
                        ],
                        if (tv)
                          TvFocusPill(
                              onSelect: onOpen,
                              child: const Text('详情',
                                  style: TextStyle(fontSize: 20)))
                        else
                          TextButton(
                              style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  backgroundColor: const Color(0x88000000),
                                  minimumSize: const Size(72, 48)),
                              onPressed: onOpen,
                              child: const Text('详情')),
                      ]),
                    ],
                  )),
            ])),
      );
    });
  }
}

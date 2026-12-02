// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marco_movie/core/cms_parser.dart';
import 'package:marco_movie/core/models.dart';
import 'package:marco_movie/ui/ohos_hero_artwork.dart';
import 'package:marco_movie/ui/poster_image.dart';

const library = CmsSite(
    key: 'library', name: '测试片库', type: 1, api: 'emby://account/fixture');

Future<Uint8List> png(int width, int height, {bool transparent = false}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), height * (transparent ? .5 : 1)),
      Paint()..color = const Color(0xFFCFAE76));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  try {
    return (await image.toByteData(format: ui.ImageByteFormat.png))!
        .buffer
        .asUint8List();
  } finally {
    image.dispose();
    picture.dispose();
  }
}

Widget page(Widget body) => MaterialApp(home: Scaffold(body: body));

Future<void> render(WidgetTester tester) async {
  for (int i = 0; i < 7; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pump();
  }
}

void main() {
  test(
      'CMS listing keeps separate still and ClearLogo metadata in JSON and XML',
      () {
    const still = 'https://fixture.invalid/film-still.jpg';
    const logo = 'https://fixture.invalid/film-title.png';
    final listings = [
      CmsParser.parseListing(
          '{"list":[{"vod_id":"1","vod_name":"A","vod_backdrop":"$still","vod_clearlogo":"$logo"}]}'),
      CmsParser.parseListing(
          '<rss><list><video><id>1</id><name>A</name><backdrop>$still</backdrop><clearlogo>$logo</clearlogo></video></list></rss>'),
    ];
    for (final listing in listings) {
      expect(listing.videos.single.backdrop, still);
      expect(listing.videos.single.clearLogo, logo);
    }
  });

  testWidgets(
      'valid artwork paints at viewport resolution and survives detail remount',
      (tester) async {
    const still = 'https://fixture.invalid/ohos-still.png';
    const logo = 'https://fixture.invalid/ohos-title.png';
    const video =
        CmsVideo(id: 'work', title: '本片', backdrop: still, clearLogo: logo);
    final backdrop = (await tester.runAsync(() => png(1280, 720)))!;
    final title =
        (await tester.runAsync(() => png(240, 80, transparent: true)))!;
    PosterLoader.seedMemoryForTest(still, backdrop);
    PosterLoader.seedMemoryForTest(logo, title);
    await tester.pumpWidget(page(const Column(children: [
      SizedBox(
          width: 300,
          height: 169,
          child: OhosHeroArtwork.backdrop(site: library, video: video)),
      OhosHeroArtwork.title(site: library, video: video),
    ])));
    await render(tester);
    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(images, hasLength(2));
    expect((images.first.image as ResizeImage).width,
        (300 * tester.view.devicePixelRatio).ceil());
    expect(images.last.semanticLabel, '本片');

    await tester.pumpWidget(page(const SizedBox()));
    await tester.pumpWidget(
        page(const OhosHeroArtwork.title(site: library, video: video)));
    expect(tester.widget<Image>(find.byType(Image)).semanticLabel, '本片');
    expect(find.text('本片'), findsNothing);
  });

  testWidgets(
      'rejects a vertical backdrop and an opaque title; late previous title cannot replace current work',
      (tester) async {
    const badStill = 'https://fixture.invalid/vertical.png';
    const opaque = 'https://fixture.invalid/opaque.png';
    final vertical = (await tester.runAsync(() => png(720, 1280)))!;
    final opaqueTitle = (await tester.runAsync(() => png(240, 80)))!;
    final goodTitle =
        (await tester.runAsync(() => png(240, 80, transparent: true)))!;
    PosterLoader.seedMemoryForTest(badStill, vertical);
    PosterLoader.seedMemoryForTest(opaque, opaqueTitle);
    const invalid = CmsVideo(
        id: 'bad', title: '无艺术字', backdrop: badStill, clearLogo: opaque);
    await tester.pumpWidget(page(const Column(children: [
      SizedBox(
          width: 360,
          height: 200,
          child: OhosHeroArtwork.backdrop(site: library, video: invalid)),
      OhosHeroArtwork.title(site: library, video: invalid),
    ])));
    await render(tester);
    expect(find.byType(Image), findsNothing);
    expect(find.text('无艺术字'), findsOneWidget);

    final slow = Completer<Uint8List>();
    PosterLoader.debugPrivateFetcherOverride = (_) => slow.future;
    addTearDown(() => PosterLoader.debugPrivateFetcherOverride = null);
    const a = CmsSite(
        key: 'a',
        type: 1,
        name: '甲站',
        isPrivate: true,
        api: 'https://a.fixture.invalid');
    const b = CmsSite(
        key: 'b',
        type: 1,
        name: '乙站',
        isPrivate: true,
        api: 'https://b.fixture.invalid');
    const first = CmsVideo(
        id: '1', title: '原片', clearLogo: 'https://a.fixture.invalid/slow.png');
    const next = CmsVideo(id: '1', title: '下一部');
    await tester
        .pumpWidget(page(const OhosHeroArtwork.title(site: a, video: first)));
    await tester
        .pumpWidget(page(const OhosHeroArtwork.title(site: b, video: next)));
    slow.complete(goodTitle);
    await render(tester);
    expect(find.text('下一部'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });
}

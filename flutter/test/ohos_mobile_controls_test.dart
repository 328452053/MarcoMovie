// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marco_movie/core/models.dart';
import 'package:marco_movie/core/ohos_runtime.dart';
import 'package:marco_movie/ui/ohos_mobile_controls.dart';

Future<void> profile(int api, {Map<String, int> symbols = const {}}) async {
  OhosRuntime.resetForTesting();
  OhosRuntime.debugIsOhosOverride = true;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(OhosRuntime.systemChannel, (call) async {
    if (call.method == 'getDeviceProfile') {
      return {
        'deviceType': 'phone',
        'sdkApiVersion': api,
        'interactiveMaterials': true,
        'navigationSymbols': symbols,
      };
    }
    return <String, Object>{};
  });
  await OhosRuntime.ensureInitialized();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(OhosRuntime.systemChannel, null);
    OhosRuntime.resetForTesting();
  });

  test('button label uses the recorded episode and progress', () {
    WatchHistoryEntry entry(String ep, int pos) => WatchHistoryEntry(
          id: 'x',
          title: '片名',
          site: 'owner',
          episode: ep,
          index: 81,
          position: pos,
          duration: 800000,
        );
    expect(ohosPlayLabel(null), '播放');
    expect(ohosPlayLabel(entry('第5集', 0)), '播放');
    expect(ohosPlayLabel(entry('第005集', 5000)), '继续观看 · 第5集');
    expect(ohosPlayLabel(entry('EP 02', 5000)), '继续观看 · 第2集');
    expect(ohosPlayLabel(entry('访谈特别篇', 5000)), '继续观看 · 访谈特别篇');
    expect(ohosPlayLabel(entry('正片', 5000)), '继续观看');
    expect(ohosPlayLabel(entry('第005集', 800000)), '播放');
  });

  testWidgets(
      'four destinations share one moving indicator and use available system glyphs',
      (tester) async {
    await profile(26, symbols: {'library': 0xE103});
    var index = 0;
    var homeReselects = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Align(
      alignment: Alignment.bottomCenter,
      child: SizedBox(
          width: 384,
          child: StatefulBuilder(
              builder: (_, setState) => OhosMobileNavigation(
                  selectedIndex: index,
                  onSelect: (i) => setState(() => index = i),
                  onHomeReselect: () => homeReselects++))),
    ))));
    final indicator = find.byKey(const ValueKey('ohos-nav-indicator'));
    final initial = tester.getCenter(indicator).dx;
    await tester.tap(find.byKey(const ValueKey('ohos-nav-0')));
    expect(homeReselects, 1);
    await tester.tap(find.byKey(const ValueKey('ohos-nav-2')));
    await tester.pump();
    final symbol = tester.widget<Text>(find.text(String.fromCharCode(0xE103)));
    expect(symbol.style?.fontFamily, 'HM Symbol');
    expect(index, 2);
    await tester.pump(const Duration(milliseconds: 80));
    final moving = tester.getCenter(indicator).dx;
    await tester.pump(const Duration(milliseconds: 241));
    expect(moving, greaterThan(initial));
    expect(moving, lessThan(tester.getCenter(indicator).dx));
    expect(tester.getCenter(indicator).dx - initial, closeTo(192, 1));
  });

  testWidgets(
      'touch light follows the finger then settles back to its resting state',
      (tester) async {
    await profile(26);
    int activations = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(
                child: SizedBox(
      width: 260,
      child: OhosPlayButton(
          label: '播放',
          title: '片名',
          expand: true,
          onPressed: () => activations++),
    )))));
    final target = tester.getRect(find.byType(OhosPlayButton));
    final light = find.byKey(const ValueKey('ohos-play-light'));
    RadialGradient gradient() =>
        (tester.widget<DecoratedBox>(light).decoration as BoxDecoration)
            .gradient! as RadialGradient;
    final gesture =
        await tester.startGesture(Offset(target.left + 15, target.center.dy));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    expect((gradient().center as Alignment).x, lessThan(-.7));
    await gesture.moveTo(Offset(target.right - 15, target.center.dy));
    await tester.pump();
    expect((gradient().center as Alignment).x, greaterThan(.7));
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(gradient().center, Alignment.center);
    expect(gradient().colors.first.a, 0);
    await tester.tap(find.byType(OhosPlayButton));
    await tester.pump();
    expect(activations, greaterThanOrEqualTo(1));
  });

  testWidgets(
      'API 12 and reduced motion retain instant navigation and static bright-contrast controls',
      (tester) async {
    for (final (api, reduce, brightness) in [
      (12, false, Brightness.light),
      (26, true, Brightness.dark)
    ]) {
      await profile(api);
      final scroll = ValueNotifier<double>(240);
      var activations = 0;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: Builder(
            builder: (ctx) => MediaQuery(
                  data: MediaQuery.of(ctx).copyWith(disableAnimations: reduce),
                  child: Scaffold(
                      body: Column(children: [
                    OhosMobileNavigation(
                        selectedIndex: 2,
                        onSelect: (_) {},
                        onHomeReselect: () {}),
                    OhosScrollLayer(
                        offset: scroll, distance: 12, child: const Text('收藏片')),
                    OhosPlayButton(
                        title: '片名',
                        label: '播放',
                        onPressed: () => activations++),
                  ])),
                )),
      ));
      expect(
          tester
              .widget<AnimatedPositionedDirectional>(
                  find.byKey(const ValueKey('ohos-nav-indicator')))
              .duration,
          Duration.zero);
      expect(find.byKey(const ValueKey('ohos-play-light')), findsNothing);
      expect(
          find.descendant(
              of: find.byType(OhosScrollLayer),
              matching: find.byType(Transform)),
          findsNothing);
      await tester.tap(find.text('播放'));
      await tester.pump();
      expect(activations, 1);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    }
  });
}

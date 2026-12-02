// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import 'package:flutter/material.dart';

/// Both pane slots keep their elements when a hinge or a split-window drag
/// crosses the breakpoint. In particular, a detail request or an episode
/// selection must survive a resize while the player route is on top.
class OhosLibraryPanes extends StatelessWidget {
  final bool wide;
  final WidgetBuilder browser;
  final Widget? detail;
  final VoidCallback onCloseDetail;

  const OhosLibraryPanes({
    super.key,
    required this.wide,
    required this.browser,
    required this.detail,
    required this.onCloseDetail,
  });

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return PopScope(
      canPop: detail == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && detail != null) onCloseDetail();
      },
      child: LayoutBuilder(builder: (context, constraints) {
        final size = constraints.biggest;
        final left = wide
            ? (size.width * .38).clamp(280.0, 440.0).toDouble()
            : size.width;
        final right = wide ? size.width - left - 1 : size.width;
        final showBrowser = wide || detail == null;
        return Stack(children: [
          Positioned(
            key: const ValueKey('ohos-library-browser'),
            top: 0,
            bottom: 0,
            left: 0,
            width: left,
            child: Offstage(
              offstage: !showBrowser,
              child: ExcludeFocus(
                excluding: !showBrowser,
                child: MediaQuery(
                  data: media.copyWith(size: Size(left, size.height)),
                  child: Builder(builder: browser),
                ),
              ),
            ),
          ),
          if (wide)
            Positioned(
                left: left,
                top: 0,
                bottom: 0,
                width: 1,
                child: ColoredBox(color: Theme.of(context).dividerColor)),
          Positioned(
            key: const ValueKey('ohos-library-detail'),
            right: 0,
            top: 0,
            bottom: 0,
            width: right,
            child: Offstage(
              offstage: !wide && detail == null,
              child: MediaQuery(
                data: media.copyWith(size: Size(right, size.height)),
                child: detail ?? const Center(child: Text('选择影片查看详情')),
              ),
            ),
          ),
        ]);
      }),
    );
  }
}

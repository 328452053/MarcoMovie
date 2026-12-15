// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Native Win32 DWM & non-client hit-test (`WM_NCHITTEST` / Win11 Snap Layouts)
/// channel bridge for `marco_movie/windows_dwm`.
///
/// Strictly no-op on non-Windows hosts and under `FLUTTER_TEST` unless a mock
/// channel handler is explicitly registered in tests.
class WindowsChromeBridge {
  static const MethodChannel _channel = MethodChannel('marco_movie/windows_dwm');

  /// True while Win32 non-client hover (`WM_NCMOUSEMOVE` on `HTMAXBUTTON`) is
  /// active over the maximize/restore button so Flutter mirrors native hover
  /// while Windows 11 renders the Snap Layouts flyout.
  static final ValueNotifier<bool> maximizeNcHovered =
      ValueNotifier<bool>(false);

  static bool _handlerInstalled = false;
  static bool? _lastDark;
  static bool? _lastFullscreen;
  static int? _lastBackdrop;
  static double _lastTitleBarHeight = -1.0;
  static Rect? _lastMaxRect;
  static bool? _lastLocked;

  static bool get _isLiveWindows =>
      !kIsWeb &&
      Platform.isWindows &&
      defaultTargetPlatform == TargetPlatform.windows &&
      !Platform.environment.containsKey('FLUTTER_TEST');

  /// Ensures native-to-Dart callbacks (such as `onMaximizeHover`) are attached.
  static void ensureInitialized() {
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onMaximizeHover') {
        final hovered = call.arguments == true;
        if (maximizeNcHovered.value != hovered) {
          maximizeNcHovered.value = hovered;
        }
      }
      return null;
    });
  }

  /// Syncs DWM dark mode, window corner preference, border color, and optional
  /// Windows 11 backdrop (`1` = solid/none, `2` = Mica, `4` = Tabbed/Mica Alt).
  static Future<void> syncAppearance({
    required bool dark,
    required bool fullscreen,
    int backdrop = 1,
  }) async {
    if (!_isLiveWindows) return;
    ensureInitialized();
    if (_lastDark == dark &&
        _lastFullscreen == fullscreen &&
        _lastBackdrop == backdrop) {
      return;
    }
    _lastDark = dark;
    _lastFullscreen = fullscreen;
    _lastBackdrop = backdrop;
    try {
      await _channel.invokeMethod<bool>('syncAppearance', <String, Object>{
        'dark': dark,
        'fullscreen': fullscreen,
        'backdrop': backdrop,
      });
    } catch (_) {}
  }

  /// Reports the unified titlebar height and the exact logical coordinates of
  /// the Maximize/Restore caption button so Win32 `WM_NCHITTEST` returns
  /// `HTMAXBUTTON` (enabling native Windows 11 Snap Layouts).
  static Future<void> setTitleBarHitZones({
    required double titleBarHeight,
    required Rect? maximizeButtonRect,
    required bool locked,
  }) async {
    if (!_isLiveWindows) return;
    ensureInitialized();
    final sameHeight = (titleBarHeight - _lastTitleBarHeight).abs() < 0.25;
    final sameLocked = locked == _lastLocked;
    final sameRect = (maximizeButtonRect == null && _lastMaxRect == null) ||
        (maximizeButtonRect != null &&
            _lastMaxRect != null &&
            (maximizeButtonRect.left - _lastMaxRect!.left).abs() < 0.5 &&
            (maximizeButtonRect.top - _lastMaxRect!.top).abs() < 0.5 &&
            (maximizeButtonRect.right - _lastMaxRect!.right).abs() < 0.5 &&
            (maximizeButtonRect.bottom - _lastMaxRect!.bottom).abs() < 0.5);
    if (sameHeight && sameLocked && sameRect) return;

    _lastTitleBarHeight = titleBarHeight;
    _lastMaxRect = maximizeButtonRect;
    _lastLocked = locked;
    try {
      await _channel.invokeMethod<bool>('setTitleBarHitZones', <String, Object>{
        'titleBarHeight': titleBarHeight,
        'maxLeft': maximizeButtonRect?.left ?? 0.0,
        'maxTop': maximizeButtonRect?.top ?? 0.0,
        'maxRight': maximizeButtonRect?.right ?? 0.0,
        'maxBottom': maximizeButtonRect?.bottom ?? 0.0,
        'locked': locked,
      });
    } catch (_) {}
  }

  @visibleForTesting
  static void resetForTesting() {
    _lastDark = null;
    _lastFullscreen = null;
    _lastBackdrop = null;
    _lastTitleBarHeight = -1.0;
    _lastMaxRect = null;
    _lastLocked = null;
    maximizeNcHovered.value = false;
  }
}

"""Unit tests for prepare_platform.py pure-native macOS 14.0+ Runner generation."""
from pathlib import Path
import tempfile
import unittest

import prepare_platform


SAMPLE_MAIN_FLUTTER_WINDOW = """import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
"""

SAMPLE_APP_DELEGATE = """import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }
}
"""

SAMPLE_ENTITLEMENTS = """<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
  <key>com.apple.security.app-sandbox</key>
  <true/>
</dict>
</plist>
"""

SAMPLE_INFO_PLIST = """<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>marco_movie</string>
  <key>LSMinimumSystemVersion</key>
  <string>11.0</string>
</dict>
</plist>
"""

SAMPLE_PODFILE = """# platform :osx, '10.14'
target 'Runner' do
  use_frameworks!
  flutter_install_all_macos_pods File.dirname(File.realpath(__FILE__))
end
"""

SAMPLE_PBXPROJ = """// !$*UTF8*$!
{
\tobjects = {
/* Begin PBXBuildFile section */
\t\t33CC11132044BFA00003C045 /* MainFlutterWindow.swift in Sources */ = {isa = PBXBuildFile; fileRef = 33CC11122044BFA00003C045 /* MainFlutterWindow.swift */; };
/* End PBXBuildFile section */
/* Begin PBXFileReference section */
\t\t33CC11122044BFA00003C045 /* MainFlutterWindow.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = MainFlutterWindow.swift; sourceTree = "<group>"; };
/* End PBXFileReference section */
/* Begin PBXGroup section */
\t\t33FAB671232836740065AC1E /* Runner */ = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t33CC11122044BFA00003C045 /* MainFlutterWindow.swift */,
\t\t\t);
\t\t\tpath = Runner;
\t\t\tsourceTree = "<group>";
\t\t};
/* End PBXGroup section */
/* Begin PBXSourcesBuildPhase section */
\t\t33CC10E92044A3C60003C045 /* Sources */ = {
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tfiles = (
\t\t\t\t33CC11132044BFA00003C045 /* MainFlutterWindow.swift in Sources */,
\t\t\t);
\t\t};
/* End PBXSourcesBuildPhase section */
\t\tMACOSX_DEPLOYMENT_TARGET = 12.0;
\t};
}
"""


class PrepareMacosRunnerTests(unittest.TestCase):
    def test_macos_pure_native_runner_generation_and_idempotency(self):
        expected_native_files = sorted(
            p.name for p in prepare_platform.MACOS_NATIVE_DIR.glob("*.swift")
        )
        self.assertGreaterEqual(
            len(expected_native_files),
            12,
            "Expected modular native SwiftUI/AppKit/libmpv sources under macos/macos_native/",
        )

        with tempfile.TemporaryDirectory(prefix="marco-macos-runner-") as tmp:
            fake_root = Path(tmp) / "macos_project"
            runner = fake_root / "macos" / "Runner"
            runner.mkdir(parents=True)
            podfile = fake_root / "macos" / "Podfile"
            podfile.write_text(SAMPLE_PODFILE, encoding="utf-8")
            pbx = fake_root / "macos" / "Runner.xcodeproj" / "project.pbxproj"
            pbx.parent.mkdir(parents=True)
            pbx.write_text(SAMPLE_PBXPROJ, encoding="utf-8")
            window_swift = runner / "MainFlutterWindow.swift"
            window_swift.write_text(SAMPLE_MAIN_FLUTTER_WINDOW, encoding="utf-8")
            app_delegate = runner / "AppDelegate.swift"
            app_delegate.write_text(SAMPLE_APP_DELEGATE, encoding="utf-8")
            (runner / "Release.entitlements").write_text(SAMPLE_ENTITLEMENTS, encoding="utf-8")
            (runner / "DebugProfile.entitlements").write_text(SAMPLE_ENTITLEMENTS, encoding="utf-8")
            (runner / "Info.plist").write_text(SAMPLE_INFO_PLIST, encoding="utf-8")

            orig_root = prepare_platform.ROOT
            try:
                prepare_platform.ROOT = fake_root
                prepare_platform.main()
                first_window = window_swift.read_text(encoding="utf-8")
                first_pbx = pbx.read_text(encoding="utf-8")
                first_podfile = podfile.read_text(encoding="utf-8")
                prepare_platform.main()
                second_window = window_swift.read_text(encoding="utf-8")
                second_pbx = pbx.read_text(encoding="utf-8")
                second_podfile = podfile.read_text(encoding="utf-8")
            finally:
                prepare_platform.ROOT = orig_root

            self.assertEqual(first_window, second_window, "MainFlutterWindow.swift must be idempotent")
            self.assertEqual(first_pbx, second_pbx, "project.pbxproj must be idempotent")
            self.assertEqual(first_podfile, second_podfile, "Podfile must be idempotent")

            # Pure native UI invariants: zero FlutterViewController / FlutterView mounted on window
            self.assertNotIn("FlutterViewController", first_window)
            self.assertNotIn("FlutterView", first_window)
            for required in (
                'FlutterEngine(name: "marco_headless_core", project: nil, allowHeadlessExecution: true)',
                '_ = headlessEngine.run(withEntrypoint: "macosHeadlessCoreMain")',
                "RegisterGeneratedPlugins(registry: headlessEngine)",
                "NSHostingController(rootView: MarcoNativeRootView(store: store))",
                "self.contentViewController = hostingController",
                "NSSize(width: 720, height: 520)",
                "self.isRestorable = false",
                "self.marcoRestoreInitialFrame()",
                "MarcoMenuBarInstaller.install(",
            ):
                self.assertIn(required, first_window)

            self.assertLess(
                first_window.index("self.marcoRestoreInitialFrame()"),
                first_window.index("super.awakeFromNib()"),
                "Saved normal bounds must be restored before first display",
            )
            self.assertIn("showPreferences", app_delegate.read_text(encoding="utf-8"))

            # Verify every native Swift file is copied and registered exactly once in project.pbxproj
            for fname in expected_native_files:
                copied = runner / fname
                self.assertTrue(copied.is_file(), f"Missing copied native Swift file: {fname}")
                self.assertEqual(
                    first_pbx.count(f"/* {fname} in Sources */ = {{isa = PBXBuildFile;"),
                    1,
                    f"Expected exactly one PBXBuildFile entry for {fname}",
                )
                self.assertEqual(
                    first_pbx.count(f"/* {fname} */ = {{isa = PBXFileReference;"),
                    1,
                    f"Expected exactly one PBXFileReference entry for {fname}",
                )
                self.assertEqual(
                    first_pbx.count(f"/* {fname} in Sources */,"),
                    1,
                    f"Expected exactly one PBXSourcesBuildPhase entry for {fname}",
                )

            # Verify macOS 14.0 Sonoma minimum deployment target everywhere
            self.assertIn("platform :osx, '14.0'", first_podfile)
            self.assertIn("MACOSX_DEPLOYMENT_TARGET = 14.0;", first_pbx)
            self.assertNotIn("MACOSX_DEPLOYMENT_TARGET = 12.0;", first_pbx)
            self.assertNotIn("MACOSX_DEPLOYMENT_TARGET = 11.0;", first_pbx)
            self.assertIn("<string>14.0</string>", (runner / "Info.plist").read_text(encoding="utf-8"))

            # Verify libmpv v0.7.3 (pgssub) Podfile upgrade remains intact
            self.assertIn("v0.7.3", first_podfile)

            # Verify sandbox entitlements
            ent = (runner / "Release.entitlements").read_text(encoding="utf-8")
            for key in (
                "com.apple.security.network.client",
                "com.apple.security.network.server",
                "com.apple.security.files.downloads.read-write",
                "com.apple.security.files.user-selected.read-write",
            ):
                self.assertIn(key, ent)
            self.assertTrue((fake_root / "assets" / "logo_mark.png").is_file())

    def test_native_architecture_feature_contracts(self):
        native_dir = prepare_platform.MACOS_NATIVE_DIR
        all_swift = {
            p.name: p.read_text(encoding="utf-8")
            for p in sorted(native_dir.glob("*.swift"))
        }

        # Zero FlutterViewController / FlutterView in native UI layer
        for name, content in all_swift.items():
            self.assertNotIn("FlutterViewController", content, f"{name} must not reference FlutterViewController")
            self.assertNotIn("FlutterView", content, f"{name} must not reference FlutterView")

        # Pure native shell + standalone Preferences window + native Menu bar
        self.assertIn("NavigationSplitView", all_swift["MarcoNativeShellView.swift"])
        self.assertIn("toolbarStyle = .preference", all_swift["MarcoPreferencesWindow.swift"])
        self.assertIn("NSApp.mainMenu", all_swift["MarcoMenuBarAndWindow.swift"])

        # Bidirectional core JSON bridge
        self.assertIn('marco_movie/native_core', all_swift["MarcoCoreBridge.swift"])
        self.assertIn('"onCoreEvent"', all_swift["MarcoCoreBridge.swift"])

        # Native libmpv OpenGL FBO + CVDisplayLink + VideoToolbox + BT.2390 HDR + AVPlayerView fallback
        self.assertIn("CAOpenGLLayer", all_swift["MarcoLibmpvBridge.swift"])
        self.assertIn("CVDisplayLink", all_swift["MarcoLibmpvBridge.swift"])
        self.assertIn("mpv_render_context_create", all_swift["MarcoLibmpvBridge.swift"])
        self.assertIn("videotoolbox", all_swift["MarcoNativePlayerEngine.swift"])
        self.assertIn("bt.2390", all_swift["MarcoNativePlayerEngine.swift"])
        self.assertIn("AVPlayerView", all_swift["MarcoNativePlayerView.swift"])

        # Native TimelineView(.animation) + Canvas Danmaku layer
        self.assertIn("TimelineView(.animation", all_swift["MarcoDanmakuCanvasView.swift"])
        self.assertIn("Canvas", all_swift["MarcoDanmakuCanvasView.swift"])

        # Window bounds memory & display sync preserved in MarcoMenuBarAndWindow.swift
        win_ext = all_swift["MarcoMenuBarAndWindow.swift"]
        for required in (
            "marco_movie/macos_window",
            "marco_macos_window_frame_v1",
            "getDisplayRefreshInfo",
            "onDisplayRefreshRateChanged",
            "MarcoMovieDisplayChanged",
            "pickLocalFile",
            "NSOpenPanel",
            "startAccessingSecurityScopedResource",
            "activateFileViewerSelecting",
            "marcoFlushLastNormalFrameOnTerminate",
            "marcoShutdownHeadlessEngine",
        ):
            self.assertIn(required, win_ext)

    def test_legacy_4429808_runner_double_upgrade_and_release_entitlements_strip(self):
        legacy_swift = """import Cocoa
import FlutterMacOS
import WebKit

class MainFlutterWindow: NSWindow {
  private var playbackActivity: NSObjectProtocol?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    self.titleVisibility = .hidden
    self.titlebarAppearsTransparent = true
    self.styleMask.insert(.fullSizeContentView)
    self.appearance = NSAppearance(named: .darkAqua)
    self.minSize = NSSize(width: 900, height: 600)
    super.awakeFromNib()
  }
}
"""
        release_with_debug = """<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
  <key>com.apple.security.app-sandbox</key>
  <true/>
  <key>com.apple.security.get-task-allow</key>
  <true/>
</dict>
</plist>
"""
        with tempfile.TemporaryDirectory(prefix="marco-macos-legacy-runner-") as tmp:
            fake_root = Path(tmp) / "macos_legacy"
            runner = fake_root / "macos" / "Runner"
            runner.mkdir(parents=True)
            window_swift = runner / "MainFlutterWindow.swift"
            window_swift.write_text(legacy_swift, encoding="utf-8")
            (runner / "AppDelegate.swift").write_text(SAMPLE_APP_DELEGATE, encoding="utf-8")
            (runner / "Release.entitlements").write_text(release_with_debug, encoding="utf-8")
            (runner / "DebugProfile.entitlements").write_text(release_with_debug, encoding="utf-8")
            (runner / "Info.plist").write_text(SAMPLE_INFO_PLIST, encoding="utf-8")

            orig_root = prepare_platform.ROOT
            try:
                prepare_platform.ROOT = fake_root
                prepare_platform.main()
                first_pass = window_swift.read_text(encoding="utf-8")
                prepare_platform.main()
                second_pass = window_swift.read_text(encoding="utf-8")
            finally:
                prepare_platform.ROOT = orig_root

            self.assertEqual(first_pass, second_pass, "Double upgrade of legacy Runner must be idempotent")
            self.assertNotIn("FlutterViewController", second_pass)
            self.assertNotIn("NSSize(width: 900, height: 600)", second_pass)
            self.assertNotIn("NSAppearance(named: .darkAqua)", second_pass)
            self.assertIn("NSSize(width: 720, height: 520)", second_pass)
            self.assertIn("allowHeadlessExecution: true", second_pass)
            self.assertIn("macosHeadlessCoreMain", second_pass)
            self.assertIn("NSHostingController", second_pass)
            self.assertEqual(second_pass.count("deinit {"), 1)

            rel_ent = (runner / "Release.entitlements").read_text(encoding="utf-8")
            dbg_ent = (runner / "DebugProfile.entitlements").read_text(encoding="utf-8")
            self.assertNotIn("com.apple.security.get-task-allow", rel_ent)
            self.assertIn("com.apple.security.get-task-allow", dbg_ent)

    def test_media_kit_video_cvdisplaylink_vsync_patch_idempotency(self):
        sample_texture_hw = """import FlutterMacOS
import OpenGL.GL
import OpenGL.GL3
public class TextureHW: NSObject {}
"""
        sample_video_output = """import FlutterMacOS
public class VideoOutput: NSObject {
  private var texture: ResizableTextureProtocol!
  private var disposed: Bool = false
  private func _init() {
    if enableHardwareAcceleration {
      texture = SafeResizableTexture(
        TextureHW(
          handle: handle,
          // Use `weak self` to prevent memory leaks
          updateCallback: { [weak self]() in
            guard let that = self else {
              return
            }
            that.updateCallback()
          }
        )
      )
    }
  }
  private func _updateCallback() {
    let size = videoSize

    if size.width == 0 || size.height == 0 {
      return
    }
    texture.render(size)
    DispatchQueue.main.sync { [weak self] in
      guard let that = self else { return }
      that.registry.textureFrameAvailable(that.textureId)
    }
  }
}
"""
        with tempfile.TemporaryDirectory(prefix="marco-mk-vsync-") as tmp:
            plugin_macos = Path(tmp) / "media_kit_video" / "macos"
            hw_path = plugin_macos / "Classes" / "plugin" / "TextureHW.swift"
            vo_path = plugin_macos / "Classes" / "plugin" / "common" / "VideoOutput.swift"
            hw_path.parent.mkdir(parents=True)
            vo_path.parent.mkdir(parents=True)
            hw_path.write_text(sample_texture_hw, encoding="utf-8")
            vo_path.write_text(sample_video_output, encoding="utf-8")

            changed_first = prepare_platform.patch_macos_media_kit_video_vsync(plugin_macos)
            self.assertTrue(changed_first)
            hw_first = hw_path.read_text(encoding="utf-8")
            vo_first = vo_path.read_text(encoding="utf-8")

            changed_second = prepare_platform.patch_macos_media_kit_video_vsync(plugin_macos)
            self.assertFalse(changed_second, "Second vsync patch pass must be a no-op")
            self.assertEqual(hw_first, hw_path.read_text(encoding="utf-8"))
            self.assertEqual(vo_first, vo_path.read_text(encoding="utf-8"))

            for token in (
                "CVDisplayLink",
                "MPV_RENDER_PARAM_ADVANCED_CONTROL",
                "mpv_render_context_update",
                "MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME",
                "mpv_render_context_report_swap",
                "MARCO_MPV_VSYNC_PACED",
                "MarcoMovieDisplayChanged",
                "endVsyncTick",
                "drainPendingUpdateWithoutRender",
            ):
                self.assertIn(token, hw_first)
            for token in (
                "private weak var hwTexture: TextureHW?",
                "hwTexture?.endVsyncTick()",
                "hwTexture?.drainPendingUpdateWithoutRender()",
                "lastRenderProducedFrame",
            ):
                self.assertIn(token, vo_first)


if __name__ == "__main__":
    unittest.main()

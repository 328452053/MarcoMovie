// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import AppKit
import CoreFoundation
import CoreVideo
import Darwin
import Foundation
import OpenGL
import OpenGL.GL3
import QuartzCore

// MARK: - libmpv C-ABI Constants (Client API v2 / mpv 0.36+)

let MPV_FORMAT_NONE: Int32 = 0
let MPV_FORMAT_STRING: Int32 = 1
let MPV_FORMAT_OSD_STRING: Int32 = 2
let MPV_FORMAT_FLAG: Int32 = 3
let MPV_FORMAT_INT64: Int32 = 4
let MPV_FORMAT_DOUBLE: Int32 = 5

let MPV_EVENT_NONE: Int32 = 0
let MPV_EVENT_SHUTDOWN: Int32 = 1
let MPV_EVENT_LOG_MESSAGE: Int32 = 2
let MPV_EVENT_GET_PROPERTY_REPLY: Int32 = 3
let MPV_EVENT_SET_PROPERTY_REPLY: Int32 = 4
let MPV_EVENT_COMMAND_REPLY: Int32 = 5
let MPV_EVENT_START_FILE: Int32 = 6
let MPV_EVENT_END_FILE: Int32 = 7
let MPV_EVENT_FILE_LOADED: Int32 = 8
let MPV_EVENT_SEEK: Int32 = 20
let MPV_EVENT_PLAYBACK_RESTART: Int32 = 21
let MPV_EVENT_PROPERTY_CHANGE: Int32 = 22

let MPV_END_FILE_REASON_EOF: Int32 = 0
let MPV_END_FILE_REASON_STOP: Int32 = 2
let MPV_END_FILE_REASON_QUIT: Int32 = 3
let MPV_END_FILE_REASON_ERROR: Int32 = 4
let MPV_END_FILE_REASON_REDIRECT: Int32 = 5

let MPV_RENDER_PARAM_INVALID: Int32 = 0
let MPV_RENDER_PARAM_API_TYPE: Int32 = 1
let MPV_RENDER_PARAM_OPENGL_INIT_PARAMS: Int32 = 2
let MPV_RENDER_PARAM_OPENGL_FBO: Int32 = 3
let MPV_RENDER_PARAM_FLIP_Y: Int32 = 4
let MPV_RENDER_PARAM_DEPTH: Int32 = 5
let MPV_RENDER_PARAM_ICC_PROFILE: Int32 = 6
let MPV_RENDER_PARAM_AMBIENT_LIGHT: Int32 = 7
let MPV_RENDER_PARAM_X11_DISPLAY: Int32 = 8
let MPV_RENDER_PARAM_WL_DISPLAY: Int32 = 9
let MPV_RENDER_PARAM_ADVANCED_CONTROL: Int32 = 10
let MPV_RENDER_PARAM_NEXT_FRAME_INFO: Int32 = 11
let MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME: Int32 = 12
let MPV_RENDER_PARAM_SKIP_RENDERING: Int32 = 13

let MPV_RENDER_UPDATE_FRAME: UInt64 = 1
let MPV_RENDER_API_TYPE_OPENGL: String = "opengl"

// MARK: - libmpv C-ABI Structs (LP64 macOS arm64 / x86_64)

struct MpvEvent {
  var event_id: Int32
  var error: Int32
  var reply_userdata: UInt64
  var data: UnsafeMutableRawPointer?
}

struct MpvEventProperty {
  var name: UnsafePointer<CChar>?
  var format: Int32
  var data: UnsafeMutableRawPointer?
}

struct MpvEventEndFile {
  var reason: Int32
  var error: Int32
  var playlist_entry_id: Int64
  var playlist_insert_id: Int64
  var playlist_insert_num_entries: Int32
}

struct MpvRenderParam {
  var type: Int32
  var data: UnsafeMutableRawPointer?

  init(type: Int32 = MPV_RENDER_PARAM_INVALID, data: UnsafeMutableRawPointer? = nil) {
    self.type = type
    self.data = data
  }
}

struct MpvOpenGLInitParams {
  var get_proc_address: (@convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?) -> UnsafeMutableRawPointer?)?
  var get_proc_address_ctx: UnsafeMutableRawPointer?
}

struct MpvOpenGLFBO {
  var fbo: Int32
  var w: Int32
  var h: Int32
  var internal_format: Int32
}

// MARK: - Dynamic libmpv Loader & Safe Swift Wrappers

final class MarcoLibmpvLibrary: @unchecked Sendable {
  /// Process-lifetime shared instance so `Mpv.framework` is dynamically loaded
  /// once and never `dlclose`d while Objective-C / CoreAudio / VideoToolbox
  /// runtime symbols remain registered.
  static let shared: MarcoLibmpvLibrary? = MarcoLibmpvLibrary()

  typealias MpvCreateFn = @convention(c) () -> OpaquePointer?
  typealias MpvInitializeFn = @convention(c) (OpaquePointer?) -> Int32
  typealias MpvTerminateDestroyFn = @convention(c) (OpaquePointer?) -> Void
  typealias MpvSetOptionStringFn = @convention(c) (OpaquePointer?, UnsafePointer<CChar>?, UnsafePointer<CChar>?) -> Int32
  typealias MpvSetPropertyStringFn = @convention(c) (OpaquePointer?, UnsafePointer<CChar>?, UnsafePointer<CChar>?) -> Int32
  typealias MpvSetPropertyFn = @convention(c) (OpaquePointer?, UnsafePointer<CChar>?, Int32, UnsafeMutableRawPointer?) -> Int32
  typealias MpvGetPropertyStringFn = @convention(c) (OpaquePointer?, UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?
  typealias MpvGetPropertyFn = @convention(c) (OpaquePointer?, UnsafePointer<CChar>?, Int32, UnsafeMutableRawPointer?) -> Int32
  typealias MpvObservePropertyFn = @convention(c) (OpaquePointer?, UInt64, UnsafePointer<CChar>?, Int32) -> Int32
  typealias MpvCommandFn = @convention(c) (OpaquePointer?, UnsafeMutablePointer<UnsafePointer<CChar>?>?) -> Int32
  typealias MpvCommandAsyncFn = @convention(c) (OpaquePointer?, UInt64, UnsafeMutablePointer<UnsafePointer<CChar>?>?) -> Int32
  typealias MpvWaitEventFn = @convention(c) (OpaquePointer?, Double) -> UnsafeRawPointer?
  typealias MpvWakeupFn = @convention(c) (OpaquePointer?) -> Void
  typealias MpvFreeFn = @convention(c) (UnsafeMutableRawPointer?) -> Void
  typealias MpvErrorStringFn = @convention(c) (Int32) -> UnsafePointer<CChar>?

  typealias MpvRenderUpdateCallbackFn = @convention(c) (UnsafeMutableRawPointer?) -> Void
  typealias MpvRenderContextCreateFn = @convention(c) (
    UnsafeMutablePointer<OpaquePointer?>?,
    OpaquePointer?,
    UnsafeMutableRawPointer?
  ) -> Int32
  typealias MpvRenderContextSetUpdateCallbackFn = @convention(c) (
    OpaquePointer?,
    MpvRenderUpdateCallbackFn?,
    UnsafeMutableRawPointer?
  ) -> Void
  typealias MpvRenderContextUpdateFn = @convention(c) (OpaquePointer?) -> UInt64
  typealias MpvRenderContextRenderFn = @convention(c) (
    OpaquePointer?,
    UnsafeMutableRawPointer?
  ) -> Int32
  typealias MpvRenderContextReportSwapFn = @convention(c) (OpaquePointer?) -> Void
  typealias MpvRenderContextFreeFn = @convention(c) (OpaquePointer?) -> Void

  private let dlHandle: UnsafeMutableRawPointer
  let loadedLibraryPath: String

  let mpv_create: MpvCreateFn
  let mpv_initialize: MpvInitializeFn
  let mpv_terminate_destroy: MpvTerminateDestroyFn
  let mpv_set_option_string: MpvSetOptionStringFn
  let mpv_set_property_string: MpvSetPropertyStringFn
  let mpv_set_property: MpvSetPropertyFn
  let mpv_get_property_string: MpvGetPropertyStringFn
  let mpv_get_property: MpvGetPropertyFn
  let mpv_observe_property: MpvObservePropertyFn
  let mpv_command: MpvCommandFn
  let mpv_command_async: MpvCommandAsyncFn
  let mpv_wait_event: MpvWaitEventFn
  let mpv_wakeup: MpvWakeupFn
  let mpv_free: MpvFreeFn
  let mpv_error_string: MpvErrorStringFn?

  let mpv_render_context_create: MpvRenderContextCreateFn
  let mpv_render_context_set_update_callback: MpvRenderContextSetUpdateCallbackFn
  let mpv_render_context_update: MpvRenderContextUpdateFn
  let mpv_render_context_render: MpvRenderContextRenderFn
  let mpv_render_context_report_swap: MpvRenderContextReportSwapFn
  let mpv_render_context_free: MpvRenderContextFreeFn

  init?() {
    var candidates: [String] = []
    if let frameworksURL = Bundle.main.privateFrameworksURL {
      candidates.append(frameworksURL.appendingPathComponent("Mpv.framework/Versions/A/Mpv").path)
      candidates.append(frameworksURL.appendingPathComponent("Mpv.framework/Mpv").path)
      candidates.append(frameworksURL.appendingPathComponent("libmpv.2.dylib").path)
      candidates.append(frameworksURL.appendingPathComponent("libmpv.dylib").path)
    }
    candidates.append("@rpath/Mpv.framework/Versions/A/Mpv")
    candidates.append("@rpath/Mpv.framework/Mpv")

    var openedHandle: UnsafeMutableRawPointer?
    var openedPath = ""
    for path in candidates {
      if let handle = dlopen(path, RTLD_NOW | RTLD_LOCAL) {
        openedHandle = handle
        openedPath = path
        break
      }
    }

    guard let rawHandle = openedHandle else {
      return nil
    }

    guard
      let fnCreate: MpvCreateFn = Self.resolveSymbol(rawHandle, "mpv_create"),
      let fnInitialize: MpvInitializeFn = Self.resolveSymbol(rawHandle, "mpv_initialize"),
      let fnTerminateDestroy: MpvTerminateDestroyFn = Self.resolveSymbol(rawHandle, "mpv_terminate_destroy"),
      let fnSetOptionString: MpvSetOptionStringFn = Self.resolveSymbol(rawHandle, "mpv_set_option_string"),
      let fnSetPropertyString: MpvSetPropertyStringFn = Self.resolveSymbol(rawHandle, "mpv_set_property_string"),
      let fnSetProperty: MpvSetPropertyFn = Self.resolveSymbol(rawHandle, "mpv_set_property"),
      let fnGetPropertyString: MpvGetPropertyStringFn = Self.resolveSymbol(rawHandle, "mpv_get_property_string"),
      let fnGetProperty: MpvGetPropertyFn = Self.resolveSymbol(rawHandle, "mpv_get_property"),
      let fnObserveProperty: MpvObservePropertyFn = Self.resolveSymbol(rawHandle, "mpv_observe_property"),
      let fnCommand: MpvCommandFn = Self.resolveSymbol(rawHandle, "mpv_command"),
      let fnCommandAsync: MpvCommandAsyncFn = Self.resolveSymbol(rawHandle, "mpv_command_async"),
      let fnWaitEvent: MpvWaitEventFn = Self.resolveSymbol(rawHandle, "mpv_wait_event"),
      let fnWakeup: MpvWakeupFn = Self.resolveSymbol(rawHandle, "mpv_wakeup"),
      let fnFree: MpvFreeFn = Self.resolveSymbol(rawHandle, "mpv_free"),
      let fnRenderCreate: MpvRenderContextCreateFn = Self.resolveSymbol(rawHandle, "mpv_render_context_create"),
      let fnRenderSetCallback: MpvRenderContextSetUpdateCallbackFn = Self.resolveSymbol(rawHandle, "mpv_render_context_set_update_callback"),
      let fnRenderUpdate: MpvRenderContextUpdateFn = Self.resolveSymbol(rawHandle, "mpv_render_context_update"),
      let fnRenderRender: MpvRenderContextRenderFn = Self.resolveSymbol(rawHandle, "mpv_render_context_render"),
      let fnRenderReportSwap: MpvRenderContextReportSwapFn = Self.resolveSymbol(rawHandle, "mpv_render_context_report_swap"),
      let fnRenderFree: MpvRenderContextFreeFn = Self.resolveSymbol(rawHandle, "mpv_render_context_free")
    else {
      dlclose(rawHandle)
      return nil
    }

    self.dlHandle = rawHandle
    self.loadedLibraryPath = openedPath
    self.mpv_create = fnCreate
    self.mpv_initialize = fnInitialize
    self.mpv_terminate_destroy = fnTerminateDestroy
    self.mpv_set_option_string = fnSetOptionString
    self.mpv_set_property_string = fnSetPropertyString
    self.mpv_set_property = fnSetProperty
    self.mpv_get_property_string = fnGetPropertyString
    self.mpv_get_property = fnGetProperty
    self.mpv_observe_property = fnObserveProperty
    self.mpv_command = fnCommand
    self.mpv_command_async = fnCommandAsync
    self.mpv_wait_event = fnWaitEvent
    self.mpv_wakeup = fnWakeup
    self.mpv_free = fnFree
    self.mpv_error_string = Self.resolveSymbol(rawHandle, "mpv_error_string")

    self.mpv_render_context_create = fnRenderCreate
    self.mpv_render_context_set_update_callback = fnRenderSetCallback
    self.mpv_render_context_update = fnRenderUpdate
    self.mpv_render_context_render = fnRenderRender
    self.mpv_render_context_report_swap = fnRenderReportSwap
    self.mpv_render_context_free = fnRenderFree
  }

  private static func resolveSymbol<T>(_ handle: UnsafeMutableRawPointer, _ name: String) -> T? {
    guard let sym = dlsym(handle, name) else { return nil }
    return unsafeBitCast(sym, to: T.self)
  }

  func errorMessage(for code: Int32) -> String {
    if let fn = mpv_error_string, let cStr = fn(code) {
      return String(cString: cStr)
    }
    return "mpv error (\(code))"
  }

  // MARK: - Safe Swift Helpers

  @discardableResult
  func setOptionString(_ handle: OpaquePointer, name: String, value: String) -> Int32 {
    name.withCString { cName in
      value.withCString { cVal in
        mpv_set_option_string(handle, cName, cVal)
      }
    }
  }

  @discardableResult
  func setPropertyString(_ handle: OpaquePointer, name: String, value: String) -> Int32 {
    name.withCString { cName in
      value.withCString { cVal in
        mpv_set_property_string(handle, cName, cVal)
      }
    }
  }

  func getPropertyString(_ handle: OpaquePointer, name: String) -> String? {
    guard let raw = name.withCString({ mpv_get_property_string(handle, $0) }) else {
      return nil
    }
    defer { mpv_free(UnsafeMutableRawPointer(raw)) }
    return String(cString: raw)
  }

  func getPropertyDouble(_ handle: OpaquePointer, name: String) -> Double? {
    var value: Double = 0
    let status = name.withCString { cName in
      withUnsafeMutablePointer(to: &value) { ptr in
        mpv_get_property(handle, cName, MPV_FORMAT_DOUBLE, UnsafeMutableRawPointer(ptr))
      }
    }
    return status >= 0 ? value : nil
  }

  func getPropertyInt64(_ handle: OpaquePointer, name: String) -> Int64? {
    var value: Int64 = 0
    let status = name.withCString { cName in
      withUnsafeMutablePointer(to: &value) { ptr in
        mpv_get_property(handle, cName, MPV_FORMAT_INT64, UnsafeMutableRawPointer(ptr))
      }
    }
    return status >= 0 ? value : nil
  }

  func getPropertyBool(_ handle: OpaquePointer, name: String) -> Bool? {
    var value: Int32 = 0
    let status = name.withCString { cName in
      withUnsafeMutablePointer(to: &value) { ptr in
        mpv_get_property(handle, cName, MPV_FORMAT_FLAG, UnsafeMutableRawPointer(ptr))
      }
    }
    return status >= 0 ? (value != 0) : nil
  }

  @discardableResult
  func setPropertyDouble(_ handle: OpaquePointer, name: String, value: Double) -> Int32 {
    var mutable = value
    return name.withCString { cName in
      withUnsafeMutablePointer(to: &mutable) { ptr in
        mpv_set_property(handle, cName, MPV_FORMAT_DOUBLE, UnsafeMutableRawPointer(ptr))
      }
    }
  }

  @discardableResult
  func setPropertyInt64(_ handle: OpaquePointer, name: String, value: Int64) -> Int32 {
    var mutable = value
    return name.withCString { cName in
      withUnsafeMutablePointer(to: &mutable) { ptr in
        mpv_set_property(handle, cName, MPV_FORMAT_INT64, UnsafeMutableRawPointer(ptr))
      }
    }
  }

  @discardableResult
  func setPropertyBool(_ handle: OpaquePointer, name: String, value: Bool) -> Int32 {
    var mutable: Int32 = value ? 1 : 0
    return name.withCString { cName in
      withUnsafeMutablePointer(to: &mutable) { ptr in
        mpv_set_property(handle, cName, MPV_FORMAT_FLAG, UnsafeMutableRawPointer(ptr))
      }
    }
  }

  @discardableResult
  func observeProperty(
    _ handle: OpaquePointer,
    name: String,
    format: Int32,
    userdata: UInt64 = 0
  ) -> Int32 {
    name.withCString { cName in
      mpv_observe_property(handle, userdata, cName, format)
    }
  }

  @discardableResult
  func command(_ handle: OpaquePointer, args: [String]) -> Int32 {
    var ownedStrings: [UnsafeMutablePointer<CChar>?] = args.map { strdup($0) }
    ownedStrings.append(nil)
    defer {
      for ptr in ownedStrings {
        if let ptr = ptr {
          free(ptr)
        }
      }
    }
    var constPtrs: [UnsafePointer<CChar>?] = ownedStrings.map { ptr in
      ptr.map { UnsafePointer($0) }
    }
    return constPtrs.withUnsafeMutableBufferPointer { buf in
      mpv_command(handle, buf.baseAddress)
    }
  }

  @discardableResult
  func commandAsync(_ handle: OpaquePointer, args: [String], replyUserdata: UInt64 = 0) -> Int32 {
    var ownedStrings: [UnsafeMutablePointer<CChar>?] = args.map { strdup($0) }
    ownedStrings.append(nil)
    defer {
      for ptr in ownedStrings {
        if let ptr = ptr {
          free(ptr)
        }
      }
    }
    var constPtrs: [UnsafePointer<CChar>?] = ownedStrings.map { ptr in
      ptr.map { UnsafePointer($0) }
    }
    return constPtrs.withUnsafeMutableBufferPointer { buf in
      mpv_command_async(handle, replyUserdata, buf.baseAddress)
    }
  }
}

// MARK: - Hardware-Accelerated OpenGL 3.2 Core CAOpenGLLayer + CVDisplayLink VSync

final class MarcoMpvOpenGLLayer: CAOpenGLLayer {
  private static let displayChangedNotification = Notification.Name("MarcoMovieDisplayChanged")
  private static let maxIdleTicksBeforeStop = 180

  private static let vsyncStateLock = NSLock()
  private static var latestVsyncPacedState: Bool?

  private static func setLatestVsyncPacedState(_ value: Bool?) {
    vsyncStateLock.lock()
    latestVsyncPacedState = value
    vsyncStateLock.unlock()
  }

  static func currentVsyncPacedOverride() -> Bool? {
    vsyncStateLock.lock()
    defer { vsyncStateLock.unlock() }
    return latestVsyncPacedState
  }

  /// Guards `mpvHandle`, `library`, `renderContext`, `activeCGLContext`,
  /// `pendingSwapForRenderedFrame`, and GL/mpv teardown.
  /// Lock ordering: NEVER acquire `vsyncLock` while holding `renderLock`, NEVER acquire
  /// `CGLLockContext` while holding `renderLock` (lock hierarchy is always CGLContext -> renderLock),
  /// and NEVER call `CVDisplayLinkStop` while holding either lock or on the CVDisplayLink callback thread.
  private let renderLock = NSLock()
  private var mpvHandle: OpaquePointer?
  private var library: MarcoLibmpvLibrary?
  private var renderContext: OpaquePointer?
  private var activeCGLContext: CGLContextObj?
  private var pendingSwapForRenderedFrame: Bool = false

  /// Guards CVDisplayLink state and wake/idle bookkeeping.
  private let vsyncLock = NSLock()
  private var displayLink: CVDisplayLink?
  private var displayObserver: NSObjectProtocol?
  private var vsyncPaced: Bool = false
  private var hasPendingUpdate: Bool = false
  private var frameRequestInFlight: Bool = false
  private var idleTickCount: Int = 0
  private var stopDisplayLinkScheduled: Bool = false
  private var isDetached: Bool = true

  var isVsyncPaced: Bool {
    vsyncLock.lock()
    let paced = vsyncPaced
    vsyncLock.unlock()
    return paced
  }

  override init() {
    super.init()
    configureDefaults()
  }

  override init(layer: Any) {
    super.init(layer: layer)
    configureDefaults()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    configureDefaults()
  }

  deinit
  {
    detach()
  }

  private func configureDefaults() {
    isAsynchronous = false
    needsDisplayOnBoundsChange = true
    isOpaque = true
    backgroundColor = NSColor.black.cgColor
    contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0
  }

  // MARK: - Attach / Detach Lifecycle

  func attach(mpvHandle: OpaquePointer, library: MarcoLibmpvLibrary) {
    detach()

    renderLock.lock()
    self.mpvHandle = mpvHandle
    self.library = library
    self.pendingSwapForRenderedFrame = false
    renderLock.unlock()

    vsyncLock.lock()
    self.isDetached = false
    self.hasPendingUpdate = true
    self.frameRequestInFlight = false
    self.idleTickCount = 0
    self.stopDisplayLinkScheduled = false
    vsyncLock.unlock()

    let paced = setupDisplayLinkIfNeeded()
    Self.setLatestVsyncPacedState(paced)

    DispatchQueue.main.async { [weak self] in
      self?.setNeedsDisplay()
    }
  }

  /// Thread-safe teardown that unregisters the mpv update callback BEFORE stopping `CVDisplayLink`
  /// (eliminating the `scheduleVsyncWake()` preemption race), clears the `CVDisplayLink` output callback,
  /// captures and clears GL/mpv state outside `CGLLockContext` (preventing AB-BA lock inversion),
  /// and frees `mpv_render_context` strictly BEFORE `mpv_terminate_destroy` runs.
  func detach() {
    vsyncLock.lock()
    let wasAlreadyDetached = isDetached
    isDetached = true
    hasPendingUpdate = false
    frameRequestInFlight = false
    idleTickCount = 0
    stopDisplayLinkScheduled = false
    vsyncPaced = false
    let link = displayLink
    displayLink = nil
    let observer = displayObserver
    displayObserver = nil
    vsyncLock.unlock()

    if !wasAlreadyDetached {
      Self.setLatestVsyncPacedState(nil)
    }

    if let observer = observer {
      NotificationCenter.default.removeObserver(observer)
    }

    renderLock.lock()
    let rc = renderContext
    let lib = library
    let ctx = activeCGLContext
    if rc != nil, lib != nil, let ctx = ctx {
      _ = CGLRetainContext(ctx)
    }
    renderContext = nil
    mpvHandle = nil
    library = nil
    activeCGLContext = nil
    pendingSwapForRenderedFrame = false
    renderLock.unlock()

    if let rc = rc, let lib = lib {
      lib.mpv_render_context_set_update_callback(rc, nil, nil)
    }

    if let link = link {
      if CVDisplayLinkIsRunning(link) {
        CVDisplayLinkStop(link)
      }
      _ = CVDisplayLinkSetOutputCallback(link, nil, nil)
      if CVDisplayLinkIsRunning(link) {
        CVDisplayLinkStop(link)
      }
    }

    if let rc = rc, let lib = lib {
      if let ctx = ctx {
        CGLLockContext(ctx)
        CGLSetCurrentContext(ctx)
        lib.mpv_render_context_free(rc)
        CGLSetCurrentContext(nil)
        CGLUnlockContext(ctx)
        CGLReleaseContext(ctx)
      } else {
        lib.mpv_render_context_free(rc)
      }
    }
  }

  func updateDisplay(_ displayID: CGDirectDisplayID) {
    vsyncLock.lock()
    let link = displayLink
    let detached = isDetached
    vsyncLock.unlock()
    guard !detached, let link = link else { return }
    CVDisplayLinkSetCurrentCGDisplay(link, displayID)
  }

  // MARK: - CGL Pixel Format & Context

  override func copyCGLPixelFormat(forDisplayMask mask: UInt32) -> CGLPixelFormatObj {
    let primaryAttrs: [CGLPixelFormatAttribute] = [
      kCGLPFAOpenGLProfile, CGLPixelFormatAttribute(rawValue: kCGLOGLPVersion_3_2_Core.rawValue),
      kCGLPFAAccelerated,
      kCGLPFADoubleBuffer,
      kCGLPFAColorSize, CGLPixelFormatAttribute(rawValue: 24),
      kCGLPFAAlphaSize, CGLPixelFormatAttribute(rawValue: 8),
      kCGLPFAAllowOfflineRenderers,
      kCGLPFASupportsAutomaticGraphicsSwitching,
      CGLPixelFormatAttribute(rawValue: 0),
    ]
    var pixelFormat: CGLPixelFormatObj?
    var virtualScreens: GLint = 0
    if CGLChoosePixelFormat(primaryAttrs, &pixelFormat, &virtualScreens) == kCGLNoError,
       let pf = pixelFormat {
      return pf
    }

    let fallbackAttrs: [CGLPixelFormatAttribute] = [
      kCGLPFAOpenGLProfile, CGLPixelFormatAttribute(rawValue: kCGLOGLPVersion_3_2_Core.rawValue),
      kCGLPFADoubleBuffer,
      kCGLPFAColorSize, CGLPixelFormatAttribute(rawValue: 24),
      kCGLPFAAllowOfflineRenderers,
      CGLPixelFormatAttribute(rawValue: 0),
    ]
    if CGLChoosePixelFormat(fallbackAttrs, &pixelFormat, &virtualScreens) == kCGLNoError,
       let pf = pixelFormat {
      return pf
    }

    return super.copyCGLPixelFormat(forDisplayMask: mask)
  }

  override func copyCGLContext(forPixelFormat pf: CGLPixelFormatObj) -> CGLContextObj {
    let ctx = super.copyCGLContext(forPixelFormat: pf)
    // CVDisplayLink and WindowServer already pace composition; avoid double VSync stalls inside CGL.
    var swapInterval: GLint = 0
    _ = CGLSetParameter(ctx, kCGLCPSwapInterval, &swapInterval)
    renderLock.lock()
    activeCGLContext = ctx
    renderLock.unlock()
    return ctx
  }

  override func releaseCGLContext(_ ctx: CGLContextObj) {
    renderLock.lock()
    var rcToFree: OpaquePointer?
    var libToFree: MarcoLibmpvLibrary?
    if activeCGLContext == ctx {
      rcToFree = renderContext
      libToFree = library
      renderContext = nil
      activeCGLContext = nil
      pendingSwapForRenderedFrame = false
    }
    renderLock.unlock()

    if let rc = rcToFree, let lib = libToFree {
      lib.mpv_render_context_set_update_callback(rc, nil, nil)
      CGLLockContext(ctx)
      CGLSetCurrentContext(ctx)
      lib.mpv_render_context_free(rc)
      CGLSetCurrentContext(nil)
      CGLUnlockContext(ctx)
    }

    super.releaseCGLContext(ctx)
  }

  // MARK: - OpenGL Frame Rendering

  override func canDraw(
    inCGLContext ctx: CGLContextObj,
    pixelFormat pf: CGLPixelFormatObj,
    forLayerTime t: CFTimeInterval,
    displayTime ts: UnsafePointer<CVTimeStamp>?
  ) -> Bool {
    guard bounds.width >= 1.0 && bounds.height >= 1.0 else {
      vsyncLock.lock()
      frameRequestInFlight = false
      vsyncLock.unlock()
      return false
    }
    vsyncLock.lock()
    let detached = isDetached
    if detached {
      frameRequestInFlight = false
      vsyncLock.unlock()
      return false
    }
    vsyncLock.unlock()

    renderLock.lock()
    let hasHandle = (mpvHandle != nil && library != nil)
    renderLock.unlock()
    if !hasHandle {
      vsyncLock.lock()
      frameRequestInFlight = false
      vsyncLock.unlock()
      return false
    }
    return true
  }

  override func draw(
    inCGLContext ctx: CGLContextObj,
    pixelFormat pf: CGLPixelFormatObj,
    forLayerTime t: CFTimeInterval,
    displayTime ts: UnsafePointer<CVTimeStamp>?
  ) {
    vsyncLock.lock()
    frameRequestInFlight = false
    let detached = isDetached
    let paced = vsyncPaced
    vsyncLock.unlock()

    var shouldWakeVsync = false
    CGLLockContext(ctx)
    CGLSetCurrentContext(ctx)
    renderLock.lock()

    if detached || mpvHandle == nil || library == nil {
      glClearColor(0.0, 0.0, 0.0, 1.0)
      glClear(GLbitfield(GL_COLOR_BUFFER_BIT))
      glFlush()
      super.draw(inCGLContext: ctx, pixelFormat: pf, forLayerTime: t, displayTime: ts)
      renderLock.unlock()
      CGLUnlockContext(ctx)
      return
    }

    activeCGLContext = ctx

    if let handle = mpvHandle, let lib = library {
      if renderContext == nil {
        shouldWakeVsync = createRenderContextLocked(
          handle: handle,
          library: lib,
          useAdvancedControl: paced
        )
        if let rc = renderContext {
          _ = lib.mpv_render_context_update(rc)
          pendingSwapForRenderedFrame = true
        }
      }

      if let rc = renderContext {
        var activeFbo: GLint = 0
        glGetIntegerv(GLenum(GL_FRAMEBUFFER_BINDING), &activeFbo)

        let scale = max(1.0, contentsScale)
        let pixelWidth = max(1, Int32((bounds.width * scale).rounded()))
        let pixelHeight = max(1, Int32((bounds.height * scale).rounded()))

        var fbo = MpvOpenGLFBO(
          fbo: Int32(activeFbo),
          w: pixelWidth,
          h: pixelHeight,
          internal_format: 0
        )
        var flipY: Int32 = 1
        var blockForTargetTime: Int32 = 0

        withUnsafeMutablePointer(to: &fbo) { fboPtr in
          withUnsafeMutablePointer(to: &flipY) { flipPtr in
            withUnsafeMutablePointer(to: &blockForTargetTime) { blockPtr in
              var params: [MpvRenderParam] = [
                MpvRenderParam(type: MPV_RENDER_PARAM_OPENGL_FBO, data: UnsafeMutableRawPointer(fboPtr)),
                MpvRenderParam(type: MPV_RENDER_PARAM_FLIP_Y, data: UnsafeMutableRawPointer(flipPtr)),
                MpvRenderParam(type: MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME, data: UnsafeMutableRawPointer(blockPtr)),
                MpvRenderParam(type: MPV_RENDER_PARAM_INVALID, data: nil),
              ]
              _ = params.withUnsafeMutableBufferPointer { buf in
                lib.mpv_render_context_render(rc, UnsafeMutableRawPointer(buf.baseAddress))
              }
            }
          }
        }

        glFlush()
        super.draw(inCGLContext: ctx, pixelFormat: pf, forLayerTime: t, displayTime: ts)

        let shouldReportSwap = paced && pendingSwapForRenderedFrame
        pendingSwapForRenderedFrame = false
        if shouldReportSwap {
          lib.mpv_render_context_report_swap(rc)
        }
      } else {
        glClearColor(0.0, 0.0, 0.0, 1.0)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT))
        glFlush()
        super.draw(inCGLContext: ctx, pixelFormat: pf, forLayerTime: t, displayTime: ts)
      }
    }

    renderLock.unlock()
    CGLUnlockContext(ctx)

    if shouldWakeVsync {
      scheduleVsyncWake()
    }
  }

  /// Must be called with `renderLock` and `CGLLockContext` held and CGL context current.
  @discardableResult
  private func createRenderContextLocked(
    handle: OpaquePointer,
    library: MarcoLibmpvLibrary,
    useAdvancedControl: Bool
  ) -> Bool {
    var glInitParams = MpvOpenGLInitParams(
      get_proc_address: { ctx, name in
        MarcoMpvOpenGLLayer.getOpenGLProcAddress(ctx, name)
      },
      get_proc_address_ctx: nil
    )
    var advancedControl: Int32 = useAdvancedControl ? 1 : 0
    var createdRC: OpaquePointer?
    var status: Int32 = -1

    MPV_RENDER_API_TYPE_OPENGL.withCString { apiCStr in
      let apiPtr = UnsafeMutableRawPointer(mutating: apiCStr)
      withUnsafeMutablePointer(to: &glInitParams) { initPtr in
        withUnsafeMutablePointer(to: &advancedControl) { advPtr in
          var params: [MpvRenderParam] = [
            MpvRenderParam(type: MPV_RENDER_PARAM_API_TYPE, data: apiPtr),
            MpvRenderParam(
              type: MPV_RENDER_PARAM_OPENGL_INIT_PARAMS,
              data: UnsafeMutableRawPointer(initPtr)
            ),
            MpvRenderParam(
              type: MPV_RENDER_PARAM_ADVANCED_CONTROL,
              data: UnsafeMutableRawPointer(advPtr)
            ),
            MpvRenderParam(type: MPV_RENDER_PARAM_INVALID, data: nil),
          ]
          status = params.withUnsafeMutableBufferPointer { buf in
            library.mpv_render_context_create(&createdRC, handle, UnsafeMutableRawPointer(buf.baseAddress))
          }
        }
      }
    }

    guard status >= 0, let rc = createdRC else {
      return false
    }
    self.renderContext = rc

    library.mpv_render_context_set_update_callback(
      rc,
      { ctx in
        guard let ctx = ctx else { return }
        let layer = Unmanaged<MarcoMpvOpenGLLayer>.fromOpaque(ctx).takeUnretainedValue()
        layer.scheduleVsyncWake()
      },
      Unmanaged.passUnretained(self).toOpaque()
    )

    return true
  }

  private static func getOpenGLProcAddress(
    _ ctx: UnsafeMutableRawPointer?,
    _ name: UnsafePointer<CChar>?
  ) -> UnsafeMutableRawPointer? {
    guard let name = name else { return nil }
    guard let symbol = CFStringCreateWithCString(
      kCFAllocatorDefault,
      name,
      CFStringEncoding(CFStringBuiltInEncodings.ASCII.rawValue)
    ) else {
      return nil
    }
    guard let bundle = CFBundleGetBundleWithIdentifier("com.apple.opengl" as CFString) else {
      return nil
    }
    return CFBundleGetFunctionPointerForName(bundle, symbol)
  }

  // MARK: - CVDisplayLink VSync Pacing

  private func setupDisplayLinkIfNeeded() -> Bool {
    vsyncLock.lock()
    if displayLink != nil {
      let paced = vsyncPaced
      vsyncLock.unlock()
      return paced
    }
    vsyncLock.unlock()

    var link: CVDisplayLink?
    var status: CVReturn = kCVReturnError
    if let screen = NSScreen.main ?? NSScreen.screens.first,
       let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
      let displayID = CGDirectDisplayID(num.uint32Value)
      status = CVDisplayLinkCreateWithCGDisplay(displayID, &link)
    }
    if status != kCVReturnSuccess || link == nil {
      status = CVDisplayLinkCreateWithActiveCGDisplays(&link)
    }
    guard status == kCVReturnSuccess, let created = link else {
      return false
    }

    let cbStatus = CVDisplayLinkSetOutputCallback(
      created,
      { (_, _, _, _, _, userInfo) -> CVReturn in
        guard let userInfo = userInfo else { return kCVReturnSuccess }
        let layer = Unmanaged<MarcoMpvOpenGLLayer>.fromOpaque(userInfo).takeUnretainedValue()
        layer.handleDisplayLinkTick()
        return kCVReturnSuccess
      },
      Unmanaged.passUnretained(self).toOpaque()
    )
    guard cbStatus == kCVReturnSuccess else {
      return false
    }

    let observer = NotificationCenter.default.addObserver(
      forName: Self.displayChangedNotification,
      object: nil,
      queue: .main
    ) { [weak self] note in
      guard let self = self,
            let num = note.userInfo?["displayID"] as? NSNumber else {
        return
      }
      self.updateDisplay(CGDirectDisplayID(num.uint32Value))
    }

    vsyncLock.lock()
    if isDetached {
      vsyncLock.unlock()
      _ = CVDisplayLinkSetOutputCallback(created, nil, nil)
      NotificationCenter.default.removeObserver(observer)
      return false
    }
    self.displayLink = created
    self.displayObserver = observer
    self.vsyncPaced = true
    vsyncLock.unlock()

    return true
  }

  private func scheduleVsyncWake() {
    vsyncLock.lock()
    if isDetached {
      vsyncLock.unlock()
      return
    }
    hasPendingUpdate = true
    idleTickCount = 0
    stopDisplayLinkScheduled = false
    let link = displayLink
    let paced = vsyncPaced
    vsyncLock.unlock()

    if let link = link, paced {
      if !CVDisplayLinkIsRunning(link) {
        CVDisplayLinkStart(link)
      }
    } else {
      DispatchQueue.main.async { [weak self] in
        self?.requestRedrawOnMainThread()
      }
    }
  }

  private func handleDisplayLinkTick() {
    vsyncLock.lock()
    if isDetached {
      let shouldDispatchStop = !stopDisplayLinkScheduled
      if shouldDispatchStop {
        stopDisplayLinkScheduled = true
      }
      vsyncLock.unlock()
      if shouldDispatchStop {
        DispatchQueue.main.async { [weak self] in
          self?.stopDisplayLinkIfIdleOrDetached()
        }
      }
      return
    }
    if frameRequestInFlight {
      vsyncLock.unlock()
      return
    }
    if !hasPendingUpdate && idleTickCount >= Self.maxIdleTicksBeforeStop {
      let shouldDispatchStop = !stopDisplayLinkScheduled
      if shouldDispatchStop {
        stopDisplayLinkScheduled = true
      }
      vsyncLock.unlock()
      if shouldDispatchStop {
        DispatchQueue.main.async { [weak self] in
          self?.stopDisplayLinkIfIdleOrDetached()
        }
      }
      return
    }
    let pendingBeforeCheck = hasPendingUpdate
    vsyncLock.unlock()

    renderLock.lock()
    let rc = renderContext
    let lib = library
    let hasHandle = (mpvHandle != nil)
    var updateFlags: UInt64 = 0
    if let rc = rc, let lib = lib {
      updateFlags = lib.mpv_render_context_update(rc)
      if (updateFlags & MPV_RENDER_UPDATE_FRAME) != 0 {
        pendingSwapForRenderedFrame = true
      }
    }
    renderLock.unlock()

    if rc == nil {
      if hasHandle && pendingBeforeCheck {
        vsyncLock.lock()
        hasPendingUpdate = false
        frameRequestInFlight = true
        idleTickCount = 0
        stopDisplayLinkScheduled = false
        vsyncLock.unlock()
        DispatchQueue.main.async { [weak self] in
          self?.requestRedrawOnMainThread()
        }
      } else {
        vsyncLock.lock()
        idleTickCount += 1
        let shouldDispatchStop = idleTickCount >= Self.maxIdleTicksBeforeStop && !stopDisplayLinkScheduled
        if shouldDispatchStop {
          stopDisplayLinkScheduled = true
        }
        vsyncLock.unlock()
        if shouldDispatchStop {
          DispatchQueue.main.async { [weak self] in
            self?.stopDisplayLinkIfIdleOrDetached()
          }
        }
      }
      return
    }

    if (updateFlags & MPV_RENDER_UPDATE_FRAME) != 0 {
      vsyncLock.lock()
      hasPendingUpdate = false
      frameRequestInFlight = true
      idleTickCount = 0
      stopDisplayLinkScheduled = false
      vsyncLock.unlock()
      DispatchQueue.main.async { [weak self] in
        self?.requestRedrawOnMainThread()
      }
    } else {
      vsyncLock.lock()
      hasPendingUpdate = false
      idleTickCount += 1
      let shouldDispatchStop = idleTickCount >= Self.maxIdleTicksBeforeStop && !stopDisplayLinkScheduled
      if shouldDispatchStop {
        stopDisplayLinkScheduled = true
      }
      vsyncLock.unlock()
      if shouldDispatchStop {
        DispatchQueue.main.async { [weak self] in
          self?.stopDisplayLinkIfIdleOrDetached()
        }
      }
    }
  }

  private func stopDisplayLinkIfIdleOrDetached() {
    vsyncLock.lock()
    stopDisplayLinkScheduled = false
    let link = displayLink
    let shouldStop = isDetached
      || (!hasPendingUpdate && !frameRequestInFlight && idleTickCount >= Self.maxIdleTicksBeforeStop)
    vsyncLock.unlock()

    if shouldStop, let link = link, CVDisplayLinkIsRunning(link) {
      CVDisplayLinkStop(link)
    }
  }

  private func requestRedrawOnMainThread() {
    vsyncLock.lock()
    let detached = isDetached
    vsyncLock.unlock()
    guard !detached else { return }
    setNeedsDisplay()
  }
}

// MARK: - Layer-Hosting NSView for libmpv Video Output

final class MarcoMpvVideoNSView: NSView {
  var mpvLayer: MarcoMpvOpenGLLayer? {
    layer as? MarcoMpvOpenGLLayer
  }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    configureView()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    configureView()
  }

  private func configureView() {
    wantsLayer = true
    layerContentsRedrawPolicy = .duringViewResize
    layerContentsPlacement = .scaleAxesIndependently
  }

  override func makeBackingLayer() -> CALayer {
    let glLayer = MarcoMpvOpenGLLayer()
    glLayer.contentsScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
    return glLayer
  }

  override var isOpaque: Bool { true }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
    mpvLayer?.contentsScale = scale
    mpvLayer?.setNeedsDisplay()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
    mpvLayer?.contentsScale = scale
    if let screen = window?.screen,
       let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
      mpvLayer?.updateDisplay(CGDirectDisplayID(num.uint32Value))
    }
    mpvLayer?.setNeedsDisplay()
  }
}

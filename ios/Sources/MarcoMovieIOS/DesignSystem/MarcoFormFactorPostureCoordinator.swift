// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Centralized Main-Actor Form-Factor & iPhone Duo 6-Posture Coordinator

import MarcoIOSCore
import ObjectiveC.runtime
import UIKit

/// Runtime-safe `@objc` delegate bridge for Apple's `UIHingeInteraction` (when available on foldable hardware).
/// Receives live hinge angle / posture / state callbacks and forwards them to `MarcoFormFactorPostureCoordinator`.
private final class MarcoHingeInteractionBridgeDelegate: NSObject {
    private weak var hostView: UIView?
    private let onHingeUpdate: @MainActor (UIView?) -> Void

    init(hostView: UIView, onHingeUpdate: @escaping @MainActor (UIView?) -> Void) {
        self.hostView = hostView
        self.onHingeUpdate = onHingeUpdate
        super.init()
    }

    private func dispatchUpdate() {
        let view = hostView
        let callback = onHingeUpdate
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                callback(view)
            }
        } else {
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    callback(view)
                }
            }
        }
    }

    @objc(hingeInteraction:didUpdateHingeAngle:)
    func hingeInteraction(_ interaction: AnyObject, didUpdateHingeAngle angle: CGFloat) {
        _ = interaction
        _ = angle
        dispatchUpdate()
    }

    @objc(hingeInteractionDidChange:)
    func hingeInteractionDidChange(_ interaction: AnyObject) {
        _ = interaction
        dispatchUpdate()
    }

    @objc(hingeInteraction:didUpdatePosture:)
    func hingeInteraction(_ interaction: AnyObject, didUpdatePosture posture: Int) {
        _ = interaction
        _ = posture
        dispatchUpdate()
    }

    @objc(hingeInteraction:didChangeState:)
    func hingeInteraction(_ interaction: AnyObject, didChangeState state: AnyObject?) {
        _ = interaction
        _ = state
        dispatchUpdate()
    }

    @objc(hingeInteractionDidUpdate:)
    func hingeInteractionDidUpdate(_ interaction: AnyObject) {
        _ = interaction
        dispatchUpdate()
    }
}

/// Centralized main-actor coordinator resolving live UIKit form-factor snapshots for iPhone,
/// foldable iPhone Duo (all 6 hardware postures), and iPadOS canvases.
///
/// Queries live `UIView.reservedRegions(kind:options:)` via safe Objective-C runtime bridging on BOTH
/// `UIWindow` and root `UIView` (distinguishing active `.division` 40pt fold creases from `.occlusion`
/// camera/status regions and NEVER caching empty probe results), attaches `UIHingeInteraction` when present,
/// and combines `traitCollection.verticalBarEdge` with asymmetric physical `safeAreaInsets`
/// (`safeLeft >= 56 -> .leading`, `safeRight >= 56 -> .trailing`).
@MainActor
public final class MarcoFormFactorPostureCoordinator {
    public static let shared = MarcoFormFactorPostureCoordinator()

    private static var hingeBridgeAssociatedKey: UInt8 = 0
    private static var hingeInteractionAssociatedKey: UInt8 = 0

    /// Launch-argument / automated test-driven posture override.
    public private(set) var simulatedOverride: MarcoSimulatedPostureOverride?

    /// Active posture override applied during geometry resolution (test/CLI harness only; never user preference).
    public var effectiveOverride: MarcoSimulatedPostureOverride? {
        simulatedOverride
    }

    private init() {
        self.simulatedOverride = MarcoSimulatedPostureOverride.parse(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment
        )
    }

    /// Sets or clears a runtime simulated posture override (automated simulator tests) and broadcasts `.marcoDevicePostureDidChange`.
    public func setSimulatedOverride(_ override: MarcoSimulatedPostureOverride?) {
        simulatedOverride = override
        NotificationCenter.default.post(name: .marcoDevicePostureDidChange, object: self)
    }

    /// Resets any simulated posture override back to `nil` and broadcasts `.marcoDevicePostureDidChange`.
    public func clearSimulatedOverride() {
        simulatedOverride = nil
        NotificationCenter.default.post(name: .marcoDevicePostureDidChange, object: self)
    }

    /// Broadcasts a live hardware posture re-evaluation signal (called by `UIHingeInteraction`,
    /// `viewDidLayoutSubviews`, and trait change callbacks — never skips due to cached empty probes).
    public func notifyHardwarePostureMayHaveChanged(from view: UIView? = nil) {
        _ = view
        NotificationCenter.default.post(name: .marcoDevicePostureDidChange, object: self)
    }

    // MARK: - Live Hardware Hinge Interaction & Trait Monitoring

    /// Attaches a runtime-bridged `UIHingeInteraction` to `view` (and its `window` if attached) whenever
    /// running on foldable hardware whose UIKit exposes `UIHingeInteraction`. Idempotent per view.
    public func attachLivePostureMonitoring(to view: UIView) {
        installHingeInteractionIfAvailable(on: view)
        if let window = view.window, window !== view {
            installHingeInteractionIfAvailable(on: window)
        }
    }

    private func installHingeInteractionIfAvailable(on view: UIView) {
        if objc_getAssociatedObject(view, &Self.hingeInteractionAssociatedKey) != nil {
            return
        }
        guard let interactionClass: AnyClass = NSClassFromString("UIHingeInteraction")
            ?? NSClassFromString("_UIHingeInteraction"),
              let nsObjectClass = interactionClass as? NSObject.Type
        else {
            return
        }

        let delegate = MarcoHingeInteractionBridgeDelegate(hostView: view) { [weak self] sourceView in
            self?.notifyHardwarePostureMayHaveChanged(from: sourceView)
        }

        let initWithDelegateSel = NSSelectorFromString("initWithDelegate:")
        let setDelegateSel = NSSelectorFromString("setDelegate:")
        let instance: NSObject?

        if nsObjectClass.instancesRespond(to: initWithDelegateSel),
           let allocated = nsObjectClass.perform(NSSelectorFromString("alloc"))?.takeRetainedValue() as? NSObject,
           let method = class_getInstanceMethod(interactionClass, initWithDelegateSel) {
            typealias InitDelegateIMP = @convention(c) (AnyObject, Selector, AnyObject) -> Unmanaged<AnyObject>?
            let imp = unsafeBitCast(method_getImplementation(method), to: InitDelegateIMP.self)
            instance = imp(allocated, initWithDelegateSel, delegate)?.takeRetainedValue() as? NSObject
        } else {
            let plain = nsObjectClass.init()
            if plain.responds(to: setDelegateSel),
               let method = class_getInstanceMethod(interactionClass, setDelegateSel) {
                typealias SetDelegateIMP = @convention(c) (AnyObject, Selector, AnyObject?) -> Void
                let imp = unsafeBitCast(method_getImplementation(method), to: SetDelegateIMP.self)
                imp(plain, setDelegateSel, delegate)
            }
            instance = plain
        }

        guard let interactionObj = instance, let uiInteraction = interactionObj as? UIInteraction else {
            return
        }

        view.addInteraction(uiInteraction)
        objc_setAssociatedObject(
            view,
            &Self.hingeBridgeAssociatedKey,
            delegate,
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC
        )
        objc_setAssociatedObject(
            view,
            &Self.hingeInteractionAssociatedKey,
            interactionObj,
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC
        )
    }

    // MARK: - Snapshot Resolution

    /// Resolves a live `MarcoPostureSnapshot` directly from explicit window bounds, trait collection,
    /// safe areas, and optional scene/window/rootView handles for runtime-safe foldable SDK reflection.
    /// Never caches empty `reservedRegions` results.
    public func snapshot(
        for size: CGSize,
        traitCollection: UITraitCollection,
        safeAreaInsets: UIEdgeInsets = .zero,
        windowScene: UIWindowScene? = nil,
        window: UIWindow? = nil,
        rootView: UIView? = nil
    ) -> MarcoPostureSnapshot {
        let isPadIdiom: Bool = {
            switch traitCollection.userInterfaceIdiom {
            case .pad:
                return true
            case .unspecified:
                return UIDevice.current.userInterfaceIdiom == .pad
            default:
                return false
            }
        }()

        let resolvedWindowScene = windowScene ?? window?.windowScene
        let detectedRegions = probeReservedRegions(
            from: resolvedWindowScene,
            window: window,
            rootView: rootView ?? window?.rootViewController?.view,
            bounds: size
        )
        let detectedVerticalBarEdge = probeVerticalBarEdge(
            from: traitCollection,
            windowScene: resolvedWindowScene,
            safeAreaInsets: safeAreaInsets,
            detectedRegions: detectedRegions,
            bounds: size
        )

        let metrics = DuoPostureLayoutMath.resolvePosture(
            boundsWidth: Double(size.width),
            boundsHeight: Double(size.height),
            isPadIdiom: isPadIdiom,
            horizontalRegular: traitCollection.horizontalSizeClass == .regular,
            verticalCompact: traitCollection.verticalSizeClass == .compact,
            safeAreaTop: Double(safeAreaInsets.top),
            safeAreaBottom: Double(safeAreaInsets.bottom),
            safeAreaLeft: Double(safeAreaInsets.left),
            safeAreaRight: Double(safeAreaInsets.right),
            hingeWidth: DuoPostureLayoutMath.defaultVerticalHingeWidth,
            detectedVerticalBarEdge: detectedVerticalBarEdge,
            detectedReservedRegions: detectedRegions,
            simulatedOverride: effectiveOverride
        )
        return MarcoPostureSnapshot(metrics: metrics)
    }

    /// Resolves a live `MarcoPostureSnapshot` for a `UIViewController`, automatically extracting its
    /// owning `UIWindow`, `UIWindowScene`, root `UIView`, and physical `safeAreaInsets`.
    public func snapshot(
        for viewController: UIViewController,
        overrideSize: CGSize? = nil
    ) -> MarcoPostureSnapshot {
        let resolvedWindow: UIWindow? = {
            if viewController.isViewLoaded, let attachedWindow = viewController.view.window {
                return attachedWindow
            }
            let activeWindows = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
            return activeWindows.first(where: { $0.isKeyWindow }) ?? activeWindows.first
        }()
        let resolvedWindowScene = resolvedWindow?.windowScene

        let resolvedSize: CGSize = {
            if let overrideSize, overrideSize.width > 0, overrideSize.height > 0 {
                return overrideSize
            }
            if viewController.isViewLoaded {
                let viewSize = viewController.view.bounds.size
                if viewSize.width > 0, viewSize.height > 0 {
                    return viewSize
                }
            }
            if let windowSize = resolvedWindow?.bounds.size,
               windowSize.width > 0, windowSize.height > 0 {
                return windowSize
            }
            if let sceneBounds = resolvedWindowScene?.screen.bounds.size,
               sceneBounds.width > 0, sceneBounds.height > 0 {
                return sceneBounds
            }
            return UIScreen.main.bounds.size
        }()

        // Always read physical window safeAreaInsets (excluding app-injected additionalSafeAreaInsets)
        // so vertical dock and top/bottom clearances never feed back into themselves.
        let resolvedSafeAreaInsets: UIEdgeInsets = {
            if let windowInsets = resolvedWindow?.safeAreaInsets {
                return windowInsets
            }
            if viewController.isViewLoaded {
                let vInsets = viewController.view.safeAreaInsets
                let add = viewController.additionalSafeAreaInsets
                return UIEdgeInsets(
                    top: max(0, vInsets.top - add.top),
                    left: max(0, vInsets.left - add.left),
                    bottom: max(0, vInsets.bottom - add.bottom),
                    right: max(0, vInsets.right - add.right)
                )
            }
            return .zero
        }()

        let resolvedRootView: UIView? = {
            if let root = resolvedWindow?.rootViewController?.view {
                return root
            }
            return viewController.isViewLoaded ? viewController.view : nil
        }()

        return snapshot(
            for: resolvedSize,
            traitCollection: viewController.traitCollection,
            safeAreaInsets: resolvedSafeAreaInsets,
            windowScene: resolvedWindowScene,
            window: resolvedWindow,
            rootView: resolvedRootView
        )
    }

    // MARK: - Runtime-Safe ObjC Reflection Helpers (Zero Private Header Dependencies)

    /// Safely inspects `traitCollection` and `windowScene` for `verticalBarEdge` (`.none`/`.leading`/`.trailing`)
    /// and combines it with asymmetric physical `safeAreaInsets` (`safeLeft >= 56 -> .leading`, `safeRight >= 56 -> .trailing`).
    public func probeVerticalBarEdge(
        from traitCollection: UITraitCollection,
        windowScene: UIWindowScene?,
        safeAreaInsets: UIEdgeInsets = .zero,
        detectedRegions: [DuoReservedRegion] = [],
        bounds: CGSize = .zero
    ) -> DuoVerticalBarEdge? {
        // 1. Authoritative physical asymmetric safe-area check (distinguishes outer landscape left vs right rotation
        //    and avoids standard iPhone symmetric 59/59 Dynamic Island false positives).
        if let physicalEdge = DuoPostureLayoutMath.inferAsymmetricVerticalBarEdge(
            safeAreaLeft: Double(safeAreaInsets.left),
            safeAreaRight: Double(safeAreaInsets.right)
        ) {
            return physicalEdge
        }

        // 2. Runtime traitCollection.verticalBarEdge / windowScene.verticalBarEdge reflection.
        let candidateTargets: [NSObject] = [traitCollection] + (windowScene.map { [$0] } ?? [])
        let candidateKeys = ["verticalBarEdge", "preferredVerticalBarEdge"]

        for target in candidateTargets {
            for key in candidateKeys {
                let selector = NSSelectorFromString(key)
                guard target.responds(to: selector) else { continue }
                if let raw = invokeZeroArgOrKVC(target: target, key: key, selector: selector),
                   let edge = parseVerticalBarEdge(raw, safeAreaInsets: safeAreaInsets) {
                    return edge
                }
            }
        }

        // 3. Occlusion region side-edge hint (if a side occlusion bar hugs leading or trailing edge).
        if bounds.width > 0.0, bounds.height > 0.0 {
            let w = Double(bounds.width)
            for region in detectedRegions where region.kind == .topRightCameraOrDynamicIsland {
                let r = region.rect
                if r.minX <= 8.0 && r.maxX <= min(124.0, w * 0.35) && r.height >= 40.0 {
                    return .leading
                }
                if r.maxX >= w - 8.0 && r.minX >= max(w - 124.0, w * 0.65) && r.height >= 40.0 {
                    return .trailing
                }
            }
        }

        return nil
    }

    /// Live-probes `UIView.reservedRegions(kind:options:)` on BOTH `window` and `rootView` (plus fallback
    /// `windowScene` properties), distinguishing active `.division` 40pt fold creases from `.occlusion`
    /// camera/status regions. NEVER caches empty probe results.
    public func probeReservedRegions(
        from windowScene: UIWindowScene?,
        window: UIWindow?,
        rootView: UIView? = nil,
        bounds: CGSize
    ) -> [DuoReservedRegion] {
        guard bounds.width > 0, bounds.height > 0 else { return [] }

        var collected: [DuoReservedRegion] = []
        var seen = Set<DuoReservedRegion>()

        func appendClassified(
            from raw: Any,
            sourceView: UIView?,
            queryKindHint: ReservedRegionQueryKindHint
        ) {
            let elements = extractSequenceElements(from: raw)
            for element in elements {
                let sourceObj = element as? NSObject
                // Reject explicitly inactive `.division` regions (e.g. unfolded flat screen reporting inactive hinge).
                if let sourceObj, isRegionExplicitlyInactive(sourceObj) {
                    continue
                }
                guard let rawRect = extractCGRect(from: element) else { continue }
                let windowRect: CGRect
                if let sourceView, let window, sourceView !== window {
                    windowRect = sourceView.convert(rawRect, to: window)
                } else {
                    windowRect = rawRect
                }
                guard let region = classifyReservedRegion(
                    rect: windowRect,
                    sourceObject: sourceObj,
                    queryKindHint: queryKindHint,
                    bounds: bounds
                ) else { continue }
                if seen.insert(region).inserted {
                    collected.append(region)
                }
            }
        }

        // 1. Primary V22 bridge: live UIView.reservedRegions(kind:options:) on BOTH window and root UIView.
        var candidateViews: [UIView] = []
        if let window {
            candidateViews.append(window)
        }
        if let root = rootView ?? window?.rootViewController?.view,
           !candidateViews.contains(where: { $0 === root }) {
            candidateViews.append(root)
        }

        for view in candidateViews {
            let results = invokeUIViewReservedRegionsBridge(on: view)
            for (rawCollection, kindHint) in results {
                appendClassified(from: rawCollection, sourceView: view, queryKindHint: kindHint)
            }
        }

        // 2. Fallback 0-arg KVC properties on windowScene, window, and rootView.
        var fallbackTargets: [(NSObject, UIView?)] = []
        if let windowScene {
            fallbackTargets.append((windowScene, nil))
        }
        for view in candidateViews {
            fallbackTargets.append((view, view))
        }

        let fallbackKeys = [
            "reservedRegions",
            "foldingReservedRegions",
            "displayReservedRegions",
        ]
        for (target, sourceView) in fallbackTargets {
            for key in fallbackKeys {
                let selector = NSSelectorFromString(key)
                guard target.responds(to: selector) else { continue }
                guard let raw = invokeZeroArgOrKVC(target: target, key: key, selector: selector) else { continue }
                appendClassified(from: raw, sourceView: sourceView, queryKindHint: .unknown)
            }
        }

        return collected
    }

    // MARK: - Objective-C Runtime Bridge for UIView.reservedRegions(kind:options:)

    private enum ReservedRegionQueryKindHint {
        case unknown
        case occlusion
        case division
    }

    private func invokeUIViewReservedRegionsBridge(on view: UIView) -> [(Any, ReservedRegionQueryKindHint)] {
        var results: [(Any, ReservedRegionQueryKindHint)] = []
        let viewClass: AnyClass = type(of: view)

        // Probe 2-argument selectors: UIView.reservedRegions(kind:options:)
        let twoArgSelectors = [
            "reservedRegionsWithKind:options:",
            "reservedRegionsOfKind:options:",
            "reservedRegionsForKind:options:",
            "reservedRegionsKind:options:",
        ]
        var matchedParameterized = false
        for selectorName in twoArgSelectors {
            let sel = NSSelectorFromString(selectorName)
            guard view.responds(to: sel),
                  let method = class_getInstanceMethod(viewClass, sel),
                  method_getNumberOfArguments(method) == 4
            else { continue }

            guard isObjectReturn(method),
                  let arg2Type = copyArgType(method, index: 2),
                  let arg3Type = copyArgType(method, index: 3),
                  isIntegerEncoding(arg2Type),
                  isIntegerEncoding(arg3Type)
            else { continue }

            matchedParameterized = true
            typealias TwoArgIMP = @convention(c) (AnyObject, Selector, Int, Int) -> Unmanaged<AnyObject>?
            let imp = unsafeBitCast(method_getImplementation(method), to: TwoArgIMP.self)

            // Query option 0 (default/active) and option 1 (active-only/include-all) across enum & bitmask kinds:
            // kind 0 / 1 / 2 cover 0-based enum (.occlusion/.division) and 1-based bitmasks (1<<0, 1<<1).
            let kindProbes: [(Int, ReservedRegionQueryKindHint)] = [
                (0, .unknown),
                (1, .unknown),
                (2, .unknown),
            ]
            for options in [0, 1] {
                var gotAnyForOption = false
                for (kindRaw, hint) in kindProbes {
                    if let obj = imp(view, sel, kindRaw, options)?.takeUnretainedValue() {
                        let elements = extractSequenceElements(from: obj)
                        if !elements.isEmpty {
                            gotAnyForOption = true
                            results.append((elements, hint))
                        }
                    }
                }
                if gotAnyForOption {
                    break
                }
            }
            break
        }

        // Probe 1-argument selectors: UIView.reservedRegions(kind:)
        if !matchedParameterized {
            let oneArgSelectors = [
                "reservedRegionsWithKind:",
                "reservedRegionsOfKind:",
                "reservedRegionsForKind:",
            ]
            for selectorName in oneArgSelectors {
                let sel = NSSelectorFromString(selectorName)
                guard view.responds(to: sel),
                      let method = class_getInstanceMethod(viewClass, sel),
                      method_getNumberOfArguments(method) == 3
                else { continue }

                guard isObjectReturn(method),
                      let arg2Type = copyArgType(method, index: 2),
                      isIntegerEncoding(arg2Type)
                else { continue }

                typealias OneArgIMP = @convention(c) (AnyObject, Selector, Int) -> Unmanaged<AnyObject>?
                let imp = unsafeBitCast(method_getImplementation(method), to: OneArgIMP.self)
                for kindRaw in [0, 1, 2] {
                    if let obj = imp(view, sel, kindRaw)?.takeUnretainedValue() {
                        let elements = extractSequenceElements(from: obj)
                        if !elements.isEmpty {
                            results.append((elements, .unknown))
                        }
                    }
                }
                break
            }
        }

        return results
    }

    private func invokeZeroArgOrKVC(target: NSObject, key: String, selector: Selector) -> Any? {
        if let method = class_getInstanceMethod(type(of: target), selector),
           method_getNumberOfArguments(method) == 2 {
            let retType = copyReturnType(method)
            if let retType, retType.hasPrefix("@") {
                typealias ZeroArgObjIMP = @convention(c) (AnyObject, Selector) -> Unmanaged<AnyObject>?
                let imp = unsafeBitCast(method_getImplementation(method), to: ZeroArgObjIMP.self)
                return imp(target, selector)?.takeUnretainedValue()
            }
            if let retType, isIntegerEncoding(retType) {
                typealias ZeroArgIntIMP = @convention(c) (AnyObject, Selector) -> Int
                let imp = unsafeBitCast(method_getImplementation(method), to: ZeroArgIntIMP.self)
                return NSNumber(value: imp(target, selector))
            }
        }
        return target.value(forKey: key)
    }

    private func isObjectReturn(_ method: Method) -> Bool {
        guard let ret = copyReturnType(method) else { return false }
        return ret.hasPrefix("@")
    }

    private func copyReturnType(_ method: Method) -> String? {
        guard let cStr = method_copyReturnType(method) else { return nil }
        defer { free(cStr) }
        return String(cString: cStr)
    }

    private func copyArgType(_ method: Method, index: UInt32) -> String? {
        guard let cStr = method_copyArgumentType(method, index) else { return nil }
        defer { free(cStr) }
        return String(cString: cStr)
    }

    private func isIntegerEncoding(_ encoding: String) -> Bool {
        guard let first = encoding.first else { return false }
        return first == "q" || first == "Q" || first == "l" || first == "L"
            || first == "i" || first == "I" || first == "s" || first == "S"
            || first == "c" || first == "C" || first == "B"
    }

    // MARK: - Private Reflection Parsing

    private func parseVerticalBarEdge(_ raw: Any, safeAreaInsets: UIEdgeInsets) -> DuoVerticalBarEdge? {
        if let text = raw as? String {
            switch text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "leading", "left", "minx":
                return .leading
            case "trailing", "right", "maxx":
                return .trailing
            case "none", "0":
                return .none
            default:
                return nil
            }
        }
        if let number = raw as? NSNumber {
            let value = number.intValue
            if value == 0 {
                return .none
            }
            // Disambiguate UIRectEdge/NSDirectionalRectEdge (left/leading=2, right/trailing=8)
            // vs 3-case enum (none=0, leading=1, trailing=2) using physical safe area when present.
            if value == 8 {
                return .trailing
            }
            if value == 1 {
                if safeAreaInsets.right >= CGFloat(DuoPostureLayoutMath.asymmetricSafeEdgeThreshold)
                    && safeAreaInsets.right > safeAreaInsets.left {
                    return .trailing
                }
                return .leading
            }
            if value == 2 {
                if safeAreaInsets.left >= CGFloat(DuoPostureLayoutMath.asymmetricSafeEdgeThreshold)
                    && safeAreaInsets.left > safeAreaInsets.right {
                    return .leading
                }
                return .trailing
            }
            if value > 0 {
                return .trailing
            }
        }
        return nil
    }

    private func isRegionExplicitlyInactive(_ obj: NSObject) -> Bool {
        for activeKey in ["isActive", "active", "isDividing", "isEnabled"] {
            let sel = NSSelectorFromString(activeKey)
            guard obj.responds(to: sel) else { continue }
            if let method = class_getInstanceMethod(type(of: obj), sel),
               method_getNumberOfArguments(method) == 2 {
                typealias BoolIMP = @convention(c) (AnyObject, Selector) -> ObjCBool
                let imp = unsafeBitCast(method_getImplementation(method), to: BoolIMP.self)
                if !imp(obj, sel).boolValue {
                    return true
                }
                return false
            }
            if let num = obj.value(forKey: activeKey) as? NSNumber {
                return !num.boolValue
            }
        }
        return false
    }

    private func extractSequenceElements(from raw: Any) -> [Any] {
        if let array = raw as? [Any] {
            return array
        }
        if let nsArray = raw as? NSArray {
            return nsArray.map { $0 }
        }
        if let nsSet = raw as? NSSet {
            return nsSet.allObjects
        }
        return []
    }

    private func extractCGRect(from element: Any) -> CGRect? {
        if let value = element as? NSValue, let rect = cgRect(from: value) {
            return rect
        }
        if let obj = element as? NSObject {
            for rectKey in ["rect", "frame", "bounds", "cgRect", "regionRect"] {
                let sel = NSSelectorFromString(rectKey)
                guard obj.responds(to: sel), let rawVal = obj.value(forKey: rectKey) else {
                    continue
                }
                if let value = rawVal as? NSValue, let rect = cgRect(from: value) {
                    return rect
                }
            }
        }
        if let dict = element as? [String: Any],
           let x = numericDouble(dict["x"]),
           let y = numericDouble(dict["y"]),
           let width = numericDouble(dict["width"]),
           let height = numericDouble(dict["height"]) {
            return CGRect(x: x, y: y, width: width, height: height)
        }
        return nil
    }

    private func cgRect(from value: NSValue) -> CGRect? {
        let encoding = String(cString: value.objCType)
        guard encoding.hasPrefix("{CGRect=") else { return nil }
        let rect = value.cgRectValue
        guard rect.origin.x.isFinite,
              rect.origin.y.isFinite,
              rect.size.width.isFinite,
              rect.size.height.isFinite,
              rect.size.width > 0,
              rect.size.height > 0
        else {
            return nil
        }
        return rect
    }

    private func numericDouble(_ raw: Any?) -> Double? {
        if let num = raw as? NSNumber {
            let d = num.doubleValue
            return d.isFinite ? d : nil
        }
        return nil
    }

    private func classifyReservedRegion(
        rect: CGRect,
        sourceObject: NSObject?,
        queryKindHint: ReservedRegionQueryKindHint,
        bounds: CGSize
    ) -> DuoReservedRegion? {
        let w = Double(bounds.width)
        let h = Double(bounds.height)
        guard w > 0.0, h > 0.0 else { return nil }

        let layoutRect = DuoLayoutRect(
            x: Double(rect.origin.x),
            y: Double(rect.origin.y),
            width: Double(rect.size.width),
            height: Double(rect.size.height)
        )
        guard !layoutRect.isEmpty else { return nil }

        // 1. Explicit semantic kind hint on the reflected region object (distinguishes `.division` vs `.occlusion`).
        if let obj = sourceObject {
            for kindKey in ["kind", "type", "regionKind", "identifier"] {
                let sel = NSSelectorFromString(kindKey)
                guard obj.responds(to: sel), let rawVal = obj.value(forKey: kindKey) else {
                    continue
                }
                if let rawKind = rawVal as? String {
                    let lowered = rawKind.lowercased()
                    if lowered.contains("occlusion") || lowered.contains("camera") || lowered.contains("island") || lowered.contains("cutout") || lowered.contains("status") {
                        return DuoReservedRegion(kind: .topRightCameraOrDynamicIsland, rect: layoutRect)
                    }
                    if lowered.contains("division") || lowered.contains("fold") || lowered.contains("hinge") || lowered.contains("crease") || lowered.contains("horizontal") || lowered.contains("tabletop") || lowered.contains("vertical") || lowered.contains("book") {
                        if lowered.contains("horizontal") || lowered.contains("tabletop") || (layoutRect.width >= layoutRect.height && layoutRect.minY > h * 0.15 && layoutRect.maxY < h * 0.85) {
                            return DuoReservedRegion(kind: .horizontalFoldCrease, rect: layoutRect)
                        }
                        if lowered.contains("vertical") || lowered.contains("book") || (layoutRect.height > layoutRect.width && layoutRect.minX > w * 0.15 && layoutRect.maxX < w * 0.85) {
                            return DuoReservedRegion(kind: .verticalFoldHinge, rect: layoutRect)
                        }
                    }
                }
            }
        }

        if queryKindHint == .occlusion {
            return DuoReservedRegion(kind: .topRightCameraOrDynamicIsland, rect: layoutRect)
        }

        // 2. Geometry-based classification:
        //    - Active horizontal `.division` crease splitting height (e.g. 40pt at y=455..495pt)
        if layoutRect.width >= w * 0.45
            && layoutRect.height >= 12.0
            && layoutRect.height < h * 0.25
            && layoutRect.minY > h * 0.15
            && layoutRect.maxY < h * 0.85 {
            return DuoReservedRegion(kind: .horizontalFoldCrease, rect: layoutRect)
        }

        //    - Active vertical `.division` hinge splitting width (e.g. 40pt at x=455..495pt)
        if layoutRect.height >= h * 0.45
            && layoutRect.width >= 12.0
            && layoutRect.width < w * 0.25
            && layoutRect.minX > w * 0.15
            && layoutRect.maxX < w * 0.85 {
            return DuoReservedRegion(kind: .verticalFoldHinge, rect: layoutRect)
        }

        //    - `.occlusion` camera cutout / status bar cluster (top-right, top-left, or side edge)
        if layoutRect.minY <= max(180.0, h * 0.28)
            && (layoutRect.maxX >= w * 0.65 || layoutRect.minX <= w * 0.35) {
            return DuoReservedRegion(kind: .topRightCameraOrDynamicIsland, rect: layoutRect)
        }

        return nil
    }
}

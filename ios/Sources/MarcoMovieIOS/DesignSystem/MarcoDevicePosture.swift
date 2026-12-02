// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — UIKit Form-Factor & iPhone Duo Posture Coordinator

import MarcoIOSCore
import UIKit

public extension Notification.Name {
    static let marcoDevicePostureDidChange = Notification.Name("marco.device.posture.didChange")
}

/// UIKit-friendly `CGFloat` / `CGRect` projection of `DuoPostureMetrics`.
public struct MarcoPostureSnapshot: Equatable, Hashable, Sendable {
    public let metrics: DuoPostureMetrics

    public init(metrics: DuoPostureMetrics) {
        self.metrics = metrics
    }

    public var posture: MarcoDevicePosture { metrics.posture }

    public var bounds: CGRect { Self.cgRect(metrics.bounds) }
    public var hingeOcclusionRect: CGRect { Self.cgRect(metrics.hingeOcclusionRect) }
    public var leadingPaneRect: CGRect { Self.cgRect(metrics.leadingPaneRect) }
    public var trailingPaneRect: CGRect { Self.cgRect(metrics.trailingPaneRect) }
    public var topCinemaPaneRect: CGRect { Self.cgRect(metrics.topCinemaPaneRect) }
    public var bottomDeckPaneRect: CGRect { Self.cgRect(metrics.bottomDeckPaneRect) }
    public var topNavAnchorRect: CGRect { Self.cgRect(metrics.topNavAnchorRect) }
    public var singlePaneModalRect: CGRect { Self.cgRect(metrics.singlePaneModalRect) }

    public var horizontalContentMargin: CGFloat { CGFloat(metrics.horizontalContentMargin) }
    public var duoGridColumnsPerPane: Int { metrics.duoGridColumnsPerPane }

    public var isPad: Bool { metrics.isPad }
    public var isDuoBook: Bool { metrics.isDuoBook }
    public var isDuoTabletop: Bool { metrics.isDuoTabletop }
    public var usesTopGlassCapsuleNav: Bool { metrics.usesTopGlassCapsuleNav }
    public var usesBottomFloatingDock: Bool { metrics.usesBottomFloatingDock }
    public var hasVerticalHinge: Bool { metrics.hasVerticalHinge }
    public var hasHorizontalCrease: Bool { metrics.hasHorizontalCrease }

    private static func cgRect(_ rect: DuoLayoutRect) -> CGRect {
        CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
    }
}

/// Centralized main-actor coordinator resolving live UIKit form-factor snapshots for iPhone,
/// foldable iPhone Duo (Book / Tabletop / Folded), and iPadOS Portrait / Landscape canvases.
@MainActor
public final class MarcoFormFactorPostureCoordinator {
    public static let shared = MarcoFormFactorPostureCoordinator()

    public private(set) var simulatedOverride: MarcoSimulatedPostureOverride?

    private init() {
        self.simulatedOverride = MarcoSimulatedPostureOverride.parse(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment
        )
    }

    /// Sets or clears a runtime simulated Duo posture override and broadcasts `.marcoDevicePostureDidChange`.
    public func setSimulatedOverride(_ override: MarcoSimulatedPostureOverride?) {
        simulatedOverride = override
        NotificationCenter.default.post(name: .marcoDevicePostureDidChange, object: self)
    }

    /// Resets any simulated posture override back to `nil` and broadcasts `.marcoDevicePostureDidChange`.
    public func clearSimulatedOverride() {
        simulatedOverride = nil
        NotificationCenter.default.post(name: .marcoDevicePostureDidChange, object: self)
    }

    /// Resolves a `MarcoPostureSnapshot` directly from explicit window bounds, trait collection, and safe areas.
    public func snapshot(
        for size: CGSize,
        traitCollection: UITraitCollection,
        safeAreaInsets: UIEdgeInsets = .zero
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

        let metrics = DuoPostureLayoutMath.resolvePosture(
            boundsWidth: Double(size.width),
            boundsHeight: Double(size.height),
            isPadIdiom: isPadIdiom,
            horizontalRegular: traitCollection.horizontalSizeClass == .regular,
            verticalCompact: traitCollection.verticalSizeClass == .compact,
            safeAreaTop: Double(safeAreaInsets.top),
            safeAreaBottom: Double(safeAreaInsets.bottom),
            hingeWidth: DuoPostureLayoutMath.defaultVerticalHingeWidth,
            simulatedOverride: simulatedOverride
        )
        return MarcoPostureSnapshot(metrics: metrics)
    }

    /// Resolves a `MarcoPostureSnapshot` for a `UIViewController`, falling back cleanly to window or
    /// screen dimensions when the view has not completed layout yet.
    public func snapshot(
        for viewController: UIViewController,
        overrideSize: CGSize? = nil
    ) -> MarcoPostureSnapshot {
        let resolvedSize: CGSize = {
            if let overrideSize, overrideSize.width > 0, overrideSize.height > 0 {
                return overrideSize
            }
            if viewController.isViewLoaded {
                let viewSize = viewController.view.bounds.size
                if viewSize.width > 0, viewSize.height > 0 {
                    return viewSize
                }
                if let windowSize = viewController.view.window?.bounds.size,
                   windowSize.width > 0, windowSize.height > 0 {
                    return windowSize
                }
            }
            let activeWindows = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
            if let keyWindow = activeWindows.first(where: { $0.isKeyWindow }) ?? activeWindows.first,
               keyWindow.bounds.width > 0, keyWindow.bounds.height > 0 {
                return keyWindow.bounds.size
            }
            return UIScreen.main.bounds.size
        }()

        let resolvedSafeAreaInsets: UIEdgeInsets = {
            if viewController.isViewLoaded {
                let viewInsets = viewController.view.safeAreaInsets
                if viewInsets != .zero {
                    return viewInsets
                }
                if let windowInsets = viewController.view.window?.safeAreaInsets {
                    return windowInsets
                }
            }
            return .zero
        }()

        return snapshot(
            for: resolvedSize,
            traitCollection: viewController.traitCollection,
            safeAreaInsets: resolvedSafeAreaInsets
        )
    }
}

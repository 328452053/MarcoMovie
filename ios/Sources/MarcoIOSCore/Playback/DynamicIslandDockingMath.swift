// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS Core — Pure-Swift Dynamic Island & Favorite Capsule Docking Geometry

import Foundation

/// Pure-Foundation rectangle expressed in points (`Double`) for Dynamic Island docking math.
/// Intentionally avoids `UIKit` / `CoreGraphics` so `MarcoIOSCore` builds cleanly on macOS `swift test`.
public struct DynamicIslandDockingRect: Equatable, Hashable, Sendable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var minX: Double { x }
    public var maxX: Double { x + width }
    public var minY: Double { y }
    public var maxY: Double { y + height }
    public var midX: Double { x + width * 0.5 }
    public var midY: Double { y + height * 0.5 }
}

/// Deterministic Dynamic Island / status-bar geometry shared by favorite postcard flight,
/// expanded settle toast docking, and split-detail Dynamic Island transition origin.
public enum DynamicIslandDockingMath {
    /// Minimum top safe area inset (in points) indicating a Dynamic Island hardware cutout.
    public static let dynamicIslandSafeAreaThreshold: Double = 50.0

    /// Dynamic Island pill rect for postcard entry & favorite capsule collapse/retract target.
    public static func islandPillRect(windowWidth: Double, safeAreaTop: Double) -> DynamicIslandDockingRect {
        let clampedWindowWidth = max(0.0, windowWidth)
        let pillWidth = min(126.0, clampedWindowWidth)
        let pillHeight = 36.0
        let topY = safeAreaTop >= dynamicIslandSafeAreaThreshold ? 11.0 : max(10.0, safeAreaTop + 6.0)
        let originX = (clampedWindowWidth - pillWidth) * 0.5
        return DynamicIslandDockingRect(x: originX, y: topY, width: pillWidth, height: pillHeight)
    }

    /// Expanded favorite toast capsule rect safely docked BELOW Dynamic Island physical cutout.
    /// Formula: `y = max(safeAreaTop + 6.0, 56.0)`.
    public static func favoriteExpandedCapsuleRect(
        windowWidth: Double,
        safeAreaTop: Double,
        capsuleHeight: Double = 56.0
    ) -> DynamicIslandDockingRect {
        let clampedWindowWidth = max(0.0, windowWidth)
        let availableWidth = max(0.0, clampedWindowWidth - 28.0)
        let capsuleWidth = min(312.0, availableWidth)
        let resolvedHeight = max(0.0, capsuleHeight)
        let originX = (clampedWindowWidth - capsuleWidth) * 0.5
        let originY = max(safeAreaTop + 6.0, 56.0)
        return DynamicIslandDockingRect(x: originX, y: originY, width: capsuleWidth, height: resolvedHeight)
    }

    /// Split detail transition origin rect matching Dynamic Island (x: midX - 63, y: 11, w: 126, h: 37).
    public static func detailTransitionOriginRect(
        windowWidth: Double,
        safeAreaTop: Double
    ) -> DynamicIslandDockingRect {
        let clampedWindowWidth = max(0.0, windowWidth)
        let originWidth = min(126.0, clampedWindowWidth)
        let originHeight = 37.0
        let originX = clampedWindowWidth * 0.5 - originWidth * 0.5
        let originY = safeAreaTop >= dynamicIslandSafeAreaThreshold ? 11.0 : max(11.0, safeAreaTop + 6.0)
        return DynamicIslandDockingRect(x: originX, y: originY, width: originWidth, height: originHeight)
    }
}

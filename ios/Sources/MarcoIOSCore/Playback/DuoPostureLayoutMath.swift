// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS Core — Pure-Swift iPhone Duo & iPad Form-Factor Posture Geometry

import Foundation

/// Pure-Foundation rectangle expressed in points (`Double`) for foldable Duo & iPad posture math.
/// Intentionally avoids `UIKit` / `CoreGraphics` so `MarcoIOSCore` builds cleanly on macOS `swift test`.
public struct DuoLayoutRect: Equatable, Hashable, Sendable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public static let zero = DuoLayoutRect(x: 0.0, y: 0.0, width: 0.0, height: 0.0)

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
    public var isEmpty: Bool { width <= 0.0 || height <= 0.0 }

    /// Strict interior overlap check matching `CGRect.intersects` (touching edges do not intersect).
    public func intersects(_ other: DuoLayoutRect) -> Bool {
        guard !isEmpty, !other.isEmpty else { return false }
        return minX < other.maxX
            && maxX > other.minX
            && minY < other.maxY
            && maxY > other.minY
    }
}

/// Physical or simulated form-factor posture for iPhone, foldable iPhone Duo, and iPadOS.
public enum MarcoDevicePosture: String, CaseIterable, Hashable, Sendable {
    /// Standard iPhone or folded iPhone Duo cover display.
    case compactPhone
    /// Unfolded left-right book dual-screen with a centered vertical hinge.
    case duoBookDualVertical
    /// Half-folded top-bottom tabletop viewing posture with a centered horizontal crease.
    case duoTabletopHorizontal
    /// Portrait iPad canvas.
    case padPortrait
    /// Landscape iPad canvas.
    case padLandscape
}

/// Launch-argument / environment override for deterministic simulator verification of iPhone Duo postures.
public enum MarcoSimulatedPostureOverride: String, CaseIterable, Hashable, Sendable {
    case iphoneDuoBook = "iphoneDuoBook"
    case iphoneDuoTabletop = "iphoneDuoTabletop"
    case iphoneDuoFolded = "iphoneDuoFolded"

    /// Parses `-MarcoSimPosture <val>`, `-MarcoSimPosture=<val>`, or `MARCO_SIM_POSTURE` environment variable.
    /// Command-line arguments take precedence over environment variables. Matching is case-insensitive.
    public static func parse(
        arguments: [String],
        environment: [String: String] = [:]
    ) -> MarcoSimulatedPostureOverride? {
        var resolvedFromArgs: MarcoSimulatedPostureOverride?
        var idx = 0
        while idx < arguments.count {
            let arg = arguments[idx]
            if arg == "-MarcoSimPosture" || arg == "--MarcoSimPosture" {
                if idx + 1 < arguments.count {
                    if let parsed = parseValue(arguments[idx + 1]) {
                        resolvedFromArgs = parsed
                    }
                    idx += 2
                    continue
                }
            } else if arg.hasPrefix("-MarcoSimPosture=") {
                let raw = String(arg.dropFirst("-MarcoSimPosture=".count))
                if let parsed = parseValue(raw) {
                    resolvedFromArgs = parsed
                }
            } else if arg.hasPrefix("--MarcoSimPosture=") {
                let raw = String(arg.dropFirst("--MarcoSimPosture=".count))
                if let parsed = parseValue(raw) {
                    resolvedFromArgs = parsed
                }
            } else if let eqIndex = arg.firstIndex(of: "=") {
                let flag = String(arg[..<eqIndex]).lowercased()
                if flag == "-marcosimposture" || flag == "--marcosimposture" {
                    let raw = String(arg[arg.index(after: eqIndex)...])
                    if let parsed = parseValue(raw) {
                        resolvedFromArgs = parsed
                    }
                }
            } else {
                let loweredFlag = arg.lowercased()
                if loweredFlag == "-marcosimposture" || loweredFlag == "--marcosimposture" {
                    if idx + 1 < arguments.count {
                        if let parsed = parseValue(arguments[idx + 1]) {
                            resolvedFromArgs = parsed
                        }
                        idx += 2
                        continue
                    }
                }
            }
            idx += 1
        }

        if let resolvedFromArgs {
            return resolvedFromArgs
        }

        if let envVal = environment["MARCO_SIM_POSTURE"], let parsed = parseValue(envVal) {
            return parsed
        }
        for (key, value) in environment where key.uppercased() == "MARCO_SIM_POSTURE" {
            if let parsed = parseValue(value) {
                return parsed
            }
        }
        return nil
    }

    private static func parseValue(_ raw: String) -> MarcoSimulatedPostureOverride? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let exact = MarcoSimulatedPostureOverride(rawValue: trimmed) {
            return exact
        }
        let lowered = trimmed.lowercased()
        for candidate in Self.allCases {
            if candidate.rawValue.lowercased() == lowered {
                return candidate
            }
        }
        return nil
    }
}

/// Complete resolved geometry snapshot for a given window size, idiom, safe areas, and posture.
public struct DuoPostureMetrics: Equatable, Hashable, Sendable {
    public let posture: MarcoDevicePosture
    public let bounds: DuoLayoutRect
    public let hingeOcclusionRect: DuoLayoutRect
    public let leadingPaneRect: DuoLayoutRect
    public let trailingPaneRect: DuoLayoutRect
    public let topCinemaPaneRect: DuoLayoutRect
    public let bottomDeckPaneRect: DuoLayoutRect
    public let topNavAnchorRect: DuoLayoutRect
    public let singlePaneModalRect: DuoLayoutRect
    public let horizontalContentMargin: Double
    public let duoGridColumnsPerPane: Int

    public init(
        posture: MarcoDevicePosture,
        bounds: DuoLayoutRect,
        hingeOcclusionRect: DuoLayoutRect,
        leadingPaneRect: DuoLayoutRect,
        trailingPaneRect: DuoLayoutRect,
        topCinemaPaneRect: DuoLayoutRect,
        bottomDeckPaneRect: DuoLayoutRect,
        topNavAnchorRect: DuoLayoutRect,
        singlePaneModalRect: DuoLayoutRect,
        horizontalContentMargin: Double,
        duoGridColumnsPerPane: Int
    ) {
        self.posture = posture
        self.bounds = bounds
        self.hingeOcclusionRect = hingeOcclusionRect
        self.leadingPaneRect = leadingPaneRect
        self.trailingPaneRect = trailingPaneRect
        self.topCinemaPaneRect = topCinemaPaneRect
        self.bottomDeckPaneRect = bottomDeckPaneRect
        self.topNavAnchorRect = topNavAnchorRect
        self.singlePaneModalRect = singlePaneModalRect
        self.horizontalContentMargin = horizontalContentMargin
        self.duoGridColumnsPerPane = duoGridColumnsPerPane
    }

    public var isPad: Bool {
        posture == .padPortrait || posture == .padLandscape
    }

    public var isDuoBook: Bool {
        posture == .duoBookDualVertical
    }

    public var isDuoTabletop: Bool {
        posture == .duoTabletopHorizontal
    }

    public var usesTopGlassCapsuleNav: Bool {
        posture == .padPortrait || posture == .padLandscape || posture == .duoBookDualVertical
    }

    public var usesBottomFloatingDock: Bool {
        posture == .compactPhone
    }

    public var hasVerticalHinge: Bool {
        posture == .duoBookDualVertical
    }

    public var hasHorizontalCrease: Bool {
        posture == .duoTabletopHorizontal
    }
}

/// Deterministic posture resolver and hinge-safe layout math shared across Core tests and UIKit shells.
public enum DuoPostureLayoutMath {
    /// Default centered vertical hinge occlusion band width in points (Book posture).
    public static let defaultVerticalHingeWidth: Double = 24.0
    /// Default centered horizontal crease occlusion band height in points (Tabletop posture).
    public static let defaultHorizontalCreaseHeight: Double = 24.0
    /// Minimum shorter side (points) for natural unfolded iPhone Duo Book detection.
    public static let duoBookMinShortSide: Double = 600.0
    /// Minimum `min(w, h) / max(w, h)` aspect ratio indicating a near-square unfolded Duo display.
    public static let duoBookMinAspectRatio: Double = 0.72

    /// Resolves device posture and hinge-safe pane, navigation capsule, and modal geometry.
    public static func resolvePosture(
        boundsWidth: Double,
        boundsHeight: Double,
        isPadIdiom: Bool,
        horizontalRegular: Bool,
        verticalCompact: Bool,
        safeAreaTop: Double = 0.0,
        safeAreaBottom: Double = 0.0,
        hingeWidth: Double = defaultVerticalHingeWidth,
        simulatedOverride: MarcoSimulatedPostureOverride? = nil
    ) -> DuoPostureMetrics {
        _ = horizontalRegular
        _ = verticalCompact

        let w = max(0.0, boundsWidth.isFinite ? boundsWidth : 0.0)
        let h = max(0.0, boundsHeight.isFinite ? boundsHeight : 0.0)
        let topSafe = max(0.0, safeAreaTop.isFinite ? safeAreaTop : 0.0)
        let bottomSafe = max(0.0, safeAreaBottom.isFinite ? safeAreaBottom : 0.0)
        let rawHinge = hingeWidth.isFinite ? hingeWidth : defaultVerticalHingeWidth
        let bounds = DuoLayoutRect(x: 0.0, y: 0.0, width: w, height: h)

        if simulatedOverride == .iphoneDuoFolded {
            return makeCompactPhoneMetrics(
                bounds: bounds,
                safeAreaTop: topSafe,
                safeAreaBottom: bottomSafe
            )
        }

        if simulatedOverride == .iphoneDuoTabletop {
            return makeDuoTabletopMetrics(
                bounds: bounds,
                safeAreaTop: topSafe,
                safeAreaBottom: bottomSafe,
                hingeHeight: rawHinge
            )
        }

        let minSide = min(w, h)
        let maxSide = max(w, h)
        let aspectRatio = maxSide > 0.0 ? (minSide / maxSide) : 0.0
        let isNaturalDuoBook = !isPadIdiom
            && !verticalCompact
            && minSide >= duoBookMinShortSide
            && aspectRatio >= duoBookMinAspectRatio

        if simulatedOverride == .iphoneDuoBook || isNaturalDuoBook {
            return makeDuoBookMetrics(
                bounds: bounds,
                safeAreaTop: topSafe,
                safeAreaBottom: bottomSafe,
                hingeWidth: rawHinge
            )
        }

        if isPadIdiom {
            return makePadMetrics(
                bounds: bounds,
                safeAreaTop: topSafe,
                safeAreaBottom: bottomSafe
            )
        }

        return makeCompactPhoneMetrics(
            bounds: bounds,
            safeAreaTop: topSafe,
            safeAreaBottom: bottomSafe
        )
    }

    /// Computes symmetric per-column item width inside one Duo pane (left or right of the vertical hinge).
    public static func splitDualGridColumnWidth(
        paneWidth: Double,
        outerMargin: Double,
        interItemSpacing: Double,
        columnsPerPane: Int = 2
    ) -> Double {
        let cols = max(1, columnsPerPane)
        let clampedPane = max(0.0, paneWidth.isFinite ? paneWidth : 0.0)
        let clampedMargin = max(0.0, outerMargin.isFinite ? outerMargin : 0.0)
        let clampedSpacing = max(0.0, interItemSpacing.isFinite ? interItemSpacing : 0.0)
        let totalSpacing = clampedSpacing * Double(cols - 1)
        let available = clampedPane - clampedMargin * 2.0 - totalSpacing
        return max(0.0, available / Double(cols))
    }

    /// Bottom safe-area offset for video subtitles.
    /// In `.duoTabletopHorizontal`, lifts subtitles strictly into `topCinemaPaneRect` at least `16pt`
    /// above `hingeOcclusionRect.minY` (measured relative to `safeAreaLayoutGuide.bottomAnchor`).
    public static func subtitleSafeBottomOffset(
        for metrics: DuoPostureMetrics,
        safeAreaBottom: Double,
        isHudVisible: Bool
    ) -> Double {
        let clampedBottom = max(0.0, safeAreaBottom.isFinite ? safeAreaBottom : 0.0)
        if metrics.posture == .duoTabletopHorizontal {
            let offsetFromWindowBottom = (metrics.bounds.height - metrics.hingeOcclusionRect.minY) + 16.0
            return max(16.0, offsetFromWindowBottom - clampedBottom)
        }
        return isHudVisible ? 128.0 : 32.0
    }

    // MARK: - Private Posture Builders

    private static func makeCompactPhoneMetrics(
        bounds: DuoLayoutRect,
        safeAreaTop: Double,
        safeAreaBottom: Double
    ) -> DuoPostureMetrics {
        let modalHeight = max(0.0, bounds.height - safeAreaTop - safeAreaBottom)
        let modalRect = DuoLayoutRect(
            x: 0.0,
            y: safeAreaTop,
            width: bounds.width,
            height: modalHeight
        )
        return DuoPostureMetrics(
            posture: .compactPhone,
            bounds: bounds,
            hingeOcclusionRect: .zero,
            leadingPaneRect: bounds,
            trailingPaneRect: .zero,
            topCinemaPaneRect: bounds,
            bottomDeckPaneRect: .zero,
            topNavAnchorRect: .zero,
            singlePaneModalRect: modalRect,
            horizontalContentMargin: 16.0,
            duoGridColumnsPerPane: 0
        )
    }

    private static func makeDuoBookMetrics(
        bounds: DuoLayoutRect,
        safeAreaTop: Double,
        safeAreaBottom: Double,
        hingeWidth: Double
    ) -> DuoPostureMetrics {
        let w = bounds.width
        let h = bounds.height

        let desiredHingeW = min(max(hingeWidth, 12.0), max(12.0, w * 0.08))
        let hingeW = min(w, desiredHingeW)
        let hingeX = (w - hingeW) * 0.5
        let hingeRect = DuoLayoutRect(x: hingeX, y: 0.0, width: hingeW, height: h)

        let leadingRect = DuoLayoutRect(x: 0.0, y: 0.0, width: hingeRect.minX, height: h)
        let trailingRect = DuoLayoutRect(
            x: hingeRect.maxX,
            y: 0.0,
            width: max(0.0, w - hingeRect.maxX),
            height: h
        )

        // Anchor floating capsule strictly inside leadingPaneRect so maxX <= hingeOcclusionRect.minX ALWAYS.
        let leadingW = leadingRect.width
        let desiredNavW = min(max(leadingW - 24.0, 180.0), 348.0)
        let clampedNavW = min(desiredNavW, max(0.0, leadingW - 12.0))
        let navX = leadingRect.minX + max(0.0, (leadingW - clampedNavW) * 0.5)
        let navY = safeAreaTop + 8.0
        let topNavRect = DuoLayoutRect(x: navX, y: navY, width: clampedNavW, height: 44.0)

        // Anchor single-pane modal strictly inside trailingPaneRect so minX >= hingeOcclusionRect.maxX ALWAYS.
        let trailingW = trailingRect.width
        let modalInsetX = min(16.0, trailingW * 0.5)
        let modalW = max(0.0, trailingW - modalInsetX * 2.0)
        let availableH = max(0.0, h - safeAreaTop - safeAreaBottom)
        let desiredModalH = min(max(availableH - 40.0, 320.0), 660.0)
        let modalH = min(desiredModalH, max(0.0, availableH - 16.0))
        let modalX = trailingRect.minX + modalInsetX
        let modalY = safeAreaTop + max(0.0, (availableH - modalH) * 0.5)
        let modalRect = DuoLayoutRect(x: modalX, y: modalY, width: modalW, height: modalH)

        return DuoPostureMetrics(
            posture: .duoBookDualVertical,
            bounds: bounds,
            hingeOcclusionRect: hingeRect,
            leadingPaneRect: leadingRect,
            trailingPaneRect: trailingRect,
            topCinemaPaneRect: bounds,
            bottomDeckPaneRect: .zero,
            topNavAnchorRect: topNavRect,
            singlePaneModalRect: modalRect,
            horizontalContentMargin: 20.0,
            duoGridColumnsPerPane: 2
        )
    }

    private static func makeDuoTabletopMetrics(
        bounds: DuoLayoutRect,
        safeAreaTop: Double,
        safeAreaBottom: Double,
        hingeHeight: Double
    ) -> DuoPostureMetrics {
        _ = safeAreaTop
        let w = bounds.width
        let h = bounds.height

        let desiredCreaseH = min(max(hingeHeight, 12.0), max(12.0, h * 0.08))
        let creaseH = min(h, desiredCreaseH)
        let creaseY = (h - creaseH) * 0.5
        let hingeRect = DuoLayoutRect(x: 0.0, y: creaseY, width: w, height: creaseH)

        let topCinemaRect = DuoLayoutRect(x: 0.0, y: 0.0, width: w, height: hingeRect.minY)
        let bottomDeckRect = DuoLayoutRect(
            x: 0.0,
            y: hingeRect.maxY,
            width: w,
            height: max(0.0, h - hingeRect.maxY)
        )

        // Anchor navigation bar inside bottomDeckPaneRect top, centered horizontally.
        let desiredNavW = min(max(w - 40.0, 220.0), 420.0)
        let navW = min(desiredNavW, max(0.0, w - 24.0))
        let navX = (w - navW) * 0.5
        let navY = bottomDeckRect.minY + 10.0
        let topNavRect = DuoLayoutRect(x: navX, y: navY, width: navW, height: 44.0)

        // Anchor single-pane modal strictly inside bottomDeckPaneRect (inset 12pt, minY >= hingeRect.maxY).
        let modalInsetX = min(12.0, w * 0.5)
        let modalInsetTop = 12.0
        let modalInsetBottom = max(12.0, safeAreaBottom + 8.0)
        let modalW = max(0.0, w - modalInsetX * 2.0)
        let modalH = max(0.0, bottomDeckRect.height - modalInsetTop - modalInsetBottom)
        let modalRect = DuoLayoutRect(
            x: modalInsetX,
            y: bottomDeckRect.minY + modalInsetTop,
            width: modalW,
            height: modalH
        )

        return DuoPostureMetrics(
            posture: .duoTabletopHorizontal,
            bounds: bounds,
            hingeOcclusionRect: hingeRect,
            leadingPaneRect: bounds,
            trailingPaneRect: .zero,
            topCinemaPaneRect: topCinemaRect,
            bottomDeckPaneRect: bottomDeckRect,
            topNavAnchorRect: topNavRect,
            singlePaneModalRect: modalRect,
            horizontalContentMargin: 20.0,
            duoGridColumnsPerPane: 0
        )
    }

    private static func makePadMetrics(
        bounds: DuoLayoutRect,
        safeAreaTop: Double,
        safeAreaBottom: Double
    ) -> DuoPostureMetrics {
        let w = bounds.width
        let h = bounds.height
        let isLandscape = (w > h) || (w >= 920.0 && w >= h)
        let posture: MarcoDevicePosture = isLandscape ? .padLandscape : .padPortrait
        let margin: Double = isLandscape ? 36.0 : 28.0

        let desiredNavW = min(max(w - 280.0, 320.0), 440.0)
        let navW = min(desiredNavW, max(0.0, w - 32.0))
        let navX = (w - navW) * 0.5
        let topNavRect = DuoLayoutRect(x: navX, y: safeAreaTop + 8.0, width: navW, height: 46.0)

        let availableH = max(0.0, h - safeAreaTop - safeAreaBottom)
        let modalW = max(0.0, min(780.0, w - 48.0))
        let modalH = max(0.0, min(660.0, availableH - 48.0))
        let modalX = (w - modalW) * 0.5
        let modalY = safeAreaTop + max(0.0, (availableH - modalH) * 0.5)
        let modalRect = DuoLayoutRect(x: modalX, y: modalY, width: modalW, height: modalH)

        return DuoPostureMetrics(
            posture: posture,
            bounds: bounds,
            hingeOcclusionRect: .zero,
            leadingPaneRect: bounds,
            trailingPaneRect: .zero,
            topCinemaPaneRect: bounds,
            bottomDeckPaneRect: .zero,
            topNavAnchorRect: topNavRect,
            singlePaneModalRect: modalRect,
            horizontalContentMargin: margin,
            duoGridColumnsPerPane: 0
        )
    }
}

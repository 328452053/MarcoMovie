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

    /// Bounding box union of two rectangles, returning the non-empty operand when one is empty.
    public func union(_ other: DuoLayoutRect) -> DuoLayoutRect {
        if isEmpty { return other }
        if other.isEmpty { return self }
        let uMinX = min(minX, other.minX)
        let uMinY = min(minY, other.minY)
        let uMaxX = max(maxX, other.maxX)
        let uMaxY = max(maxY, other.maxY)
        return DuoLayoutRect(
            x: uMinX,
            y: uMinY,
            width: max(0.0, uMaxX - uMinX),
            height: max(0.0, uMaxY - uMinY)
        )
    }
}

/// Platform-agnostic interface orientation policy resolved from device idiom and Duo posture.
/// Maps directly onto `UIInterfaceOrientationMask` in `RootNavigationCoordinator`:
/// - `.all`: iPadOS & Apple Silicon Mac
/// - `.allButUpsideDown`: All 6 iPhone Duo postures (including folded outer portrait/landscape rotation)
/// - `.portrait`: Standard single-screen straight iPhone
public enum DuoSupportedOrientationPolicy: String, CaseIterable, Hashable, Sendable {
    case portrait
    case allButUpsideDown
    case all
}

/// Platform-agnostic interface orientation hint mapped from `UIWindowScene.interfaceOrientation`
/// so `MarcoIOSCore` can detect hardware bottom-right camera avoidance on rotated/hovering iPhone Duo
/// without importing `UIKit`.
public enum DuoInterfaceOrientationHint: String, CaseIterable, Hashable, Sendable {
    case unknown
    case portrait
    case portraitUpsideDown
    case landscapeLeft
    case landscapeRight
}

/// Calibrated iOS 27.1+ iPhone Duo top status-bar, camera-axis, and vertical rail geometry ruler.
public struct DuoStatusHeaderGeometry: Equatable, Hashable, Sendable {
    /// Target centerY (points from physical top edge) aligned with hardware camera / Wi-Fi / clock status axis
    /// (`48pt` outer portrait, unfolded inner & hover — symmetric with the `48pt` right vertical rail axis; `40pt` compact outer landscape).
    public let rowCenterY: Double
    /// Status / camera band height (`54pt` outer portrait, `46pt` outer landscape, `44pt` inner & hover).
    public let statusBandHeight: Double
    /// Row-1 leading edge avoidance from physical leading edge (`20pt` standard; mirrored when `verticalRailEdge == .leading`).
    public let topRowLeadingAvoidance: Double
    /// Row-1 trailing edge avoidance from physical trailing edge (`208pt` outer portrait, `156pt` inner/hover, `100pt` outer landscape dock edge, or wider from `.occlusion` union).
    public let topRowTrailingAvoidance: Double
    /// Vertical side rail width (`56pt` standard, `52pt` compact outer landscape, `0pt` when no vertical rail).
    public let verticalRailWidth: Double
    /// Physical center axis distance (points from attached screen edge) locking vertical rails to the `48pt` camera axis.
    public let verticalRailCenterAxisFromEdge: Double
    /// Outer margin from attached physical edge (`20pt` for 56pt rail, `22pt` for 52pt rail).
    public let verticalRailEdgeOffset: Double
    /// Lower-weighted thumb-zone vertical bias inside the safe vertical rail band (`0.62` standard, `0.58` compact outer landscape, `0.38` when avoiding bottom-right camera).
    public let verticalRailLowerBias: Double
    /// Minimum top clearance (points from physical top edge) for vertical rails (`182pt` outer portrait, `96pt` outer landscape, `136pt` inner/book, expanded by `.occlusion` union).
    public let verticalRailTopClearance: Double
    /// Top-left `<` back button diameter (`48pt` outer portrait, `44pt` outer landscape & inner/hover).
    public let leadingBackButtonSize: Double
    /// Minimum Y (points from physical top edge) below the status/camera band for search bars & secondary content (`88pt` outer portrait, `76pt` outer landscape, `78pt` inner/hover, expanded by `.occlusion` union).
    public let contentBelowStatusMinY: Double
    /// Bounding union of ALL active top-edge `.occlusion` reserved regions (`.zero` when none reported).
    public let topEdgeOcclusionUnionRect: DuoLayoutRect
    /// Physical edge (`.leading` / `.trailing` / `.none`) hosting the vertical camera/status rail.
    public let verticalRailEdge: DuoVerticalBarEdge
    /// Whether the posture uses compact outer-landscape rail density (`52pt` width, `0.58` lower bias).
    public let isCompactRailDensity: Bool
    /// Minimum bottom clearance (points from physical bottom edge) for vertical rails (`>= 104pt` inner/book, `>= 90pt` outer landscape when avoiding bottom-right camera, expanded by bottom `.occlusion` union).
    public let verticalRailBottomClearance: Double
    /// Bounding union of ALL active lower-half (`.bottomEdgeCameraOcclusion`) reserved regions (`.zero` when none reported).
    public let bottomEdgeOcclusionUnionRect: DuoLayoutRect
    /// Whether bottom-right hardware camera avoidance is active (either live bottom `.occlusion` or rotated landscape-left trailing-rail orientation).
    public let hasBottomRightCameraAvoidance: Bool

    public static let standardNone = DuoStatusHeaderGeometry(
        rowCenterY: 0.0,
        statusBandHeight: 44.0,
        topRowLeadingAvoidance: 16.0,
        topRowTrailingAvoidance: 16.0,
        verticalRailWidth: 0.0,
        verticalRailCenterAxisFromEdge: 48.0,
        verticalRailEdgeOffset: 0.0,
        verticalRailLowerBias: 0.62,
        verticalRailTopClearance: 0.0,
        leadingBackButtonSize: 40.0,
        contentBelowStatusMinY: 0.0,
        topEdgeOcclusionUnionRect: .zero,
        verticalRailEdge: .none,
        isCompactRailDensity: false,
        verticalRailBottomClearance: 0.0,
        bottomEdgeOcclusionUnionRect: .zero,
        hasBottomRightCameraAvoidance: false
    )

    public init(
        rowCenterY: Double,
        statusBandHeight: Double,
        topRowLeadingAvoidance: Double,
        topRowTrailingAvoidance: Double,
        verticalRailWidth: Double,
        verticalRailCenterAxisFromEdge: Double = 48.0,
        verticalRailEdgeOffset: Double,
        verticalRailLowerBias: Double,
        verticalRailTopClearance: Double,
        leadingBackButtonSize: Double,
        contentBelowStatusMinY: Double,
        topEdgeOcclusionUnionRect: DuoLayoutRect = .zero,
        verticalRailEdge: DuoVerticalBarEdge = .none,
        isCompactRailDensity: Bool = false,
        verticalRailBottomClearance: Double = 0.0,
        bottomEdgeOcclusionUnionRect: DuoLayoutRect = .zero,
        hasBottomRightCameraAvoidance: Bool = false
    ) {
        self.rowCenterY = rowCenterY
        self.statusBandHeight = statusBandHeight
        self.topRowLeadingAvoidance = topRowLeadingAvoidance
        self.topRowTrailingAvoidance = topRowTrailingAvoidance
        self.verticalRailWidth = verticalRailWidth
        self.verticalRailCenterAxisFromEdge = verticalRailCenterAxisFromEdge
        self.verticalRailEdgeOffset = verticalRailEdgeOffset
        self.verticalRailLowerBias = verticalRailLowerBias
        self.verticalRailTopClearance = verticalRailTopClearance
        self.leadingBackButtonSize = leadingBackButtonSize
        self.contentBelowStatusMinY = contentBelowStatusMinY
        self.topEdgeOcclusionUnionRect = topEdgeOcclusionUnionRect
        self.verticalRailEdge = verticalRailEdge
        self.isCompactRailDensity = isCompactRailDensity
        self.verticalRailBottomClearance = verticalRailBottomClearance
        self.bottomEdgeOcclusionUnionRect = bottomEdgeOcclusionUnionRect
        self.hasBottomRightCameraAvoidance = hasBottomRightCameraAvoidance
    }
}

/// Edge where the Apple HIG iPhone Duo vertical Liquid Glass control bar is docked.
public enum DuoVerticalBarEdge: String, CaseIterable, Hashable, Sendable {
    case none
    case leading
    case trailing
}

/// Fold split orientation when an iPhone Duo is in `.duoPartiallyFolded` posture.
public enum DuoPartialFoldSplitMode: String, CaseIterable, Hashable, Sendable {
    case none
    case tabletopHorizontal
    case bookVertical
}

/// Semantic classification of hardware reserved/occlusion regions reported by foldable displays.
public enum DuoReservedRegionKind: String, CaseIterable, Hashable, Sendable {
    case topRightCameraOrDynamicIsland
    case bottomEdgeCameraOcclusion
    case horizontalFoldCrease
    case verticalFoldHinge
}

/// Geometry descriptor for a display-reserved region (camera cutout, Dynamic Island, fold crease, or hinge).
public struct DuoReservedRegion: Equatable, Hashable, Sendable {
    public let kind: DuoReservedRegionKind
    public let rect: DuoLayoutRect

    public init(kind: DuoReservedRegionKind, rect: DuoLayoutRect) {
        self.kind = kind
        self.rect = rect
    }
}

/// Pure-Swift editorial Hero typography and page-indicator alignment contract across iPhone,
/// foldable iPhone Duo (all 6 postures), and iPadOS.
public struct DuoHeroEditorialLayoutSpec: Equatable, Hashable, Sendable {
    public let isLeftAligned: Bool
    public let leadingMargin: Double
    public let trailingMargin: Double
    public let maxTitleWidth: Double
    public let maxTitleHeight: Double
    public let fallbackMaxFontSize: Double
    public let alignPageIndicatorLeading: Bool

    public init(
        isLeftAligned: Bool,
        leadingMargin: Double,
        trailingMargin: Double,
        maxTitleWidth: Double,
        maxTitleHeight: Double,
        fallbackMaxFontSize: Double,
        alignPageIndicatorLeading: Bool
    ) {
        self.isLeftAligned = isLeftAligned
        self.leadingMargin = leadingMargin
        self.trailingMargin = trailingMargin
        self.maxTitleWidth = maxTitleWidth
        self.maxTitleHeight = maxTitleHeight
        self.fallbackMaxFontSize = fallbackMaxFontSize
        self.alignPageIndicatorLeading = alignPageIndicatorLeading
    }
}

/// Physical or simulated form-factor posture for iPhone, foldable iPhone Duo (6 postures), and iPadOS.
public enum MarcoDevicePosture: String, CaseIterable, Hashable, Sendable {
    /// Standard single-screen iPhone.
    case compactPhone
    /// 1. iPhone Duo folded outer cover screen in portrait (vertical Liquid Glass dock along 48pt status axis).
    case duoOuterCompact
    /// 2. iPhone Duo folded outer cover screen in landscape (compact 52pt vertical dock mirrored to `.leading`/`.trailing`).
    case duoOuterLandscape
    /// 3. iPhone Duo unfolded inner screen in landscape (`phone + regular×regular`, `width >= height`):
    /// vertical Liquid Glass dock aligned to 48pt status axis + full-bleed Hero + 4-column grid.
    case duoInnerLandscape
    /// 4. iPhone Duo unfolded inner screen in portrait (`phone + regular×regular`, `height > width`):
    /// centered bottom floating capsule dock (maxWidth 430pt) + 2:3 non-collage portrait Hero + 148pt top-right avoidance.
    case duoInnerPortrait
    /// 5 & 6. iPhone Duo partially folded (Tabletop horizontal crease `y=455..495pt` OR Book vertical hinge `x=455..495pt`,
    /// distinguished by `DuoPostureMetrics.partialFoldMode`).
    case duoPartiallyFolded
    /// Portrait iPad canvas.
    case padPortrait
    /// Landscape iPad canvas.
    case padLandscape
}

/// Launch-argument / environment / test-harness override for deterministic iPhone Duo postures.
public enum MarcoSimulatedPostureOverride: String, CaseIterable, Hashable, Sendable {
    case duoOuter = "duoOuter"
    case duoOuterLandscape = "duoOuterLandscape"
    case duoInnerLandscape = "duoInnerLandscape"
    case duoInnerPortrait = "duoInnerPortrait"
    case duoTabletop = "duoTabletop"
    case duoBookFolded = "duoBookFolded"
    case compactPhone = "compactPhone"

    // MARK: - Backward-Compatible Legacy Aliases

    public static let iphoneDuoBook: MarcoSimulatedPostureOverride = .duoBookFolded
    public static let iphoneDuoTabletop: MarcoSimulatedPostureOverride = .duoTabletop
    public static let iphoneDuoFolded: MarcoSimulatedPostureOverride = .compactPhone
    public static let duoOuterCompact: MarcoSimulatedPostureOverride = .duoOuter

    /// Parses canonical names (`duoOuter`, `duoOuterLandscape`, `duoInnerLandscape`, `duoInnerPortrait`,
    /// `duoTabletop`, `duoBookFolded`, `compactPhone`) and legacy aliases (`iphoneDuoBook`, `iphoneDuoTabletop`,
    /// `iphoneDuoFolded`, `duoOuterCompact`) case-insensitively. `"auto"` or empty strings resolve to `nil`.
    public static func parse(rawValue: String) -> MarcoSimulatedPostureOverride? {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lowered = trimmed.lowercased()
        if lowered == "auto" {
            return nil
        }
        if let exact = MarcoSimulatedPostureOverride(rawValue: trimmed) {
            return exact
        }
        for candidate in Self.allCases {
            if candidate.rawValue.lowercased() == lowered {
                return candidate
            }
        }
        switch lowered {
        case "iphoneduobook", "duobook", "duobookdualvertical":
            return .duoBookFolded
        case "iphoneduotabletop", "duotabletophorizontal":
            return .duoTabletop
        case "iphoneduofolded":
            return .compactPhone
        case "duooutercompact", "duoouterportrait", "outerportrait":
            return .duoOuter
        case "duoouterland", "outerlandscape", "duoouterhorizontal":
            return .duoOuterLandscape
        default:
            return nil
        }
    }

    /// Parses `-MarcoSimPosture <val>`, `-MarcoSimPosture=<val>`, or `MARCO_SIM_POSTURE` environment variable.
    /// Command-line arguments take precedence over environment variables. Matching is case-insensitive.
    public static func parse(
        arguments: [String],
        environment: [String: String] = [:]
    ) -> MarcoSimulatedPostureOverride? {
        var resolvedFromArgs: MarcoSimulatedPostureOverride?
        var explicitAutoFromArgs = false
        var idx = 0

        func consumeArgValue(_ raw: String) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.lowercased() == "auto" {
                explicitAutoFromArgs = true
                resolvedFromArgs = nil
                return
            }
            if let parsed = parse(rawValue: trimmed) {
                explicitAutoFromArgs = false
                resolvedFromArgs = parsed
            }
        }

        while idx < arguments.count {
            let arg = arguments[idx]
            if arg == "-MarcoSimPosture" || arg == "--MarcoSimPosture" {
                if idx + 1 < arguments.count {
                    consumeArgValue(arguments[idx + 1])
                    idx += 2
                    continue
                }
            } else if arg.hasPrefix("-MarcoSimPosture=") {
                let raw = String(arg.dropFirst("-MarcoSimPosture=".count))
                consumeArgValue(raw)
            } else if arg.hasPrefix("--MarcoSimPosture=") {
                let raw = String(arg.dropFirst("--MarcoSimPosture=".count))
                consumeArgValue(raw)
            } else if let eqIndex = arg.firstIndex(of: "=") {
                let flag = String(arg[..<eqIndex]).lowercased()
                if flag == "-marcosimposture" || flag == "--marcosimposture" {
                    let raw = String(arg[arg.index(after: eqIndex)...])
                    consumeArgValue(raw)
                }
            } else {
                let loweredFlag = arg.lowercased()
                if loweredFlag == "-marcosimposture" || loweredFlag == "--marcosimposture" {
                    if idx + 1 < arguments.count {
                        consumeArgValue(arguments[idx + 1])
                        idx += 2
                        continue
                    }
                }
            }
            idx += 1
        }

        if explicitAutoFromArgs {
            return nil
        }
        if let resolvedFromArgs {
            return resolvedFromArgs
        }

        if let envVal = environment["MARCO_SIM_POSTURE"] {
            if envVal.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "auto" {
                return nil
            }
            if let parsed = parse(rawValue: envVal) {
                return parsed
            }
        }
        for (key, value) in environment where key.uppercased() == "MARCO_SIM_POSTURE" {
            if value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "auto" {
                return nil
            }
            if let parsed = parse(rawValue: value) {
                return parsed
            }
        }
        return nil
    }
}

/// Complete resolved geometry snapshot for a given window size, idiom, safe areas, reserved regions, and posture.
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
    public let partialFoldMode: DuoPartialFoldSplitMode
    public let verticalBarEdge: DuoVerticalBarEdge
    public let reservedRegions: [DuoReservedRegion]
    public let topRightCameraReservedRect: DuoLayoutRect
    public let verticalSideDockRect: DuoLayoutRect
    public let contentRightInsetForVerticalDock: Double
    public let evenGridColumns: Int
    /// Leading-side effective clearance (`max(safeLeft, 84) + 16`) when `verticalBarEdge == .leading`.
    public let contentLeftInsetForVerticalDock: Double
    /// Required vertical dock top clearance (`y >= 182` outer portrait, `>= 96` outer landscape, `>= 136` inner landscape/book).
    public let verticalSideDockTopClearance: Double
    /// Compact density mode (`true` on `.duoOuterLandscape`: 52pt dock width, 36pt buttons, total height <= 310pt).
    public let verticalSideDockCompactMode: Bool
    /// Vertical dock center-axis distance from its attached physical screen edge (48pt).
    public let verticalSideDockCenterAxisFromEdge: Double
    /// Row-1 controls target centerY from physical top edge aligned with calibrated hardware camera/status axis (`46`/`40`/`43pt`).
    public let topRowCenterY: Double
    /// Row-1 leading edge avoidance from physical leading edge (`20pt` standard; mirrored when `verticalBarEdge == .leading`).
    public let topRowLeadingAvoidance: Double
    /// Row-1 trailing edge avoidance from physical trailing edge (`208pt` outer portrait / `156pt` inner & hover / `100pt` outer landscape dock edge).
    public let topRowTrailingAvoidance: Double
    /// Book mode right pane rect when the right vertical dock is collapsed (e.g. VideoDetail `495..927pt`).
    public let detailTrailingPaneRect: DuoLayoutRect
    /// Calibrated iOS 27.1+ Duo status header, camera-axis, and vertical rail geometry ruler.
    public let statusHeaderGeometry: DuoStatusHeaderGeometry
    /// Required vertical dock bottom clearance (points from physical bottom edge; `>= 104pt` inner/book, `>= 90pt` outer landscape under bottom-right camera avoidance).
    public let verticalSideDockBottomClearance: Double
    /// Bounding union of active lower-half (`.bottomEdgeCameraOcclusion`) hardware camera occlusions (`.zero` when none reported).
    public let bottomEdgeCameraReservedRect: DuoLayoutRect
    /// Interface orientation hint captured from `UIWindowScene.interfaceOrientation` (`.unknown` when unavailable).
    public let interfaceOrientationHint: DuoInterfaceOrientationHint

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
        duoGridColumnsPerPane: Int,
        partialFoldMode: DuoPartialFoldSplitMode = .none,
        verticalBarEdge: DuoVerticalBarEdge = .none,
        reservedRegions: [DuoReservedRegion] = [],
        topRightCameraReservedRect: DuoLayoutRect = .zero,
        verticalSideDockRect: DuoLayoutRect = .zero,
        contentRightInsetForVerticalDock: Double = 0.0,
        evenGridColumns: Int = 0,
        contentLeftInsetForVerticalDock: Double = 0.0,
        verticalSideDockTopClearance: Double = 0.0,
        verticalSideDockCompactMode: Bool = false,
        verticalSideDockCenterAxisFromEdge: Double = DuoPostureLayoutMath.verticalDockCenterAxisFromEdge,
        topRowCenterY: Double = 0.0,
        topRowLeadingAvoidance: Double = 0.0,
        topRowTrailingAvoidance: Double = 0.0,
        detailTrailingPaneRect: DuoLayoutRect = .zero,
        statusHeaderGeometry: DuoStatusHeaderGeometry? = nil,
        verticalSideDockBottomClearance: Double = 0.0,
        bottomEdgeCameraReservedRect: DuoLayoutRect = .zero,
        interfaceOrientationHint: DuoInterfaceOrientationHint = .unknown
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
        self.partialFoldMode = partialFoldMode
        self.verticalBarEdge = verticalBarEdge
        self.reservedRegions = reservedRegions
        self.topRightCameraReservedRect = topRightCameraReservedRect
        self.verticalSideDockRect = verticalSideDockRect
        self.contentRightInsetForVerticalDock = contentRightInsetForVerticalDock
        self.evenGridColumns = evenGridColumns
        self.contentLeftInsetForVerticalDock = contentLeftInsetForVerticalDock
        self.verticalSideDockTopClearance = verticalSideDockTopClearance
        self.verticalSideDockCompactMode = verticalSideDockCompactMode
        self.verticalSideDockCenterAxisFromEdge = verticalSideDockCenterAxisFromEdge
        let resolvedStatusHeader = statusHeaderGeometry ?? DuoPostureLayoutMath.makeStatusHeaderGeometry(
            posture: posture,
            partialFoldMode: partialFoldMode,
            bounds: bounds,
            verticalBarEdge: verticalBarEdge,
            topRowCenterY: topRowCenterY,
            topRowLeadingAvoidance: topRowLeadingAvoidance,
            topRowTrailingAvoidance: topRowTrailingAvoidance,
            verticalSideDockTopClearance: verticalSideDockTopClearance,
            verticalSideDockCompactMode: verticalSideDockCompactMode,
            topEdgeOcclusionUnionRect: topRightCameraReservedRect,
            verticalSideDockBottomClearance: verticalSideDockBottomClearance,
            bottomEdgeOcclusionUnionRect: bottomEdgeCameraReservedRect,
            interfaceOrientation: interfaceOrientationHint
        )
        self.topRowCenterY = resolvedStatusHeader.rowCenterY > 0.0 ? resolvedStatusHeader.rowCenterY : topRowCenterY
        self.topRowLeadingAvoidance = topRowLeadingAvoidance
        self.topRowTrailingAvoidance = topRowTrailingAvoidance
        self.detailTrailingPaneRect = detailTrailingPaneRect
        self.statusHeaderGeometry = resolvedStatusHeader
        self.verticalSideDockBottomClearance = resolvedStatusHeader.verticalRailBottomClearance > 0.0
            ? max(verticalSideDockBottomClearance, resolvedStatusHeader.verticalRailBottomClearance)
            : verticalSideDockBottomClearance
        self.bottomEdgeCameraReservedRect = bottomEdgeCameraReservedRect
        self.interfaceOrientationHint = interfaceOrientationHint
    }

    public var isPad: Bool {
        posture == .padPortrait || posture == .padLandscape
    }

    public var isDuoOuter: Bool {
        posture == .duoOuterCompact || posture == .duoOuterLandscape
    }

    public var isDuoOuterCompact: Bool {
        posture == .duoOuterCompact
    }

    public var isDuoOuterLandscape: Bool {
        posture == .duoOuterLandscape
    }

    public var isDuoInnerLandscape: Bool {
        posture == .duoInnerLandscape
    }

    public var isDuoInnerPortrait: Bool {
        posture == .duoInnerPortrait
    }

    public var isDuoPartiallyFolded: Bool {
        posture == .duoPartiallyFolded
    }

    public var isDuoBook: Bool {
        posture == .duoPartiallyFolded && partialFoldMode == .bookVertical
    }

    public var isDuoTabletop: Bool {
        posture == .duoPartiallyFolded && partialFoldMode == .tabletopHorizontal
    }

    public var isDuoUnfoldedDualCabin: Bool {
        isDuoBook
    }

    public var isAnyDuoPosture: Bool {
        isDuoOuter || isDuoInnerLandscape || isDuoInnerPortrait || isDuoPartiallyFolded
    }

    /// V22/V23: Outer portrait, outer landscape, inner landscape, and Book folded all anchor the vertical side dock
    /// along the 48pt status-bar / camera axis (`.leading` or `.trailing`).
    public var usesVerticalSideDock: Bool {
        posture == .duoOuterCompact
            || posture == .duoOuterLandscape
            || posture == .duoInnerLandscape
            || isDuoBook
    }

    /// V22/V23: Standard compact iPhone, unfolded inner portrait, and Tabletop (laptop hover) use the centered
    /// bottom floating dock (maxWidth 430pt). Outer portrait/landscape NEVER show the bottom floating dock.
    public var usesBottomFloatingDock: Bool {
        posture == .compactPhone
            || posture == .duoInnerPortrait
            || isDuoTabletop
    }

    /// V22/V23: Top floating glass capsule navigation belongs exclusively to iPadOS (`padPortrait` / `padLandscape`).
    public var usesTopGlassCapsuleNav: Bool {
        posture == .padPortrait || posture == .padLandscape
    }

    public var hasVerticalHinge: Bool {
        isDuoBook
    }

    public var hasHorizontalCrease: Bool {
        isDuoTabletop
    }

    /// Distance from the attached physical screen edge to the outer edge of the vertical dock
    /// (`20pt` for standard 56pt dock, `22pt` for compact 52pt dock -> exact 48pt center axis).
    public var verticalSideDockEdgeOffset: Double {
        guard usesVerticalSideDock, verticalSideDockRect.width > 0.0 else { return 0.0 }
        return max(4.0, verticalSideDockCenterAxisFromEdge - verticalSideDockRect.width * 0.5)
    }

    /// Non-double-indented leading inset inside `safeAreaLayoutGuide` so total physical clearance equals
    /// `max(physicalSafeLeft, 84) + 16` when `verticalBarEdge == .leading`.
    public func additionalLeadingInsetInsideSafeArea(
        physicalSafeLeft: Double,
        defaultMargin: Double? = nil
    ) -> Double {
        let baseMargin = defaultMargin ?? horizontalContentMargin
        let safeLeft = max(0.0, physicalSafeLeft.isFinite ? physicalSafeLeft : 0.0)
        guard usesVerticalSideDock, verticalBarEdge == .leading else {
            return baseMargin
        }
        let targetPhysical = max(contentLeftInsetForVerticalDock, max(safeLeft, DuoPostureLayoutMath.defaultVerticalDockPhysicalBandWidth) + DuoPostureLayoutMath.defaultVerticalDockContentGap)
        return max(DuoPostureLayoutMath.defaultVerticalDockContentGap, targetPhysical - safeLeft)
    }

    /// Non-double-indented trailing inset inside `safeAreaLayoutGuide` so total physical clearance equals
    /// `max(physicalSafeRight, 84) + 16` when `verticalBarEdge == .trailing`.
    public func additionalTrailingInsetInsideSafeArea(
        physicalSafeRight: Double,
        defaultMargin: Double? = nil
    ) -> Double {
        let baseMargin = defaultMargin ?? horizontalContentMargin
        let safeRight = max(0.0, physicalSafeRight.isFinite ? physicalSafeRight : 0.0)
        guard usesVerticalSideDock, verticalBarEdge == .trailing else {
            return baseMargin
        }
        let targetPhysical = max(contentRightInsetForVerticalDock, max(safeRight, DuoPostureLayoutMath.defaultVerticalDockPhysicalBandWidth) + DuoPostureLayoutMath.defaultVerticalDockContentGap)
        return max(DuoPostureLayoutMath.defaultVerticalDockContentGap, targetPhysical - safeRight)
    }
}

/// Deterministic Apple HIG posture resolver and calibrated V23 iOS 27.1+ iPhone Duo 6-posture layout math
/// shared across Core tests and UIKit shells.
public enum DuoPostureLayoutMath {
    /// Standard width (points) for the iPhone Duo vertical Liquid Glass control bar (`20 + 56/2 = 48pt` axis).
    public static let defaultVerticalDockWidth: Double = 56.0
    /// Compact density width (points) for `.duoOuterLandscape` (`22 + 52/2 = 48pt` axis).
    public static let compactOuterLandscapeVerticalDockWidth: Double = 52.0
    /// Compact button dimension (points) for `.duoOuterLandscape`.
    public static let compactOuterLandscapeVerticalDockButtonSize: Double = 36.0
    /// Maximum total cluster height (points) for `.duoOuterLandscape` compact vertical dock.
    public static let compactOuterLandscapeVerticalDockMaxHeight: Double = 310.0
    /// Physical center axis (points from the attached edge) aligning the vertical dock to the hardware camera / status column.
    public static let verticalDockCenterAxisFromEdge: Double = 48.0
    /// Edge offset (points) from the physical edge for standard 56pt vertical dock (`trailing = -20pt` / `leading = +20pt`).
    public static let defaultVerticalDockTrailingMargin: Double = 20.0
    /// Edge offset (points) from the physical edge for compact 52pt vertical dock (`trailing = -22pt` / `leading = +22pt`).
    public static let compactOuterLandscapeVerticalDockEdgeMargin: Double = 22.0
    /// Physical hardware status-bar & vertical-dock band width (points).
    public static let defaultVerticalDockPhysicalBandWidth: Double = 84.0
    /// Standard breathing gap (points) between the 84pt vertical-dock band and scrollable content (`84 + 16 = 100pt`).
    public static let defaultVerticalDockContentGap: Double = 16.0
    /// Minimum asymmetric safeAreaInset threshold (points) distinguishing a hardware vertical bar edge from standard insets.
    public static let asymmetricSafeEdgeThreshold: Double = 56.0
    /// Minimum left/right delta (points) ensuring symmetric Dynamic Island landscape insets (`59/59`) never trigger Duo edge detection.
    public static let asymmetricSafeEdgeMinDelta: Double = 20.0

    /// Per-posture minimum top clearance (points from physical top) for vertical side rails.
    public static let duoOuterPortraitDockTopClearance: Double = 182.0
    public static let duoOuterLandscapeDockTopClearance: Double = 96.0
    public static let duoInnerLandscapeDockTopClearance: Double = 136.0

    /// V23 calibrated vertical rail lower-weighted thumb-zone bias (`0.62` standard, `0.58` compact outer landscape).
    public static let duoDefaultVerticalRailLowerBias: Double = 0.62
    public static let duoOuterLandscapeVerticalRailLowerBias: Double = 0.58

    /// V25 bottom-right hardware camera avoidance floors (points from physical bottom edge),
    /// elevated center-of-gravity rail lower bias (`0.38`), and lower-half `.occlusion` Y-fraction (`0.55`).
    public static let duoInnerBottomCameraRailClearance: Double = 104.0
    public static let duoOuterLandscapeBottomCameraRailClearance: Double = 90.0
    public static let duoBottomCameraVerticalRailLowerBias: Double = 0.38
    public static let duoBottomEdgeOcclusionMinYFraction: Double = 0.55

    /// V24 calibrated Row-1 controls centerY (points from physical top) aligned strictly with hardware Wi-Fi / clock axis:
    /// `48.0pt` across outer portrait, unfolded inner landscape/portrait & hover postures (symmetric with the `48.0pt` vertical rail axis);
    /// `40.0pt` for compact outer landscape.
    public static let duoOuterPortraitRow1CenterY: Double = 48.0
    public static let duoOuterLandscapeRow1CenterY: Double = 40.0
    public static let duoInnerLandscapeRow1CenterY: Double = 48.0
    public static let duoInnerPortraitRow1CenterY: Double = 48.0

    /// V24 official horizontal wordmark (`BrandHorizontalDark`/`BrandHorizontalLight`) optical baseline
    /// centerY compensation (points) applied to `leftHeaderDuoCenterYConstraint` (`+2.5pt` compact / `+3.0pt` standard)
    /// so the `MarcoMovie` wordmark optical midline sits within `< 0.5pt` of `[多仓][源管理][配置]` and system Wi-Fi / clock.
    public static let duoBrandLogoCompactOpticalCenterYOffset: Double = 2.5
    public static let duoBrandLogoStandardOpticalCenterYOffset: Double = 3.0

    /// V23 calibrated status / camera band heights (`54`/`46`/`44pt`).
    public static let duoOuterPortraitStatusBandHeight: Double = 54.0
    public static let duoOuterLandscapeStatusBandHeight: Double = 46.0
    public static let duoInnerStatusBandHeight: Double = 44.0

    /// V23 calibrated top-left `<` back button diameters (`48pt` outer portrait, `44pt` outer landscape & inner/hover).
    public static let duoOuterPortraitBackButtonSize: Double = 48.0
    public static let duoDefaultBackButtonSize: Double = 44.0

    /// V24 calibrated content / search bar minimum Y below top status/camera band (`88`/`76`/`78pt`).
    public static let duoOuterPortraitContentBelowStatusMinY: Double = 88.0
    public static let duoOuterLandscapeContentBelowStatusMinY: Double = 76.0
    public static let duoInnerContentBelowStatusMinY: Double = 78.0

    /// V24 outer-portrait (`.duoOuterCompact`) left-aligned editorial typography leading anchor (`20.0pt`,
    /// collinear with top-left Logo & `<` back button) and vertical rail breathing buffer (`12.0pt`).
    public static let duoOuterCompactEditorialLeadingMargin: Double = 20.0
    public static let duoOuterCompactEditorialRailBuffer: Double = 12.0

    /// Maximum width (points) of the centered bottom floating Liquid Glass dock on `.duoInnerPortrait`, `.duoTabletop` & compact phones.
    public static let duoInnerPortraitBottomDockMaxWidth: Double = 430.0
    /// V23 calibrated Row-1 trailing avoidance on outer portrait (`208pt`) clearing the extended top-right camera + status cluster.
    public static let duoOuterPortraitTopRightAvoidance: Double = 208.0
    /// V23 calibrated Row-1 trailing avoidance on unfolded inner & hover postures (`156pt`).
    public static let duoInnerTopRightAvoidance: Double = 156.0
    /// V23 calibrated Row-1 trailing avoidance alias retained for `.duoInnerPortrait` / `.duoTabletop` (`156pt`).
    public static let duoInnerPortraitTopRightAvoidance: Double = 156.0
    /// Target safe-zone width (points) for outer portrait Row-1 (`482 - 208 = 274pt`).
    public static let duoOuterPortraitSafeZoneMaxWidth: Double = 274.0
    /// Standard leading margin (points) for Row-1 controls on Duo (`20pt`).
    public static let duoDefaultTopRowLeadingAvoidance: Double = 20.0
    /// Legacy alias constants retained for source compatibility.
    public static let duoTopRightStatusAvoidanceDefault: Double = 156.0
    public static let duoTopRightStatusAvoidanceMin: Double = 100.0
    public static let duoTopRightStatusAvoidanceMax: Double = 208.0

    /// Returns the optical centerY compensation (points) for the official horizontal `MarcoMovie` wordmark
    /// lockup on Duo Row-1 (`+2.5pt` compact, `+3.0pt` standard, `0.0pt` for icon-only fallback).
    public static func duoBrandLogoOpticalCenterYOffset(
        isCompact: Bool,
        usesOfficialWordmark: Bool = true
    ) -> Double {
        guard usesOfficialWordmark else { return 0.0 }
        return isCompact ? duoBrandLogoCompactOpticalCenterYOffset : duoBrandLogoStandardOpticalCenterYOffset
    }

    /// Computes horizontal insets for `.duoOuterCompact` left-aligned editorial typography:
    /// leading edge locked to `20.0pt` (collinear with top-left Logo & `<` back button), opposite edge clearing
    /// the `56pt` vertical control rail band (`max(edgeOffset + railWidth, 84pt, physicalSafe) + 12pt` buffer).
    public static func duoOuterCompactEditorialHorizontalInsets(
        for metrics: DuoPostureMetrics,
        safeAreaLeft: Double = 0.0,
        safeAreaRight: Double = 0.0
    ) -> (leading: Double, trailing: Double, maxContentWidth: Double) {
        let header = metrics.statusHeaderGeometry
        let clampedLeft = max(0.0, safeAreaLeft.isFinite ? safeAreaLeft : 0.0)
        let clampedRight = max(0.0, safeAreaRight.isFinite ? safeAreaRight : 0.0)
        let railWidth = header.verticalRailWidth > 0.0 ? header.verticalRailWidth : defaultVerticalDockWidth
        let railEdgeOffset = header.verticalRailEdgeOffset > 0.0 ? header.verticalRailEdgeOffset : defaultVerticalDockTrailingMargin
        let railBand = max(railEdgeOffset + railWidth, defaultVerticalDockPhysicalBandWidth)
        let isLeadingRail = (metrics.verticalBarEdge == .leading)
        let railClearance = max(railBand, isLeadingRail ? clampedLeft : clampedRight) + duoOuterCompactEditorialRailBuffer
        let leading: Double = isLeadingRail ? railClearance : duoOuterCompactEditorialLeadingMargin
        let trailing: Double = isLeadingRail ? duoOuterCompactEditorialLeadingMargin : railClearance
        let maxContentWidth = max(160.0, metrics.bounds.width - leading - trailing)
        return (leading: leading, trailing: trailing, maxContentWidth: maxContentWidth)
    }

    /// Resolves V25 Hero editorial alignment, horizontal margins, title sizing (`maxTitleWidth`, `maxTitleHeight`,
    /// `fallbackMaxFontSize`), and page-indicator leading alignment across all iPhone, Duo, and iPad postures.
    public static func heroEditorialLayoutSpec(
        for metrics: DuoPostureMetrics,
        containerWidth: Double? = nil,
        safeAreaLeft: Double = 0.0,
        safeAreaRight: Double = 0.0,
        clearsVerticalRail: Bool = true
    ) -> DuoHeroEditorialLayoutSpec {
        let w: Double = {
            if let cw = containerWidth, cw.isFinite, cw > 1.0 {
                return cw
            }
            return max(0.0, metrics.bounds.width.isFinite ? metrics.bounds.width : 0.0)
        }()
        let clampedLeft = max(0.0, safeAreaLeft.isFinite ? safeAreaLeft : 0.0)
        let clampedRight = max(0.0, safeAreaRight.isFinite ? safeAreaRight : 0.0)

        switch metrics.posture {
        case .duoOuterCompact:
            let insets = duoOuterCompactEditorialHorizontalInsets(
                for: metrics,
                safeAreaLeft: clampedLeft,
                safeAreaRight: clampedRight
            )
            let usableW = max(160.0, w - insets.leading - insets.trailing)
            return DuoHeroEditorialLayoutSpec(
                isLeftAligned: true,
                leadingMargin: insets.leading,
                trailingMargin: insets.trailing,
                maxTitleWidth: min(max(usableW, 160.0), 356.0),
                maxTitleHeight: 96.0,
                fallbackMaxFontSize: 38.0,
                alignPageIndicatorLeading: true
            )

        case .duoInnerLandscape:
            let leadingMargin: Double
            let trailingMargin: Double
            if clearsVerticalRail && metrics.usesVerticalSideDock {
                let insets = duoOuterCompactEditorialHorizontalInsets(
                    for: metrics,
                    safeAreaLeft: clampedLeft,
                    safeAreaRight: clampedRight
                )
                leadingMargin = insets.leading
                trailingMargin = insets.trailing
            } else {
                leadingMargin = duoDetailSymmetricalContentMargin
                trailingMargin = duoDetailSymmetricalContentMargin
            }
            let usableW = max(160.0, w - leadingMargin - trailingMargin)
            return DuoHeroEditorialLayoutSpec(
                isLeftAligned: true,
                leadingMargin: leadingMargin,
                trailingMargin: trailingMargin,
                maxTitleWidth: min(max(usableW, 280.0), 560.0),
                maxTitleHeight: 104.0,
                fallbackMaxFontSize: 42.0,
                alignPageIndicatorLeading: true
            )

        case .duoOuterLandscape:
            let leadingMargin: Double
            let trailingMargin: Double
            if clearsVerticalRail && metrics.usesVerticalSideDock {
                let insets = duoOuterCompactEditorialHorizontalInsets(
                    for: metrics,
                    safeAreaLeft: clampedLeft,
                    safeAreaRight: clampedRight
                )
                leadingMargin = insets.leading
                trailingMargin = insets.trailing
            } else {
                leadingMargin = duoOuterCompactEditorialLeadingMargin
                trailingMargin = duoOuterCompactEditorialLeadingMargin
            }
            let usableW = max(160.0, w - leadingMargin - trailingMargin)
            return DuoHeroEditorialLayoutSpec(
                isLeftAligned: true,
                leadingMargin: leadingMargin,
                trailingMargin: trailingMargin,
                maxTitleWidth: min(max(usableW, 220.0), 440.0),
                maxTitleHeight: 104.0,
                fallbackMaxFontSize: 42.0,
                alignPageIndicatorLeading: true
            )

        case .padLandscape:
            let margin = 36.0
            let usableW = max(280.0, w - margin * 2.0)
            return DuoHeroEditorialLayoutSpec(
                isLeftAligned: true,
                leadingMargin: margin,
                trailingMargin: margin,
                maxTitleWidth: min(580.0, usableW),
                maxTitleHeight: 104.0,
                fallbackMaxFontSize: 42.0,
                alignPageIndicatorLeading: false
            )

        case .padPortrait:
            let margin = 28.0
            let usableW = max(260.0, w - margin * 2.0)
            return DuoHeroEditorialLayoutSpec(
                isLeftAligned: true,
                leadingMargin: margin,
                trailingMargin: margin,
                maxTitleWidth: min(540.0, usableW),
                maxTitleHeight: 96.0,
                fallbackMaxFontSize: 38.0,
                alignPageIndicatorLeading: false
            )

        case .duoInnerPortrait:
            let margin = 20.0
            let usableW = max(260.0, w - margin * 2.0)
            return DuoHeroEditorialLayoutSpec(
                isLeftAligned: false,
                leadingMargin: margin,
                trailingMargin: margin,
                maxTitleWidth: min(usableW, 480.0),
                maxTitleHeight: 88.0,
                fallbackMaxFontSize: 36.0,
                alignPageIndicatorLeading: false
            )

        case .duoPartiallyFolded:
            let margin = 20.0
            if metrics.isDuoBook {
                let usableW = max(160.0, w - margin * 2.0)
                return DuoHeroEditorialLayoutSpec(
                    isLeftAligned: false,
                    leadingMargin: margin,
                    trailingMargin: margin,
                    maxTitleWidth: min(usableW, 380.0),
                    maxTitleHeight: 84.0,
                    fallbackMaxFontSize: 34.0,
                    alignPageIndicatorLeading: false
                )
            }
            let usableW = max(240.0, w - margin * 2.0)
            return DuoHeroEditorialLayoutSpec(
                isLeftAligned: false,
                leadingMargin: margin,
                trailingMargin: margin,
                maxTitleWidth: min(usableW, 420.0),
                maxTitleHeight: 72.0,
                fallbackMaxFontSize: 34.0,
                alignPageIndicatorLeading: false
            )

        case .compactPhone:
            let margin = 20.0
            let usableW = max(260.0, w - margin * 2.0)
            return DuoHeroEditorialLayoutSpec(
                isLeftAligned: false,
                leadingMargin: margin,
                trailingMargin: margin,
                maxTitleWidth: min(usableW, 350.0),
                maxTitleHeight: 74.0,
                fallbackMaxFontSize: 32.0,
                alignPageIndicatorLeading: false
            )
        }
    }

    /// Physical 40pt active `.division` fold band width/height on iPhone Duo (`455..495pt` on 950pt long edge).
    public static let defaultFoldDivisionBandSize: Double = 40.0
    /// Default vertical hinge occlusion band width in points.
    public static let defaultVerticalHingeWidth: Double = 40.0
    /// Center hinge avoidance band width (points) in partially folded Book posture (`x = 455..495pt`).
    public static let defaultBookFoldedHingeWidth: Double = 40.0
    /// Default centered horizontal crease occlusion band height in points in Tabletop posture (`y = 455..495pt`).
    public static let defaultHorizontalCreaseHeight: Double = 40.0
    /// Symmetric body horizontal margin (points) on VideoDetail in expanded landscape & Book detail trailing pane (`y >= 124pt`).
    public static let duoDetailSymmetricalContentMargin: Double = 24.0
    /// Minimum Y (points) below which VideoDetail body content spans physical full width symmetrically on expanded landscape.
    public static let duoDetailBodyMinY: Double = 124.0

    /// Minimum portrait aspect ratio (`width / height`) indicating a wide-short iPhone Duo outer cover display.
    /// Standard iPhone portrait aspect ratio is ~0.46–0.56 so this yields zero false positives.
    public static let duoOuterMinPortraitAspectRatio: Double = 0.62
    /// Legacy reference minimum shorter side (points) for unfolded display heuristics.
    public static let duoBookMinShortSide: Double = 600.0
    /// Legacy reference minimum aspect ratio for unfolded display heuristics.
    public static let duoBookMinAspectRatio: Double = 0.72

    /// Resolves supported interface orientation policy for a given posture and idiom:
    /// - iPad / Mac: `.all`
    /// - Any of the 6 iPhone Duo postures (including folded outer portrait/landscape): `.allButUpsideDown`
    /// - Standard single-screen straight iPhone (`.compactPhone`): `.portrait`
    public static func supportedOrientationPolicy(
        for metrics: DuoPostureMetrics,
        isPadIdiom: Bool = false
    ) -> DuoSupportedOrientationPolicy {
        if isPadIdiom || metrics.isPad {
            return .all
        }
        if metrics.isAnyDuoPosture {
            return .allButUpsideDown
        }
        return .portrait
    }

    /// Computes the bounding union of ALL active top-edge `.occlusion` (`topRightCameraOrDynamicIsland`)
    /// reserved regions instead of taking only `.first` (so split iOS 27.1+ camera punch-hole + top status/clock
    /// occlusion clusters are avoided as one complete bounding box).
    public static func topEdgeOcclusionUnion(
        from regions: [DuoReservedRegion],
        boundsHeight: Double
    ) -> DuoLayoutRect {
        let clampedH = boundsHeight.isFinite ? max(0.0, boundsHeight) : 0.0
        let maxTopMinY = clampedH > 0.0 ? max(180.0, clampedH * 0.28) : Double.greatestFiniteMagnitude
        let maxTopMaxY = clampedH > 0.0 ? max(200.0, clampedH * 0.45) : Double.greatestFiniteMagnitude
        var combined = DuoLayoutRect.zero
        for region in regions where region.kind == .topRightCameraOrDynamicIsland && !region.rect.isEmpty {
            let r = region.rect
            guard r.minY <= maxTopMinY && r.maxY <= maxTopMaxY else { continue }
            combined = combined.union(r)
        }
        return combined
    }

    /// Computes the bounding union of ALL active lower-half `.occlusion` (`.bottomEdgeCameraOcclusion`)
    /// reserved regions whose `minY >= boundsHeight * duoBottomEdgeOcclusionMinYFraction` (`0.55`).
    public static func bottomEdgeOcclusionUnion(
        from regions: [DuoReservedRegion],
        boundsHeight: Double
    ) -> DuoLayoutRect {
        let clampedH = boundsHeight.isFinite ? max(0.0, boundsHeight) : 0.0
        let minBottomY = clampedH > 0.0 ? (clampedH * duoBottomEdgeOcclusionMinYFraction) : 0.0
        var combined = DuoLayoutRect.zero
        for region in regions where region.kind == .bottomEdgeCameraOcclusion && !region.rect.isEmpty {
            let r = region.rect
            guard r.x.isFinite, r.y.isFinite, r.width.isFinite, r.height.isFinite else { continue }
            guard r.width > 0.0, r.height > 0.0 else { continue }
            if clampedH > 0.0 {
                guard r.minY >= minBottomY else { continue }
            }
            combined = combined.union(r)
        }
        return combined
    }

    /// Determines whether bottom-right hardware camera avoidance must lift vertical rails / docks:
    /// - `true` unconditionally whenever any active lower-half `.bottomEdgeCameraOcclusion` rect is reported;
    /// - `true` whenever rotated/hovering in `.landscapeLeft` with a non-leading vertical rail on
    ///   `.duoInnerLandscape`, `.duoOuterLandscape`, or `.duoPartiallyFolded` (`.bookVertical`);
    /// - `false` otherwise (preserving 100% V22/V23/V24 defaults when orientation is `.unknown` and no bottom occlusion exists).
    public static func hasBottomRightCameraAvoidance(
        posture: MarcoDevicePosture,
        partialFoldMode: DuoPartialFoldSplitMode,
        verticalBarEdge: DuoVerticalBarEdge,
        interfaceOrientation: DuoInterfaceOrientationHint,
        bottomEdgeOcclusionRect: DuoLayoutRect
    ) -> Bool {
        if !bottomEdgeOcclusionRect.isEmpty {
            return true
        }
        guard interfaceOrientation == .landscapeLeft, verticalBarEdge != .leading else {
            return false
        }
        switch posture {
        case .duoInnerLandscape, .duoOuterLandscape:
            return true
        case .duoPartiallyFolded:
            return partialFoldMode == .bookVertical
        case .compactPhone, .duoOuterCompact, .duoInnerPortrait, .padPortrait, .padLandscape:
            return false
        }
    }

    /// Computes bottom margin (points from physical bottom edge) for the centered bottom floating capsule dock
    /// (`.compactPhone`, `.duoInnerPortrait`, `.duoTabletop`). Preserves exact baseline margins when no bottom
    /// occlusion is present, and lifts cleanly above any active `.bottomEdgeCameraOcclusion` rect.
    public static func bottomFloatingDockBottomMargin(
        for metrics: DuoPostureMetrics,
        safeAreaBottom: Double,
        isCompactLandscape: Bool
    ) -> Double {
        let clampedBottom = max(0.0, safeAreaBottom.isFinite ? safeAreaBottom : 0.0)
        let baseMargin: Double = isCompactLandscape
            ? max(clampedBottom - 6.0, 10.0)
            : max(clampedBottom - 14.0, 12.0)
        let bottomOcc = !metrics.bottomEdgeCameraReservedRect.isEmpty
            ? metrics.bottomEdgeCameraReservedRect
            : metrics.statusHeaderGeometry.bottomEdgeOcclusionUnionRect
        guard !bottomOcc.isEmpty, metrics.bounds.height > 0.0 else {
            return baseMargin
        }
        let occLift = max(0.0, metrics.bounds.height - bottomOcc.minY) + 12.0
        return max(baseMargin, occLift)
    }

    /// Returns the calibrated V23/V25 `DuoStatusHeaderGeometry` for a resolved `DuoPostureMetrics` snapshot.
    public static func statusHeaderGeometry(for metrics: DuoPostureMetrics) -> DuoStatusHeaderGeometry {
        metrics.statusHeaderGeometry
    }

    /// Builds calibrated V23/V25 `DuoStatusHeaderGeometry` incorporating top-edge & bottom-edge `.occlusion` union expansion.
    public static func makeStatusHeaderGeometry(
        posture: MarcoDevicePosture,
        partialFoldMode: DuoPartialFoldSplitMode,
        bounds: DuoLayoutRect,
        verticalBarEdge: DuoVerticalBarEdge,
        topRowCenterY: Double,
        topRowLeadingAvoidance: Double,
        topRowTrailingAvoidance: Double,
        verticalSideDockTopClearance: Double,
        verticalSideDockCompactMode: Bool,
        topEdgeOcclusionUnionRect: DuoLayoutRect,
        verticalSideDockBottomClearance: Double = 0.0,
        bottomEdgeOcclusionUnionRect: DuoLayoutRect = .zero,
        interfaceOrientation: DuoInterfaceOrientationHint = .unknown
    ) -> DuoStatusHeaderGeometry {
        let isBook = (posture == .duoPartiallyFolded && partialFoldMode == .bookVertical)
        let isTabletop = (posture == .duoPartiallyFolded && partialFoldMode == .tabletopHorizontal)
        let isDuo = posture == .duoOuterCompact
            || posture == .duoOuterLandscape
            || posture == .duoInnerLandscape
            || posture == .duoInnerPortrait
            || posture == .duoPartiallyFolded
        guard isDuo else {
            return DuoStatusHeaderGeometry(
                rowCenterY: topRowCenterY,
                statusBandHeight: 44.0,
                topRowLeadingAvoidance: topRowLeadingAvoidance > 0.0 ? topRowLeadingAvoidance : 16.0,
                topRowTrailingAvoidance: topRowTrailingAvoidance > 0.0 ? topRowTrailingAvoidance : 16.0,
                verticalRailWidth: 0.0,
                verticalRailCenterAxisFromEdge: verticalDockCenterAxisFromEdge,
                verticalRailEdgeOffset: 0.0,
                verticalRailLowerBias: duoDefaultVerticalRailLowerBias,
                verticalRailTopClearance: 0.0,
                leadingBackButtonSize: 40.0,
                contentBelowStatusMinY: 0.0,
                topEdgeOcclusionUnionRect: topEdgeOcclusionUnionRect,
                verticalRailEdge: .none,
                isCompactRailDensity: false,
                verticalRailBottomClearance: 0.0,
                bottomEdgeOcclusionUnionRect: bottomEdgeOcclusionUnionRect,
                hasBottomRightCameraAvoidance: !bottomEdgeOcclusionUnionRect.isEmpty
            )
        }

        let isOuterPortrait = (posture == .duoOuterCompact)
        let isOuterLandscape = (posture == .duoOuterLandscape)
        let usesVerticalRail = isOuterPortrait || isOuterLandscape || posture == .duoInnerLandscape || isBook
        let isCompactRail = isOuterLandscape || verticalSideDockCompactMode

        let calibratedCenterY: Double
        let calibratedBandHeight: Double
        let calibratedBelowStatusMinY: Double
        let calibratedBackSize: Double
        let calibratedDockTop: Double

        if isOuterPortrait {
            calibratedCenterY = duoOuterPortraitRow1CenterY
            calibratedBandHeight = duoOuterPortraitStatusBandHeight
            calibratedBelowStatusMinY = duoOuterPortraitContentBelowStatusMinY
            calibratedBackSize = duoOuterPortraitBackButtonSize
            calibratedDockTop = duoOuterPortraitDockTopClearance
        } else if isOuterLandscape {
            calibratedCenterY = duoOuterLandscapeRow1CenterY
            calibratedBandHeight = duoOuterLandscapeStatusBandHeight
            calibratedBelowStatusMinY = duoOuterLandscapeContentBelowStatusMinY
            calibratedBackSize = duoDefaultBackButtonSize
            calibratedDockTop = duoOuterLandscapeDockTopClearance
        } else {
            calibratedCenterY = (posture == .duoInnerPortrait || isTabletop)
                ? duoInnerPortraitRow1CenterY
                : duoInnerLandscapeRow1CenterY
            calibratedBandHeight = duoInnerStatusBandHeight
            calibratedBelowStatusMinY = duoInnerContentBelowStatusMinY
            calibratedBackSize = duoDefaultBackButtonSize
            calibratedDockTop = usesVerticalRail ? duoInnerLandscapeDockTopClearance : 0.0
        }

        let baseCenterY = topRowCenterY > 0.0 ? max(topRowCenterY, calibratedCenterY) : calibratedCenterY
        let occlusionMidY: Double = (
            !topEdgeOcclusionUnionRect.isEmpty
                && topEdgeOcclusionUnionRect.minY <= 64.0
                && topEdgeOcclusionUnionRect.maxY <= 110.0
        ) ? topEdgeOcclusionUnionRect.midY : 0.0
        let resolvedCenterY = max(baseCenterY, occlusionMidY)
        let occlusionBelowY: Double = (!topEdgeOcclusionUnionRect.isEmpty && topEdgeOcclusionUnionRect.maxY <= max(bounds.height * 0.45, 200.0))
            ? (topEdgeOcclusionUnionRect.maxY + 12.0)
            : 0.0
        let resolvedBelowStatusMinY = max(calibratedBelowStatusMinY, occlusionBelowY)

        let railWidth: Double = usesVerticalRail
            ? (isCompactRail ? compactOuterLandscapeVerticalDockWidth : defaultVerticalDockWidth)
            : 0.0
        let railEdgeOffset: Double = usesVerticalRail
            ? max(4.0, verticalDockCenterAxisFromEdge - railWidth * 0.5)
            : 0.0
        let resolvedRailEdge: DuoVerticalBarEdge = usesVerticalRail
            ? (verticalBarEdge == .leading ? .leading : .trailing)
            : .none
        let bottomAvoidance = hasBottomRightCameraAvoidance(
            posture: posture,
            partialFoldMode: partialFoldMode,
            verticalBarEdge: resolvedRailEdge,
            interfaceOrientation: interfaceOrientation,
            bottomEdgeOcclusionRect: bottomEdgeOcclusionUnionRect
        )
        let lowerBias: Double
        let resolvedRailBottomClearance: Double
        if usesVerticalRail && bottomAvoidance {
            let occClearance: Double = bottomEdgeOcclusionUnionRect.isEmpty
                ? 0.0
                : (max(0.0, bounds.height - bottomEdgeOcclusionUnionRect.minY) + 12.0)
            let minCameraFloor: Double = isCompactRail
                ? duoOuterLandscapeBottomCameraRailClearance
                : duoInnerBottomCameraRailClearance
            resolvedRailBottomClearance = max(verticalSideDockBottomClearance, minCameraFloor, occClearance)
            lowerBias = duoBottomCameraVerticalRailLowerBias
        } else {
            resolvedRailBottomClearance = usesVerticalRail ? max(0.0, verticalSideDockBottomClearance) : 0.0
            lowerBias = isCompactRail
                ? duoOuterLandscapeVerticalRailLowerBias
                : duoDefaultVerticalRailLowerBias
        }
        let resolvedRailTopClearance: Double = usesVerticalRail
            ? max(verticalSideDockTopClearance, calibratedDockTop, occlusionBelowY)
            : 0.0

        let w = bounds.width
        let occTrailingAvoid: Double = (!topEdgeOcclusionUnionRect.isEmpty && w > 0.0 && topEdgeOcclusionUnionRect.maxX >= w * 0.5)
            ? (max(0.0, w - topEdgeOcclusionUnionRect.minX) + 12.0)
            : 0.0
        let occLeadingAvoid: Double = (!topEdgeOcclusionUnionRect.isEmpty && w > 0.0 && topEdgeOcclusionUnionRect.minX <= w * 0.5 && topEdgeOcclusionUnionRect.maxX <= w * 0.65)
            ? (max(0.0, topEdgeOcclusionUnionRect.maxX) + 12.0)
            : 0.0

        let resolvedLeadingAvoid: Double
        let resolvedTrailingAvoid: Double
        if usesVerticalRail && verticalBarEdge == .leading {
            let leadingBaseline: Double = isOuterPortrait
                ? duoOuterPortraitTopRightAvoidance
                : (isOuterLandscape ? (defaultVerticalDockPhysicalBandWidth + defaultVerticalDockContentGap) : duoInnerTopRightAvoidance)
            resolvedLeadingAvoid = max(leadingBaseline, topRowLeadingAvoidance, occLeadingAvoid)
            resolvedTrailingAvoid = max(duoDefaultTopRowLeadingAvoidance, topRowTrailingAvoidance, occTrailingAvoid)
        } else {
            let trailingBaseline: Double = isOuterPortrait
                ? duoOuterPortraitTopRightAvoidance
                : (isOuterLandscape ? (defaultVerticalDockPhysicalBandWidth + defaultVerticalDockContentGap) : duoInnerTopRightAvoidance)
            resolvedLeadingAvoid = max(duoDefaultTopRowLeadingAvoidance, topRowLeadingAvoidance, occLeadingAvoid)
            resolvedTrailingAvoid = max(trailingBaseline, topRowTrailingAvoidance, occTrailingAvoid)
        }

        return DuoStatusHeaderGeometry(
            rowCenterY: resolvedCenterY,
            statusBandHeight: calibratedBandHeight,
            topRowLeadingAvoidance: resolvedLeadingAvoid,
            topRowTrailingAvoidance: resolvedTrailingAvoid,
            verticalRailWidth: railWidth,
            verticalRailCenterAxisFromEdge: verticalDockCenterAxisFromEdge,
            verticalRailEdgeOffset: railEdgeOffset,
            verticalRailLowerBias: lowerBias,
            verticalRailTopClearance: resolvedRailTopClearance,
            leadingBackButtonSize: calibratedBackSize,
            contentBelowStatusMinY: resolvedBelowStatusMinY,
            topEdgeOcclusionUnionRect: topEdgeOcclusionUnionRect,
            verticalRailEdge: resolvedRailEdge,
            isCompactRailDensity: isCompactRail,
            verticalRailBottomClearance: resolvedRailBottomClearance,
            bottomEdgeOcclusionUnionRect: bottomEdgeOcclusionUnionRect,
            hasBottomRightCameraAvoidance: bottomAvoidance
        )
    }

    /// Infers an asymmetric hardware vertical bar edge (`.leading` / `.trailing`) from `traitCollection.verticalBarEdge`
    /// and asymmetric physical `safeAreaInsets` (`safeLeft >= 56` -> `.leading`, `safeRight >= 56` -> `.trailing`).
    /// Symmetric landscape safe areas (e.g. standard iPhone 59/59) return `nil`.
    public static func inferAsymmetricVerticalBarEdge(
        detectedVerticalBarEdge: DuoVerticalBarEdge? = nil,
        safeAreaLeft: Double,
        safeAreaRight: Double
    ) -> DuoVerticalBarEdge? {
        let left = max(0.0, safeAreaLeft.isFinite ? safeAreaLeft : 0.0)
        let right = max(0.0, safeAreaRight.isFinite ? safeAreaRight : 0.0)

        // Asymmetric physical hardware safe-area insets are authoritative for rotated outer/inner Duo orientation.
        if left >= asymmetricSafeEdgeThreshold && (left - right) >= asymmetricSafeEdgeMinDelta {
            return .leading
        }
        if right >= asymmetricSafeEdgeThreshold && (right - left) >= asymmetricSafeEdgeMinDelta {
            return .trailing
        }
        if let detected = detectedVerticalBarEdge, detected != .none {
            return detected
        }
        return nil
    }

    /// Resolves device posture and reserved-region / hinge-safe pane, dock, navigation capsule, and modal geometry.
    public static func resolvePosture(
        boundsWidth: Double,
        boundsHeight: Double,
        isPadIdiom: Bool,
        horizontalRegular: Bool,
        verticalCompact: Bool,
        safeAreaTop: Double = 0.0,
        safeAreaBottom: Double = 0.0,
        safeAreaLeft: Double = 0.0,
        safeAreaRight: Double = 0.0,
        hingeWidth: Double = defaultVerticalHingeWidth,
        detectedVerticalBarEdge: DuoVerticalBarEdge? = nil,
        detectedReservedRegions: [DuoReservedRegion] = [],
        simulatedOverride: MarcoSimulatedPostureOverride? = nil,
        confirmedDuoHardwareSession: Bool = false,
        interfaceOrientation: DuoInterfaceOrientationHint = .unknown
    ) -> DuoPostureMetrics {
        let w = max(0.0, boundsWidth.isFinite ? boundsWidth : 0.0)
        let h = max(0.0, boundsHeight.isFinite ? boundsHeight : 0.0)
        let topSafe = max(0.0, safeAreaTop.isFinite ? safeAreaTop : 0.0)
        let bottomSafe = max(0.0, safeAreaBottom.isFinite ? safeAreaBottom : 0.0)
        let leftSafe = max(0.0, safeAreaLeft.isFinite ? safeAreaLeft : 0.0)
        let rightSafe = max(0.0, safeAreaRight.isFinite ? safeAreaRight : 0.0)
        let rawHinge = hingeWidth.isFinite ? hingeWidth : defaultVerticalHingeWidth
        let bounds = DuoLayoutRect(x: 0.0, y: 0.0, width: w, height: h)

        let asymmetricEdge = inferAsymmetricVerticalBarEdge(
            detectedVerticalBarEdge: detectedVerticalBarEdge,
            safeAreaLeft: leftSafe,
            safeAreaRight: rightSafe
        )

        let detectedHorizontalCrease = detectedReservedRegions.first { region in
            region.kind == .horizontalFoldCrease
                && !region.rect.isEmpty
                && region.rect.minY > 0.0
                && region.rect.maxY < h
        }
        let detectedVerticalHinge = detectedReservedRegions.first { region in
            region.kind == .verticalFoldHinge
                && !region.rect.isEmpty
                && region.rect.minX > 0.0
                && region.rect.maxX < w
        }

        // Priority 1: Explicit simulated override (CLI / env / automated tests)
        if let override = simulatedOverride {
            switch override {
            case .compactPhone:
                return makeCompactPhoneMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            case .duoOuter:
                return makeDuoOuterCompactMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    safeAreaLeft: leftSafe,
                    safeAreaRight: rightSafe,
                    verticalBarEdge: asymmetricEdge ?? .trailing,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            case .duoOuterLandscape:
                return makeDuoOuterLandscapeMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    safeAreaLeft: leftSafe,
                    safeAreaRight: rightSafe,
                    verticalBarEdge: asymmetricEdge ?? .trailing,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            case .duoInnerLandscape:
                return makeDuoInnerLandscapeMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    safeAreaLeft: leftSafe,
                    safeAreaRight: rightSafe,
                    verticalBarEdge: asymmetricEdge ?? .trailing,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            case .duoInnerPortrait:
                return makeDuoInnerPortraitMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            case .duoTabletop:
                return makeDuoTabletopMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    hingeHeight: max(rawHinge, defaultHorizontalCreaseHeight),
                    detectedCreaseRect: detectedHorizontalCrease?.rect,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            case .duoBookFolded:
                return makeDuoBookFoldedMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    safeAreaLeft: leftSafe,
                    safeAreaRight: rightSafe,
                    hingeWidth: max(rawHinge, defaultBookFoldedHingeWidth),
                    verticalBarEdge: asymmetricEdge ?? .trailing,
                    detectedHingeRect: detectedVerticalHinge?.rect,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            }
        }

        // Priority 2: Runtime-reflected active `.division` fold crease / hinge regions (non-iPad)
        if !isPadIdiom {
            if let horizontalCrease = detectedHorizontalCrease {
                return makeDuoTabletopMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    hingeHeight: horizontalCrease.rect.height,
                    detectedCreaseRect: horizontalCrease.rect,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            }
            if let verticalHinge = detectedVerticalHinge {
                return makeDuoBookFoldedMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    safeAreaLeft: leftSafe,
                    safeAreaRight: rightSafe,
                    hingeWidth: max(verticalHinge.rect.width, defaultBookFoldedHingeWidth),
                    verticalBarEdge: asymmetricEdge ?? .trailing,
                    detectedHingeRect: verticalHinge.rect,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            }
        }

        // Priority 3: iPadOS Portrait / Landscape
        if isPadIdiom {
            return makePadMetrics(
                bounds: bounds,
                safeAreaTop: topSafe,
                safeAreaBottom: bottomSafe,
                detectedReservedRegions: detectedReservedRegions,
                interfaceOrientation: interfaceOrientation
            )
        }

        // Priority 4: Natural UIKit trait + hardware edge detection for iPhone Duo 6 postures
        if horizontalRegular && !verticalCompact {
            // Unfolded inner Duo display (`phone + regular×regular`)
            if w >= h {
                return makeDuoInnerLandscapeMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    safeAreaLeft: leftSafe,
                    safeAreaRight: rightSafe,
                    verticalBarEdge: asymmetricEdge ?? .trailing,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            } else {
                return makeDuoInnerPortraitMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            }
        }

        // Folded outer cover display in landscape:
        // Identified by landscape geometry (`w > h`) combined with:
        // - explicit vertical bar edge or asymmetric physical safe-area inset (`safeLeft >= 56` or `safeRight >= 56`),
        // - OR wide-short outer cover ratio (`0.62 <= h/w < 0.96`, regardless of `verticalCompact` — all straight
        //   single-screen iPhones have `h/w <= 0.5625 < 0.62`, yielding zero false positives!),
        // - OR confirmed foldable hardware session (`confirmedDuoHardwareSession == true`) preventing mid-rotation
        //   near-square intermediate frames (`0.96 <= h/w <= 1.0`) or transient trait lags from dropping to `.compactPhone`.
        if w > h {
            if let edge = asymmetricEdge {
                return makeDuoOuterLandscapeMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    safeAreaLeft: leftSafe,
                    safeAreaRight: rightSafe,
                    verticalBarEdge: edge,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            }
            let landscapeShortRatio = w > 0.0 ? (h / w) : 0.0
            let isWideOuterLandscape = !horizontalRegular
                && landscapeShortRatio >= duoOuterMinPortraitAspectRatio
                && (confirmedDuoHardwareSession ? landscapeShortRatio <= 1.0 : landscapeShortRatio < 0.96)
            if isWideOuterLandscape || confirmedDuoHardwareSession {
                return makeDuoOuterLandscapeMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    safeAreaLeft: leftSafe,
                    safeAreaRight: rightSafe,
                    verticalBarEdge: .trailing,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            }
        }

        // Folded outer cover display in portrait (`w <= h`)
        if !horizontalRegular && !verticalCompact {
            let portraitAspect = h > 0.0 ? (w / h) : 0.0
            let isWideOuterCover = h > 0.0
                && portraitAspect >= duoOuterMinPortraitAspectRatio
                && (confirmedDuoHardwareSession ? portraitAspect <= 1.0 : portraitAspect < 0.96)
            if asymmetricEdge != nil || isWideOuterCover || confirmedDuoHardwareSession {
                return makeDuoOuterCompactMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    safeAreaLeft: leftSafe,
                    safeAreaRight: rightSafe,
                    verticalBarEdge: asymmetricEdge ?? .trailing,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            }
        } else if confirmedDuoHardwareSession && w <= h {
            // Mid-rotation transient portrait frame on confirmed foldable hardware where UIKit traits lag bounds:
            // keep Duo portrait posture instead of transiently dropping to `.compactPhone`.
            if horizontalRegular {
                return makeDuoInnerPortraitMetrics(
                    bounds: bounds,
                    safeAreaTop: topSafe,
                    safeAreaBottom: bottomSafe,
                    detectedReservedRegions: detectedReservedRegions,
                    interfaceOrientation: interfaceOrientation
                )
            }
            return makeDuoOuterCompactMetrics(
                bounds: bounds,
                safeAreaTop: topSafe,
                safeAreaBottom: bottomSafe,
                safeAreaLeft: leftSafe,
                safeAreaRight: rightSafe,
                verticalBarEdge: asymmetricEdge ?? .trailing,
                detectedReservedRegions: detectedReservedRegions,
                interfaceOrientation: interfaceOrientation
            )
        }

        // Standard tall iPhone portrait or standard symmetric-safe-area iPhone landscape
        return makeCompactPhoneMetrics(
            bounds: bounds,
            safeAreaTop: topSafe,
            safeAreaBottom: bottomSafe,
            detectedReservedRegions: detectedReservedRegions,
            interfaceOrientation: interfaceOrientation
        )
    }

    /// Computes symmetric per-column item width inside one Duo pane (left or right of the center hinge/gap).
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
    /// In Tabletop posture (`metrics.isDuoTabletop`), lifts subtitles strictly into `topCinemaPaneRect`
    /// at least `16pt` above `hingeOcclusionRect.minY` (measured relative to `safeAreaLayoutGuide.bottomAnchor`).
    public static func subtitleSafeBottomOffset(
        for metrics: DuoPostureMetrics,
        safeAreaBottom: Double,
        isHudVisible: Bool
    ) -> Double {
        let clampedBottom = max(0.0, safeAreaBottom.isFinite ? safeAreaBottom : 0.0)
        if metrics.isDuoTabletop {
            let offsetFromWindowBottom = (metrics.bounds.height - metrics.hingeOcclusionRect.minY) + 16.0
            return max(16.0, offsetFromWindowBottom - clampedBottom)
        }
        return isHudVisible ? 128.0 : 32.0
    }

    /// Resolves iPad top status bar clearance (points) from physical top safe area and system status bar height.
    /// Guarantees at least `24pt` clearance whenever the status bar is visible so floating top chrome never collides with clock/date/battery.
    public static func padStatusBarClearance(
        physicalSafeAreaTop: Double,
        statusBarFrameHeight: Double,
        isStatusBarHidden: Bool
    ) -> Double {
        let safeTop = max(0.0, physicalSafeAreaTop.isFinite ? physicalSafeAreaTop : 0.0)
        guard !isStatusBarHidden else {
            return safeTop
        }
        let barHeight = max(0.0, statusBarFrameHeight.isFinite ? statusBarFrameHeight : 0.0)
        return max(safeTop, barHeight, 24.0)
    }

    /// Minimum top offset (from physical view top edge) for the centered iPad / regular-width top floating glass capsule.
    /// Always `>= 32pt` when the status bar is visible.
    public static func padTopCapsuleMinY(statusBarClearance: Double) -> Double {
        let clearance = max(0.0, statusBarClearance.isFinite ? statusBarClearance : 0.0)
        return clearance + 8.0
    }

    /// Target Row-1 controls centerY (points from physical top edge) aligned with the system Wi-Fi / clock axis
    /// across all 6 iPhone Duo postures (`48.0pt` standard, `40.0pt` compact outer landscape, expanded by top occlusion midY).
    public static func duoTopRowTargetCenterY(for metrics: DuoPostureMetrics) -> Double {
        if metrics.statusHeaderGeometry.rowCenterY > 0.0 {
            return metrics.statusHeaderGeometry.rowCenterY
        }
        if metrics.topRowCenterY > 0.0 {
            return metrics.topRowCenterY
        }
        switch metrics.posture {
        case .duoInnerLandscape:
            return duoInnerLandscapeRow1CenterY
        case .duoInnerPortrait:
            return duoInnerPortraitRow1CenterY
        case .duoOuterCompact:
            return duoOuterPortraitRow1CenterY
        case .duoOuterLandscape:
            return duoOuterLandscapeRow1CenterY
        case .duoPartiallyFolded:
            return metrics.isDuoBook ? duoInnerLandscapeRow1CenterY : duoInnerPortraitRow1CenterY
        case .compactPhone, .padPortrait, .padLandscape:
            return 0.0
        }
    }

    /// Leading edge clearance (points from physical leading edge) for Row-1 floating controls on all 6 Duo postures.
    /// Mirrors to calibrated dock/status avoidance (`208pt` outer portrait / `156pt` inner & Book / `100pt` outer landscape)
    /// whenever `verticalBarEdge == .leading`, expanded by any leading top-edge `.occlusion` union.
    public static func duoTopRowLeadingAvoidance(
        for metrics: DuoPostureMetrics,
        safeAreaLeft: Double = 0.0
    ) -> Double {
        let safeLeft = max(0.0, safeAreaLeft.isFinite ? safeAreaLeft : 0.0)
        guard metrics.isAnyDuoPosture else {
            return metrics.topRowLeadingAvoidance > 0.0 ? metrics.topRowLeadingAvoidance : metrics.horizontalContentMargin
        }
        let headerLeading = metrics.statusHeaderGeometry.topRowLeadingAvoidance
        if metrics.usesVerticalSideDock && metrics.verticalBarEdge == .leading {
            let dockAvoid = max(safeLeft, defaultVerticalDockPhysicalBandWidth) + defaultVerticalDockContentGap
            return max(headerLeading, metrics.topRowLeadingAvoidance, dockAvoid)
        }
        return max(headerLeading, metrics.topRowLeadingAvoidance, duoDefaultTopRowLeadingAvoidance)
    }

    /// Trailing edge clearance (points from physical trailing edge) for Row-1 floating controls across all 6 Duo postures:
    /// - Outer Portrait (`.trailing`): `>= 208pt` (clearing extended top-right camera + status cluster, expanded by `.occlusion` union)
    /// - Inner Landscape, Book, Inner Portrait & Tabletop: `>= 156pt` (expanded by `.occlusion` union)
    /// - Outer Landscape: mirrored (`>= 100pt` when `.trailing`, `>= 20pt` when `.leading`, expanded by `.occlusion` union)
    public static func duoTopRowTrailingAvoidance(
        for metrics: DuoPostureMetrics,
        boundsWidth: Double? = nil,
        safeAreaRight: Double = 0.0
    ) -> Double {
        guard metrics.isAnyDuoPosture else {
            return metrics.horizontalContentMargin
        }
        let w = max(boundsWidth ?? metrics.bounds.width, metrics.bounds.width)
        let safeRight = max(0.0, safeAreaRight.isFinite ? safeAreaRight : 0.0)
        let headerTrailing = metrics.statusHeaderGeometry.topRowTrailingAvoidance
        let occlusionAvoid = occlusionEdgeAvoidances(
            rect: metrics.topRightCameraReservedRect,
            boundsWidth: w
        ).trailing

        if metrics.isDuoInnerPortrait || metrics.isDuoTabletop {
            return max(duoInnerTopRightAvoidance, headerTrailing, metrics.topRowTrailingAvoidance, occlusionAvoid)
        }

        if metrics.usesVerticalSideDock {
            if metrics.verticalBarEdge == .leading {
                // Mirrored: vertical status/dock bar is on the leading edge, so trailing uses clean margin unless occluded.
                return max(duoDefaultTopRowLeadingAvoidance, headerTrailing, metrics.topRowTrailingAvoidance, occlusionAvoid)
            }
            let dockAvoid = max(safeRight, defaultVerticalDockPhysicalBandWidth) + defaultVerticalDockContentGap
            return max(dockAvoid, headerTrailing, metrics.topRowTrailingAvoidance, occlusionAvoid)
        }

        return max(metrics.horizontalContentMargin, headerTrailing, occlusionAvoid)
    }

    /// Physical top offset (points from view top edge) anchoring Row-1 controls strictly level with the
    /// hardware status bar / camera axis (`46/40/43pt`) across all 6 iPhone Duo postures.
    public static func duoTopRowPhysicalTop(
        for metrics: DuoPostureMetrics,
        safeAreaTop: Double,
        controlHeight: Double = 40.0
    ) -> Double {
        let topSafe = max(0.0, safeAreaTop.isFinite ? safeAreaTop : 0.0)
        let h = max(24.0, controlHeight.isFinite ? controlHeight : 40.0)
        if metrics.isAnyDuoPosture {
            let targetCenterY = duoTopRowTargetCenterY(for: metrics)
            if targetCenterY > 0.0 {
                return max(6.0, targetCenterY - h * 0.5)
            }
        }
        let cameraRect = metrics.topRightCameraReservedRect
        if !cameraRect.isEmpty {
            return max(6.0, cameraRect.midY - h * 0.5)
        }
        if topSafe > h + 8.0 {
            return min(14.0, max(6.0, (topSafe - h) * 0.5))
        }
        return 6.0
    }

    /// Computes whether the Home floating header (`MarcoMovie` left + `[多仓][源管理][配置]` right) fits on a single row
    /// alongside the centered top floating capsule or drops cleanly onto a second row below the capsule.
    public static func homeHeaderLayout(
        isPad: Bool,
        effectiveWidth: Double,
        statusBarClearance: Double,
        padCapsuleMaxWidth: Double = 440.0,
        estimatedLeftWidth: Double = 152.0,
        estimatedRightWidth: Double = 186.0
    ) -> (isSingleRow: Bool, topFromPhysicalEdge: Double) {
        let w = max(0.0, effectiveWidth.isFinite ? effectiveWidth : 0.0)
        let clearance = max(0.0, statusBarClearance.isFinite ? statusBarClearance : 0.0)
        guard isPad else {
            return (isSingleRow: true, topFromPhysicalEdge: max(clearance, 6.0))
        }
        let capsuleW = max(0.0, padCapsuleMaxWidth.isFinite ? padCapsuleMaxWidth : 440.0)
        let leftW = max(0.0, estimatedLeftWidth.isFinite ? estimatedLeftWidth : 152.0)
        let rightW = max(0.0, estimatedRightWidth.isFinite ? estimatedRightWidth : 186.0)
        let sideClearance = (w - capsuleW) * 0.5
        let minRequiredSide = max(leftW, rightW) + 28.0
        if w >= 980.0 && sideClearance >= minRequiredSide {
            return (isSingleRow: true, topFromPhysicalEdge: clearance + 10.0)
        }
        return (isSingleRow: false, topFromPhysicalEdge: clearance + 58.0)
    }

    /// Responsive column count for the Home curated widescreen topic bento shelf (`光影风向标`).
    public static func curatedTopicBentoColumns(usableWidth: Double) -> Int {
        let w = max(0.0, usableWidth.isFinite ? usableWidth : 0.0)
        if w >= 960.0 {
            return 4
        }
        if w >= 680.0 {
            return 3
        }
        return 2
    }

    /// Responsive card width for the iPad Home Continue Watching (`继续观看`) horizontal shelf.
    public static func continueWatchingCardWidth(usableWidth: Double, isLandscape: Bool) -> Double {
        let w = max(0.0, usableWidth.isFinite ? usableWidth : 0.0)
        if isLandscape {
            return min(max(w / 4.25, 236.0), 276.0)
        }
        return min(max(w / 3.25, 220.0), 260.0)
    }

    // MARK: - Reserved Region & Vertical Side Dock Geometry Helpers

    private static func occlusionEdgeAvoidances(
        rect: DuoLayoutRect,
        boundsWidth: Double
    ) -> (leading: Double, trailing: Double) {
        guard !rect.isEmpty, boundsWidth > 0.0 else { return (0.0, 0.0) }
        let trailingAvoid: Double = (rect.maxX >= boundsWidth * 0.5)
            ? (max(0.0, boundsWidth - rect.minX) + 12.0)
            : 0.0
        let leadingAvoid: Double = (rect.minX <= boundsWidth * 0.5 && rect.maxX <= boundsWidth * 0.65)
            ? (max(0.0, rect.maxX) + 12.0)
            : 0.0
        return (leadingAvoid, trailingAvoid)
    }

    private static func mergedReservedRegions(
        base: [DuoReservedRegion],
        synthesizing kind: DuoReservedRegionKind,
        rect: DuoLayoutRect
    ) -> [DuoReservedRegion] {
        guard !rect.isEmpty else { return base }
        if base.contains(where: { $0.kind == kind && !$0.rect.isEmpty }) {
            return base
        }
        return base + [DuoReservedRegion(kind: kind, rect: rect)]
    }

    private struct VerticalDockGeometry {
        let dockRect: DuoLayoutRect
        let topClearance: Double
        let bottomClearance: Double
        let leftContentInset: Double
        let rightContentInset: Double
        let compactMode: Bool
    }

    private static func makeVerticalSideDockGeometry(
        posture: MarcoDevicePosture,
        partialFoldMode: DuoPartialFoldSplitMode,
        boundsWidth w: Double,
        boundsHeight h: Double,
        edge: DuoVerticalBarEdge,
        compact: Bool,
        minimumTopClearance: Double,
        safeAreaLeft: Double,
        safeAreaRight: Double,
        safeAreaBottom: Double,
        cameraRect: DuoLayoutRect,
        bottomEdgeOcclusionRect: DuoLayoutRect,
        interfaceOrientation: DuoInterfaceOrientationHint
    ) -> VerticalDockGeometry {
        let effectiveEdge: DuoVerticalBarEdge = (edge == .leading) ? .leading : .trailing
        let targetDockW = compact ? compactOuterLandscapeVerticalDockWidth : defaultVerticalDockWidth
        let dockW = min(targetDockW, w)
        // Align vertical dock center axis strictly to 48pt from the attached physical screen edge:
        // - Standard 56pt dock: edgeOffset = 48 - 28 = 20pt (`trailing = -20pt` or `leading = +20pt`)
        // - Compact 52pt dock:  edgeOffset = 48 - 26 = 22pt (`trailing = -22pt` or `leading = +22pt`)
        // NEVER subtract safeRight=84pt which pushes the dock into page content!
        let edgeOffset = max(4.0, verticalDockCenterAxisFromEdge - dockW * 0.5)
        let dockX: Double
        if effectiveEdge == .leading {
            dockX = min(edgeOffset, max(0.0, w - dockW))
        } else {
            dockX = max(0.0, w - edgeOffset - dockW)
        }

        let cameraAvoidY: Double = (!cameraRect.isEmpty && cameraRect.maxY <= h * 0.45)
            ? (cameraRect.maxY + 12.0)
            : 0.0
        let topClearance = max(minimumTopClearance, cameraAvoidY)
        let baseBottomMargin = compact
            ? (max(safeAreaBottom, 12.0) + 8.0)
            : (max(safeAreaBottom, 16.0) + 12.0)
        let needsBottomAvoidance = hasBottomRightCameraAvoidance(
            posture: posture,
            partialFoldMode: partialFoldMode,
            verticalBarEdge: effectiveEdge,
            interfaceOrientation: interfaceOrientation,
            bottomEdgeOcclusionRect: bottomEdgeOcclusionRect
        )
        let bottomMargin: Double
        let lowerBias: Double
        if needsBottomAvoidance {
            let occClearance: Double = bottomEdgeOcclusionRect.isEmpty
                ? 0.0
                : (max(0.0, h - bottomEdgeOcclusionRect.minY) + 12.0)
            let minCameraFloor: Double = (posture == .duoOuterLandscape || compact)
                ? duoOuterLandscapeBottomCameraRailClearance
                : duoInnerBottomCameraRailClearance
            bottomMargin = max(baseBottomMargin, minCameraFloor, occClearance)
            lowerBias = duoBottomCameraVerticalRailLowerBias
        } else {
            bottomMargin = baseBottomMargin
            lowerBias = compact ? duoOuterLandscapeVerticalRailLowerBias : duoDefaultVerticalRailLowerBias
        }
        let availableBandH = max(0.0, h - topClearance - bottomMargin)
        let maxDockH = compact ? compactOuterLandscapeVerticalDockMaxHeight : 310.0
        let dockH = min(maxDockH, availableBandH)
        let dockY = topClearance + max(0.0, (availableBandH - dockH) * lowerBias)

        let dockRect = DuoLayoutRect(x: dockX, y: dockY, width: dockW, height: dockH)
        let physicalEdgeSafe = (effectiveEdge == .leading) ? safeAreaLeft : safeAreaRight
        let effectiveContentClearance = w > 0.0
            ? (max(physicalEdgeSafe, defaultVerticalDockPhysicalBandWidth) + defaultVerticalDockContentGap)
            : 0.0

        return VerticalDockGeometry(
            dockRect: dockRect,
            topClearance: topClearance,
            bottomClearance: bottomMargin,
            leftContentInset: effectiveEdge == .leading ? effectiveContentClearance : 0.0,
            rightContentInset: effectiveEdge == .trailing ? effectiveContentClearance : 0.0,
            compactMode: compact
        )
    }

    // MARK: - Private Posture Builders

    private static func makeCompactPhoneMetrics(
        bounds: DuoLayoutRect,
        safeAreaTop: Double,
        safeAreaBottom: Double,
        detectedReservedRegions: [DuoReservedRegion],
        interfaceOrientation: DuoInterfaceOrientationHint
    ) -> DuoPostureMetrics {
        let modalHeight = max(0.0, bounds.height - safeAreaTop - safeAreaBottom)
        let modalRect = DuoLayoutRect(
            x: 0.0,
            y: safeAreaTop,
            width: bounds.width,
            height: modalHeight
        )
        let detectedCamera = topEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: bounds.height
        )
        let detectedBottomCamera = bottomEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: bounds.height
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
            duoGridColumnsPerPane: 0,
            partialFoldMode: .none,
            verticalBarEdge: .none,
            reservedRegions: detectedReservedRegions,
            topRightCameraReservedRect: detectedCamera,
            verticalSideDockRect: .zero,
            contentRightInsetForVerticalDock: 0.0,
            evenGridColumns: 0,
            bottomEdgeCameraReservedRect: detectedBottomCamera,
            interfaceOrientationHint: interfaceOrientation
        )
    }

    /// Posture 1: Folded Outer Cover Portrait (`.duoOuterCompact`)
    /// - Vertical side dock (56pt, center axis 48pt -> edgeOffset 20pt, lower bias 0.62), top clearance >= 182pt, bottom dock HIDDEN
    /// - Row-1 centerY = 46pt, statusBandHeight = 54pt, trailing avoidance >= 208pt (mirrored when `.leading`)
    private static func makeDuoOuterCompactMetrics(
        bounds: DuoLayoutRect,
        safeAreaTop: Double,
        safeAreaBottom: Double,
        safeAreaLeft: Double,
        safeAreaRight: Double,
        verticalBarEdge: DuoVerticalBarEdge,
        detectedReservedRegions: [DuoReservedRegion],
        interfaceOrientation: DuoInterfaceOrientationHint
    ) -> DuoPostureMetrics {
        let w = bounds.width
        let h = bounds.height
        let edge: DuoVerticalBarEdge = (verticalBarEdge == .leading) ? .leading : .trailing

        let detectedCamera = topEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: h
        )
        let detectedBottomCamera = bottomEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: h
        )

        let dock = makeVerticalSideDockGeometry(
            posture: .duoOuterCompact,
            partialFoldMode: .none,
            boundsWidth: w,
            boundsHeight: h,
            edge: edge,
            compact: false,
            minimumTopClearance: duoOuterPortraitDockTopClearance,
            safeAreaLeft: safeAreaLeft,
            safeAreaRight: safeAreaRight,
            safeAreaBottom: safeAreaBottom,
            cameraRect: detectedCamera,
            bottomEdgeOcclusionRect: detectedBottomCamera,
            interfaceOrientation: interfaceOrientation
        )

        let modalHeight = max(0.0, h - safeAreaTop - safeAreaBottom)
        let modalX = edge == .leading ? dock.leftContentInset : 0.0
        let modalW = max(0.0, w - dock.leftContentInset - dock.rightContentInset)
        let modalRect = DuoLayoutRect(
            x: modalX,
            y: safeAreaTop,
            width: modalW,
            height: modalHeight
        )

        let occ = occlusionEdgeAvoidances(rect: detectedCamera, boundsWidth: w)
        let topLeading = edge == .leading
            ? max(dock.leftContentInset, duoOuterPortraitTopRightAvoidance, occ.leading)
            : max(duoDefaultTopRowLeadingAvoidance, occ.leading)
        let topTrailing = edge == .trailing
            ? max(dock.rightContentInset, duoOuterPortraitTopRightAvoidance, occ.trailing)
            : max(duoDefaultTopRowLeadingAvoidance, occ.trailing)

        return DuoPostureMetrics(
            posture: .duoOuterCompact,
            bounds: bounds,
            hingeOcclusionRect: .zero,
            leadingPaneRect: bounds,
            trailingPaneRect: .zero,
            topCinemaPaneRect: bounds,
            bottomDeckPaneRect: .zero,
            topNavAnchorRect: .zero,
            singlePaneModalRect: modalRect,
            horizontalContentMargin: 16.0,
            duoGridColumnsPerPane: 0,
            partialFoldMode: .none,
            verticalBarEdge: edge,
            reservedRegions: detectedReservedRegions,
            topRightCameraReservedRect: detectedCamera,
            verticalSideDockRect: dock.dockRect,
            contentRightInsetForVerticalDock: dock.rightContentInset,
            evenGridColumns: 0,
            contentLeftInsetForVerticalDock: dock.leftContentInset,
            verticalSideDockTopClearance: dock.topClearance,
            verticalSideDockCompactMode: false,
            verticalSideDockCenterAxisFromEdge: verticalDockCenterAxisFromEdge,
            topRowCenterY: duoOuterPortraitRow1CenterY,
            topRowLeadingAvoidance: topLeading,
            topRowTrailingAvoidance: topTrailing,
            verticalSideDockBottomClearance: dock.bottomClearance,
            bottomEdgeCameraReservedRect: detectedBottomCamera,
            interfaceOrientationHint: interfaceOrientation
        )
    }

    /// Posture 2: Folded Outer Cover Landscape (`.duoOuterLandscape`)
    /// - Compact vertical side dock (52pt width, 36pt buttons, total height <= 310pt, center axis 48pt -> edgeOffset 22pt, lower bias 0.58)
    /// - Top clearance >= 96pt; supports both `.leading` and `.trailing` rotation mirroring; bottom dock HIDDEN
    /// - Row-1 centerY = 40pt, statusBandHeight = 46pt with mirrored leading/trailing clearance
    private static func makeDuoOuterLandscapeMetrics(
        bounds: DuoLayoutRect,
        safeAreaTop: Double,
        safeAreaBottom: Double,
        safeAreaLeft: Double,
        safeAreaRight: Double,
        verticalBarEdge: DuoVerticalBarEdge,
        detectedReservedRegions: [DuoReservedRegion],
        interfaceOrientation: DuoInterfaceOrientationHint
    ) -> DuoPostureMetrics {
        let w = bounds.width
        let h = bounds.height
        let edge: DuoVerticalBarEdge = (verticalBarEdge == .leading) ? .leading : .trailing

        let detectedCamera = topEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: h
        )
        let detectedBottomCamera = bottomEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: h
        )

        let dock = makeVerticalSideDockGeometry(
            posture: .duoOuterLandscape,
            partialFoldMode: .none,
            boundsWidth: w,
            boundsHeight: h,
            edge: edge,
            compact: true,
            minimumTopClearance: duoOuterLandscapeDockTopClearance,
            safeAreaLeft: safeAreaLeft,
            safeAreaRight: safeAreaRight,
            safeAreaBottom: safeAreaBottom,
            cameraRect: detectedCamera,
            bottomEdgeOcclusionRect: detectedBottomCamera,
            interfaceOrientation: interfaceOrientation
        )

        let availableH = max(0.0, h - safeAreaTop - safeAreaBottom)
        let usableW = max(0.0, w - dock.leftContentInset - dock.rightContentInset)
        let modalW = max(0.0, min(520.0, usableW - 24.0))
        let modalH = max(0.0, min(420.0, availableH - 24.0))
        let modalX = dock.leftContentInset + max(12.0, (usableW - modalW) * 0.5)
        let modalY = safeAreaTop + max(12.0, (availableH - modalH) * 0.5)
        let modalRect = DuoLayoutRect(x: modalX, y: modalY, width: modalW, height: modalH)

        let occ = occlusionEdgeAvoidances(rect: detectedCamera, boundsWidth: w)
        let topLeading = edge == .leading
            ? max(dock.leftContentInset, occ.leading)
            : max(duoDefaultTopRowLeadingAvoidance, occ.leading)
        let topTrailing = edge == .trailing
            ? max(dock.rightContentInset, occ.trailing)
            : max(duoDefaultTopRowLeadingAvoidance, occ.trailing)

        return DuoPostureMetrics(
            posture: .duoOuterLandscape,
            bounds: bounds,
            hingeOcclusionRect: .zero,
            leadingPaneRect: bounds,
            trailingPaneRect: .zero,
            topCinemaPaneRect: bounds,
            bottomDeckPaneRect: .zero,
            topNavAnchorRect: .zero,
            singlePaneModalRect: modalRect,
            horizontalContentMargin: 16.0,
            duoGridColumnsPerPane: 0,
            partialFoldMode: .none,
            verticalBarEdge: edge,
            reservedRegions: detectedReservedRegions,
            topRightCameraReservedRect: detectedCamera,
            verticalSideDockRect: dock.dockRect,
            contentRightInsetForVerticalDock: dock.rightContentInset,
            evenGridColumns: 0,
            contentLeftInsetForVerticalDock: dock.leftContentInset,
            verticalSideDockTopClearance: dock.topClearance,
            verticalSideDockCompactMode: true,
            verticalSideDockCenterAxisFromEdge: verticalDockCenterAxisFromEdge,
            topRowCenterY: duoOuterLandscapeRow1CenterY,
            topRowLeadingAvoidance: topLeading,
            topRowTrailingAvoidance: topTrailing,
            verticalSideDockBottomClearance: dock.bottomClearance,
            bottomEdgeCameraReservedRect: detectedBottomCamera,
            interfaceOrientationHint: interfaceOrientation
        )
    }

    /// Posture 5: Unfolded Inner Landscape (`.duoInnerLandscape`)
    /// - Standard 56pt vertical side dock aligned to 48pt status axis (`trailing = -20pt` / `leading = +20pt`, lower bias 0.62), top clearance >= 136pt
    /// - Row-1 centerY = 43pt, statusBandHeight = 44pt, dock-side avoidance >= 156pt
    /// - Full-bleed Hero extending beneath smoked glass dock; content clears dock without double inset
    private static func makeDuoInnerLandscapeMetrics(
        bounds: DuoLayoutRect,
        safeAreaTop: Double,
        safeAreaBottom: Double,
        safeAreaLeft: Double,
        safeAreaRight: Double,
        verticalBarEdge: DuoVerticalBarEdge,
        detectedReservedRegions: [DuoReservedRegion],
        interfaceOrientation: DuoInterfaceOrientationHint
    ) -> DuoPostureMetrics {
        let w = bounds.width
        let h = bounds.height
        let edge: DuoVerticalBarEdge = (verticalBarEdge == .leading) ? .leading : .trailing

        let detectedCamera = topEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: h
        )
        let detectedBottomCamera = bottomEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: h
        )

        let dock = makeVerticalSideDockGeometry(
            posture: .duoInnerLandscape,
            partialFoldMode: .none,
            boundsWidth: w,
            boundsHeight: h,
            edge: edge,
            compact: false,
            minimumTopClearance: duoInnerLandscapeDockTopClearance,
            safeAreaLeft: safeAreaLeft,
            safeAreaRight: safeAreaRight,
            safeAreaBottom: safeAreaBottom,
            cameraRect: detectedCamera,
            bottomEdgeOcclusionRect: detectedBottomCamera,
            interfaceOrientation: interfaceOrientation
        )

        let availableH = max(0.0, h - safeAreaTop - safeAreaBottom)
        let usableW = max(0.0, w - dock.leftContentInset - dock.rightContentInset)
        let modalW = max(0.0, min(620.0, usableW - 32.0))
        let modalH = max(0.0, min(660.0, availableH - 40.0))
        let modalX = dock.leftContentInset + max(16.0, (usableW - modalW) * 0.5)
        let modalY = safeAreaTop + max(0.0, (availableH - modalH) * 0.5)
        let modalRect = DuoLayoutRect(x: modalX, y: modalY, width: modalW, height: modalH)

        let occ = occlusionEdgeAvoidances(rect: detectedCamera, boundsWidth: w)
        let topLeading = edge == .leading
            ? max(dock.leftContentInset, duoInnerTopRightAvoidance, occ.leading)
            : max(duoDefaultTopRowLeadingAvoidance, occ.leading)
        let topTrailing = edge == .trailing
            ? max(dock.rightContentInset, duoInnerTopRightAvoidance, occ.trailing)
            : max(duoDefaultTopRowLeadingAvoidance, occ.trailing)

        return DuoPostureMetrics(
            posture: .duoInnerLandscape,
            bounds: bounds,
            hingeOcclusionRect: .zero,
            leadingPaneRect: bounds,
            trailingPaneRect: .zero,
            topCinemaPaneRect: bounds,
            bottomDeckPaneRect: .zero,
            topNavAnchorRect: .zero,
            singlePaneModalRect: modalRect,
            horizontalContentMargin: 20.0,
            duoGridColumnsPerPane: 0,
            partialFoldMode: .none,
            verticalBarEdge: edge,
            reservedRegions: detectedReservedRegions,
            topRightCameraReservedRect: detectedCamera,
            verticalSideDockRect: dock.dockRect,
            contentRightInsetForVerticalDock: dock.rightContentInset,
            evenGridColumns: 4,
            contentLeftInsetForVerticalDock: dock.leftContentInset,
            verticalSideDockTopClearance: dock.topClearance,
            verticalSideDockCompactMode: false,
            verticalSideDockCenterAxisFromEdge: verticalDockCenterAxisFromEdge,
            topRowCenterY: duoInnerLandscapeRow1CenterY,
            topRowLeadingAvoidance: topLeading,
            topRowTrailingAvoidance: topTrailing,
            verticalSideDockBottomClearance: dock.bottomClearance,
            bottomEdgeCameraReservedRect: detectedBottomCamera,
            interfaceOrientationHint: interfaceOrientation
        )
    }

    /// Posture 6: Unfolded Inner Portrait (`.duoInnerPortrait`)
    /// - Centered bottom floating Liquid Glass dock (`maxWidth 430pt`), ZERO vertical dock, ZERO top glass capsule
    /// - Row-1 centerY = 43pt, statusBandHeight = 44pt, right status avoidance >= 156pt
    /// - 2:3 non-collage portrait Hero + 4-column grid
    private static func makeDuoInnerPortraitMetrics(
        bounds: DuoLayoutRect,
        safeAreaTop: Double,
        safeAreaBottom: Double,
        detectedReservedRegions: [DuoReservedRegion],
        interfaceOrientation: DuoInterfaceOrientationHint
    ) -> DuoPostureMetrics {
        let w = bounds.width
        let h = bounds.height

        let availableH = max(0.0, h - safeAreaTop - safeAreaBottom)
        let modalW = max(0.0, min(620.0, w - 32.0))
        let modalH = max(0.0, min(660.0, availableH - 40.0))
        let modalX = (w - modalW) * 0.5
        let modalY = safeAreaTop + max(0.0, (availableH - modalH) * 0.5)
        let modalRect = DuoLayoutRect(x: modalX, y: modalY, width: modalW, height: modalH)

        let detectedCamera = topEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: h
        )
        let detectedBottomCamera = bottomEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: h
        )
        let occ = occlusionEdgeAvoidances(rect: detectedCamera, boundsWidth: w)

        return DuoPostureMetrics(
            posture: .duoInnerPortrait,
            bounds: bounds,
            hingeOcclusionRect: .zero,
            leadingPaneRect: bounds,
            trailingPaneRect: .zero,
            topCinemaPaneRect: bounds,
            bottomDeckPaneRect: .zero,
            topNavAnchorRect: .zero,
            singlePaneModalRect: modalRect,
            horizontalContentMargin: 20.0,
            duoGridColumnsPerPane: 0,
            partialFoldMode: .none,
            verticalBarEdge: .none,
            reservedRegions: detectedReservedRegions,
            topRightCameraReservedRect: detectedCamera,
            verticalSideDockRect: .zero,
            contentRightInsetForVerticalDock: 0.0,
            evenGridColumns: 4,
            contentLeftInsetForVerticalDock: 0.0,
            verticalSideDockTopClearance: 0.0,
            verticalSideDockCompactMode: false,
            verticalSideDockCenterAxisFromEdge: verticalDockCenterAxisFromEdge,
            topRowCenterY: duoInnerPortraitRow1CenterY,
            topRowLeadingAvoidance: max(duoDefaultTopRowLeadingAvoidance, occ.leading),
            topRowTrailingAvoidance: max(duoInnerTopRightAvoidance, occ.trailing),
            bottomEdgeCameraReservedRect: detectedBottomCamera,
            interfaceOrientationHint: interfaceOrientation
        )
    }

    /// Posture 4: Partially Folded Book Vertical (`.duoPartiallyFolded` + `.bookVertical`)
    /// - 40pt vertical division crease (`x = 455..495pt` on 950pt width) with ZERO controls/text
    /// - Left page `0..455pt`; right page `495..867pt` (with right 84pt vertical dock), or `495..927pt` on Detail (no right dock)
    /// - Retains right 84pt vertical side dock (`56pt` centered at 48pt axis -> `trailing = -20pt`, lower bias 0.62, top clearance >= 136pt)
    /// - Row-1 centerY = 43pt, trailing avoidance >= 156pt, top bar split across left & right pages without crossing crease
    private static func makeDuoBookFoldedMetrics(
        bounds: DuoLayoutRect,
        safeAreaTop: Double,
        safeAreaBottom: Double,
        safeAreaLeft: Double,
        safeAreaRight: Double,
        hingeWidth: Double,
        verticalBarEdge: DuoVerticalBarEdge,
        detectedHingeRect: DuoLayoutRect?,
        detectedReservedRegions: [DuoReservedRegion],
        interfaceOrientation: DuoInterfaceOrientationHint
    ) -> DuoPostureMetrics {
        let w = bounds.width
        let h = bounds.height
        let edge: DuoVerticalBarEdge = (verticalBarEdge == .leading) ? .leading : .trailing

        let hingeRect: DuoLayoutRect
        if let detected = detectedHingeRect, !detected.isEmpty {
            let widenedW = min(w, max(detected.width, defaultBookFoldedHingeWidth))
            let clampedX = min(max(0.0, detected.midX - widenedW * 0.5), max(0.0, w - widenedW))
            hingeRect = DuoLayoutRect(x: clampedX, y: 0.0, width: widenedW, height: h)
        } else {
            let baseHingeW = max(hingeWidth, defaultBookFoldedHingeWidth)
            let maxAllowedW = max(defaultBookFoldedHingeWidth, w * 0.12)
            let hingeW = min(w, min(baseHingeW, maxAllowedW))
            let hingeX = (w - hingeW) * 0.5
            hingeRect = DuoLayoutRect(x: hingeX, y: 0.0, width: hingeW, height: h)
        }

        let detectedCamera = topEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: h
        )
        let detectedBottomCamera = bottomEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: h
        )

        let dock = makeVerticalSideDockGeometry(
            posture: .duoPartiallyFolded,
            partialFoldMode: .bookVertical,
            boundsWidth: w,
            boundsHeight: h,
            edge: edge,
            compact: false,
            minimumTopClearance: duoInnerLandscapeDockTopClearance,
            safeAreaLeft: safeAreaLeft,
            safeAreaRight: safeAreaRight,
            safeAreaBottom: safeAreaBottom,
            cameraRect: detectedCamera,
            bottomEdgeOcclusionRect: detectedBottomCamera,
            interfaceOrientation: interfaceOrientation
        )

        let dockBand = max(edge == .leading ? safeAreaLeft : safeAreaRight, defaultVerticalDockPhysicalBandWidth)
        let leadingRect: DuoLayoutRect
        let trailingRect: DuoLayoutRect
        let detailTrailingRect: DuoLayoutRect
        if edge == .leading {
            let leadingStart = min(dockBand, hingeRect.minX)
            leadingRect = DuoLayoutRect(
                x: leadingStart,
                y: 0.0,
                width: max(0.0, hingeRect.minX - leadingStart),
                height: h
            )
            trailingRect = DuoLayoutRect(
                x: hingeRect.maxX,
                y: 0.0,
                width: max(0.0, w - hingeRect.maxX),
                height: h
            )
            detailTrailingRect = DuoLayoutRect(
                x: hingeRect.maxX,
                y: 0.0,
                width: max(0.0, w - duoDetailSymmetricalContentMargin - hingeRect.maxX),
                height: h
            )
        } else {
            leadingRect = DuoLayoutRect(x: 0.0, y: 0.0, width: hingeRect.minX, height: h)
            let rightUsableLimit = max(hingeRect.maxX, w - dockBand)
            trailingRect = DuoLayoutRect(
                x: hingeRect.maxX,
                y: 0.0,
                width: max(0.0, rightUsableLimit - hingeRect.maxX),
                height: h
            )
            let detailRightLimit = max(hingeRect.maxX, w - duoDetailSymmetricalContentMargin)
            detailTrailingRect = DuoLayoutRect(
                x: hingeRect.maxX,
                y: 0.0,
                width: max(0.0, detailRightLimit - hingeRect.maxX),
                height: h
            )
        }

        // Single-pane modal strictly inside trailingPaneRect (clears BOTH the 40pt vertical hinge AND the 84pt vertical dock).
        let trailingW = trailingRect.width
        let modalInsetX = min(16.0, trailingW * 0.5)
        let modalW = max(0.0, trailingW - modalInsetX * 2.0)
        let availableH = max(0.0, h - safeAreaTop - safeAreaBottom)
        let desiredModalH = min(max(availableH - 40.0, 320.0), 660.0)
        let modalH = min(desiredModalH, max(0.0, availableH - 16.0))
        let modalX = trailingRect.minX + modalInsetX
        let modalY = safeAreaTop + max(0.0, (availableH - modalH) * 0.5)
        let modalRect = DuoLayoutRect(x: modalX, y: modalY, width: modalW, height: modalH)

        let regions = mergedReservedRegions(
            base: detectedReservedRegions,
            synthesizing: .verticalFoldHinge,
            rect: hingeRect
        )

        let occ = occlusionEdgeAvoidances(rect: detectedCamera, boundsWidth: w)
        let topLeading = edge == .leading
            ? max(dock.leftContentInset, duoInnerTopRightAvoidance, occ.leading)
            : max(duoDefaultTopRowLeadingAvoidance, occ.leading)
        let topTrailing = edge == .trailing
            ? max(dock.rightContentInset, duoInnerTopRightAvoidance, occ.trailing)
            : max(duoDefaultTopRowLeadingAvoidance, occ.trailing)

        return DuoPostureMetrics(
            posture: .duoPartiallyFolded,
            bounds: bounds,
            hingeOcclusionRect: hingeRect,
            leadingPaneRect: leadingRect,
            trailingPaneRect: trailingRect,
            topCinemaPaneRect: bounds,
            bottomDeckPaneRect: .zero,
            topNavAnchorRect: .zero,
            singlePaneModalRect: modalRect,
            horizontalContentMargin: 20.0,
            duoGridColumnsPerPane: 2,
            partialFoldMode: .bookVertical,
            verticalBarEdge: edge,
            reservedRegions: regions,
            topRightCameraReservedRect: detectedCamera,
            verticalSideDockRect: dock.dockRect,
            contentRightInsetForVerticalDock: dock.rightContentInset,
            evenGridColumns: 4,
            contentLeftInsetForVerticalDock: dock.leftContentInset,
            verticalSideDockTopClearance: dock.topClearance,
            verticalSideDockCompactMode: false,
            verticalSideDockCenterAxisFromEdge: verticalDockCenterAxisFromEdge,
            topRowCenterY: duoInnerLandscapeRow1CenterY,
            topRowLeadingAvoidance: topLeading,
            topRowTrailingAvoidance: topTrailing,
            detailTrailingPaneRect: detailTrailingRect,
            verticalSideDockBottomClearance: dock.bottomClearance,
            bottomEdgeCameraReservedRect: detectedBottomCamera,
            interfaceOrientationHint: interfaceOrientation
        )
    }

    /// Posture 3: Partially Folded Tabletop Horizontal (`.duoPartiallyFolded` + `.tabletopHorizontal`)
    /// - 40pt horizontal division crease (`y = 455..495pt` on 950pt height) with ZERO controls/text
    /// - Upper pane (`0..455pt`): pure showcase (455pt Home Hero / Detail Poster+Title+Play / 16:9 Player)
    /// - Lower pane (`495..950pt`): independent scrollable console + centered bottom `MarcoFloatingDockView` (maxWidth 430pt; NO `MarcoPadTopTabBarView`)
    /// - Row-1 centerY = 43pt, right status avoidance >= 156pt
    private static func makeDuoTabletopMetrics(
        bounds: DuoLayoutRect,
        safeAreaTop: Double,
        safeAreaBottom: Double,
        hingeHeight: Double,
        detectedCreaseRect: DuoLayoutRect?,
        detectedReservedRegions: [DuoReservedRegion],
        interfaceOrientation: DuoInterfaceOrientationHint
    ) -> DuoPostureMetrics {
        _ = safeAreaTop
        let w = bounds.width
        let h = bounds.height

        let hingeRect: DuoLayoutRect
        if let detected = detectedCreaseRect, !detected.isEmpty {
            hingeRect = detected
        } else {
            let desiredCreaseH = min(max(hingeHeight, defaultHorizontalCreaseHeight), max(defaultHorizontalCreaseHeight, h * 0.08))
            let creaseH = min(h, desiredCreaseH)
            let creaseY = (h - creaseH) * 0.5
            hingeRect = DuoLayoutRect(x: 0.0, y: creaseY, width: w, height: creaseH)
        }

        let topCinemaRect = DuoLayoutRect(x: 0.0, y: 0.0, width: w, height: hingeRect.minY)
        let bottomDeckRect = DuoLayoutRect(
            x: 0.0,
            y: hingeRect.maxY,
            width: w,
            height: max(0.0, h - hingeRect.maxY)
        )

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

        let detectedCamera = topEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: h
        )
        let detectedBottomCamera = bottomEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: h
        )
        let occ = occlusionEdgeAvoidances(rect: detectedCamera, boundsWidth: w)
        let regions = mergedReservedRegions(
            base: detectedReservedRegions,
            synthesizing: .horizontalFoldCrease,
            rect: hingeRect
        )

        return DuoPostureMetrics(
            posture: .duoPartiallyFolded,
            bounds: bounds,
            hingeOcclusionRect: hingeRect,
            leadingPaneRect: bounds,
            trailingPaneRect: .zero,
            topCinemaPaneRect: topCinemaRect,
            bottomDeckPaneRect: bottomDeckRect,
            topNavAnchorRect: .zero,
            singlePaneModalRect: modalRect,
            horizontalContentMargin: 20.0,
            duoGridColumnsPerPane: 0,
            partialFoldMode: .tabletopHorizontal,
            verticalBarEdge: .none,
            reservedRegions: regions,
            topRightCameraReservedRect: detectedCamera,
            verticalSideDockRect: .zero,
            contentRightInsetForVerticalDock: 0.0,
            evenGridColumns: 0,
            contentLeftInsetForVerticalDock: 0.0,
            verticalSideDockTopClearance: 0.0,
            verticalSideDockCompactMode: false,
            verticalSideDockCenterAxisFromEdge: verticalDockCenterAxisFromEdge,
            topRowCenterY: duoInnerPortraitRow1CenterY,
            topRowLeadingAvoidance: max(duoDefaultTopRowLeadingAvoidance, occ.leading),
            topRowTrailingAvoidance: max(duoInnerTopRightAvoidance, occ.trailing),
            bottomEdgeCameraReservedRect: detectedBottomCamera,
            interfaceOrientationHint: interfaceOrientation
        )
    }

    private static func makePadMetrics(
        bounds: DuoLayoutRect,
        safeAreaTop: Double,
        safeAreaBottom: Double,
        detectedReservedRegions: [DuoReservedRegion],
        interfaceOrientation: DuoInterfaceOrientationHint
    ) -> DuoPostureMetrics {
        let w = bounds.width
        let h = bounds.height
        let isLandscape = (w > h) || (w >= 920.0 && w >= h)
        let posture: MarcoDevicePosture = isLandscape ? .padLandscape : .padPortrait
        let margin: Double = isLandscape ? 36.0 : 28.0

        let clearance = padStatusBarClearance(
            physicalSafeAreaTop: safeAreaTop,
            statusBarFrameHeight: 24.0,
            isStatusBarHidden: false
        )
        let desiredNavW = min(max(w - 280.0, 320.0), 440.0)
        let navW = min(desiredNavW, max(0.0, w - 32.0))
        let navX = (w - navW) * 0.5
        let topNavRect = DuoLayoutRect(
            x: navX,
            y: padTopCapsuleMinY(statusBarClearance: clearance),
            width: navW,
            height: 46.0
        )

        let availableH = max(0.0, h - safeAreaTop - safeAreaBottom)
        let modalW = max(0.0, min(780.0, w - 48.0))
        let modalH = max(0.0, min(660.0, availableH - 48.0))
        let modalX = (w - modalW) * 0.5
        let modalY = safeAreaTop + max(0.0, (availableH - modalH) * 0.5)
        let modalRect = DuoLayoutRect(x: modalX, y: modalY, width: modalW, height: modalH)

        let detectedCamera = topEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: h
        )
        let detectedBottomCamera = bottomEdgeOcclusionUnion(
            from: detectedReservedRegions,
            boundsHeight: h
        )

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
            duoGridColumnsPerPane: 0,
            partialFoldMode: .none,
            verticalBarEdge: .none,
            reservedRegions: detectedReservedRegions,
            topRightCameraReservedRect: detectedCamera,
            verticalSideDockRect: .zero,
            contentRightInsetForVerticalDock: 0.0,
            evenGridColumns: 0,
            bottomEdgeCameraReservedRect: detectedBottomCamera,
            interfaceOrientationHint: interfaceOrientation
        )
    }
}

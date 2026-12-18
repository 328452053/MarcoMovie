// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Pure Swift Physics, Gesture Thresholds & State Math for Liquid Glass Dynamic Pill

import Foundation

/// Ordered card slots hosted by `MarcoDynamicPillDockView`.
public enum DynamicPillCardKind: Int, CaseIterable, Hashable, Sendable {
    case brand = 0
    case resume = 1
    case source = 2
    case live = 3
    case cloud = 4
    case favorites = 5

    /// Strictly one-way cyclic progression across all 6 cards.
    public var next: DynamicPillCardKind {
        let all = Self.allCases
        return all[(rawValue + 1) % all.count]
    }

    public var displayName: String {
        switch self {
        case .brand: return "品牌主页"
        case .resume: return "继续观看"
        case .source: return "切换片源"
        case .live: return "电视直播"
        case .cloud: return "云盘中心"
        case .favorites: return "追剧收藏"
        }
    }

    /// Compact 2-character title used inside the macOS Dock-style semi-arc fan-out showcase.
    public var shortTitle: String {
        switch self {
        case .brand: return "主页"
        case .resume: return "续播"
        case .source: return "换源"
        case .live: return "直播"
        case .cloud: return "网盘"
        case .favorites: return "收藏"
        }
    }
}

/// Geometry descriptor for one card in the macOS Dock-style curved semi-arc fan-out menu.
public struct DynamicPillArcFanItemLayout: Equatable, Sendable {
    public let index: Int
    public let centerX: Double
    public let centerY: Double
    public let rotationRadians: Double
    public let staggerDelay: Double

    public init(
        index: Int,
        centerX: Double,
        centerY: Double,
        rotationRadians: Double,
        staggerDelay: Double
    ) {
        self.index = index
        self.centerX = centerX
        self.centerY = centerY
        self.rotationRadians = rotationRadians
        self.staggerDelay = staggerDelay
    }
}

/// Real-time 360-degree drag kinematics sample for the floating card & rising next card.
public struct DynamicPillDragSample: Equatable, Sendable {
    public let offsetX: Double
    public let offsetY: Double
    public let tiltRadians: Double
    public let revealProgress: Double

    public init(offsetX: Double, offsetY: Double, tiltRadians: Double, revealProgress: Double) {
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.tiltRadians = tiltRadians
        self.revealProgress = revealProgress
    }
}

/// Two-stage 360-degree peel-and-tuck kinematics sample (`t ∈ [0, 1]`) guaranteeing the
/// outgoing card visibly arcs behind the deck (`behindDeck == true`) and stacks onto the bottom
/// of the pile (`alpha >= 0.68`) instead of vanishing.
public struct DynamicPillCardTuckSample: Equatable, Sendable {
    public let translationX: Double
    public let translationY: Double
    public let tiltRadians: Double
    public let scale: Double
    public let alpha: Double
    public let behindDeck: Bool

    public init(
        translationX: Double,
        translationY: Double,
        tiltRadians: Double,
        scale: Double,
        alpha: Double,
        behindDeck: Bool
    ) {
        self.translationX = translationX
        self.translationY = translationY
        self.tiltRadians = tiltRadians
        self.scale = scale
        self.alpha = alpha
        self.behindDeck = behindDeck
    }
}

/// Non-overlapping two-phase cross-morph choreography values for the scroll-down Dynamic Pill
/// shrink animation (`progress ∈ [0, 1]`).
public struct DynamicPillScrollMorphSample: Equatable, Sendable {
    public let fullContentAlpha: Double
    public let fullContentScale: Double
    public let fullContentOffsetY: Double
    public let slimBrandAlpha: Double
    public let slimBrandScale: Double
    public let slimBrandOffsetY: Double

    public init(
        fullContentAlpha: Double,
        fullContentScale: Double,
        fullContentOffsetY: Double,
        slimBrandAlpha: Double,
        slimBrandScale: Double,
        slimBrandOffsetY: Double
    ) {
        self.fullContentAlpha = fullContentAlpha
        self.fullContentScale = fullContentScale
        self.fullContentOffsetY = fullContentOffsetY
        self.slimBrandAlpha = slimBrandAlpha
        self.slimBrandScale = slimBrandScale
        self.slimBrandOffsetY = slimBrandOffsetY
    }
}

/// Pure Foundation geometry & physics helpers for the iOS Tactile Dynamic Pill.
public enum DynamicPillDeckMath {
    /// 360-degree omni-directional swipe commit check along the user's exact drag vector.
    ///
    /// Supports slow intentional drags (`>= 24%` of directional reference span) as well as quick
    /// directional flicks (`velocityAlong >= 260 pt/s` with `>= 12%` displacement).
    public static func shouldCommitOmniSwipe(
        dx: Double,
        dy: Double,
        velocityX: Double,
        velocityY: Double,
        cardWidth: Double,
        cardHeight: Double
    ) -> Bool {
        let distance = hypot(dx, dy)
        guard distance > 1.0 else { return false }
        let ux = dx / distance
        let uy = dy / distance
        let speedAlong = ux * velocityX + uy * velocityY
        let safeW = max(1.0, cardWidth)
        let safeH = max(1.0, cardHeight)
        let refSpan = max(1.0, hypot(ux * safeW * 0.44, uy * safeH * 0.90))
        if speedAlong >= 260.0 && distance >= refSpan * 0.12 {
            return true
        }
        return distance >= refSpan * 0.24
    }

    /// Computes damped rubber-band translation, natural banking tilt (`<= 9.5 deg`), and
    /// `0...1` next-card reveal progress for any 360-degree finger drag.
    public static func dragFollowSample(
        dx: Double,
        dy: Double,
        cardWidth: Double,
        cardHeight: Double
    ) -> DynamicPillDragSample {
        let distance = hypot(dx, dy)
        guard distance > 0.001 else {
            return DynamicPillDragSample(offsetX: 0, offsetY: 0, tiltRadians: 0, revealProgress: 0)
        }
        let maxFollowRadius = 112.0
        let resistance = min(0.84, maxFollowRadius / max(1.0, distance))
        let followX = dx * resistance
        let followY = dy * resistance
        let maxTilt = 0.165 // ~9.45 deg
        let tilt = min(maxTilt, max(-maxTilt, dx / 720.0))

        let ux = dx / distance
        let uy = dy / distance
        let safeW = max(1.0, cardWidth)
        let safeH = max(1.0, cardHeight)
        let refSpan = max(1.0, hypot(ux * safeW * 0.44, uy * safeH * 0.90))
        let reveal = min(1.0, max(0.0, distance / (refSpan * 0.48)))

        return DynamicPillDragSample(
            offsetX: followX,
            offsetY: followY,
            tiltRadians: tilt,
            revealProgress: reveal
        )
    }

    /// Computes the Stage-1 peel apex vector along the swipe angle before the card drops behind the deck.
    public static func peelApexOffset(
        dx: Double,
        dy: Double,
        cardWidth: Double,
        cardHeight: Double
    ) -> (x: Double, y: Double, tiltRadians: Double) {
        let distance = hypot(dx, dy)
        let ux = distance > 0.001 ? (dx / distance) : 0.0
        let uy = distance > 0.001 ? (dy / distance) : -1.0
        let apexX = ux * max(64.0, cardWidth * 0.56)
        let apexY = uy * max(62.0, cardHeight * 1.24)
        let tilt = min(0.165, max(-0.165, ux * 0.155))
        return (x: apexX, y: apexY, tiltRadians: tilt)
    }

    /// Two-stage 360-degree stacked-card peel-and-tuck trajectory (`progress ∈ [0, 1]`):
    /// - `0.00...0.44`: card peels out along `(dirX, dirY)` above the deck (`behindDeck == false`)
    /// - `0.44...1.00`: card drops behind the deck (`behindDeck == true`) and glides directly into
    ///   the visible bottom rear slot (`rearBottomOffsetY`) with solid opacity (`>= 0.72`) so the
    ///   card physically tucks underneath the stack rather than vanishing.
    public static func cardTuckSample360(
        progress: Double,
        startOffsetX: Double,
        startOffsetY: Double,
        dirX: Double,
        dirY: Double,
        cardWidth: Double,
        cardHeight: Double,
        rearBottomOffsetY: Double = 10.2
    ) -> DynamicPillCardTuckSample {
        let p = min(1.0, max(0.0, progress))
        let apex = peelApexOffset(dx: dirX, dy: dirY, cardWidth: cardWidth, cardHeight: cardHeight)
        let startTilt = min(0.165, max(-0.165, startOffsetX / max(1.0, cardWidth * 0.56) * 0.14))
        let split = 0.44

        if p <= split {
            let u = easeOutCubic(p / split)
            return DynamicPillCardTuckSample(
                translationX: lerp(startOffsetX, apex.x, u),
                translationY: lerp(startOffsetY, apex.y, u),
                tiltRadians: lerp(startTilt, apex.tiltRadians, u),
                scale: lerp(0.98, 0.91, u),
                alpha: lerp(1.0, 0.96, u),
                behindDeck: false
            )
        }
        let v = easeInOutCubic((p - split) / (1.0 - split))
        return DynamicPillCardTuckSample(
            translationX: lerp(apex.x, 0.0, v),
            translationY: lerp(apex.y, rearBottomOffsetY, v),
            tiltRadians: lerp(apex.tiltRadians, 0.0, v),
            scale: lerp(0.91, 0.85, v),
            alpha: lerp(0.94, 0.72, v),
            behindDeck: true
        )
    }

    /// Computes symmetric upward semi-arc positions & gentle tangent fan rotations (inspired by
    /// macOS Dock's curved Downloads Fan) while clamping safely inside horizontal container margins.
    public static func arcFanItemLayouts(
        count: Int,
        preferredRadius: Double = 152.0,
        startAngleDeg: Double = -65.0,
        endAngleDeg: Double = 65.0,
        anchorX: Double,
        anchorY: Double,
        containerWidth: Double,
        itemHalfWidth: Double = 29.0,
        horizontalInset: Double = 14.0
    ) -> [DynamicPillArcFanItemLayout] {
        guard count > 0 else { return [] }
        let halfSweepRad = max(abs(startAngleDeg), abs(endAngleDeg)) * .pi / 180.0
        let sinSweep = max(0.25, sin(halfSweepRad))
        let usableHalfW = max(itemHalfWidth + 16.0, containerWidth * 0.5 - horizontalInset - itemHalfWidth)
        let effectiveRadius = min(max(86.0, preferredRadius), usableHalfW / sinSweep)
        let maxAnchorDelta = max(0.0, usableHalfW - effectiveRadius * sinSweep)
        let centerRefX = containerWidth * 0.5
        let clampedOriginX = min(centerRefX + maxAnchorDelta, max(centerRefX - maxAnchorDelta, anchorX))

        let stepDeg: Double = count > 1 ? (endAngleDeg - startAngleDeg) / Double(count - 1) : 0.0
        var results: [DynamicPillArcFanItemLayout] = []
        results.reserveCapacity(count)
        for i in 0..<count {
            let angleDeg = count > 1 ? (startAngleDeg + stepDeg * Double(i)) : 0.0
            let rad = angleDeg * .pi / 180.0
            let cx = clampedOriginX + sin(rad) * effectiveRadius
            let cy = anchorY - cos(rad) * effectiveRadius
            // Subtle tangent tilt (30% of radial angle, ~±19.5° at extremes) for authentic macOS fan feel
            let tilt = rad * 0.30
            let stagger = Double(i) * 0.022
            results.append(
                DynamicPillArcFanItemLayout(
                    index: i,
                    centerX: cx,
                    centerY: cy,
                    rotationRadians: tilt,
                    staggerDelay: stagger
                )
            )
        }
        return results
    }

    /// Computes upward-fanned full tactile card layouts radiating out of the Dynamic Pill along a
    /// sweeping curved fan arc (matching macOS Dock's Fan stack aesthetic while keeping every full
    /// tactile card readable and effortlessly scrubbable with one thumb).
    public static func upwardCardFanLayouts(
        count: Int,
        anchorX: Double,
        anchorY: Double,
        containerWidth: Double,
        containerHeight: Double,
        topSafeInset: Double = 64.0,
        cardWidth: Double = 236.0,
        cardHeight: Double = 50.0
    ) -> [DynamicPillArcFanItemLayout] {
        guard count > 0 else { return [] }
        let safeHalfW = cardWidth * 0.5 + 16.0
        let minCenterX = safeHalfW
        let maxCenterX = max(minCenterX, containerWidth - safeHalfW)

        let bottomClearance = min(34.0, max(18.0, containerHeight * 0.042))
        let lowestY = anchorY - (cardHeight * 0.5 + bottomClearance)
        let highestAllowedY = max(topSafeInset + cardHeight * 0.5 + 26.0, 96.0)
        let availableRise = max(Double(max(1, count - 1)) * 38.0, lowestY - highestAllowedY)
        // Generous airy breathing room (~28pt open gap between consecutive cards on portrait phones)
        let targetStepY = cardHeight + 28.0
        let desiredStepY = min(targetStepY, max(44.0, availableRise / Double(max(1, count - 1))))

        // Align directly above the held bottom Dynamic Pill card and fan smoothly upward & outward
        let screenMidX = containerWidth * 0.5
        let baseCenterX = min(maxCenterX, max(minCenterX, anchorX))
        let maxArcBowX = min(40.0, max(14.0, (containerWidth - cardWidth) * 0.30))
        // Fan diagonally toward the open side of the screen (sweeping cleanly right when deck is on left of pill)
        let bowSign: Double = (anchorX <= screenMidX) ? 1.0 : -1.0

        var results: [DynamicPillArcFanItemLayout] = []
        results.reserveCapacity(count)
        for i in 0..<count {
            let t = count > 1 ? Double(i) / Double(count - 1) : 0.0
            // Crisp diagonal fan sweeping upward directly out from underneath the bottom Dynamic Pill card
            let cy = lowestY - Double(i) * desiredStepY
            let curveX = bowSign * (pow(t, 1.30) * maxArcBowX - sin(t * .pi) * 2.0)
            let cx = min(maxCenterX, max(minCenterX, baseCenterX + curveX))
            // Refined diagonal angle (1.8° at bottom up to 9.0° at top) for smooth Retina typography & edges
            let rotDeg = bowSign * (1.8 + pow(t, 1.12) * 7.2)
            let rotRad = rotDeg * .pi / 180.0
            let stagger = Double(i) * 0.022
            results.append(
                DynamicPillArcFanItemLayout(
                    index: i,
                    centerX: cx,
                    centerY: cy,
                    rotationRadians: rotRad,
                    staggerDelay: stagger
                )
            )
        }
        return results
    }

    /// Finds the fanned card currently under the user's sliding thumb, using generous rectangular
    /// card-corridor hit testing so continuous vertical/curved thumb scrubbing feels effortless.
    public static func nearestUpwardCardFanIndex(
        pointX: Double,
        pointY: Double,
        layouts: [DynamicPillArcFanItemLayout],
        cardHalfWidth: Double = 134.0,
        cardHalfHeight: Double = 32.0
    ) -> Int? {
        guard !layouts.isEmpty else { return nil }
        var bestIndex: Int?
        var bestScore = Double.greatestFiniteMagnitude
        for item in layouts {
            let dx = abs(pointX - item.centerX)
            let dy = abs(pointY - item.centerY)
            guard dx <= cardHalfWidth + 44.0, dy <= cardHalfHeight + 24.0 else { continue }
            // Weight vertical proximity higher since cards fan upward along Y
            let score = dy * 1.45 + dx * 0.28
            if score < bestScore {
                bestScore = score
                bestIndex = item.index
            }
        }
        return bestIndex
    }

    /// Non-overlapping two-phase choreography for smoothly morphing the full Dynamic Pill into
    /// the slim official brand-lockup capsule without ghosting or abrupt layer snaps.
    public static func scrollMorphSample(progress: Double) -> DynamicPillScrollMorphSample {
        let p = min(1.0, max(0.0, progress))
        let exitPhase = min(1.0, p / 0.44)
        let exitEase = easeInOutCubic(exitPhase)
        let enterPhase = min(1.0, max(0.0, (p - 0.44) / 0.56))
        let enterEase = easeOutCubic(enterPhase)

        return DynamicPillScrollMorphSample(
            fullContentAlpha: max(0.0, 1.0 - exitEase),
            fullContentScale: 1.0 - 0.11 * exitEase,
            fullContentOffsetY: 3.5 * exitEase,
            slimBrandAlpha: enterEase,
            slimBrandScale: 0.86 + 0.14 * enterEase,
            slimBrandOffsetY: 4.5 * (1.0 - enterEase)
        )
    }

    /// Finds the nearest semi-arc card within `maxHitDistance` of the user's dragging finger.
    public static func nearestArcFanIndex(
        pointX: Double,
        pointY: Double,
        layouts: [DynamicPillArcFanItemLayout],
        maxHitDistance: Double = 54.0
    ) -> Int? {
        var bestIndex: Int?
        var bestDistance = maxHitDistance
        for item in layouts {
            let d = hypot(pointX - item.centerX, pointY - item.centerY)
            if d <= bestDistance {
                bestDistance = d
                bestIndex = item.index
            }
        }
        return bestIndex
    }

    /// Determines whether downward Home feed scrolling should morph the Dynamic Pill into its
    /// compact slim Logo+Text capsule. Returns `true` when scrolling downward past `24pt`,
    /// `false` near top (`<= 14pt`) or on intentional upward scroll (`deltaY <= -6pt`),
    /// otherwise preserves `currentlyMinimized` for hysteresis stability.
    public static func resolveScrollMinimizedState(
        offsetY: Double,
        deltaY: Double,
        currentlyMinimized: Bool
    ) -> Bool {
        if offsetY <= 14.0 {
            return false
        }
        if deltaY >= 2.0 && offsetY > 24.0 {
            return true
        }
        if deltaY <= -6.0 {
            return false
        }
        return currentlyMinimized
    }

    /// Smooth opacity envelope for the Brand card's subtle gesture micro-caption:
    /// fades in (`0...0.28s`), holds calmly (`0.28...3.10s`), and dissolves cleanly (`3.10...4.25s`).
    public static func brandHintAlpha(elapsedSeconds: Double) -> Double {
        if elapsedSeconds <= 0.0 { return 0.0 }
        let peak = 0.84
        if elapsedSeconds < 0.28 {
            return peak * easeOutCubic(elapsedSeconds / 0.28)
        }
        if elapsedSeconds < 3.10 {
            return peak
        }
        if elapsedSeconds < 4.25 {
            let u = (elapsedSeconds - 3.10) / 1.15
            return peak * (1.0 - easeInOutCubic(u))
        }
        return 0.0
    }

    /// Switches front card to `.resume` strictly when returning from playback with valid watch history.
    public static func resolveCardOnPlaybackReturn(
        current: DynamicPillCardKind,
        hasWatchHistory: Bool
    ) -> DynamicPillCardKind {
        hasWatchHistory ? .resume : current
    }

    /// Clamped progress ratio for the Resume card progress track (`0.06...1.0`), or `nil` when duration is unknown.
    public static func resumeProgressFraction(positionSec: Int, durationSec: Int) -> Double? {
        guard durationSec > 0 else {
            return positionSec > 0 ? 0.22 : nil
        }
        let ratio = Double(max(0, positionSec)) / Double(durationSec)
        return min(1.0, max(0.06, ratio))
    }

    /// Formats compact episode + progress metadata (e.g. `第03集 · 18:42 / 45:00` or `04:38 / 12:14`).
    public static func formatResumeSubtitle(
        episode: String,
        positionSec: Int,
        durationSec: Int
    ) -> String {
        let cleanEpisode = episode.trimmingCharacters(in: .whitespacesAndNewlines)
        let timePart: String
        if durationSec > 0 {
            timePart = "\(formatCompactTimecode(positionSec)) / \(formatCompactTimecode(durationSec))"
        } else if positionSec > 0 {
            timePart = "已看 \(formatCompactTimecode(positionSec))"
        } else {
            timePart = "点击继续观看"
        }
        if cleanEpisode.isEmpty {
            return timePart
        }
        return "\(cleanEpisode) · \(timePart)"
    }

    /// Tabular `MM:SS` or `H:MM:SS` formatter for Resume card timecodes.
    public static func formatCompactTimecode(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let h = clamped / 3600
        let m = (clamped % 3600) / 60
        let s = clamped % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }

    private static func easeOutCubic(_ t: Double) -> Double {
        let inv = 1.0 - min(1.0, max(0.0, t))
        return 1.0 - inv * inv * inv
    }

    private static func easeInOutCubic(_ t: Double) -> Double {
        let x = min(1.0, max(0.0, t))
        if x < 0.5 {
            return 4.0 * x * x * x
        }
        let f = -2.0 * x + 2.0
        return 1.0 - (f * f * f) * 0.5
    }
}

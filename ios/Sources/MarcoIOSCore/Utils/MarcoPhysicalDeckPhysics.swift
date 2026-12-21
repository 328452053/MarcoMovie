// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Pure Physical Card Deck Layout & Pinch-Spacing Physics Engine

import Foundation

/// Four continuous physical stacking regimes driven seamlessly by a single two-finger pinch spacing
/// parameter `spacingProgress ∈ [0.0, 1.0]`.
public enum MarcoDeckSpacingMode: Int, CaseIterable, Sendable {
    /// Tightly stacked physical business-card deck with top/bottom edge peeks and peel-over scroll.
    case tightDeck = 0
    /// Elastic overlapping Rolodex / Wallet cascade with top-edge compression (default).
    case fannedStack = 1
    /// Expressive 3D perspective depth wheel where the focal card stands upright in center stage.
    case perspectiveCascade = 2
    /// Clean non-overlapping flat vertical gallery list.
    case spacedGallery = 3

    public var displayTitle: String {
        switch self {
        case .tightDeck: return "紧凑叠堆"
        case .fannedStack: return "错落叠堆"
        case .perspectiveCascade: return "景深翻页"
        case .spacedGallery: return "舒展列表"
        }
    }

    public var shortLabel: String {
        switch self {
        case .tightDeck: return "紧凑"
        case .fannedStack: return "叠堆"
        case .perspectiveCascade: return "景深"
        case .spacedGallery: return "列表"
        }
    }

    public var symbolName: String {
        switch self {
        case .tightDeck: return "square.stack.fill"
        case .fannedStack: return "rectangle.stack.fill"
        case .perspectiveCascade: return "square.stack.3d.up.fill"
        case .spacedGallery: return "rectangle.grid.1x2.fill"
        }
    }

    /// Canonical resting spacing progress when selected directly from a preset button or menu.
    public var presetProgress: Double {
        switch self {
        case .tightDeck: return 0.10
        case .fannedStack: return 0.44
        case .perspectiveCascade: return 0.69
        case .spacedGallery: return 0.94
        }
    }

    /// Next mode when cycling via a single tap on the compact spacing pill.
    public var nextCycledMode: MarcoDeckSpacingMode {
        let all = Self.allCases
        let nextIdx = (rawValue + 1) % all.count
        return all[nextIdx]
    }
}

/// Pure deterministic geometric pose computed for a single physical card inside the deck viewport.
public struct MarcoPhysicalDeckCardPose: Equatable, Sendable {
    public let index: Int
    /// Card vertical center in viewport coordinates (relative to the deck container's bounds).
    public let viewportCenterY: Double
    public let scale: Double
    /// Perspective X-axis tilt in radians (positive tilts top edge away / bottom closer, negative tilts top closer).
    public let rotationXRadians: Double
    public let alpha: Double
    public let shadowOpacity: Double
    /// Monotonic layering order applied to `CALayer.zPosition`.
    public let zPosition: Double
    public let isFocal: Bool

    public init(
        index: Int,
        viewportCenterY: Double,
        scale: Double,
        rotationXRadians: Double,
        alpha: Double,
        shadowOpacity: Double,
        zPosition: Double,
        isFocal: Bool
    ) {
        self.index = index
        self.viewportCenterY = viewportCenterY
        self.scale = scale
        self.rotationXRadians = rotationXRadians
        self.alpha = alpha
        self.shadowOpacity = shadowOpacity
        self.zPosition = zPosition
        self.isFocal = isFocal
    }
}

/// Deterministic, UIKit-independent physical card deck math engine.
/// Smoothly blends Tight Deck <-> Fanned Elastic Stack <-> 3D Perspective Cascade <-> Spaced Gallery
/// across `spacingProgress ∈ [0.0, 1.0]` so two-finger pinch-to-zoom produces zero discontinuities.
public enum MarcoPhysicalDeckPhysics {
    public static let defaultSpacingProgress: Double = MarcoDeckSpacingMode.fannedStack.presetProgress

    @inline(__always)
    public static func clamp(_ value: Double, min lo: Double, max hi: Double) -> Double {
        if !value.isFinite { return lo }
        return Swift.max(lo, Swift.min(hi, value))
    }

    @inline(__always)
    public static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * clamp(t, min: 0.0, max: 1.0)
    }

    @inline(__always)
    public static func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        guard edge1 > edge0 else { return x >= edge1 ? 1.0 : 0.0 }
        let t = clamp((x - edge0) / (edge1 - edge0), min: 0.0, max: 1.0)
        return t * t * (3.0 - 2.0 * t)
    }

    /// Maps continuous `spacingProgress ∈ [0.0, 1.0]` to its primary physical mode.
    public static func mode(for spacingProgress: Double) -> MarcoDeckSpacingMode {
        let p = clamp(spacingProgress, min: 0.0, max: 1.0)
        if p <= 0.28 { return .tightDeck }
        if p <= 0.58 { return .fannedStack }
        if p <= 0.80 { return .perspectiveCascade }
        return .spacedGallery
    }

    /// Computes strictly monotonically increasing visual base spacing pitch between adjacent cards.
    public static func visualPitch(for spacingProgress: Double, cardHeight: Double) -> Double {
        let h = max(120.0, cardHeight.isFinite ? cardHeight : 196.0)
        let p = clamp(spacingProgress, min: 0.0, max: 1.0)
        // Piece-wise continuous anchors:
        // 0.00 -> 16pt (tight card-edge peek)
        // 0.28 -> 48pt (tight -> fanned boundary)
        // 0.44 -> 78pt (default fanned Rolodex exposing full header strip)
        // 0.58 -> 114pt (fanned -> 3D cascade boundary)
        // 0.80 -> h + 4pt (3D cascade -> flat gallery boundary)
        // 1.00 -> h + 18pt (generous spaced flat gallery)
        if p <= 0.28 {
            return lerp(16.0, 48.0, p / 0.28)
        } else if p <= 0.44 {
            return lerp(48.0, 78.0, (p - 0.28) / 0.16)
        } else if p <= 0.58 {
            return lerp(78.0, 114.0, (p - 0.44) / 0.14)
        } else if p <= 0.80 {
            return lerp(114.0, h + 4.0, (p - 0.58) / 0.22)
        } else {
            return lerp(h + 4.0, h + 18.0, (p - 0.80) / 0.20)
        }
    }

    /// Scroll distance required to advance by one card index.
    /// In tight deck mode we keep a comfortable tactile drag stride (~112pt per peeled card)
    /// and blend smoothly into 1:1 visual pitch for fanned, cascade, and flat list modes.
    public static func scrollStride(for spacingProgress: Double, cardHeight: Double) -> Double {
        let p = clamp(spacingProgress, min: 0.0, max: 1.0)
        let pitch = visualPitch(for: p, cardHeight: cardHeight)
        let tightWeight = 1.0 - smoothstep(0.16, 0.36, p)
        return lerp(pitch, 112.0, tightWeight)
    }

    /// Total scrollable content height for `UIScrollView` so every card from index `0` to `n-1`
    /// can be scrolled into full unobstructed view without getting trapped behind the floating bottom pills.
    public static func contentHeight(
        cardCount: Int,
        spacingProgress: Double,
        cardHeight: Double,
        viewportHeight: Double,
        topInset: Double,
        bottomInset: Double
    ) -> Double {
        let vh = max(240.0, viewportHeight.isFinite ? viewportHeight : 640.0)
        let h = max(120.0, cardHeight.isFinite ? cardHeight : 196.0)
        let top = max(0.0, topInset.isFinite ? topInset : 12.0)
        let bottom = max(0.0, bottomInset.isFinite ? bottomInset : 96.0)
        guard cardCount > 1 else {
            return max(vh + 1.0, top + h + bottom)
        }
        let p = clamp(spacingProgress, min: 0.0, max: 1.0)
        let tightWeight = 1.0 - smoothstep(0.16, 0.36, p)
        let stride = scrollStride(for: p, cardHeight: h)

        // Tight deck: scroll range is exactly `(n - 1) * stride` so scrolling 0 -> maxOffset peels every card 0 -> n-1.
        let tightContentHeight = vh + Double(cardCount - 1) * stride

        // Linear/fanned/cascade/list: first card starts at `top`, last card ends cleanly above `bottom`.
        let linearPitch = visualPitch(for: p, cardHeight: h)
        let linearContentHeight = max(
            vh + 1.0,
            top + 12.0 + Double(cardCount - 1) * linearPitch + h + bottom + 18.0
        )

        return lerp(linearContentHeight, tightContentHeight, tightWeight)
    }

    /// Computes exact poses for all cards at the current `scrollOffset` and `spacingProgress`.
    public static func layoutCards(
        cardCount: Int,
        spacingProgress: Double,
        scrollOffset: Double,
        cardHeight: Double,
        viewportHeight: Double,
        topInset: Double,
        bottomInset: Double
    ) -> [MarcoPhysicalDeckCardPose] {
        guard cardCount > 0 else { return [] }
        let vh = max(240.0, viewportHeight.isFinite ? viewportHeight : 640.0)
        let h = max(120.0, cardHeight.isFinite ? cardHeight : 196.0)
        let top = max(0.0, topInset.isFinite ? topInset : 12.0)
        let bottom = max(0.0, bottomInset.isFinite ? bottomInset : 96.0)
        let safeOffset = scrollOffset.isFinite ? scrollOffset : 0.0
        let p = clamp(spacingProgress, min: 0.0, max: 1.0)

        let usableTop = top + 12.0
        let usableBottom = max(usableTop + h + 20.0, vh - bottom)
        let stageCenterY = usableTop + (usableBottom - usableTop) * 0.48

        if cardCount == 1 {
            // Single card sits gracefully in upper-center canvas with elastic overscroll response
            let elasticY = lerp(usableTop + h * 0.5 + 8.0, stageCenterY, 1.0 - smoothstep(0.25, 0.70, p)) - safeOffset * 0.35
            return [
                MarcoPhysicalDeckCardPose(
                    index: 0,
                    viewportCenterY: elasticY,
                    scale: 1.0,
                    rotationXRadians: 0.0,
                    alpha: 1.0,
                    shadowOpacity: 0.22,
                    zPosition: 100.0,
                    isFocal: true
                ),
            ]
        }

        // Smooth regime blend weights (sum-normalized across transitions, zero hard jumps)
        let tightWeight = 1.0 - smoothstep(0.16, 0.36, p)
        let fanWeight = smoothstep(0.16, 0.36, p) * (1.0 - smoothstep(0.50, 0.66, p))
        let cascadeWeight = smoothstep(0.50, 0.66, p) * (1.0 - smoothstep(0.76, 0.88, p))
        let listWeight = smoothstep(0.76, 0.88, p)
        let nonTightSum = max(0.0001, fanWeight + cascadeWeight + listWeight)

        let stride = scrollStride(for: p, cardHeight: h)
        let pitch = visualPitch(for: p, cardHeight: h)
        let maxIndex = Double(cardCount - 1)
        let activeIndexFloat = clamp(safeOffset / max(1.0, stride), min: -0.35, max: maxIndex + 0.35)
        let nearestFocalIdx = Int(clamp(round(activeIndexFloat), min: 0.0, max: maxIndex))

        // Estimate focal index in linear regimes (card nearest stageCenterY)
        var bestLinearFocalIdx = 0
        var bestLinearDist = Double.greatestFiniteMagnitude
        for i in 0..<cardCount {
            let rawY = usableTop + h * 0.5 + Double(i) * pitch - safeOffset
            let dist = abs(rawY - stageCenterY)
            if dist < bestLinearDist {
                bestLinearDist = dist
                bestLinearFocalIdx = i
            }
        }
        let resolvedFocalIndex = tightWeight >= 0.5 ? nearestFocalIdx : bestLinearFocalIdx

        let peekUp = lerp(12.0, 22.0, clamp(p / 0.28, min: 0.0, max: 1.0))
        let peekDown = lerp(14.0, 24.0, clamp(p / 0.28, min: 0.0, max: 1.0))

        var poses: [MarcoPhysicalDeckCardPose] = []
        poses.reserveCapacity(cardCount)

        for i in 0..<cardCount {
            // 1. Tight Physical Deck Pose (cards stack tightly around focal card, peeling forward/back on scroll)
            let delta = Double(i) - activeIndexFloat
            let tightY: Double
            let tightScale: Double
            let tightRotX: Double
            let tightAlpha: Double
            let tightShadow: Double
            let tightZ: Double

            if delta <= 0.0 {
                // Cards already peeled/behind focal stack neatly ABOVE with tapered business-card edge peeks
                let depth = -delta
                let cappedDepth = min(depth, 4.5)
                // Slight progressive compression so deeper cards tuck tightly together like a physical deck
                let compressedPeek = cappedDepth * peekUp - cappedDepth * cappedDepth * 0.65
                tightY = stageCenterY - compressedPeek
                tightScale = max(0.84, 1.0 - cappedDepth * 0.038)
                tightRotX = max(-0.07, -cappedDepth * 0.014)
                tightAlpha = depth > 4.2 ? clamp(1.0 - (depth - 4.2) * 0.85, min: 0.0, max: 1.0) : 1.0
                tightShadow = lerp(0.24, 0.11, clamp(cappedDepth / 4.0, min: 0.0, max: 1.0))
                tightZ = 100.0 - depth
            } else {
                // Incoming cards peek cleanly BELOW and swing smoothly forward onto the top of the deck as delta -> 0
                let depth = delta
                let cappedDepth = min(depth, 4.5)
                let peelSwing = sin(clamp(depth, min: 0.0, max: 1.0) * .pi) * 28.0
                let compressedPeek = cappedDepth * peekDown - cappedDepth * cappedDepth * 0.55
                tightY = stageCenterY + compressedPeek + peelSwing
                tightScale = max(0.85, 1.0 - cappedDepth * 0.032 + sin(clamp(depth, min: 0.0, max: 1.0) * .pi) * 0.025)
                tightRotX = min(0.14, sin(clamp(depth, min: 0.0, max: 1.0) * .pi) * 0.12 + cappedDepth * 0.012)
                tightAlpha = depth > 4.2 ? clamp(1.0 - (depth - 4.2) * 0.85, min: 0.0, max: 1.0) : 1.0
                tightShadow = lerp(0.26, 0.12, clamp(cappedDepth / 4.0, min: 0.0, max: 1.0))
                // Incoming card crosses onto the front layer right as it passes the peel apex (delta < 0.45)
                tightZ = depth < 0.45 ? (100.0 + (0.45 - depth)) : (100.0 - depth)
            }

            // 2. Non-Tight Pose (Fanned Elastic Stack / 3D Perspective Cascade / Spaced Gallery List)
            let rawLinearY = usableTop + h * 0.5 + Double(i) * pitch - safeOffset
            // Elastic top-edge tucking in Fanned Stack (cards scrolled above top edge compress softly instead of harsh clipping)
            let topAnchorY = usableTop + h * 0.5
            let fanY: Double
            let fanScale: Double
            let fanRotX: Double
            if rawLinearY < topAnchorY {
                let overflow = topAnchorY - rawLinearY
                // Logarithmic rubber-band tuck so past cards nestle into a compact fan header at the top
                let tucked = 26.0 * log(1.0 + overflow / 64.0)
                fanY = topAnchorY - tucked
                fanScale = max(0.88, 1.0 - min(overflow / 420.0, 0.12))
                fanRotX = max(-0.11, -min(overflow / 320.0, 0.11))
            } else {
                // Subtle elastic stretch on downward overscroll (when safeOffset < 0)
                let pullExtra = safeOffset < 0.0 ? (-safeOffset * Double(i) * 0.08) : 0.0
                fanY = rawLinearY + pullExtra
                fanScale = 1.0
                fanRotX = 0.0
            }

            // 3D Perspective Cascade Pose (expressive depth tilt & focal spotlight centered in viewport)
            let normDist = clamp((rawLinearY - stageCenterY) / max(180.0, (usableBottom - usableTop) * 0.55), min: -1.5, max: 1.5)
            let cascadeY = rawLinearY
            let cascadeScale = clamp(1.02 - abs(normDist) * 0.11, min: 0.86, max: 1.02)
            let cascadeRotX = clamp(-normDist * 0.24, min: -0.28, max: 0.26)
            let cascadeAlpha = clamp(1.0 - max(0.0, abs(normDist) - 1.15) * 0.65, min: 0.25, max: 1.0)
            let cascadeShadow = lerp(0.26, 0.13, clamp(abs(normDist), min: 0.0, max: 1.0))

            // Spaced Flat Gallery List Pose (crisp zero-overlap vertical gallery)
            let listY = rawLinearY
            let listScale = 1.0
            let listRotX = 0.0
            let listAlpha = 1.0
            let listShadow = 0.18

            // Combine non-tight regimes smoothly
            let wFan = fanWeight / nonTightSum
            let wCascade = cascadeWeight / nonTightSum
            let wList = listWeight / nonTightSum

            let nonTightY = fanY * wFan + cascadeY * wCascade + listY * wList
            let nonTightScale = fanScale * wFan + cascadeScale * wCascade + listScale * wList
            let nonTightRotX = fanRotX * wFan + cascadeRotX * wCascade + listRotX * wList
            let nonTightAlpha = 1.0 * wFan + cascadeAlpha * wCascade + listAlpha * wList
            let nonTightShadow = 0.21 * wFan + cascadeShadow * wCascade + listShadow * wList
            let nonTightZ = Double(i) + 1.0

            // Final smooth blend between Tight Deck and Non-Tight regimes
            let finalY = lerp(nonTightY, tightY, tightWeight)
            let finalScale = lerp(nonTightScale, tightScale, tightWeight)
            let finalRotX = lerp(nonTightRotX, tightRotX, tightWeight)
            let finalAlpha = clamp(lerp(nonTightAlpha, tightAlpha, tightWeight), min: 0.0, max: 1.0)
            let finalShadow = clamp(lerp(nonTightShadow, tightShadow, tightWeight), min: 0.0, max: 0.45)
            let finalZ = tightWeight >= 0.5 ? tightZ : nonTightZ

            poses.append(
                MarcoPhysicalDeckCardPose(
                    index: i,
                    viewportCenterY: finalY,
                    scale: finalScale,
                    rotationXRadians: finalRotX,
                    alpha: finalAlpha,
                    shadowOpacity: finalShadow,
                    zPosition: finalZ,
                    isFocal: i == resolvedFocalIndex
                )
            )
        }

        return poses
    }

    /// Computes the adjusted scroll offset when the user pinches from `oldProgress` to `newProgress`
    /// so the card beneath the pinch midpoint stays smoothly anchored without jumping.
    public static func adjustedScrollOffsetForPinch(
        oldProgress: Double,
        newProgress: Double,
        oldOffset: Double,
        cardCount: Int,
        cardHeight: Double,
        viewportHeight: Double,
        topInset: Double,
        bottomInset: Double,
        anchorViewportY: Double
    ) -> Double {
        guard cardCount > 1 else { return 0.0 }
        let vh = max(240.0, viewportHeight.isFinite ? viewportHeight : 640.0)
        let h = max(120.0, cardHeight.isFinite ? cardHeight : 196.0)
        let top = max(0.0, topInset.isFinite ? topInset : 12.0)
        let bottom = max(0.0, bottomInset.isFinite ? bottomInset : 96.0)
        let safeOldOffset = oldOffset.isFinite ? oldOffset : 0.0

        let oldP = clamp(oldProgress, min: 0.0, max: 1.0)
        let newP = clamp(newProgress, min: 0.0, max: 1.0)

        let oldTight = 1.0 - smoothstep(0.16, 0.36, oldP)
        let newTight = 1.0 - smoothstep(0.16, 0.36, newP)

        let oldStride = max(1.0, scrollStride(for: oldP, cardHeight: h))
        let newStride = max(1.0, scrollStride(for: newP, cardHeight: h))
        let oldPitch = max(1.0, visualPitch(for: oldP, cardHeight: h))
        let newPitch = max(1.0, visualPitch(for: newP, cardHeight: h))

        let usableTop = top + 12.0
        let anchorY = clamp(anchorViewportY, min: usableTop, max: max(usableTop + 40.0, vh - bottom))

        // Estimate continuous card index currently under the pinch focal anchor
        let linearFocalIdx = (safeOldOffset + anchorY - (usableTop + h * 0.5)) / oldPitch
        let tightFocalIdx = safeOldOffset / oldStride
        let focalIndex = clamp(
            lerp(linearFocalIdx, tightFocalIdx, oldTight),
            min: 0.0,
            max: Double(cardCount - 1)
        )

        let targetLinearOffset = focalIndex * newPitch + (usableTop + h * 0.5) - anchorY
        let targetTightOffset = focalIndex * newStride
        let blendedTarget = lerp(targetLinearOffset, targetTightOffset, newTight)

        let newContentH = contentHeight(
            cardCount: cardCount,
            spacingProgress: newP,
            cardHeight: h,
            viewportHeight: vh,
            topInset: top,
            bottomInset: bottom
        )
        let maxOffset = max(0.0, newContentH - vh)
        return clamp(blendedTarget, min: 0.0, max: maxOffset)
    }
}

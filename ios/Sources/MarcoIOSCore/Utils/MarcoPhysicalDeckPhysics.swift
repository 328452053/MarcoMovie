// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// Raw values identify the presets. Pinching uses the separate density order below.
public enum MarcoDeckSpacingMode: Int, CaseIterable, Sendable {
    case tightDeck, fannedStack, perspectiveCascade, scattered, spacedGallery

    public var displayTitle: String {
        switch self {
        case .tightDeck: return "紧凑"
        case .fannedStack: return "层叠"
        case .perspectiveCascade: return "立体翻转"
        case .scattered: return "散开"
        case .spacedGallery: return "舒展"
        }
    }

    public var symbolName: String {
        switch self {
        case .tightDeck: return "tray.full"
        case .fannedStack: return "rectangle.stack"
        case .perspectiveCascade: return "square.stack.3d.down.right"
        case .scattered: return "circle.grid.2x2"
        case .spacedGallery: return "rectangle.grid.1x2"
        }
    }

    public var presetProgress: Double {
        switch self {
        case .tightDeck: return 0.10
        case .fannedStack: return 0.44
        case .perspectiveCascade: return 0.69
        case .scattered: return 0.81
        case .spacedGallery: return 0.94
        }
    }

    public var nextCycledMode: MarcoDeckSpacingMode {
        Self.allCases[(rawValue + 1) % Self.allCases.count]
    }
}

/// Coordinates are relative to the viewport, independent of UIScrollView's content offset.
public struct MarcoPhysicalDeckCardPose: Equatable, Sendable {
    public let index: Int
    public var viewportCenterY: Double
    public var offsetX: Double = 0
    public var scale: Double = 1
    public var rotationXRadians: Double = 0
    public var rotationYRadians: Double = 0
    public var rotationZRadians: Double = 0
    public var alpha: Double = 1
    public var shadowOpacity: Double = 0.07
    public var zPosition: Double = 0
    public var isFocal: Bool = false

    fileprivate func blended(to other: Self, fraction: Double, depthFraction: Double) -> Self {
        func mix(_ start: Double, _ end: Double) -> Double {
            start + (end - start) * fraction
        }
        var result = other
        result.viewportCenterY = mix(viewportCenterY, other.viewportCenterY)
        result.offsetX = mix(offsetX, other.offsetX)
        result.scale = mix(scale, other.scale)
        result.rotationXRadians = mix(rotationXRadians, other.rotationXRadians)
        // A spring can carry the almost edge-on faces past 90° and mirror their text.
        result.rotationYRadians = max(-1.52, min(1.52, mix(rotationYRadians, other.rotationYRadians)))
        result.rotationZRadians = mix(rotationZRadians, other.rotationZRadians)
        result.alpha = max(0, min(1, mix(alpha, other.alpha)))
        result.shadowOpacity = max(0, min(1, mix(shadowOpacity, other.shadowOpacity)))
        // In a pile row n is behind the face at -n. In a list it covers earlier
        // rows at +n. A linear blend makes every card swap order on the same frame.
        // Let the first rows unfold first and retrace that path when closing.
        var z = depthFraction
        if zPosition < 0 && other.zPosition > 0 {
            z = MarcoPhysicalDeckPhysics.smoothstep(0.12 + 0.09 * min(6, -zPosition), 1, z)
        } else if zPosition > 0 && other.zPosition < 0 {
            z = 1 - MarcoPhysicalDeckPhysics.smoothstep(0.12 + 0.09 * min(6, -other.zPosition), 1, 1 - z)
        }
        result.zPosition = z >= 1 ? other.zPosition : zPosition + (other.zPosition - zPosition) * z
        result.isFocal = fraction < 0.5 ? isFocal : other.isFocal
        return result
    }
}

public enum MarcoPhysicalDeckPhysics {
    public static let defaultSpacingProgress = MarcoDeckSpacingMode.tightDeck.presetProgress
    public static let aspectRatio = 1.76

    public static func clamp(_ value: Double, min lo: Double, max hi: Double) -> Double {
        value.isFinite ? Swift.max(lo, Swift.min(hi, value)) : lo
    }

    fileprivate static func smoothstep(_ low: Double, _ high: Double, _ x: Double) -> Double {
        let t = clamp((x - low) / (high - low), min: 0, max: 1)
        return t * t * (3 - 2 * t)
    }

    public static func mode(for spacingProgress: Double) -> MarcoDeckSpacingMode {
        let p = clamp(spacingProgress, min: 0, max: 1)
        if p <= 0.28 { return .tightDeck }
        if p <= 0.58 { return .fannedStack }
        if p <= 0.75 { return .perspectiveCascade }
        if p <= 0.875 { return .scattered }
        return .spacedGallery
    }

    /// Pinching adjusts the gap between cards without passing through the two
    /// spatial layouts. A pinch in either spatial layout returns to a linear one.
    public static func pinchTarget(from mode: MarcoDeckSpacingMode, expanding: Bool) -> MarcoDeckSpacingMode {
        switch mode {
        case .tightDeck: return expanding ? .fannedStack : .tightDeck
        case .spacedGallery: return expanding ? .spacedGallery : .fannedStack
        case .fannedStack, .perspectiveCascade, .scattered:
            return expanding ? .spacedGallery : .tightDeck
        }
    }

    public static func pinchFraction(scale: Double) -> Double {
        guard scale.isFinite, scale > 0 else { return 0 }
        return min(1, abs(log2(scale)) / log2(1.5))
    }

    /// Direct manipulation has no spring or delay. Both endpoints are viewport
    /// poses, so reversing the pinch retraces the same path even after a scroll.
    public static func interpolate(
        from start: MarcoPhysicalDeckCardPose, to end: MarcoPhysicalDeckCardPose,
        fraction: Double, cardHeight: Double
    ) -> MarcoPhysicalDeckCardPose {
        let t = clamp(fraction, min: 0, max: 1)
        guard t > 0 else { return start }
        guard t < 1 else { return end }
        var card = start.blended(to: end, fraction: t, depthFraction: t)
        let travel = abs(end.viewportCenterY - start.viewportCenterY) / max(1, cardHeight)
        card.rotationXRadians -= 0.18 * sin(.pi * t) * min(1, travel)
        return card
    }

    /// Keep the continuous progress API for callers that supply intermediate
    /// values. Gesture interpolation uses just the selected pair of layouts.
    private struct Blend {
        let from: MarcoDeckSpacingMode
        let to: MarcoDeckSpacingMode
        let t: Double

        init(_ progress: Double) {
            let p = clamp(progress, min: 0, max: 1)
            switch p {
            case ..<0.44:
                from = .tightDeck
                to = .fannedStack
                t = smoothstep(0.12, 0.44, p)
            case ..<0.69:
                from = .fannedStack
                to = .perspectiveCascade
                t = smoothstep(0.47, 0.69, p)
            case ..<0.81:
                from = .perspectiveCascade
                to = .scattered
                t = smoothstep(0.69, 0.81, p)
            default:
                from = .scattered
                to = .spacedGallery
                t = smoothstep(0.81, 0.94, p)
            }
        }

        var listWeight: Double {
            let a = from == .fannedStack || from == .spacedGallery ? 1.0 : 0.0
            let b = to == .fannedStack || to == .spacedGallery ? 1.0 : 0.0
            return a + (b - a) * t
        }
    }

    /// Card edge spacing in the two linear layouts. Use the same proportions on iPad.
    public static func visualPitch(for spacingProgress: Double, cardHeight: Double) -> Double {
        let h = max(120, cardHeight.isFinite ? cardHeight : 196)
        let p = clamp(spacingProgress, min: 0, max: 1)
        if p < 0.44 { return h * (0.07 + 0.325 * p / 0.44) }
        if p < 0.94 { return h * (0.395 + 0.685 * (p - 0.44) / 0.5) }
        return h * (1.08 + 0.25 * (p - 0.94))
    }

    public static func scrollStride(for spacingProgress: Double, cardHeight: Double) -> Double {
        let h = max(120, cardHeight.isFinite ? cardHeight : 196)
        let blend = Blend(spacingProgress)
        func stride(_ mode: MarcoDeckSpacingMode) -> Double {
            switch mode {
            case .tightDeck: return h * 0.62
            case .perspectiveCascade, .scattered: return h * 0.75
            case .fannedStack, .spacedGallery:
                return visualPitch(for: mode.presetProgress, cardHeight: h)
            }
        }
        let a = stride(blend.from)
        return a + (stride(blend.to) - a) * blend.t
    }

    public static func contentHeight(
        cardCount: Int, spacingProgress: Double, cardHeight: Double, viewportHeight: Double,
        topInset: Double, bottomInset: Double
    ) -> Double {
        let vh = max(1, viewportHeight)
        guard cardCount > 1 else { return vh }
        let travel = Double(cardCount - 1) * scrollStride(for: spacingProgress, cardHeight: cardHeight)
        // Centered layouts let both end cards reach the same focal position. Lists
        // stop with the last card just clear of the floating tab bar.
        let spare = max(0, vh - topInset - bottomInset - cardHeight - 12)
        return vh + travel - min(spare, travel) * Blend(spacingProgress).listWeight
    }

    public static func adjustedScrollOffsetForPinch(
        oldProgress: Double, newProgress: Double, oldOffset: Double, cardCount: Int,
        cardHeight: Double, viewportHeight: Double, topInset: Double, bottomInset: Double,
        anchorViewportY: Double
    ) -> Double {
        guard cardCount > 1 else { return 0 }
        let oldStride = scrollStride(for: oldProgress, cardHeight: cardHeight)
        let newStride = scrollStride(for: newProgress, cardHeight: cardHeight)
        let anchor = max(0, min(viewportHeight - bottomInset, anchorViewportY) - topInset - cardHeight * 0.5)
        let index = (oldOffset + anchor * Blend(oldProgress).listWeight) / oldStride
        let newOffset = index * newStride - anchor * Blend(newProgress).listWeight
        let height = contentHeight(
            cardCount: cardCount, spacingProgress: newProgress, cardHeight: cardHeight,
            viewportHeight: viewportHeight, topInset: topInset, bottomInset: bottomInset
        )
        return clamp(newOffset, min: 0, max: height - viewportHeight)
    }

    // Each card owns a stable slot. Focusing a different card leaves the rest of
    // the composition in place. Values are normalized to card width and stage height.
    private static let slots: [(x: Double, y: Double, angle: Double)] = [
        (-0.38, 0.81, 0.38), (0.08, 0.18, -0.16), (0.43, 0.45, 0.06),
        (-0.17, 0.61, -0.42), (0.39, 0.80, -0.28), (-0.42, 0.23, -0.38),
        (0.36, 0.20, 0.23), (-0.08, 0.16, -0.06), (-0.40, 0.44, 0.29),
        (0.14, 0.86, -0.21), (-0.08, 0.73, 0.14), (-0.29, 0.32, -0.16),
        (0.40, 0.65, -0.29), (-0.42, 0.62, -0.35), (0.13, 0.64, 0.15),
        (0.25, 0.33, 0.38)
    ]

    public static func layoutCards(
        cardCount: Int, spacingProgress: Double, scrollOffset: Double, cardHeight: Double,
        viewportHeight: Double, topInset: Double, bottomInset: Double, stretch: Double = 0,
        visibleOnly: Bool = false
    ) -> [MarcoPhysicalDeckCardPose] {
        guard cardCount > 0 else { return [] }
        let h = max(120, cardHeight.isFinite ? cardHeight : 196)
        let w = h * aspectRatio
        let top = max(0, topInset)
        let stageHeight = max(h, viewportHeight - top - max(0, bottomInset))
        let center = top + h * 0.5 + (stageHeight - h) * 0.36
        let progress = clamp(spacingProgress, min: 0, max: 1)
        let blend = Blend(progress)
        let stride = scrollStride(for: progress, cardHeight: h)
        let index = clamp(scrollOffset / stride, min: -1.5, max: Double(cardCount) + 0.5)
        let clipped = clamp(index, min: 0, max: Double(cardCount - 1))
        let focal = clipped >= Double(cardCount - 1) ? cardCount - 1 : Int(clipped.rounded())
        let pull = (clipped - index) * stride * 0.45
        let extensionFactor = clamp(stretch, min: 0, max: 1)
        let span = Double(slots.count - 1)
        let firstSlot = clamp(clipped - span / 2, min: 0, max: max(0, Double(cardCount - slots.count)))

        // Include the fading edge cards, the tucked rows, and the first row just
        // beyond the viewport. Stretch only pushes later rows farther offscreen.
        func visibleRange(_ mode: MarcoDeckSpacingMode) -> ClosedRange<Int> {
            func bounded(_ value: Double) -> Int {
                if value >= Double(cardCount - 1) { return cardCount - 1 }
                return value > 0 ? Int(value) : 0
            }
            switch mode {
            case .tightDeck:
                return bounded(clipped - 1)...bounded(ceil(clipped + 5.5))
            case .perspectiveCascade:
                return bounded(clipped - 3.05)...bounded(ceil(clipped + 3.05))
            case .scattered:
                return bounded(firstSlot)...bounded(ceil(firstSlot + span))
            case .fannedStack, .spacedGallery:
                let pitch = visualPitch(for: mode.presetProgress, cardHeight: h)
                let rows = max(0, (viewportHeight - top + h * 0.5) / pitch)
                return bounded(index - 4)...max(focal, bounded(ceil(index + rows)))
            }
        }

        func pose(_ mode: MarcoDeckSpacingMode, _ i: Int) -> MarcoPhysicalDeckCardPose {
            let d = Double(i) - clipped
            let distance = abs(d)
            var card = MarcoPhysicalDeckCardPose(index: i, viewportCenterY: center + pull)
            card.isFocal = i == focal
            switch mode {
            case .tightDeck:
                // A single face in front, with a diminishing stack peeking above.
                // As the face peels away the next card grows into the same slot.
                let depth = min(5, distance)
                let peel = min(1, max(0, -d))
                card.viewportCenterY -= h * (0.088 * depth + 0.96 * peel)
                card.offsetX = -w * 0.10 * peel
                card.scale = 1 - 0.039 * depth
                card.rotationXRadians = 0.35 * peel
                card.rotationZRadians = -0.13 * peel
                card.alpha = d < 0 ? 1 - smoothstep(0.15, 0.92, peel) : 1 - smoothstep(3.5, 5.5, distance)
                card.zPosition = d < -0.93 ? d : -d
            case .fannedStack, .spacedGallery:
                let row = Double(i) - index
                let pitch = visualPitch(for: mode.presetProgress, cardHeight: h)
                let tucked = min(4, max(0, -row))
                let spread = mode == .fannedStack ? 0.16 : 0.08
                let gap = min(6, max(0, row)) * h * extensionFactor * spread
                card.viewportCenterY = top + h * 0.5 + max(0, row) * pitch + gap - tucked * h * 0.046
                card.scale = 1 - tucked * 0.032
                card.rotationXRadians = -extensionFactor * 0.2 * min(1, abs(row))
                let belowStage = card.viewportCenterY > viewportHeight + h
                card.alpha = belowStage ? 0 : 1 - smoothstep(2.8, 4, -row)
                card.zPosition = row
            case .perspectiveCascade:
                // Travel on a diagonal arc. Both neighbors turn edge-on about the
                // vertical axis while the card crossing the center faces the reader.
                let angle = min(1.46, 0.85 * distance - 0.075 * min(4, distance * distance))
                let sign = d < 0 ? -1.0 : 1.0
                // Separate the two faces as their depth order crosses mid-swipe.
                let crossing = sin(.pi * min(1, distance))
                card.offsetX = w * sign * (0.355 * sin(angle) + 0.046 * crossing)
                // At half a step the two nearest cards exchange depth. Their
                // projected faces clear each other at a full card height apart.
                let near = 0.525 * sin(.pi * min(0.5, distance))
                let far = max(0, distance - 0.5)
                card.viewportCenterY += h * sign * min(1.32, near + 0.5 * far * far / (1.5 + far))
                card.scale = 1 - 0.43 * smoothstep(0, 2.25, distance)
                card.rotationYRadians = angle
                card.rotationXRadians = max(-0.08, min(0.08, -0.04 * d))
                card.alpha = 1 - smoothstep(1.75, 3.05, distance)
                card.zPosition = -distance
            case .scattered:
                let slot = slots[i % slots.count]
                let away = smoothstep(0, 1, distance)
                let relativeY = top + slot.y * stageHeight - center
                card.offsetX = slot.x * w * away
                card.viewportCenterY += relativeY * away
                card.scale = 1 - 0.43 * away
                card.rotationZRadians = slot.angle * away
                card.zPosition = (1 - away) * 20 + Double(((i % slots.count) * 7) % slots.count) / 16
                let overflow = max(firstSlot - Double(i), Double(i) - firstSlot - span)
                card.alpha = 1 - smoothstep(0, 1, overflow)
            }
            return card
        }

        var indices = 0...(cardCount - 1)
        if visibleOnly {
            indices = visibleRange(blend.t == 1 ? blend.to : blend.from)
            if blend.t > 0 && blend.t < 1 {
                let other = visibleRange(blend.to)
                indices = min(indices.lowerBound, other.lowerBound)...max(indices.upperBound, other.upperBound)
            }
        }
        return indices.map { i in
            if blend.t == 0 { return pose(blend.from, i) }
            if blend.t == 1 { return pose(blend.to, i) }
            return interpolate(from: pose(blend.from, i), to: pose(blend.to, i), fraction: blend.t, cardHeight: h)
        }
    }

    /// Analytic damped spring sampled at display refresh rate. A delayed card starts
    /// at its original pose, including when a second selection interrupts a spring.
    public static func transition(
        from start: MarcoPhysicalDeckCardPose, to end: MarcoPhysicalDeckCardPose,
        elapsed: Double, delay: Double, scattering: Bool, cardHeight: Double
    ) -> MarcoPhysicalDeckCardPose {
        guard start != end else { return end }
        let time = elapsed - delay
        guard time > 0 else { return start }
        guard time < 0.72 else { return end }
        // The first overshoot lands about 0.30 s after each card starts moving.
        let phase = time * 10.5
        let decay = exp(-8.3 * time)
        let amount = 1 - decay * (cos(phase) + 8.3 / 10.5 * sin(phase))
        // Only the spatial motion bounces. Depth reaches its destination once
        // and stays there, even during the spring's second oscillation.
        let depth = phase >= .pi ? 1 : clamp(amount, min: 0, max: 1)
        var card = start.blended(to: end, fraction: amount, depthFraction: depth)
        let impulse = 2.5 * sin(phase) * decay
        let travel = (end.viewportCenterY - start.viewportCenterY) / max(1, cardHeight)
        card.rotationXRadians += impulse * 0.32 * clamp(travel, min: -1, max: 1)
        if scattering {
            if end.isFocal && start.isFocal {
                // The held face leans clockwise while the other cards fan out,
                // then levels out after they have reached their slots.
                let lean = sin(.pi * min(1, time / 0.62))
                card.rotationZRadians += 0.44 * lean * lean
            } else {
                let sign = end.index.isMultiple(of: 2) ? 1.0 : -1.0
                card.rotationZRadians += impulse * sign * (end.isFocal ? 0.14 : 0.48)
            }
        }
        return card
    }
}

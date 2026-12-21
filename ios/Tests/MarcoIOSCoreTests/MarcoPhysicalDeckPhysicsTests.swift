// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Adversarial Unit Tests for Physical Card Deck Spacing & Pinch-to-Zoom Physics Engine

import XCTest
@testable import MarcoIOSCore

final class MarcoPhysicalDeckPhysicsTests: XCTestCase {
    private typealias Physics = MarcoPhysicalDeckPhysics

    func testPinchMovesOnlyBetweenDensitiesAndUsesReciprocalScale() {
        let densities: [MarcoDeckSpacingMode] = [.tightDeck, .fannedStack, .spacedGallery]
        for (i, mode) in densities.enumerated() {
            XCTAssertEqual(Physics.pinchTarget(from: mode, expanding: true), densities[min(i + 1, 2)])
            XCTAssertEqual(Physics.pinchTarget(from: mode, expanding: false), densities[max(i - 1, 0)])
        }
        for mode in [MarcoDeckSpacingMode.scattered, .perspectiveCascade] {
            XCTAssertEqual(Physics.pinchTarget(from: mode, expanding: true), .spacedGallery)
            XCTAssertEqual(Physics.pinchTarget(from: mode, expanding: false), .tightDeck)
        }
        for scale in [0, -1, .nan, .infinity] {
            XCTAssertEqual(Physics.pinchFraction(scale: scale), 0)
        }
        for step in 0...12 {
            let scale = pow(1.5, Double(step) / 10)
            let progress = min(1, Double(step) / 10)
            XCTAssertEqual(Physics.pinchFraction(scale: scale), progress, accuracy: 1e-9)
            XCTAssertEqual(Physics.pinchFraction(scale: 1 / scale), progress, accuracy: 1e-9)
        }
    }

    func testWindowIncludesAllFadingCardsAndPreservesAbsoluteIndices() {
        for p in [0.10, 0.32, 0.44, 0.51, 0.69, 0.76, 0.81, 0.88, 0.94] {
            for offset in [-70.0, 0, 47.25, 1567.8, 7900.4, 27000] {
                func frame(visibleOnly: Bool) -> [MarcoPhysicalDeckCardPose] {
                    Physics.layoutCards(
                        cardCount: 100, spacingProgress: p, scrollOffset: offset,
                        cardHeight: 172, viewportHeight: 838, topInset: 30, bottomInset: 90,
                        stretch: 0.4, visibleOnly: visibleOnly
                    )
                }
                let all = frame(visibleOnly: false)
                let window = frame(visibleOnly: true)
                let visible: (MarcoPhysicalDeckCardPose) -> Bool = { $0.alpha > 0 }
                XCTAssertEqual(window.filter(visible), all.filter(visible))
                XCTAssertEqual(window.filter(\.isFocal).count, 1)
                if let first = window.first {
                    XCTAssertEqual(window, Array(all[first.index..<(first.index + window.count)]))
                }
            }
        }
        for mode in MarcoDeckSpacingMode.allCases {
            let stride = Physics.scrollStride(for: mode.presetProgress, cardHeight: 172)
            let window = Physics.layoutCards(
                cardCount: 1_000_000, spacingProgress: mode.presetProgress, scrollOffset: stride * 873_421.6,
                cardHeight: 172, viewportHeight: 838, topInset: 30, bottomInset: 90, visibleOnly: true
            )
            XCTAssertLessThan(window.count, 24)
            XCTAssertEqual(window.first(where: \.isFocal)?.index, 873_422)
        }
    }

    func testPinchStaggersDepthSwapsAndRetracesItsPath() {
        let start = poses(.tightDeck)
        let end = poses(.fannedStack)
        var previousSwap = 0
        for i in 1...5 {
            var firstSwap: Int?
            for frame in 0...100 {
                let fraction = Double(frame) / 100
                let opening = Physics.interpolate(from: start[i], to: end[i], fraction: fraction, cardHeight: 200)
                let closing = Physics.interpolate(from: end[i], to: start[i], fraction: 1 - fraction, cardHeight: 200)
                XCTAssertEqual(opening.viewportCenterY, closing.viewportCenterY, accuracy: 1e-8)
                XCTAssertEqual(opening.zPosition, closing.zPosition, accuracy: 1e-8)
                XCTAssertEqual(opening.rotationXRadians, closing.rotationXRadians, accuracy: 1e-8)
                if opening.zPosition > 0 && firstSwap == nil { firstSwap = frame }
            }
            XCTAssertGreaterThan(firstSwap ?? -1, previousSwap)
            previousSwap = firstSwap ?? 0
        }
    }

    func testCrossingFacesClearAfterPerspectiveProjection() {
        // Match the camera distance in MarcoWalletCardStackView. Bound each
        // projected face using its closest corner, including both tilt axes.
        let width = Physics.aspectRatio * 200
        func halfHeight(_ card: MarcoPhysicalDeckCardPose) -> Double {
            let yaw = width * abs(sin(card.rotationYRadians))
            let pitch = 200 * abs(sin(card.rotationXRadians))
            let nearestZ = card.scale * (yaw + pitch) * 0.5
            return card.scale * 100 / (1 - nearestZ / (width * 2.15))
        }
        let cards = poses(.perspectiveCascade, at: 4.5)
        XCTAssertEqual(cards[4].zPosition, cards[5].zPosition, accuracy: 1e-8)
        XCTAssertLessThan(cards[4].viewportCenterY + halfHeight(cards[4]),
                          cards[5].viewportCenterY - halfHeight(cards[5]))
        var previous = poses(.perspectiveCascade, at: 4)[4].viewportCenterY
        for step in 1...100 {
            let current = poses(.perspectiveCascade, at: 4 + Double(step) / 100)[4]
            XCTAssertLessThan(current.viewportCenterY, previous)
            previous = current.viewportCenterY
        }
    }

    func testInterruptedPinchSettlesWithoutDepthBounceOrMirroredFaces() {
        let pile = poses(.tightDeck, at: 4)
        let fan = poses(.fannedStack, at: 4)
        for mode in MarcoDeckSpacingMode.allCases {
            for end in poses(mode, at: 4) {
                let start = Physics.interpolate(
                    from: pile[end.index], to: fan[end.index], fraction: 0.63, cardHeight: 200
                )
                var last = start
                for tick in 0...100 {
                    let card = Physics.transition(
                        from: start, to: end, elapsed: Double(tick) / 120, delay: 0.06,
                        scattering: mode == .scattered, cardHeight: 200
                    )
                    if tick == 0 { XCTAssertEqual(card, start) }
                    XCTAssertGreaterThanOrEqual(card.zPosition, min(last.zPosition, end.zPosition))
                    XCTAssertLessThanOrEqual(card.zPosition, max(last.zPosition, end.zPosition))
                    XCTAssertLessThan(abs(card.rotationYRadians), .pi / 2)
                    last = card
                }
                XCTAssertEqual(last, end)
            }
        }
    }

    func testModeBoundariesAndClamping() {
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: -1.0), .tightDeck)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.0), .tightDeck)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.28), .tightDeck)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.29), .fannedStack)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.44), .fannedStack)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.58), .fannedStack)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.59), .perspectiveCascade)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.75), .perspectiveCascade)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.76), .scattered)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.875), .scattered)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.88), .spacedGallery)
        for mode in MarcoDeckSpacingMode.allCases {
            XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: mode.presetProgress), mode)
        }
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 1.0), .spacedGallery)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 2.5), .spacedGallery)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: .nan), .tightDeck)
    }

    func testVisualPitchIsStrictlyMonotonicAcrossFullPinchRange() {
        let cardHeight = 200.0
        var prevPitch = -1.0
        for step in 0...100 {
            let p = Double(step) / 100.0
            let pitch = MarcoPhysicalDeckPhysics.visualPitch(for: p, cardHeight: cardHeight)
            XCTAssertTrue(pitch.isFinite, "Pitch must always be finite at p=\(p)")
            XCTAssertGreaterThan(pitch, prevPitch, "Pitch must increase monotonically at p=\(p)")
            prevPitch = pitch
        }

        let tightPitch = MarcoPhysicalDeckPhysics.visualPitch(for: 0.0, cardHeight: cardHeight)
        let fannedPitch = MarcoPhysicalDeckPhysics.visualPitch(for: 0.44, cardHeight: cardHeight)
        let galleryPitch = MarcoPhysicalDeckPhysics.visualPitch(for: 1.0, cardHeight: cardHeight)

        XCTAssertLessThanOrEqual(tightPitch, 20.0, "Tight deck must peek compactly")
        XCTAssertGreaterThanOrEqual(fannedPitch, 70.0, "Default fanned stack must expose crisp card header strip")
        XCTAssertLessThan(fannedPitch, cardHeight * 0.6, "Fanned stack must meaningfully overlap cards")
        XCTAssertGreaterThanOrEqual(galleryPitch, cardHeight + 14.0, "Spaced gallery must completely eliminate overlap")
    }

    func testLayoutEdgeCasesNeverProduceNaNOrInvalidScales() {
        XCTAssertTrue(
            MarcoPhysicalDeckPhysics.layoutCards(
                cardCount: 0,
                spacingProgress: 0.44,
                scrollOffset: 0,
                cardHeight: 200,
                viewportHeight: 700,
                topInset: 10,
                bottomInset: 100
            ).isEmpty
        )

        let single = MarcoPhysicalDeckPhysics.layoutCards(
            cardCount: 1,
            spacingProgress: 0.44,
            scrollOffset: -40,
            cardHeight: 200,
            viewportHeight: 700,
            topInset: 10,
            bottomInset: 100
        )
        XCTAssertEqual(single.count, 1)
        XCTAssertEqual(single[0].scale, 1.0, accuracy: 0.001)
        XCTAssertTrue(single[0].isFocal)

        for p in [0.0, 0.10, 0.28, 0.44, 0.69, 0.81, 0.94, 1.0] {
            for offset in [-80.0, 0.0, 180.0, 900.0, 2400.0] {
                let poses = MarcoPhysicalDeckPhysics.layoutCards(
                    cardCount: 11,
                    spacingProgress: p,
                    scrollOffset: offset,
                    cardHeight: 200,
                    viewportHeight: 720,
                    topInset: 10,
                    bottomInset: 100
                )
                XCTAssertEqual(poses.count, 11)
                for pose in poses {
                    XCTAssertTrue(pose.viewportCenterY.isFinite)
                    XCTAssertTrue(pose.scale.isFinite && pose.scale > 0.5 && pose.scale <= 1.2)
                    XCTAssertTrue(pose.rotationXRadians.isFinite)
                    XCTAssertTrue(pose.rotationYRadians.isFinite)
                    XCTAssertTrue(pose.rotationZRadians.isFinite)
                    XCTAssertTrue(pose.offsetX.isFinite)
                    XCTAssertTrue(pose.alpha >= 0.0 && pose.alpha <= 1.0)
                    XCTAssertTrue(pose.shadowOpacity >= 0.0 && pose.shadowOpacity <= 1.0)
                    XCTAssertTrue(pose.zPosition.isFinite)
                }
            }
        }
    }

    func testTightDeckStackingAndSpacedGalleryZeroOverlap() {
        let cardH = 200.0
        // Tight deck scrolled to index 4, with previously peeled cards hidden.
        let tightStride = MarcoPhysicalDeckPhysics.scrollStride(for: 0.05, cardHeight: cardH)
        let tightPoses = MarcoPhysicalDeckPhysics.layoutCards(
            cardCount: 11,
            spacingProgress: 0.05,
            scrollOffset: 4.0 * tightStride,
            cardHeight: cardH,
            viewportHeight: 720,
            topInset: 10,
            bottomInset: 100
        )
        XCTAssertTrue(tightPoses[4].isFocal)
        XCTAssertEqual(tightPoses[4].scale, 1.0, accuracy: 0.005)
        XCTAssertLessThan(tightPoses[3].viewportCenterY, tightPoses[4].viewportCenterY)
        XCTAssertLessThan(tightPoses[3].scale, tightPoses[4].scale)
        XCTAssertGreaterThan(tightPoses[4].zPosition, tightPoses[3].zPosition)

        // 2. Spaced Gallery List -> flat zero-overlap uniform vertical gaps
        let listPoses = MarcoPhysicalDeckPhysics.layoutCards(
            cardCount: 11,
            spacingProgress: 0.96,
            scrollOffset: 0.0,
            cardHeight: cardH,
            viewportHeight: 720,
            topInset: 10,
            bottomInset: 100
        )
        for idx in 1..<listPoses.count {
            let deltaY = listPoses[idx].viewportCenterY - listPoses[idx - 1].viewportCenterY
            XCTAssertGreaterThanOrEqual(deltaY, cardH + 14.0, "Spaced gallery cards must never overlap")
            XCTAssertEqual(listPoses[idx].scale, 1.0, accuracy: 0.001)
            XCTAssertEqual(listPoses[idx].rotationXRadians, 0.0, accuracy: 0.001)
        }
    }

    func testPerspectiveCascadeTiltsCardsSymmetricallyAroundFocalCenter() {
        let cardH = 200.0
        let cascadePoses = MarcoPhysicalDeckPhysics.layoutCards(
            cardCount: 11,
            spacingProgress: 0.69,
            scrollOffset: 450.0,
            cardHeight: cardH,
            viewportHeight: 720,
            topInset: 10,
            bottomInset: 100
        )
        guard let focal = cascadePoses.first(where: \.isFocal) else {
            return XCTFail("Expected a focal card in perspective cascade")
        }
        XCTAssertGreaterThanOrEqual(focal.scale, 0.98)
        if focal.index > 1 {
            XCTAssertGreaterThan(cascadePoses[focal.index - 2].rotationXRadians, 0.05)
        }
        if focal.index + 2 < cascadePoses.count {
            XCTAssertLessThan(cascadePoses[focal.index + 2].rotationXRadians, -0.05)
        }
    }

    func testPinchAnchorOffsetRemainsBoundedAndSmooth() {
        let cardH = 200.0
        let vh = 720.0
        let transitions: [(Double, Double)] = [
            (0.44, 0.10),
            (0.10, 0.69),
            (0.69, 0.94),
            (0.94, 0.44),
        ]
        var offset = 240.0
        for (oldP, newP) in transitions {
            offset = MarcoPhysicalDeckPhysics.adjustedScrollOffsetForPinch(
                oldProgress: oldP,
                newProgress: newP,
                oldOffset: offset,
                cardCount: 11,
                cardHeight: cardH,
                viewportHeight: vh,
                topInset: 10,
                bottomInset: 100,
                anchorViewportY: 320
            )
            let maxOffset = max(
                0.0,
                MarcoPhysicalDeckPhysics.contentHeight(
                    cardCount: 11,
                    spacingProgress: newP,
                    cardHeight: cardH,
                    viewportHeight: vh,
                    topInset: 10,
                    bottomInset: 100
                ) - vh
            )
            XCTAssertTrue(offset.isFinite)
            XCTAssertGreaterThanOrEqual(offset, 0.0)
            XCTAssertLessThanOrEqual(offset, maxOffset + 0.01)
        }
    }

    private func poses(
        _ mode: MarcoDeckSpacingMode, at index: Double = 0, stretch: Double = 0, count: Int = 11
    ) -> [MarcoPhysicalDeckCardPose] {
        let p = mode.presetProgress
        let stride = MarcoPhysicalDeckPhysics.scrollStride(for: p, cardHeight: 200)
        return MarcoPhysicalDeckPhysics.layoutCards(
            cardCount: count, spacingProgress: p, scrollOffset: index * stride,
            cardHeight: 200, viewportHeight: 800, topInset: 44, bottomInset: 98, stretch: stretch
        )
    }

    func testFirstFaceHasOnlyUpperPeeksAndSlidesOffTheStack() {
        let deck = poses(.tightDeck)
        XCTAssertTrue(deck[0].isFocal)
        for index in 1...4 {
            let front = deck[index - 1]
            let back = deck[index]
            XCTAssertLessThan(back.viewportCenterY, front.viewportCenterY)
            XCTAssertLessThan(back.scale, front.scale)
            XCTAssertLessThan(back.zPosition, front.zPosition)
            XCTAssertGreaterThan(back.alpha, 0)
        }
        XCTAssertEqual(deck[6].alpha, 0)
        let peeled = poses(.tightDeck, at: 1)
        XCTAssertEqual(peeled[0].alpha, 0)
        XCTAssertEqual(peeled[1].viewportCenterY, deck[0].viewportCenterY, accuracy: 0.001)
        XCTAssertEqual(peeled[1].scale, 1)
    }

    func testRollingListsPinPriorCardsAndStretchOnlyTheExposedRows() {
        for mode in [MarcoDeckSpacingMode.fannedStack, .spacedGallery] {
            let rows = poses(mode, at: 4)
            let stretched = poses(mode, at: 4, stretch: 1)
            XCTAssertEqual(rows[0].alpha, 0)
            XCTAssertLessThan(rows[3].scale, rows[4].scale)
            XCTAssertEqual(rows[4].viewportCenterY, 144, accuracy: 0.001)
            XCTAssertEqual(rows[4].viewportCenterY, stretched[4].viewportCenterY)
            XCTAssertGreaterThan(stretched[5].viewportCenterY, rows[5].viewportCenterY)
            XCTAssertGreaterThan(rows[5].zPosition, rows[4].zPosition)
        }
    }

    func testCascadeRecedesDiagonallyAndEndsOnAFullFace() {
        let cards = poses(.perspectiveCascade, at: 5)
        let face = cards[5]
        XCTAssertEqual(face.rotationYRadians, 0, accuracy: 0.001)
        for direction in [-1, 1] {
            let near = cards[5 + direction]
            let far = cards[5 + 2 * direction]
            XCTAssertLessThan(near.zPosition, face.zPosition)
            XCTAssertGreaterThan(near.offsetX * Double(direction), 60)
            XCTAssertGreaterThan(near.rotationYRadians, 0.7)
            XCTAssertGreaterThan(far.rotationYRadians, near.rotationYRadians)
            XCTAssertLessThan(far.rotationYRadians, .pi / 2)
            XCTAssertLessThan(far.scale, near.scale)
        }
        for mode in [MarcoDeckSpacingMode.tightDeck, .perspectiveCascade, .scattered] {
            let height = MarcoPhysicalDeckPhysics.contentHeight(
                cardCount: 11, spacingProgress: mode.presetProgress,
                cardHeight: 200, viewportHeight: 800, topInset: 44, bottomInset: 98
            )
            let stride = MarcoPhysicalDeckPhysics.scrollStride(for: mode.presetProgress, cardHeight: 200)
            let last = poses(mode, at: (height - 800) / stride)[10]
            XCTAssertEqual(last.scale, 1, accuracy: 0.001)
            XCTAssertEqual(last.offsetX, 0, accuracy: 0.001)
            XCTAssertTrue(last.isFocal)
        }
    }

    func testScatterRefocusLeavesOtherCardsInTheirSlots() {
        let before = poses(.scattered, at: 3)
        let after = poses(.scattered, at: 7)
        XCTAssertEqual(before[3].viewportCenterY, after[7].viewportCenterY)
        XCTAssertEqual(after[7].offsetX, 0)
        XCTAssertEqual(after[7].rotationZRadians, 0)
        for i in after.indices where i != 7 {
            XCTAssertGreaterThan(abs(after[i].rotationZRadians), 0)
            XCTAssertLessThan(after[i].zPosition, after[7].zPosition)
            if i != 3 { XCTAssertEqual(before[i], after[i]) }
        }
        let many = poses(.scattered, at: 120, count: 300)
        XCTAssertEqual(many.filter { $0.alpha == 1 }.count, 15)
        XCTAssertTrue(many[120].isFocal)
    }

    func testFocusedCardLeansDuringScatterAndLevelsOutWithoutDrifting() {
        let start = poses(.perspectiveCascade, at: 4)[4]
        let end = poses(.scattered, at: 4)[4]
        func frame(_ t: Double) -> MarcoPhysicalDeckCardPose {
            MarcoPhysicalDeckPhysics.transition(
                from: start, to: end, elapsed: t, delay: 0, scattering: true, cardHeight: 200
            )
        }
        let peak = frame(0.31)
        XCTAssertEqual(peak.viewportCenterY, start.viewportCenterY, accuracy: 0.001)
        XCTAssertEqual(peak.offsetX, 0, accuracy: 0.001)
        XCTAssertEqual(peak.scale, 1, accuracy: 0.001)
        XCTAssertEqual(peak.rotationZRadians, 0.44, accuracy: 0.01)
        XCTAssertEqual(frame(0.62).rotationZRadians, 0, accuracy: 0.001)
        XCTAssertEqual(frame(0.75), end)
    }

    func testInterruptedSpringStartsAtDisplayedPoseAndSettlesExactly() {
        let first = poses(.tightDeck)[2]
        let target = poses(.fannedStack)[2]
        let final = poses(.scattered)[2]
        func frame(_ from: MarcoPhysicalDeckCardPose, _ to: MarcoPhysicalDeckCardPose,
                   _ elapsed: Double) -> MarcoPhysicalDeckCardPose {
            MarcoPhysicalDeckPhysics.transition(
                from: from, to: to, elapsed: elapsed, delay: 0.04, scattering: to == final, cardHeight: 200
            )
        }
        XCTAssertEqual(frame(first, target, 0.02), first)
        let current = frame(first, target, 0.14)
        XCTAssertNotEqual(current, first)
        XCTAssertNotEqual(current, target)
        XCTAssertEqual(frame(current, final, 0), current)
        XCTAssertNotEqual(frame(current, final, 0.15).rotationZRadians, 0)
        XCTAssertEqual(frame(current, final, 0.92), final)
    }
}

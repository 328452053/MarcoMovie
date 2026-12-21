// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Adversarial Unit Tests for Physical Card Deck Spacing & Pinch-to-Zoom Physics Engine

import XCTest
@testable import MarcoIOSCore

final class MarcoPhysicalDeckPhysicsTests: XCTestCase {
    func testModeBoundariesAndClamping() {
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: -1.0), .tightDeck)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.0), .tightDeck)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.28), .tightDeck)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.29), .fannedStack)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.44), .fannedStack)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.58), .fannedStack)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.59), .perspectiveCascade)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.80), .perspectiveCascade)
        XCTAssertEqual(MarcoPhysicalDeckPhysics.mode(for: 0.81), .spacedGallery)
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

        for p in [0.0, 0.10, 0.28, 0.44, 0.69, 0.94, 1.0] {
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
                    XCTAssertTrue(pose.alpha >= 0.0 && pose.alpha <= 1.0)
                    XCTAssertTrue(pose.shadowOpacity >= 0.0 && pose.shadowOpacity <= 1.0)
                    XCTAssertTrue(pose.zPosition.isFinite)
                }
            }
        }
    }

    func testTightDeckStackingAndSpacedGalleryZeroOverlap() {
        let cardH = 200.0
        // 1. Tight Deck scrolled to card index 4 -> cards 0..3 stack cleanly above with tapered scale, card 4 is focal upright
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
}

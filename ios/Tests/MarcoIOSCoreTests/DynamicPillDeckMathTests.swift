// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Pure-Swift Regression Tests for Dynamic Pill Physics, Swipe Math & Dock Style Preferences

import Foundation
import XCTest
@testable import MarcoIOSCore

final class DynamicPillDeckMathTests: XCTestCase {
    func testOneWayCyclicProgressionAcrossAllSixCards() {
        var card = DynamicPillCardKind.brand
        let expectedOrder: [DynamicPillCardKind] = [
            .resume,
            .source,
            .live,
            .cloud,
            .favorites,
            .brand,
        ]
        for expected in expectedOrder {
            card = card.next
            XCTAssertEqual(card, expected)
        }
    }

    func testOmniDirectional360SwipeCommitThresholds() {
        // Cardinal + diagonal slow drags beyond 24% reference span must commit
        let commits: [(Double, Double)] = [
            (0, -18),
            (0, 22),
            (-36, 0),
            (36, 0),
            (-26, 26),
            (28, -22),
        ]
        for (dx, dy) in commits {
            XCTAssertTrue(
                DynamicPillDeckMath.shouldCommitOmniSwipe(
                    dx: dx,
                    dy: dy,
                    velocityX: 0,
                    velocityY: 0,
                    cardWidth: 248,
                    cardHeight: 62
                ),
                "Expected drag (\(dx), \(dy)) to commit card advance"
            )
        }

        // Tiny jitter must never commit
        XCTAssertFalse(
            DynamicPillDeckMath.shouldCommitOmniSwipe(
                dx: 0.5,
                dy: 0.4,
                velocityX: 900,
                velocityY: 0,
                cardWidth: 248,
                cardHeight: 62
            )
        )

        // Short flick commits only when velocity aligns with drag direction
        XCTAssertTrue(
            DynamicPillDeckMath.shouldCommitOmniSwipe(
                dx: 16,
                dy: 0,
                velocityX: 340,
                velocityY: 0,
                cardWidth: 248,
                cardHeight: 62
            )
        )
        XCTAssertFalse(
            DynamicPillDeckMath.shouldCommitOmniSwipe(
                dx: 16,
                dy: 0,
                velocityX: -340,
                velocityY: 0,
                cardWidth: 248,
                cardHeight: 62
            )
        )
    }

    func testDragFollowKinematicsAndTiltClamping() {
        let rest = DynamicPillDeckMath.dragFollowSample(dx: 0, dy: 0, cardWidth: 248, cardHeight: 62)
        XCTAssertEqual(rest.offsetX, 0, accuracy: 0.001)
        XCTAssertEqual(rest.offsetY, 0, accuracy: 0.001)
        XCTAssertEqual(rest.tiltRadians, 0, accuracy: 0.001)
        XCTAssertEqual(rest.revealProgress, 0, accuracy: 0.001)

        let farRight = DynamicPillDeckMath.dragFollowSample(dx: 360, dy: -40, cardWidth: 248, cardHeight: 62)
        XCTAssertGreaterThan(farRight.offsetX, 0)
        XCTAssertLessThanOrEqual(farRight.offsetX, 120)
        XCTAssertLessThanOrEqual(abs(farRight.tiltRadians), 0.166)
        XCTAssertEqual(farRight.revealProgress, 1.0, accuracy: 0.001)

        let farLeft = DynamicPillDeckMath.dragFollowSample(dx: -360, dy: 20, cardWidth: 248, cardHeight: 62)
        XCTAssertLessThan(farLeft.tiltRadians, 0)
        XCTAssertGreaterThanOrEqual(farLeft.tiltRadians, -0.166)
    }

    func testPeelApexFollowsSwipeAngle() {
        let upApex = DynamicPillDeckMath.peelApexOffset(dx: 0, dy: -30, cardWidth: 248, cardHeight: 62)
        XCTAssertEqual(upApex.x, 0, accuracy: 0.001)
        XCTAssertLessThan(upApex.y, -60)

        let rightApex = DynamicPillDeckMath.peelApexOffset(dx: 40, dy: 0, cardWidth: 248, cardHeight: 62)
        XCTAssertGreaterThan(rightApex.x, 100)
        XCTAssertEqual(rightApex.y, 0, accuracy: 0.001)
        XCTAssertGreaterThan(rightApex.tiltRadians, 0)
    }

    func testBrandHintAlphaEnvelope() {
        XCTAssertEqual(DynamicPillDeckMath.brandHintAlpha(elapsedSeconds: 0.0), 0.0, accuracy: 0.001)
        XCTAssertGreaterThan(DynamicPillDeckMath.brandHintAlpha(elapsedSeconds: 0.14), 0.2)
        XCTAssertEqual(DynamicPillDeckMath.brandHintAlpha(elapsedSeconds: 1.5), 0.84, accuracy: 0.001)
        let fading = DynamicPillDeckMath.brandHintAlpha(elapsedSeconds: 3.65)
        XCTAssertGreaterThan(fading, 0.0)
        XCTAssertLessThan(fading, 0.84)
        XCTAssertEqual(DynamicPillDeckMath.brandHintAlpha(elapsedSeconds: 4.5), 0.0, accuracy: 0.001)
    }

    func testResumeFormattingAndPlaybackReturnActivation() {
        XCTAssertEqual(DynamicPillDeckMath.resolveCardOnPlaybackReturn(current: .source, hasWatchHistory: false), .source)
        XCTAssertEqual(DynamicPillDeckMath.resolveCardOnPlaybackReturn(current: .source, hasWatchHistory: true), .resume)

        XCTAssertNil(DynamicPillDeckMath.resumeProgressFraction(positionSec: 0, durationSec: 0))
        XCTAssertEqual(DynamicPillDeckMath.resumeProgressFraction(positionSec: 120, durationSec: 0) ?? 0, 0.22, accuracy: 0.001)
        XCTAssertEqual(DynamicPillDeckMath.resumeProgressFraction(positionSec: 2, durationSec: 3600) ?? 0, 0.06, accuracy: 0.001)
        XCTAssertEqual(DynamicPillDeckMath.resumeProgressFraction(positionSec: 1800, durationSec: 3600) ?? 0, 0.50, accuracy: 0.001)

        XCTAssertEqual(
            DynamicPillDeckMath.formatResumeSubtitle(episode: "第03集", positionSec: 278, durationSec: 734),
            "第03集 · 04:38 / 12:14"
        )
        XCTAssertEqual(
            DynamicPillDeckMath.formatResumeSubtitle(episode: "", positionSec: 3665, durationSec: 7200),
            "1:01:05 / 2:00:00"
        )
    }

    func testPlaybackPreferencesBottomDockStyleCodableAndLegacyDefault() throws {
        let defaultPrefs = PlaybackPreferences()
        XCTAssertEqual(defaultPrefs.iosBottomDockStyle, .dynamicPill)

        var classicPrefs = PlaybackPreferences()
        classicPrefs.iosBottomDockStyle = .classicDock
        let encoded = try JSONEncoder().encode(classicPrefs)
        let decoded = try JSONDecoder().decode(PlaybackPreferences.self, from: encoded)
        XCTAssertEqual(decoded.iosBottomDockStyle, .classicDock)

        // Legacy JSON missing iosBottomDockStyle must default cleanly to .dynamicPill
        let legacyJson = Data("{\"playSpeed\":1.25,\"appThemeMode\":\"dark\"}".utf8)
        let legacyDecoded = try JSONDecoder().decode(PlaybackPreferences.self, from: legacyJson)
        XCTAssertEqual(legacyDecoded.iosBottomDockStyle, .dynamicPill)
        XCTAssertEqual(legacyDecoded.playSpeed, 1.25, accuracy: 0.001)
    }

    func testArcFanItemLayoutsSymmetryBoundsAndHitDetection() {
        let layouts = DynamicPillDeckMath.arcFanItemLayouts(
            count: DynamicPillCardKind.allCases.count,
            preferredRadius: 152.0,
            startAngleDeg: -65.0,
            endAngleDeg: 65.0,
            anchorX: 160.0,
            anchorY: 740.0,
            containerWidth: 390.0,
            itemHalfWidth: 29.0,
            horizontalInset: 14.0
        )
        XCTAssertEqual(layouts.count, 6)

        // All 6 items must stay inside horizontal safe margins and arch above anchorY
        for item in layouts {
            XCTAssertGreaterThanOrEqual(item.centerX - 29.0, 13.5)
            XCTAssertLessThanOrEqual(item.centerX + 29.0, 390.0 - 13.5)
            XCTAssertLessThan(item.centerY, 740.0)
        }
        // Center items sit higher than outer extremes (forming a true upward semi-arc)
        XCTAssertLessThan(layouts[2].centerY, layouts[0].centerY)
        XCTAssertLessThan(layouts[3].centerY, layouts[5].centerY)
        // Leftmost tilts counter-clockwise, rightmost tilts clockwise
        XCTAssertLessThan(layouts[0].rotationRadians, 0)
        XCTAssertGreaterThan(layouts[5].rotationRadians, 0)
        // Strictly ordered left-to-right
        for i in 1..<layouts.count {
            XCTAssertGreaterThan(layouts[i].centerX, layouts[i - 1].centerX)
        }

        // Nearest hit detection matches exact card center and returns nil far away
        let hit = DynamicPillDeckMath.nearestArcFanIndex(
            pointX: layouts[3].centerX + 4,
            pointY: layouts[3].centerY - 3,
            layouts: layouts
        )
        XCTAssertEqual(hit, 3)
        let miss = DynamicPillDeckMath.nearestArcFanIndex(
            pointX: 195.0,
            pointY: 200.0,
            layouts: layouts
        )
        XCTAssertNil(miss)
    }

    func testScrollMinimizedStateMachine() {
        XCTAssertFalse(DynamicPillDeckMath.resolveScrollMinimizedState(offsetY: 8, deltaY: 12, currentlyMinimized: true))
        XCTAssertTrue(DynamicPillDeckMath.resolveScrollMinimizedState(offsetY: 48, deltaY: 5, currentlyMinimized: false))
        XCTAssertTrue(DynamicPillDeckMath.resolveScrollMinimizedState(offsetY: 90, deltaY: 0, currentlyMinimized: true))
        XCTAssertFalse(DynamicPillDeckMath.resolveScrollMinimizedState(offsetY: 90, deltaY: -10, currentlyMinimized: true))
    }
}

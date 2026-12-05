// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS Core — Apple HIG iPhone Duo 5-Posture, Vertical Side Dock & Preview Mode Tests

import Foundation
import XCTest
@testable import MarcoIOSCore

final class DuoPostureAndVerticalDockTests: XCTestCase {

    // MARK: - 1. Outer Cover Screen (duoOuterCompact) vs Standard iPhone

    func testDuoOuterCompactVerticalDockAndZeroStandardPhoneFalsePositive() {
        // Wide-short iPhone Duo outer cover display (e.g. 480x680, aspect ~0.706 >= 0.62)
        // Under V17 native UIKit trait adaptation, compact widths use the native bottom floating dock
        // and the custom vertical side dock is decommissioned (usesVerticalSideDock == false, right inset == 0).
        let outer = DuoPostureLayoutMath.resolvePosture(
            boundsWidth: 480.0,
            boundsHeight: 680.0,
            isPadIdiom: false,
            horizontalRegular: false,
            verticalCompact: false,
            safeAreaTop: 54.0,
            safeAreaBottom: 20.0,
            safeAreaRight: 0.0
        )

        XCTAssertEqual(outer.posture, .duoOuterCompact)
        XCTAssertEqual(outer.partialFoldMode, .none)
        XCTAssertEqual(outer.verticalBarEdge, .none)
        XCTAssertTrue(outer.isDuoOuter)
        XCTAssertFalse(outer.usesVerticalSideDock)
        XCTAssertTrue(outer.usesBottomFloatingDock)
        XCTAssertFalse(outer.usesTopGlassCapsuleNav)
        XCTAssertFalse(outer.isDuoUnfoldedDualCabin)
        XCTAssertEqual(outer.evenGridColumns, 0)
        XCTAssertEqual(outer.verticalSideDockRect, .zero)
        XCTAssertEqual(outer.contentRightInsetForVerticalDock, 0.0, accuracy: 1e-6)

        // Runtime-reflected verticalBarEdge == .trailing still classifies .duoOuterCompact while keeping native bottom dock
        let reflectedOuter = DuoPostureLayoutMath.resolvePosture(
            boundsWidth: 420.0,
            boundsHeight: 740.0,
            isPadIdiom: false,
            horizontalRegular: false,
            verticalCompact: false,
            safeAreaTop: 48.0,
            safeAreaBottom: 20.0,
            detectedVerticalBarEdge: .trailing
        )
        XCTAssertEqual(reflectedOuter.posture, .duoOuterCompact)
        XCTAssertEqual(reflectedOuter.verticalBarEdge, .none)
        XCTAssertFalse(reflectedOuter.usesVerticalSideDock)
        XCTAssertTrue(reflectedOuter.usesBottomFloatingDock)
        XCTAssertEqual(reflectedOuter.verticalSideDockRect, .zero)
        XCTAssertEqual(reflectedOuter.contentRightInsetForVerticalDock, 0.0, accuracy: 1e-6)

        // Explicit top-right camera reserved region from reflection is preserved without reserving any right-edge dock inset
        let customCamera = DuoLayoutRect(x: 400.0, y: 0.0, width: 80.0, height: 68.0)
        let withCameraRegion = DuoPostureLayoutMath.resolvePosture(
            boundsWidth: 480.0,
            boundsHeight: 680.0,
            isPadIdiom: false,
            horizontalRegular: false,
            verticalCompact: false,
            safeAreaTop: 44.0,
            safeAreaBottom: 20.0,
            detectedReservedRegions: [
                DuoReservedRegion(kind: .topRightCameraOrDynamicIsland, rect: customCamera),
            ]
        )
        XCTAssertEqual(withCameraRegion.topRightCameraReservedRect, customCamera)
        XCTAssertFalse(withCameraRegion.usesVerticalSideDock)
        XCTAssertEqual(withCameraRegion.verticalSideDockRect, .zero)
        XCTAssertEqual(withCameraRegion.contentRightInsetForVerticalDock, 0.0, accuracy: 1e-6)

        // Standard single-screen iPhones MUST remain .compactPhone with usesVerticalSideDock == false
        let standardPhones: [(Double, Double)] = [
            (393.0, 852.0), // iPhone 15/16 Pro (~0.461)
            (375.0, 667.0), // iPhone SE (~0.562)
            (440.0, 956.0), // iPhone 16 Pro Max (~0.460)
            (414.0, 896.0), // iPhone 11 (~0.462)
        ]
        for (w, h) in standardPhones {
            let phone = DuoPostureLayoutMath.resolvePosture(
                boundsWidth: w,
                boundsHeight: h,
                isPadIdiom: false,
                horizontalRegular: false,
                verticalCompact: false,
                safeAreaTop: 59.0,
                safeAreaBottom: 34.0
            )
            XCTAssertEqual(phone.posture, .compactPhone, "Standard iPhone \(w)x\(h) must stay .compactPhone")
            XCTAssertFalse(phone.usesVerticalSideDock)
            XCTAssertEqual(phone.verticalBarEdge, .none)
            XCTAssertTrue(phone.usesBottomFloatingDock)
            XCTAssertFalse(phone.usesTopGlassCapsuleNav)
            XCTAssertEqual(phone.contentRightInsetForVerticalDock, 0.0, accuracy: 1e-6)
        }
    }

    // MARK: - 2. Unfolded Inner Landscape (duoInnerLandscape)

    func testDuoInnerLandscapeKeepsRightVerticalDockAndDualCabinAvoidsDock() {
        let landscapeSizes: [(Double, Double)] = [
            (840.0, 680.0),
            (780.0, 780.0), // square w >= h stays inner landscape per Apple HIG
        ]

        for (w, h) in landscapeSizes {
            let metrics = DuoPostureLayoutMath.resolvePosture(
                boundsWidth: w,
                boundsHeight: h,
                isPadIdiom: false,
                horizontalRegular: true,
                verticalCompact: false,
                safeAreaTop: 44.0,
                safeAreaBottom: 20.0,
                safeAreaRight: 0.0
            )

            XCTAssertEqual(metrics.posture, .duoInnerLandscape)
            XCTAssertEqual(metrics.partialFoldMode, .none)
            XCTAssertEqual(metrics.verticalBarEdge, .trailing)
            XCTAssertTrue(metrics.isDuoInnerLandscape)
            XCTAssertFalse(metrics.isDuoUnfoldedDualCabin, "Flat unfolded .duoInnerLandscape must render 100% full-bleed single stage (only isDuoBook splits)")
            XCTAssertTrue(metrics.usesVerticalSideDock, ".duoInnerLandscape must activate right-edge vertical dock")
            XCTAssertFalse(metrics.usesBottomFloatingDock)
            XCTAssertFalse(metrics.usesTopGlassCapsuleNav, ".duoInnerLandscape must never use top glass capsule nav")
            XCTAssertFalse(metrics.hasVerticalHinge)
            XCTAssertEqual(metrics.evenGridColumns, 4)
            XCTAssertEqual(metrics.topNavAnchorRect, .zero)

            // Right-edge 56pt vertical dock sits strictly below top-right status area
            XCTAssertEqual(metrics.verticalSideDockRect.width, DuoPostureLayoutMath.defaultVerticalDockWidth, accuracy: 1e-6)
            XCTAssertGreaterThan(metrics.verticalSideDockRect.height, 120.0)
            XCTAssertGreaterThanOrEqual(metrics.verticalSideDockRect.minY, 64.0)
            XCTAssertLessThanOrEqual(metrics.verticalSideDockRect.maxX, w - DuoPostureLayoutMath.defaultVerticalDockTrailingMargin + 1e-6)
            XCTAssertGreaterThan(metrics.contentRightInsetForVerticalDock, 60.0)

            // Full-bleed single stage (leadingPaneRect == bounds, trailingPaneRect == .zero)
            XCTAssertEqual(metrics.leadingPaneRect, metrics.bounds)
            XCTAssertEqual(metrics.trailingPaneRect, .zero)

            // Top-row trailing avoidance reserves 112~132pt for top-right status clock/ring-signal cluster
            let trailingAvoid = DuoPostureLayoutMath.duoTopRowTrailingAvoidance(for: metrics)
            XCTAssertGreaterThanOrEqual(trailingAvoid, 112.0)
            XCTAssertLessThanOrEqual(trailingAvoid, 132.0)
        }
    }

    // MARK: - 3. Unfolded Inner Portrait (duoInnerPortrait)

    func testDuoInnerPortraitSwitchesBackToBottomFloatingDockWithEvenGrid() {
        let metrics = DuoPostureLayoutMath.resolvePosture(
            boundsWidth: 680.0,
            boundsHeight: 840.0,
            isPadIdiom: false,
            horizontalRegular: true,
            verticalCompact: false,
            safeAreaTop: 44.0,
            safeAreaBottom: 24.0
        )

        XCTAssertEqual(metrics.posture, .duoInnerPortrait)
        XCTAssertEqual(metrics.partialFoldMode, .none)
        XCTAssertEqual(metrics.verticalBarEdge, .none)
        XCTAssertTrue(metrics.isDuoInnerPortrait)
        XCTAssertFalse(metrics.usesTopGlassCapsuleNav, ".duoInnerPortrait must never use top glass capsule nav")
        XCTAssertTrue(metrics.usesBottomFloatingDock, ".duoInnerPortrait must use centered bottom floating dock (maxWidth 430pt)")
        XCTAssertFalse(metrics.usesVerticalSideDock)
        XCTAssertFalse(metrics.isDuoUnfoldedDualCabin)
        XCTAssertEqual(metrics.evenGridColumns, 4)
        XCTAssertEqual(metrics.verticalSideDockRect, .zero)
        XCTAssertEqual(metrics.contentRightInsetForVerticalDock, 0.0, accuracy: 1e-6)
        XCTAssertEqual(metrics.topNavAnchorRect, .zero)
        XCTAssertEqual(DuoPostureLayoutMath.duoInnerPortraitBottomDockMaxWidth, 430.0, accuracy: 1e-6)
    }

    // MARK: - 4. Partially Folded Tabletop (Simulated & Runtime-Reflected Horizontal Crease)

    func testDuoPartiallyFoldedTabletopSimulatedAndRuntimeReflectedCrease() {
        // 4A. Simulated duoTabletop
        let simulated = DuoPostureLayoutMath.resolvePosture(
            boundsWidth: 760.0,
            boundsHeight: 820.0,
            isPadIdiom: false,
            horizontalRegular: true,
            verticalCompact: false,
            safeAreaTop: 44.0,
            safeAreaBottom: 20.0,
            simulatedOverride: .duoTabletop
        )
        XCTAssertEqual(simulated.posture, .duoPartiallyFolded)
        XCTAssertEqual(simulated.partialFoldMode, .tabletopHorizontal)
        XCTAssertTrue(simulated.isDuoPartiallyFolded)
        XCTAssertTrue(simulated.isDuoTabletop)
        XCTAssertTrue(simulated.hasHorizontalCrease)
        XCTAssertFalse(simulated.usesVerticalSideDock)
        XCTAssertFalse(simulated.usesBottomFloatingDock)

        let simSubOffset = DuoPostureLayoutMath.subtitleSafeBottomOffset(
            for: simulated,
            safeAreaBottom: 20.0,
            isHudVisible: true
        )
        let simSubBottomY = simulated.bounds.height - 20.0 - simSubOffset
        XCTAssertLessThanOrEqual(simSubBottomY, simulated.hingeOcclusionRect.minY - 16.0 + 1e-6)

        // 4B. Runtime-reflected horizontalFoldCrease region (NO simulatedOverride!)
        let reflectedCrease = DuoLayoutRect(x: 0.0, y: 340.0, width: 760.0, height: 28.0)
        let reflected = DuoPostureLayoutMath.resolvePosture(
            boundsWidth: 760.0,
            boundsHeight: 820.0,
            isPadIdiom: false,
            horizontalRegular: true,
            verticalCompact: false,
            safeAreaTop: 44.0,
            safeAreaBottom: 20.0,
            detectedReservedRegions: [
                DuoReservedRegion(kind: .horizontalFoldCrease, rect: reflectedCrease),
            ]
        )
        XCTAssertEqual(reflected.posture, .duoPartiallyFolded)
        XCTAssertEqual(reflected.partialFoldMode, .tabletopHorizontal)
        XCTAssertTrue(reflected.isDuoTabletop)
        XCTAssertEqual(reflected.hingeOcclusionRect, reflectedCrease)
        XCTAssertEqual(reflected.topCinemaPaneRect.maxY, 340.0, accuracy: 1e-6)
        XCTAssertEqual(reflected.bottomDeckPaneRect.minY, 368.0, accuracy: 1e-6)

        let reflectedSubOffset = DuoPostureLayoutMath.subtitleSafeBottomOffset(
            for: reflected,
            safeAreaBottom: 20.0,
            isHudVisible: false
        )
        let reflectedSubBottomY = reflected.bounds.height - 20.0 - reflectedSubOffset
        XCTAssertLessThanOrEqual(reflectedSubBottomY, reflectedCrease.minY - 16.0 + 1e-6)
        XCTAssertLessThan(reflectedSubBottomY, reflected.topCinemaPaneRect.maxY)
    }

    // MARK: - 5. Partially Folded Book (Simulated & Runtime-Reflected Wider Vertical Hinge)

    func testDuoPartiallyFoldedBookVerticalSimulatedAndRuntimeReflectedHinge() {
        // 5A. Simulated duoBookFolded
        let simulated = DuoPostureLayoutMath.resolvePosture(
            boundsWidth: 760.0,
            boundsHeight: 820.0,
            isPadIdiom: false,
            horizontalRegular: true,
            verticalCompact: false,
            safeAreaTop: 44.0,
            safeAreaBottom: 20.0,
            simulatedOverride: .duoBookFolded
        )
        XCTAssertEqual(simulated.posture, .duoPartiallyFolded)
        XCTAssertEqual(simulated.partialFoldMode, .bookVertical)
        XCTAssertTrue(simulated.isDuoBook)
        XCTAssertTrue(simulated.isDuoUnfoldedDualCabin)
        XCTAssertTrue(simulated.hasVerticalHinge)
        XCTAssertTrue(simulated.usesTopGlassCapsuleNav)
        XCTAssertFalse(simulated.usesVerticalSideDock)
        XCTAssertEqual(simulated.evenGridColumns, 4)
        XCTAssertGreaterThanOrEqual(simulated.hingeOcclusionRect.width, 36.0)
        XCTAssertLessThanOrEqual(simulated.topNavAnchorRect.maxX, simulated.leadingPaneRect.maxX)
        XCTAssertGreaterThanOrEqual(simulated.singlePaneModalRect.minX, simulated.trailingPaneRect.minX)
        XCTAssertFalse(simulated.topNavAnchorRect.intersects(simulated.hingeOcclusionRect))
        XCTAssertFalse(simulated.singlePaneModalRect.intersects(simulated.hingeOcclusionRect))

        // 5B. Runtime-reflected narrow verticalFoldHinge region (widened to at least 36pt!)
        let rawFoldHinge = DuoLayoutRect(x: 370.0, y: 0.0, width: 20.0, height: 820.0)
        let reflected = DuoPostureLayoutMath.resolvePosture(
            boundsWidth: 760.0,
            boundsHeight: 820.0,
            isPadIdiom: false,
            horizontalRegular: true,
            verticalCompact: false,
            safeAreaTop: 44.0,
            safeAreaBottom: 20.0,
            detectedReservedRegions: [
                DuoReservedRegion(kind: .verticalFoldHinge, rect: rawFoldHinge),
            ]
        )
        XCTAssertEqual(reflected.posture, .duoPartiallyFolded)
        XCTAssertEqual(reflected.partialFoldMode, .bookVertical)
        XCTAssertTrue(reflected.isDuoBook)
        XCTAssertGreaterThanOrEqual(reflected.hingeOcclusionRect.width, 36.0)
        XCTAssertEqual(reflected.hingeOcclusionRect.midX, rawFoldHinge.midX, accuracy: 1e-6)
        XCTAssertLessThanOrEqual(reflected.topNavAnchorRect.maxX, reflected.leadingPaneRect.maxX)
        XCTAssertLessThanOrEqual(reflected.topNavAnchorRect.maxX, reflected.hingeOcclusionRect.minX)
        XCTAssertGreaterThanOrEqual(reflected.singlePaneModalRect.minX, reflected.hingeOcclusionRect.maxX)
        XCTAssertLessThanOrEqual(reflected.singlePaneModalRect.maxX, reflected.trailingPaneRect.maxX)
    }

    // MARK: - 6. All 5 Canonical -MarcoSimPosture CLI Arguments + Legacy Aliases

    func testAllFiveCanonicalSimPostureCLIArgsAndLegacyAliases() {
        let canonicalCases: [(String, MarcoSimulatedPostureOverride, MarcoDevicePosture)] = [
            ("duoOuter", .duoOuter, .duoOuterCompact),
            ("duoInnerLandscape", .duoInnerLandscape, .duoInnerLandscape),
            ("duoInnerPortrait", .duoInnerPortrait, .duoInnerPortrait),
            ("duoTabletop", .duoTabletop, .duoPartiallyFolded),
            ("duoBookFolded", .duoBookFolded, .duoPartiallyFolded),
        ]

        for (rawArg, expectedOverride, expectedPosture) in canonicalCases {
            XCTAssertEqual(
                MarcoSimulatedPostureOverride.parse(
                    arguments: ["MarcoMovieIOS", "-MarcoSimPosture", rawArg]
                ),
                expectedOverride
            )
            XCTAssertEqual(
                MarcoSimulatedPostureOverride.parse(
                    arguments: ["MarcoMovieIOS", "-MarcoSimPosture=\(rawArg.uppercased())"]
                ),
                expectedOverride
            )
            XCTAssertEqual(
                MarcoSimulatedPostureOverride.parse(rawValue: rawArg),
                expectedOverride
            )

            let resolved = DuoPostureLayoutMath.resolvePosture(
                boundsWidth: 430.0,
                boundsHeight: 820.0,
                isPadIdiom: false,
                horizontalRegular: false,
                verticalCompact: false,
                safeAreaTop: 48.0,
                safeAreaBottom: 20.0,
                simulatedOverride: expectedOverride
            )
            XCTAssertEqual(resolved.posture, expectedPosture)
        }

        // Legacy compatibility aliases
        XCTAssertEqual(MarcoSimulatedPostureOverride.parse(rawValue: "iphoneDuoBook"), .duoBookFolded)
        XCTAssertEqual(MarcoSimulatedPostureOverride.parse(rawValue: "iphoneDuoTabletop"), .duoTabletop)
        XCTAssertEqual(MarcoSimulatedPostureOverride.parse(rawValue: "iphoneDuoFolded"), .compactPhone)
        XCTAssertEqual(MarcoSimulatedPostureOverride.parse(rawValue: "compactPhone"), .compactPhone)
        XCTAssertNil(MarcoSimulatedPostureOverride.parse(rawValue: "auto"))
    }

    // MARK: - 7. PlaybackPreferences.duoPosturePreviewMode Codable & Legacy JSON Compatibility

    func testPlaybackPreferencesDuoPosturePreviewModeCodableAndLegacyDecode() throws {
        // Default is "auto"
        let defaults = PlaybackPreferences()
        XCTAssertEqual(defaults.duoPosturePreviewMode, "auto")

        // Round-trip every canonical Settings preview mode
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        for mode in PlaybackPreferences.supportedDuoPosturePreviewModes {
            let prefs = PlaybackPreferences(duoPosturePreviewMode: mode)
            XCTAssertEqual(prefs.duoPosturePreviewMode, mode)
            let data = try encoder.encode(prefs)
            let decoded = try decoder.decode(PlaybackPreferences.self, from: data)
            XCTAssertEqual(decoded.duoPosturePreviewMode, mode)
        }

        // Legacy JSON missing duoPosturePreviewMode cleanly defaults to "auto"
        let legacyJson = """
        {
          "playSpeed": 1.25,
          "autoNext": false,
          "defaultAspectMode": "fill"
        }
        """
        let legacyDecoded = try decoder.decode(
            PlaybackPreferences.self,
            from: Data(legacyJson.utf8)
        )
        XCTAssertEqual(legacyDecoded.playSpeed, 1.25, accuracy: 1e-6)
        XCTAssertFalse(legacyDecoded.autoNext)
        XCTAssertEqual(legacyDecoded.defaultAspectMode, "fill")
        XCTAssertEqual(legacyDecoded.duoPosturePreviewMode, "auto")

        // Invalid or empty value safely normalizes to "auto"
        let normalizedInvalid = PlaybackPreferences(duoPosturePreviewMode: "invalidMode")
        XCTAssertEqual(normalizedInvalid.duoPosturePreviewMode, "auto")
    }
}

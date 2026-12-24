// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Regression Core Tests:
// 1. libmpv CJK Subtitle Performance Policy (bitmap vs text sub-visibility, font provider disabled)
// 2. SubtitleDocumentCodec.stripMarkup fast-path & ASS/HTML tag stripping
// 3. CmsParser two-level categories (JSON type_pid, nested children, XML pid) & multi-format filters
// 4. CatalogCategoryHierarchy (topLevelCategories, childCategories, activeTopLevelCategoryId,
//    flexible filter resolution, and primary inline sub-filter selection)

import Foundation
import XCTest
@testable import MarcoIOSCore

final class PlayerHudSubtitlesAndSecondaryCategoryTests: XCTestCase {

    // MARK: - 1. libmpv CJK Subtitle & Font Policy

    func testBitmapSubtitleCodecClassification() {
        XCTAssertTrue(IosMpvProfile.isBitmapSubtitleCodec("hdmv_pgs_subtitle"))
        XCTAssertTrue(IosMpvProfile.isBitmapSubtitleCodec("PGS"))
        XCTAssertTrue(IosMpvProfile.isBitmapSubtitleCodec("dvd_subtitle"))
        XCTAssertTrue(IosMpvProfile.isBitmapSubtitleCodec("dvdsub"))
        XCTAssertTrue(IosMpvProfile.isBitmapSubtitleCodec("dvb_subtitle"))
        XCTAssertTrue(IosMpvProfile.isBitmapSubtitleCodec("vobsub"))
        XCTAssertTrue(IosMpvProfile.isBitmapSubtitleCodec("xsub"))

        XCTAssertFalse(IosMpvProfile.isBitmapSubtitleCodec(""))
        XCTAssertFalse(IosMpvProfile.isBitmapSubtitleCodec("ass"))
        XCTAssertFalse(IosMpvProfile.isBitmapSubtitleCodec("ssa"))
        XCTAssertFalse(IosMpvProfile.isBitmapSubtitleCodec("subrip"))
        XCTAssertFalse(IosMpvProfile.isBitmapSubtitleCodec("srt"))
        XCTAssertFalse(IosMpvProfile.isBitmapSubtitleCodec("webvtt"))
        XCTAssertFalse(IosMpvProfile.isBitmapSubtitleCodec("mov_text"))
        XCTAssertFalse(IosMpvProfile.isBitmapSubtitleCodec("hdmv_text_subtitle"))
    }

    func testMpvSubVisibilityOnlyEnabledForVisibleBitmapTracks() {
        // Text subtitles (including CJK ASS/SRT) render via UIKit `sub-text`, so mpv `sub-visibility` stays OFF.
        XCTAssertFalse(
            IosMpvProfile.shouldEnableMpvSubVisibility(overlayEnabled: true, selectedTrackIsBitmap: false)
        )
        XCTAssertFalse(
            IosMpvProfile.shouldEnableMpvSubVisibility(overlayEnabled: false, selectedTrackIsBitmap: false)
        )
        // Graphic/bitmap subtitles (PGS/VOBSUB/DVB) enable mpv `sub-visibility` ONLY when overlay is visible.
        XCTAssertTrue(
            IosMpvProfile.shouldEnableMpvSubVisibility(overlayEnabled: true, selectedTrackIsBitmap: true)
        )
        XCTAssertFalse(
            IosMpvProfile.shouldEnableMpvSubVisibility(overlayEnabled: false, selectedTrackIsBitmap: true)
        )
    }

    func testMpvProfileDisablesLibassFontScanningAndEmbeddedFonts() {
        let props = IosMpvProfile.buildMpvProperties()
        XCTAssertEqual(props["sub-font-provider"], "none")
        XCTAssertEqual(props["embeddedfonts"], "no")
        XCTAssertEqual(props["sub-ass-override"], "strip")
    }

    // MARK: - 2. SubtitleDocumentCodec.stripMarkup Fast-Path & Tag Stripping

    func testStripMarkupFastPathAndMarkupRemoval() {
        XCTAssertEqual(SubtitleDocumentCodec.stripMarkup(""), "")
        XCTAssertEqual(SubtitleDocumentCodec.stripMarkup("  今天天气真好  "), "今天天气真好")
        XCTAssertEqual(SubtitleDocumentCodec.stripMarkup("Hello world"), "Hello world")
        XCTAssertEqual(
            SubtitleDocumentCodec.stripMarkup(#"{\an8\fnPingFang SC}第一行\N<i>第二行</i>\h结束"#),
            "第一行\n第二行 结束"
        )
        XCTAssertEqual(
            SubtitleDocumentCodec.stripMarkup(#"Line 1\nLine 2"#),
            "Line 1\nLine 2"
        )
    }

    // MARK: - 3. CmsParser Secondary Categories & Flexible Filters (Issue #279)

    func testParseCategoriesSupportsFlatParentIdNestedChildrenAndXmlPid() {
        let flatJson = """
        {
          "class": [
            {"type_id": 1, "type_pid": 0, "type_name": "电影"},
            {"type_id": 2, "type_pid": 0, "type_name": "电视剧"},
            {"type_id": 6, "type_pid": 1, "type_name": "动作片"},
            {"type_id": 7, "type_pid": 1, "type_name": "喜剧片"},
            {"type_id": 13, "type_pid": 2, "type_name": "国产剧"}
          ]
        }
        """
        let flatCats = CmsParser.parseCategories(flatJson)
        XCTAssertEqual(flatCats.count, 5)
        XCTAssertTrue(CatalogCategoryHierarchy.hasHierarchy(in: flatCats))
        XCTAssertEqual(CatalogCategoryHierarchy.topLevelCategories(from: flatCats).map(\.id), ["1", "2"])
        XCTAssertEqual(CatalogCategoryHierarchy.childCategories(of: "1", in: flatCats).map(\.name), ["动作片", "喜剧片"])
        XCTAssertEqual(CatalogCategoryHierarchy.childCategories(of: "2", in: flatCats).map(\.name), ["国产剧"])
        XCTAssertEqual(CatalogCategoryHierarchy.activeTopLevelCategoryId(for: "6", in: flatCats), "1")
        XCTAssertEqual(CatalogCategoryHierarchy.activeTopLevelCategoryId(for: "1", in: flatCats), "1")

        let nestedJson = """
        {
          "class": [
            {
              "type_id": "movie",
              "type_name": "电影",
              "children": [
                {"id": "movie_action", "name": "动作"},
                {"id": "movie_scifi", "name": "科幻"}
              ]
            }
          ]
        }
        """
        let nestedCats = CmsParser.parseCategories(nestedJson)
        XCTAssertEqual(CatalogCategoryHierarchy.topLevelCategories(from: nestedCats).map(\.id), ["movie"])
        XCTAssertEqual(
            CatalogCategoryHierarchy.childCategories(of: "movie", in: nestedCats).map(\.id),
            ["movie_action", "movie_scifi"]
        )

        let xml = """
        <?xml version="1.0" encoding="utf-8"?>
        <rss version="5.1">
          <class>
            <ty id="1" pid="0">电影</ty>
            <ty id="6" pid="1">动作片</ty>
            <ty id="7" type_pid="1">喜剧片</ty>
          </class>
        </rss>
        """
        let xmlCats = CmsParser.parseCategories(xml)
        XCTAssertEqual(CatalogCategoryHierarchy.topLevelCategories(from: xmlCats).map(\.id), ["1"])
        XCTAssertEqual(CatalogCategoryHierarchy.childCategories(of: "1", in: xmlCats).map(\.id), ["6", "7"])
    }

    func testParseCategoriesPreservesOrphanParentIdsAtTopLevel() {
        let categories = [
            CmsCategory(id: "10", name: "电影", parentId: "99"),
            CmsCategory(id: "20", name: "剧集", parentId: "0"),
        ]
        XCTAssertFalse(CatalogCategoryHierarchy.hasHierarchy(in: categories))
        XCTAssertEqual(CatalogCategoryHierarchy.topLevelCategories(from: categories).map(\.id), ["10", "20"])
    }

    func testParseFiltersSupportsAlternativeSchemasAndStringifiedPayloads() {
        let singularFilterJson = """
        {
          "filter": {
            "电影": [
              {"key": "area", "name": "地区", "options": [{"title": "全部", "id": ""}, {"title": "大陆", "id": "CN"}]},
              {"key": "class", "name": "剧情", "values": ["动作", "喜剧", "科幻"]}
            ],
            "*": {
              "id": "year",
              "label": "年份",
              "value": "2026,2025,2024"
            }
          }
        }
        """
        let parsed = CmsParser.parseFilters(singularFilterJson)
        XCTAssertEqual(parsed["电影"]?.count, 2)
        XCTAssertEqual(parsed["电影"]?[1].options.map(\.name), ["动作", "喜剧", "科幻"])
        XCTAssertEqual(parsed["*"]?.first?.key, "year")
        XCTAssertEqual(parsed["*"]?.first?.options.map(\.value), ["2026", "2025", "2024"])

        let nestedDataJson = """
        {
          "data": {
            "filters": "{\\"1\\":[{\\"key\\":\\"type\\",\\"name\\":\\"类型\\",\\"value\\":[{\\"n\\":\\"悬疑\\",\\"v\\":\\"mystery\\"}]}]}"
          }
        }
        """
        let nestedParsed = CmsParser.parseFilters(nestedDataJson)
        XCTAssertEqual(nestedParsed["1"]?.first?.key, "type")
        XCTAssertEqual(nestedParsed["1"]?.first?.options.first?.value, "mystery")
    }

    func testResolveFilterGroupsAndPrimaryInlineSubFilterPriority() {
        let categories = [
            CmsCategory(id: "1", name: "电影", parentId: "0"),
            CmsCategory(id: "6", name: "动作片", parentId: "1"),
            CmsCategory(id: "2", name: "动漫", parentId: "0"),
        ]
        let filtersByCategory: [String: [CmsFilterGroup]] = [
            "电影": [
                CmsFilterGroup(key: "year", name: "年份", options: [CmsFilterOption(name: "2026", value: "2026")]),
                CmsFilterGroup(
                    key: "class",
                    name: "剧情",
                    options: [
                        CmsFilterOption(name: "全部", value: ""),
                        CmsFilterOption(name: "科幻", value: "scifi"),
                        CmsFilterOption(name: "悬疑", value: "suspense"),
                    ]
                ),
            ],
            "*": [
                CmsFilterGroup(key: "area", name: "地区", options: [CmsFilterOption(name: "日本", value: "JP")]),
            ],
        ]

        // Matches by category display name
        let movieGroups = CatalogCategoryHierarchy.resolveFilterGroups(
            forCategoryId: "1",
            categories: categories,
            filtersByCategory: filtersByCategory
        )
        XCTAssertEqual(movieGroups.map(\.key), ["year", "class"])

        // Child category inherits parent filters when no child-specific map exists
        let actionGroups = CatalogCategoryHierarchy.resolveFilterGroups(
            forCategoryId: "6",
            categories: categories,
            filtersByCategory: filtersByCategory
        )
        XCTAssertEqual(actionGroups.map(\.key), ["year", "class"])

        // Unmatched category falls back to wildcard "*"
        let animeGroups = CatalogCategoryHierarchy.resolveFilterGroups(
            forCategoryId: "2",
            categories: categories,
            filtersByCategory: filtersByCategory
        )
        XCTAssertEqual(animeGroups.map(\.key), ["area"])

        // Primary inline sub-filter prioritizes `class`/`剧情` ahead of `year`
        let primary = CatalogCategoryHierarchy.primaryInlineSubFilterGroup(from: movieGroups)
        XCTAssertEqual(primary?.key, "class")
    }

    // MARK: - 5. High-FPS Speed-Up ProMotion Frame Pacing & Vsync Skip Cadence

    func testFramePacingPlanRampsProMotionTo120HzFor60FpsSpeedUp() {
        // 60FPS @ 1.0x on 120Hz ProMotion stays at 60Hz preferred (power efficient).
        let base60 = IosMpvProfile.resolveFramePacingPlan(
            sourceFps: 60.0,
            playbackRate: 1.0,
            displayMaxRefreshHz: 120.0
        )
        XCTAssertEqual(base60.preferredDisplayHz, 60.0, accuracy: 0.1)
        XCTAssertFalse(base60.shouldThrottleExcessRenders)

        // 60FPS @ 1.5x (90fps) and 2.0x (120fps) on 120Hz ProMotion ramp to 120Hz without render-skipping.
        for rate in [1.25, 1.5, 2.0] {
            let plan = IosMpvProfile.resolveFramePacingPlan(
                sourceFps: 60.0,
                playbackRate: rate,
                displayMaxRefreshHz: 120.0
            )
            XCTAssertEqual(plan.minimumDisplayHz, 80.0, accuracy: 0.1)
            XCTAssertEqual(plan.maximumDisplayHz, 120.0, accuracy: 0.1)
            XCTAssertEqual(plan.preferredDisplayHz, 120.0, accuracy: 0.1)
            XCTAssertFalse(plan.shouldThrottleExcessRenders)
        }

        // 60FPS @ 3.0x (180fps) exceeds even 120Hz ProMotion and enables excess-render throttling.
        let fastProMotion = IosMpvProfile.resolveFramePacingPlan(
            sourceFps: 60.0,
            playbackRate: 3.0,
            displayMaxRefreshHz: 120.0
        )
        XCTAssertEqual(fastProMotion.preferredDisplayHz, 120.0, accuracy: 0.1)
        XCTAssertTrue(fastProMotion.shouldThrottleExcessRenders)

        // On 60Hz displays, 60FPS @ 1.25x-3.0x caps at 60Hz and enables uniform vsync throttling.
        let fast60Hz = IosMpvProfile.resolveFramePacingPlan(
            sourceFps: 60.0,
            playbackRate: 1.5,
            displayMaxRefreshHz: 60.0
        )
        XCTAssertEqual(fast60Hz.maximumDisplayHz, 60.0, accuracy: 0.1)
        XCTAssertEqual(fast60Hz.preferredDisplayHz, 60.0, accuracy: 0.1)
        XCTAssertTrue(fast60Hz.shouldThrottleExcessRenders)

        // 24FPS @ 1.0x on 120Hz ProMotion never throttles.
        let cinema24 = IosMpvProfile.resolveFramePacingPlan(
            sourceFps: 23.976,
            playbackRate: 1.0,
            displayMaxRefreshHz: 120.0
        )
        XCTAssertEqual(cinema24.preferredDisplayHz, 60.0, accuracy: 0.1)
        XCTAssertFalse(cinema24.shouldThrottleExcessRenders)
    }

    func testShouldSkipIntermediateRenderFrameProducesUniformVsyncCadence() {
        // Adversarial vo_libmpv simulation matching MMMpvNativeBridge.mm:
        // - video-timing-offset = 0.025 (frames arrive up to 25ms early)
        // - Skipped frames use BLOCK_FOR_TARGET_TIME = 0 (wall clock advances only 0.1ms!)
        // - Rendered frames use BLOCK_FOR_TARGET_TIME = 1 (render 1ms then wait until exact PTS)
        func simulateRealisticVoLibmpv(
            displayHz: Double,
            effectiveFps: Double,
            phase: Double,
            useVsyncTimestamp: Bool = true,
            durationSeconds: Double = 2.0
        ) -> (fps: Double, maxGap: Int, maxConsecutiveSkips: Int) {
            let vsyncInterval = 1.0 / displayHz
            let frameInterval = 1.0 / effectiveFps
            let totalFrames = Int((effectiveFps * durationSeconds).rounded())
            var wallTime = 10.0
            var lastRendered = 0.0
            var consecutiveSkipped = 0
            var maxConsecutiveSkips = 0
            var renderedCount = 0
            var previousRenderedIndex: Int?
            var maxGap = 1

            for index in 1...totalFrames {
                let pts = 10.0 + Double(index) * frameInterval
                let arrive = max(wallTime, pts - 0.025)
                let nextVsync: Double
                if useVsyncTimestamp {
                    let bucket = floor((arrive - (10.0 + phase * vsyncInterval)) / vsyncInterval) + 1.0
                    nextVsync = 10.0 + (bucket + phase) * vsyncInterval
                } else {
                    nextVsync = 0.0
                }
                let skip = IosMpvProfile.shouldSkipIntermediateRenderFrame(
                    nowSeconds: arrive,
                    lastRenderedSeconds: lastRendered,
                    nextVsyncTargetSeconds: nextVsync,
                    displayRefreshHz: displayHz,
                    effectiveVideoFps: effectiveFps,
                    consecutiveSkippedCount: consecutiveSkipped
                )
                if skip {
                    consecutiveSkipped += 1
                    maxConsecutiveSkips = max(maxConsecutiveSkips, consecutiveSkipped)
                    wallTime = arrive + 0.0001
                } else {
                    wallTime = max(arrive + 0.001, pts)
                    renderedCount += 1
                    if let prev = previousRenderedIndex {
                        maxGap = max(maxGap, index - prev)
                    }
                    previousRenderedIndex = index
                    lastRendered = wallTime
                    consecutiveSkipped = 0
                }
            }
            return (Double(renderedCount) / durationSeconds, maxGap, maxConsecutiveSkips)
        }

        // Sweep across 5 vsync phase offsets on BOTH 60Hz and 120Hz ProMotion displays.
        for phase in [0.0, 0.2, 0.4, 0.6, 0.8] {
            let r75 = simulateRealisticVoLibmpv(displayHz: 60.0, effectiveFps: 75.0, phase: phase)
            XCTAssertEqual(r75.fps, 60.0, accuracy: 1.5)
            XCTAssertLessThanOrEqual(r75.maxGap, 2)
            XCTAssertLessThanOrEqual(r75.maxConsecutiveSkips, 1)

            let r90 = simulateRealisticVoLibmpv(displayHz: 60.0, effectiveFps: 90.0, phase: phase)
            XCTAssertEqual(r90.fps, 60.0, accuracy: 1.5)
            XCTAssertLessThanOrEqual(r90.maxGap, 2)
            XCTAssertLessThanOrEqual(r90.maxConsecutiveSkips, 1)

            // Critical regression: 120fps on 60Hz MUST NOT burst-skip 4 frames under BLOCK=0!
            let r120 = simulateRealisticVoLibmpv(displayHz: 60.0, effectiveFps: 120.0, phase: phase)
            XCTAssertEqual(r120.fps, 60.0, accuracy: 1.5)
            XCTAssertLessThanOrEqual(r120.maxGap, 2)
            XCTAssertLessThanOrEqual(r120.maxConsecutiveSkips, 1)

            let r180 = simulateRealisticVoLibmpv(displayHz: 60.0, effectiveFps: 180.0, phase: phase)
            XCTAssertEqual(r180.fps, 60.0, accuracy: 1.5)
            XCTAssertLessThanOrEqual(r180.maxGap, 3)
            XCTAssertLessThanOrEqual(r180.maxConsecutiveSkips, 2)

            // 120Hz ProMotion: 120fps renders every single frame; 180fps converges cleanly to 120fps.
            let pro120 = simulateRealisticVoLibmpv(displayHz: 120.0, effectiveFps: 120.0, phase: phase)
            XCTAssertEqual(pro120.fps, 120.0, accuracy: 0.5)
            XCTAssertEqual(pro120.maxGap, 1)
            XCTAssertEqual(pro120.maxConsecutiveSkips, 0)

            let pro180 = simulateRealisticVoLibmpv(displayHz: 120.0, effectiveFps: 180.0, phase: phase)
            XCTAssertEqual(pro180.fps, 120.0, accuracy: 1.5)
            XCTAssertLessThanOrEqual(pro180.maxGap, 2)
            XCTAssertLessThanOrEqual(pro180.maxConsecutiveSkips, 1)
        }

        // Fallback mode (nextVsyncTargetSeconds == 0) must also never burst-skip under BLOCK=0.
        let fallback120 = simulateRealisticVoLibmpv(displayHz: 60.0, effectiveFps: 120.0, phase: 0.0, useVsyncTimestamp: false)
        XCTAssertEqual(fallback120.fps, 60.0, accuracy: 1.5)
        XCTAssertLessThanOrEqual(fallback120.maxConsecutiveSkips, 1)

        let fallback180 = simulateRealisticVoLibmpv(displayHz: 60.0, effectiveFps: 180.0, phase: 0.0, useVsyncTimestamp: false)
        XCTAssertEqual(fallback180.fps, 60.0, accuracy: 1.5)
        XCTAssertLessThanOrEqual(fallback180.maxConsecutiveSkips, 2)
    }

    func testFramePacingAndSkipDecisionsHandleAdversarialInputs() {
        // Non-finite, zero, and negative inputs sanitize safely without NaN/crash.
        let badPlan = IosMpvProfile.resolveFramePacingPlan(
            sourceFps: .nan,
            playbackRate: .infinity,
            displayMaxRefreshHz: -10.0
        )
        XCTAssertEqual(badPlan.sourceFps, 30.0, accuracy: 0.01)
        XCTAssertEqual(badPlan.playbackRate, 1.0, accuracy: 0.01)
        XCTAssertEqual(badPlan.effectiveDisplayCapHz, 60.0, accuracy: 0.01)
        XCTAssertFalse(badPlan.shouldThrottleExcessRenders)

        // First frame (lastRenderedSeconds == 0), NaN inputs, and starvation cap >= 4 never skip.
        XCTAssertFalse(
            IosMpvProfile.shouldSkipIntermediateRenderFrame(
                nowSeconds: 10.0,
                lastRenderedSeconds: 0.0,
                nextVsyncTargetSeconds: 10.016,
                displayRefreshHz: 60.0,
                effectiveVideoFps: 180.0,
                consecutiveSkippedCount: 0
            )
        )
        XCTAssertFalse(
            IosMpvProfile.shouldSkipIntermediateRenderFrame(
                nowSeconds: .nan,
                lastRenderedSeconds: 10.0,
                nextVsyncTargetSeconds: 10.016,
                displayRefreshHz: 60.0,
                effectiveVideoFps: 180.0,
                consecutiveSkippedCount: 0
            )
        )
        XCTAssertFalse(
            IosMpvProfile.shouldSkipIntermediateRenderFrame(
                nowSeconds: 10.005,
                lastRenderedSeconds: 10.000,
                nextVsyncTargetSeconds: 10.0166,
                displayRefreshHz: 60.0,
                effectiveVideoFps: 180.0,
                consecutiveSkippedCount: 4
            )
        )
        // Stale far-future nextVsyncTargetSeconds falls back cleanly instead of infinite skipping.
        XCTAssertFalse(
            IosMpvProfile.shouldSkipIntermediateRenderFrame(
                nowSeconds: 10.005,
                lastRenderedSeconds: 10.000,
                nextVsyncTargetSeconds: 999.0,
                displayRefreshHz: 60.0,
                effectiveVideoFps: 90.0,
                consecutiveSkippedCount: 0
            )
        )
    }
}



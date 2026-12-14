// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Unit Tests for iPad Adaptation, Line Selection Preservation,
// TV-Style Clock Preference Defaults & Verified IPA Download Progress

import CryptoKit
import Foundation
import XCTest
@testable import MarcoIOSCore

private final class UpdateTestLockedBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: T

    init(_ initial: T) {
        self.storage = initial
    }

    var value: T {
        get {
            lock.lock()
            defer { lock.unlock() }
            return storage
        }
        set {
            lock.lock()
            storage = newValue
            lock.unlock()
        }
    }

    @discardableResult
    func mutate<R>(_ block: (inout T) -> R) -> R {
        lock.lock()
        defer { lock.unlock() }
        return block(&storage)
    }
}

private struct UpdateMockSegmentResponse: Sendable {
    let statusCode: Int
    let headers: [String: String]
    let body: Data
    let failImmediately: Error?
    let failAfterBody: Error?

    init(
        statusCode: Int = 200,
        headers: [String: String] = [:],
        body: Data = Data(),
        failImmediately: Error? = nil,
        failAfterBody: Error? = nil
    ) {
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
        self.failImmediately = failImmediately
        self.failAfterBody = failAfterBody
    }
}

private final class UpdateResumeMockURLProtocol: URLProtocol, @unchecked Sendable {
    private static let handlerBox = UpdateTestLockedBox<(@Sendable (URLRequest) -> UpdateMockSegmentResponse)?>(nil)
    private let stoppedBox = UpdateTestLockedBox<Bool>(false)

    static func setHandler(_ handler: (@Sendable (URLRequest) -> UpdateMockSegmentResponse)?) {
        handlerBox.value = handler
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let spec = Self.handlerBox.value?(request) ?? UpdateMockSegmentResponse(statusCode: 404)
        if let immediate = spec.failImmediately {
            client?.urlProtocol(self, didFailWithError: immediate)
            return
        }
        let http = HTTPURLResponse(
            url: url,
            statusCode: spec.statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: spec.headers
        )!
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)

        if let afterErr = spec.failAfterBody {
            // Deliver body chunk and subsequent stream drop asynchronously so URLSessionDataDelegate
            // processes `didReceive(response:)` + `completionHandler(.allow)` and flushes `didReceive(data:)`
            // to disk before CFNetwork aborts the stream with the simulated error.
            let body = spec.body
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.03) { [weak self] in
                guard let self = self, !self.stoppedBox.value else { return }
                if !body.isEmpty {
                    self.client?.urlProtocol(self, didLoad: body)
                }
                DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.05) { [weak self] in
                    guard let self = self, !self.stoppedBox.value else { return }
                    self.client?.urlProtocol(self, didFailWithError: afterErr)
                }
            }
        } else {
            if !spec.body.isEmpty {
                client?.urlProtocol(self, didLoad: spec.body)
            }
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {
        stoppedBox.value = true
    }
}

final class PadAdaptationLineSelectionAndUpdateTests: XCTestCase {
    override func tearDown() {
        UpdateResumeMockURLProtocol.setHandler(nil)
        super.tearDown()
    }
    // MARK: - 1. PlaybackLineSelectionResolver (Zero Snap-Back Across Devices)

    func testExplicitUserLineSelectionOverridesWatchHistoryPreferredLineAndUnloggedTier() {
        let lines = [
            CmsLine(id: "line_direct", name: "直链高速", episodes: [CmsEpisode(name: "第1集", url: "https://stream.marco.invalid/1.m3u8")]),
            CmsLine(id: "line_quark", name: "夸克原画", episodes: [CmsEpisode(name: "第1集", url: "mmquark://share?shareUrl=https://pan.quark.cn.invalid/s/abc123")]),
            CmsLine(id: "line_115", name: "115网盘", episodes: [CmsEpisode(name: "第1集", url: "mm115://share?shareUrl=https://115cdn.com.invalid/s/xyz999")]),
        ]

        // User explicitly tapped unlogged 115网盘 (index 2) while watch history points to 直链高速 and preferredLine is 夸克原画.
        let snapshot = SelectedLineSnapshot.capture(from: lines, index: 2)
        let resolved = PlaybackLineSelectionResolver.resolveLineIndex(
            in: lines,
            currentIndex: 2,
            userExplicitlySelected: true,
            explicitSnapshot: snapshot,
            preferredInitialSnapshot: nil,
            historyLineId: "line_direct",
            historyLineName: "直链高速",
            preferredLineKeyword: "夸克原画",
            loggedInDrives: ["quark"]
        )
        XCTAssertEqual(resolved, 2, "Explicitly tapped line must NEVER snap back to watch history, preferredLine, or logged-in line 0")
        XCTAssertFalse(
            PlaybackLineSelectionResolver.shouldAutoFailoverOnPlaybackError(userExplicitlySelectedLine: true),
            "Explicitly selected line must NOT trigger automatic silent failover back to line 0 on error"
        )
        XCTAssertTrue(
            PlaybackLineSelectionResolver.shouldAutoFailoverOnPlaybackError(userExplicitlySelectedLine: false),
            "Automatic initial launch may still fail over cleanly if default line fails"
        )
    }

    func testStage1ToStage2ExpansionAndResortingPreservesUserSelectedLine() {
        // Stage 1 placeholder lines before share expansion
        let stage1Lines = [
            CmsLine(id: "quark_raw", name: "夸克", episodes: [CmsEpisode(name: "展开中", url: "https://pan.quark.cn.invalid/s/aaa111")]),
            CmsLine(id: "115_raw", name: "115网盘", episodes: [CmsEpisode(name: "展开中", url: "https://115cdn.com.invalid/s/bbb222")]),
        ]
        let userTapSnap = SelectedLineSnapshot.capture(from: stage1Lines, index: 1)

        // Stage 2 expands IDs to `<rawId>|<canonicalUrl>`, appends numeric suffixes, and re-sorts logged-in drives to front.
        let stage2SortedLines = [
            CmsLine(id: "quark_raw|https://pan.quark.cn.invalid/s/aaa111", name: "夸克 1", episodes: [CmsEpisode(name: "第1集", url: "mmquark://file/1")]),
            CmsLine(id: "quark_raw|https://pan.quark.cn.invalid/s/ccc333", name: "夸克 2", episodes: [CmsEpisode(name: "第1集", url: "mmquark://file/2")]),
            CmsLine(id: "115_raw|https://115cdn.com.invalid/s/bbb222", name: "115网盘 1", episodes: [CmsEpisode(name: "第1集", url: "mm115://file/3")]),
        ]

        let resolved = PlaybackLineSelectionResolver.resolveLineIndex(
            in: stage2SortedLines,
            currentIndex: 1,
            userExplicitlySelected: true,
            explicitSnapshot: userTapSnap,
            preferredInitialSnapshot: userTapSnap,
            historyLineId: nil,
            historyLineName: nil,
            preferredLineKeyword: nil,
            loggedInDrives: ["quark"]
        )
        XCTAssertEqual(resolved, 2, "Stage 2 expanded/renamed line (`115_raw|...`, `115网盘 1`) must remain selected instead of snapping back to index 0")
    }

    func testNormalizedBaseLineNameStripsExpansionSuffixes() {
        XCTAssertEqual(PlaybackLineSelectionResolver.normalizedBaseLineName("夸克 1"), "夸克")
        XCTAssertEqual(PlaybackLineSelectionResolver.normalizedBaseLineName("115网盘#2"), "115网盘")
        XCTAssertEqual(PlaybackLineSelectionResolver.normalizedBaseLineName("百度网盘（3）"), "百度网盘")
        XCTAssertEqual(PlaybackLineSelectionResolver.normalizedBaseLineName("直链高清"), "直链高清")
    }

    // MARK: - 2. iPad Portrait Single-Row Top Bar Alignment Math

    func testPadHeaderAlignedTopOffsetCentersLogoDockAndRightPillsExactly() {
        let clearance = 24.0
        let dockTop = DuoPostureLayoutMath.padTopCapsuleMinY(statusBarClearance: clearance) // 32.0
        let dockHeight = 46.0
        let dockCenterY = dockTop + dockHeight * 0.5 // 55.0

        let compactLogoTop = DuoPostureLayoutMath.padHeaderAlignedTopOffset(
            dockTop: dockTop,
            dockHeight: dockHeight,
            itemHeight: 36.0
        )
        let standardLogoTop = DuoPostureLayoutMath.padHeaderAlignedTopOffset(
            dockTop: dockTop,
            dockHeight: dockHeight,
            itemHeight: 40.0
        )
        let pillsTop = DuoPostureLayoutMath.padHeaderAlignedTopOffset(
            dockTop: dockTop,
            dockHeight: dockHeight,
            itemHeight: 34.0
        )

        XCTAssertEqual(compactLogoTop + 18.0, dockCenterY, accuracy: 0.5)
        XCTAssertEqual(standardLogoTop + 20.0, dockCenterY, accuracy: 0.5)
        XCTAssertEqual(pillsTop + 17.0, dockCenterY, accuracy: 0.5)
    }

    // MARK: - 3. iPad Curated Sections Full-Row Adaptive Sizing

    func testPadCuratedThreeCardSectionsFillFullSingleRowInPortraitAndLandscape() {
        for usableW in [772.0, 1124.0] {
            let studio = DuoPostureLayoutMath.padEditorialOrStudioMetrics(usableWidth: usableW, itemCount: 3)
            XCTAssertEqual(studio.columns, 3, "3-card studio gallery must fill 1 single row at width \(usableW)")
            XCTAssertFalse(studio.isHorizontalScroll)
            let studioSpan = Double(studio.columns) * studio.cardWidth + Double(studio.columns - 1) * studio.interItemSpacing
            XCTAssertLessThanOrEqual(usableW - studioSpan, Double(studio.columns), "3 cards must fill ~100% of usable row width")

            let mosaic = DuoPostureLayoutMath.padMosaicMetrics(usableWidth: usableW, itemCount: 3)
            XCTAssertEqual(mosaic.columns, 3, "3-card poster mosaic must fill 1 single row at width \(usableW)")
            let mosaicSpan = Double(mosaic.columns) * mosaic.cardWidth + Double(mosaic.columns - 1) * mosaic.interItemSpacing
            XCTAssertLessThanOrEqual(usableW - mosaicSpan, Double(mosaic.columns))
        }

        // 4-card Editorial Picks: 4-col single row in Landscape, 2x2 grid in Portrait
        let edLand = DuoPostureLayoutMath.padEditorialOrStudioMetrics(usableWidth: 1124.0, itemCount: 4)
        XCTAssertEqual(edLand.columns, 4)
        let edPort = DuoPostureLayoutMath.padEditorialOrStudioMetrics(usableWidth: 772.0, itemCount: 4)
        XCTAssertEqual(edPort.columns, 2)

        // 6-card Mood Capsules: 6-col single row in Landscape, 3x2 grid in Portrait
        let moodLand = DuoPostureLayoutMath.padMoodCapsuleMetrics(usableWidth: 1124.0, itemCount: 6)
        XCTAssertEqual(moodLand.columns, 6)
        let moodPort = DuoPostureLayoutMath.padMoodCapsuleMetrics(usableWidth: 772.0, itemCount: 6)
        XCTAssertEqual(moodPort.columns, 3)

        // Hot Stream: horizontal single row (TOP 1, 2, 3...)
        let hotLand = DuoPostureLayoutMath.padHotStreamMetrics(usableWidth: 1124.0, isLandscape: true)
        XCTAssertTrue(hotLand.isHorizontalScroll)
        XCTAssertGreaterThanOrEqual(hotLand.columns, 5)
    }

    // MARK: - 4. iPad Detail Tailored Landscape & Portrait Metrics

    func testPadDetailHeroControlDeckAndEpisodeGridMetrics() {
        let landHero = DuoPostureLayoutMath.padDetailHeroHeight(containerWidth: 1180.0, containerHeight: 820.0, isLandscape: true)
        XCTAssertGreaterThanOrEqual(landHero, 370.0)
        XCTAssertLessThanOrEqual(landHero, 450.0)

        let portHero = DuoPostureLayoutMath.padDetailHeroHeight(containerWidth: 820.0, containerHeight: 1180.0, isLandscape: false)
        XCTAssertGreaterThanOrEqual(portHero, 390.0)
        XCTAssertLessThanOrEqual(portHero, 490.0)

        XCTAssertTrue(DuoPostureLayoutMath.padDetailUsesHorizontalControlDeck(containerWidth: 820.0, isPad: true))
        XCTAssertTrue(DuoPostureLayoutMath.padDetailUsesHorizontalControlDeck(containerWidth: 1180.0, isPad: true))
        XCTAssertFalse(DuoPostureLayoutMath.padDetailUsesHorizontalControlDeck(containerWidth: 430.0, isPad: false))

        // Multi-episode series: 4 cols Landscape, 3 cols Portrait, exact 16:9 still height
        let landEps = DuoPostureLayoutMath.padDetailEpisodeMetrics(usableWidth: 1124.0, isLandscape: true, episodeCount: 16)
        XCTAssertEqual(landEps.columns, 4)
        XCTAssertFalse(landEps.isSingleMovieCard)
        XCTAssertEqual(landEps.stillHeight, (landEps.cardWidth * 9.0 / 16.0).rounded(), accuracy: 0.5)

        let portEps = DuoPostureLayoutMath.padDetailEpisodeMetrics(usableWidth: 772.0, isLandscape: false, episodeCount: 16)
        XCTAssertEqual(portEps.columns, 3)
        XCTAssertFalse(portEps.isSingleMovieCard)

        // Single-episode movie: sleek horizontal cinema card
        let singleMovie = DuoPostureLayoutMath.padDetailEpisodeMetrics(usableWidth: 1124.0, isLandscape: true, episodeCount: 1)
        XCTAssertTrue(singleMovie.isSingleMovieCard)
        XCTAssertEqual(singleMovie.columns, 1)
        XCTAssertEqual(singleMovie.cardHeight, 128.0, accuracy: 0.5)
        XCTAssertLessThanOrEqual(singleMovie.cardWidth, 680.0)
    }

    // MARK: - 5. AppUpdateService Download Progress & TV-Style Clock Preference Default

    func testUpdateDownloadProgressAndTrollStoreLocalFileUrl() throws {
        let pMid = UpdateDownloadProgress(bytesWritten: 25_000_000, totalBytesExpected: 50_000_000)
        XCTAssertEqual(pMid.fractionCompleted ?? -1.0, 0.5, accuracy: 1e-6)
        let pUnknown = UpdateDownloadProgress(bytesWritten: 1024, totalBytesExpected: -1)
        XCTAssertNil(pUnknown.fractionCompleted)

        let localIpa = URL(fileURLWithPath: "/tmp/MarcoMovie-0.8.13-ios-unsigned.ipa")
        let trollLocal = try AppUpdateService.trollStoreInstallUrl(for: localIpa)
        XCTAssertTrue(trollLocal.absoluteString.hasPrefix("apple-magnifier://install?url="))
        XCTAssertTrue(AppUpdateService.officialDownloadPageUrl.hasPrefix("https://marcotv.wlj9919.top/movie"))
    }

    func testPlayerAlwaysShowClockDefaultsToTrueAndPreservesExplicitFalse() throws {
        let fresh = PlaybackPreferences()
        XCTAssertTrue(fresh.playerAlwaysShowClock, "TV-style playback time & current clock overlay should default to enabled")

        let decodedEmpty = try JSONDecoder().decode(PlaybackPreferences.self, from: Data("{}".utf8))
        XCTAssertTrue(decodedEmpty.playerAlwaysShowClock)

        var disabled = PlaybackPreferences()
        disabled.playerAlwaysShowClock = false
        let encoded = try JSONEncoder().encode(disabled)
        let decodedDisabled = try JSONDecoder().decode(PlaybackPreferences.self, from: encoded)
        XCTAssertFalse(decodedDisabled.playerAlwaysShowClock, "Explicit user opt-out must round-trip cleanly")
    }

    // MARK: - 6. Concise Release Notes Summary & Resumable IPA Timeout Recovery

    func testSummarizeReleaseNotesCondensesVerboseMarkdownAndDropsBoilerplate() {
        let verboseMarkdown = """
        # Marco Movie iOS / iPadOS 0.8.12（构建号 119）

        发布日期：2026-12-14。

        ## 主要优化与修复

        - **播放拉起 HUD 零掉帧优化**：
          - 消除底栏玻璃容器（`bottomBarSurface`）内部 12+ 个工具栏按钮的嵌套玻璃叠层。
          - libmpv 渲染管线升级三缓冲 IOSurface 环（`kMpvRingSlots = 3`）。
        - **开启中文字幕卡顿根治**：
          - 默认设置 `sub-font-provider="none"` 与 `sub-visibility="no"`。
        - **二级分类支持（#279）**：
          - 增强 `CmsParser` 对 JSON `type_pid` 与 XML `<ty>` 的解析。
        - **iOS 手机端返回手势修复（#70）**：
          - 统一 `MarcoInteractivePopCoordinator` 并在 `didShow` 持续维护。

        ## 下载

        - iOS 15.0 及以上选择 `MarcoMovie-0.8.12-ios-iphone-ipad-unsigned.ipa`。

        ## 验证范围

        构建提交为 [d8edd796](https://github.com/Pilipala9919/MarcoMovie/commit/d8edd796)。

        ## 安装包 SHA-256

        | 文件 | SHA-256 |
        |---|---|
        | `MarcoMovie-0.8.12-ios-unsigned.ipa` | `335c8e1488ae74db370dd885b7fe8f31b469fc22705f78d65c921c59625f528e` |

        > 发布目标主线提交：[`d41644fe`](https://github.com/Pilipala9919/MarcoMovie/commit/d41644fe)
        """

        let summary = AppUpdateService.summarizeReleaseNotes(verboseMarkdown, maxItems: 4, maxLineLength: 44)
        let lines = summary.components(separatedBy: .newlines)
        XCTAssertEqual(lines.count, 4, "Verbose release notes should condense to 4 crisp headline bullets: \(summary)")
        XCTAssertTrue(summary.contains("播放拉起 HUD 零掉帧优化"))
        XCTAssertTrue(summary.contains("开启中文字幕卡顿根治"))
        XCTAssertTrue(summary.contains("二级分类支持（#279）"))
        XCTAssertTrue(summary.contains("iOS 手机端返回手势修复（#70）"))
        XCTAssertFalse(summary.contains("**"))
        XCTAssertFalse(summary.contains("`"))
        XCTAssertFalse(summary.contains("##"))
        XCTAssertFalse(summary.contains("SHA-256"))
        XCTAssertFalse(summary.contains("335c8e14"))
        XCTAssertFalse(summary.contains("https://"))
        XCTAssertFalse(summary.contains("bottomBarSurface"))
        XCTAssertFalse(summary.contains("kMpvRingSlots"))

        // Short plain-text notes pass through cleanly without superfluous bullets
        XCTAssertEqual(AppUpdateService.summarizeReleaseNotes("修复已知问题，提升播放稳定性。"), "修复已知问题，提升播放稳定性")
        XCTAssertEqual(AppUpdateService.summarizeReleaseNotes("   \n  "), "")
    }

    private func makeUpdateMockSession() -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [UpdateResumeMockURLProtocol.self]
        return URLSession(configuration: cfg)
    }

    private func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func testResumableIpaDownloadRecoversFromMidStreamTimeoutAndDrops() async throws {
        // 120 KiB deterministic payload
        let totalSize = 120 * 1024
        var bytes = [UInt8](repeating: 0, count: totalSize)
        for i in 0..<totalSize {
            bytes[i] = UInt8((i * 31 + 17) & 0xFF)
        }
        let fullPayload = Data(bytes)
        let expectedSha = sha256Hex(fullPayload)

        let rangesSeen = UpdateTestLockedBox<[String]>([])
        let attemptCount = UpdateTestLockedBox<Int>(0)

        UpdateResumeMockURLProtocol.setHandler { req in
            let idx = attemptCount.mutate { count -> Int in
                count += 1
                return count
            }
            let rangeHeader = req.value(forHTTPHeaderField: "Range") ?? "<none>"
            rangesSeen.mutate { $0.append(rangeHeader) }

            let chunk = 40 * 1024
            if idx == 1 {
                // Segment 1: deliver first 40 KiB, then simulate mid-stream timeout
                return UpdateMockSegmentResponse(
                    statusCode: 200,
                    headers: ["Content-Length": "\(totalSize)"],
                    body: fullPayload.subdata(in: 0..<chunk),
                    failAfterBody: URLError(.timedOut)
                )
            } else if idx == 2 {
                // Segment 2: simulate immediate connect timeout before headers arrive
                return UpdateMockSegmentResponse(failImmediately: URLError(.timedOut))
            } else if idx == 3 {
                // Segment 3: deliver next 40 KiB via 206 Partial Content, then drop connection
                return UpdateMockSegmentResponse(
                    statusCode: 206,
                    headers: [
                        "Content-Length": "\(chunk)",
                        "Content-Range": "bytes \(chunk)-\(chunk * 2 - 1)/\(totalSize)",
                    ],
                    body: fullPayload.subdata(in: chunk..<(chunk * 2)),
                    failAfterBody: URLError(.networkConnectionLost)
                )
            } else {
                // Segment 4: finish final 40 KiB via 206 Partial Content
                return UpdateMockSegmentResponse(
                    statusCode: 206,
                    headers: [
                        "Content-Length": "\(totalSize - chunk * 2)",
                        "Content-Range": "bytes \(chunk * 2)-\(totalSize - 1)/\(totalSize)",
                    ],
                    body: fullPayload.subdata(in: (chunk * 2)..<totalSize)
                )
            }
        }

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MarcoUpdateResume_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let release = AppUpdateRelease(
            version: "0.8.13",
            buildNumber: 120,
            releaseNotes: "- **断点续传修复**",
            downloadUrl: "https://github.com/Pilipala9919/MarcoMovie/releases/download/ios-v0.8.13/MarcoMovie-0.8.13-ios-unsigned.ipa",
            sha256: expectedSha
        )

        let progressEvents = UpdateTestLockedBox<[UpdateDownloadProgress]>([])
        let service = AppUpdateService(session: makeUpdateMockSession())
        let finalUrl = try await service.downloadVerifiedIpa(
            release: release,
            destinationDirectory: tmpDir,
            preferIos14: false,
            maxRetries: 4,
            requestTimeoutSeconds: 5,
            stallTimeoutSeconds: 5,
            retryBaseDelaySeconds: 0.01,
            onProgress: { prog in
                progressEvents.mutate { $0.append(prog) }
            }
        )

        XCTAssertEqual(try Data(contentsOf: finalUrl), fullPayload)
        XCTAssertEqual(rangesSeen.value, ["<none>", "bytes=40960-", "bytes=40960-", "bytes=81920-"])
        XCTAssertEqual(AppUpdateService.partialDownloadBytes(for: release, in: tmpDir, preferIos14: false), 0)
        XCTAssertTrue(progressEvents.value.contains(where: { $0.retryAttempt >= 1 }))
        XCTAssertTrue(progressEvents.value.contains(where: { $0.isVerifyingSha256 }))
    }

    func testResumableIpaDownloadPreservesPartialProgressAndSelfHealsCorruptPart() async throws {
        let totalSize = 64 * 1024
        var bytes = [UInt8](repeating: 0, count: totalSize)
        for i in 0..<totalSize {
            bytes[i] = UInt8((i * 13 + 7) & 0xFF)
        }
        let fullPayload = Data(bytes)
        let expectedSha = sha256Hex(fullPayload)

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MarcoUpdatePersist_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let release = AppUpdateRelease(
            version: "0.8.13",
            buildNumber: 120,
            releaseNotes: "修复超时",
            downloadUrl: "https://github.com/Pilipala9919/MarcoMovie/releases/download/ios-v0.8.13/MarcoMovie-0.8.13-ios-unsigned.ipa",
            sha256: expectedSha
        )
        let service = AppUpdateService(session: makeUpdateMockSession())

        // Part A: Exhaust retries after writing 32 KiB -> .part file must be preserved on disk
        let half = 32 * 1024
        let callIdx = UpdateTestLockedBox<Int>(0)
        UpdateResumeMockURLProtocol.setHandler { _ in
            let n = callIdx.mutate { c -> Int in c += 1; return c }
            if n == 1 {
                return UpdateMockSegmentResponse(
                    statusCode: 200,
                    headers: ["Content-Length": "\(totalSize)"],
                    body: fullPayload.subdata(in: 0..<half),
                    failAfterBody: URLError(.timedOut)
                )
            }
            return UpdateMockSegmentResponse(failImmediately: URLError(.timedOut))
        }

        do {
            _ = try await service.downloadVerifiedIpa(
                release: release,
                destinationDirectory: tmpDir,
                preferIos14: false,
                maxRetries: 1,
                requestTimeoutSeconds: 5,
                stallTimeoutSeconds: 5,
                retryBaseDelaySeconds: 0.01
            )
            XCTFail("Expected download to throw after exhausting retries")
        } catch {
            // Expected timeout failure; partial bytes MUST remain preserved for manual retry
        }
        XCTAssertEqual(AppUpdateService.partialDownloadBytes(for: release, in: tmpDir, preferIos14: false), Int64(half))

        // Now corrupt the preserved .part file (simulate bit-flip on disk); the next attempt will
        // resume via Range, fail SHA-256, automatically discard the corrupt .part, and re-download cleanly from 0!
        let partFile = tmpDir.appendingPathComponent(".MarcoMovie-0.8.13-ios-unsigned.ipa.\(expectedSha.prefix(12)).part")
        XCTAssertTrue(FileManager.default.fileExists(atPath: partFile.path))
        try Data(repeating: 0xEE, count: half).write(to: partFile, options: .atomic)

        let secondPassRanges = UpdateTestLockedBox<[String]>([])
        UpdateResumeMockURLProtocol.setHandler { req in
            let rangeHeader = req.value(forHTTPHeaderField: "Range") ?? "<none>"
            secondPassRanges.mutate { $0.append(rangeHeader) }
            if rangeHeader == "bytes=\(half)-" {
                return UpdateMockSegmentResponse(
                    statusCode: 206,
                    headers: [
                        "Content-Length": "\(totalSize - half)",
                        "Content-Range": "bytes \(half)-\(totalSize - 1)/\(totalSize)",
                    ],
                    body: fullPayload.subdata(in: half..<totalSize)
                )
            }
            return UpdateMockSegmentResponse(
                statusCode: 200,
                headers: ["Content-Length": "\(totalSize)"],
                body: fullPayload
            )
        }

        let healedUrl = try await service.downloadVerifiedIpa(
            release: release,
            destinationDirectory: tmpDir,
            preferIos14: false,
            maxRetries: 2,
            requestTimeoutSeconds: 5,
            stallTimeoutSeconds: 5,
            retryBaseDelaySeconds: 0.01
        )
        XCTAssertEqual(try Data(contentsOf: healedUrl), fullPayload)
        XCTAssertEqual(secondPassRanges.value, ["bytes=32768-", "<none>"])
    }
}

// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import CryptoKit
import Foundation
import XCTest
@testable import MarcoIOSCore

private final class V28LockedBox<T>: @unchecked Sendable {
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

    func withLock<R>(_ body: (inout T) -> R) -> R {
        lock.lock()
        defer { lock.unlock() }
        return body(&storage)
    }
}

private final class V28AiMockURLProtocol: URLProtocol {
    typealias Handler = @Sendable (URLRequest) throws -> (Int, Data)
    private static let lock = NSLock()
    private static var handler: Handler?

    static func setHandler(_ next: @escaping Handler) {
        lock.lock()
        handler = next
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        let active = Self.handler
        Self.lock.unlock()
        guard let active else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        let req = request
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let (code, body) = try active(req)
                let resp = HTTPURLResponse(
                    url: req.url ?? URL(string: "https://ai-sub.example/v1/chat/completions")!,
                    statusCode: code,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "application/json"]
                )!
                self.client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
                self.client?.urlProtocol(self, didLoad: body)
                self.client?.urlProtocolDidFinishLoading(self)
            } catch {
                self.client?.urlProtocol(self, didFailWithError: error)
            }
        }
    }

    override func stopLoading() {}
}

final class V28UniversalPipSpeedAndRealtimeAiTests: XCTestCase {

    private func makeMockAiSession() -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [V28AiMockURLProtocol.self]
        return URLSession(configuration: cfg)
    }

    private func makeUnlockedAiService(storageDir: URL) throws -> (IOSStorageManager, AiService) {
        let storage = IOSStorageManager(
            storageDirectory: storageDir,
            keychain: InMemoryKeychainStore()
        )
        storage.saveAiConfig(
            AiConfig(
                enabled: true,
                authMode: .apiKey,
                protocolType: .openaiCompatible,
                baseUrl: "https://ai-sub.example/v1",
                model: "marco-fast-v28",
                fastModel: "marco-fast-v28",
                subtitleTranslateEnabled: true,
                subtitleRefinementMode: .replaceMatched,
                subtitleDisplayStyle: .bilingualZhTop,
                autoOverwriteIncompleteSubtitles: true
            )
        )
        try storage.setAiSecret("sk-v28-unit-test-secret")
        let aiService = AiService(storage: storage, session: makeMockAiSession())
        let privKey = Curve25519.Signing.PrivateKey()
        let pubHex = privKey.publicKey.rawRepresentation.map { String(format: "%02x", $0) }.joined()
        aiService.labPasscodePublicKeyHex = pubHex
        let labToken = try AiLabPasscodeVerifier.signForTesting(
            payload: ["v": 1, "tag": "v28-unit", "plat": "ios"],
            privateKey: privKey
        )
        _ = try aiService.saveLabPasscode(labToken, publicKeyHex: pubHex)
        return (storage, aiService)
    }

    private static func readBodyString(_ request: URLRequest) -> String {
        let data: Data
        if let body = request.httpBody {
            data = body
        } else if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var acc = Data()
            var buf = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buf, maxLength: buf.count)
                if n <= 0 { break }
                acc.append(buf, count: n)
            }
            data = acc
        } else {
            data = Data()
        }
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: - 1. IosMpvProfile Bracketed stream-lavf-o, Async Decode Queues & Direct File Unwrap

    func testIosMpvProfileBracketedStreamLavfOptionsAsyncDecodeQueuesAndDirectUnwrap() {
        let vodOpts = IosMpvProfile.remoteVodStreamLavfOptions
        XCTAssertTrue(
            vodOpts.contains("reconnect_on_http_error=[429,500,502,503,504]"),
            "reconnect_on_http_error MUST wrap comma-separated HTTP codes in [...] so libmpv key-value parser preserves tcp_nodelay & rw_timeout: \(vodOpts)"
        )
        XCTAssertTrue(vodOpts.contains("tcp_nodelay=1"))
        XCTAssertTrue(vodOpts.contains("rw_timeout=4500000"))

        let fallbackOpts = IosMpvProfile.fallbackStreamLavfOptions
        XCTAssertFalse(
            fallbackOpts.contains("reconnect_on_http_error"),
            "Fallback stream-lavf-o must omit reconnect_on_http_error for older FFmpeg builds"
        )
        XCTAssertTrue(fallbackOpts.contains("tcp_nodelay=1"))

        XCTAssertEqual(IosMpvProfile.effectiveBridgeHwdec(for: "no"), "no")
        XCTAssertEqual(
            IosMpvProfile.effectiveBridgeHwdec(for: "videotoolbox"),
            "videotoolbox,videotoolbox-copy,auto-safe"
        )

        let hiProfile = DeviceHardwareProfile(
            physicalMemoryBytes: 8 * 1024 * 1024 * 1024,
            processorCount: 6,
            isLowPowerModeEnabled: false
        )
        let queueProps = IosMpvProfile.asyncDecodeQueueProperties(
            physicalMemoryBytes: hiProfile.physicalMemoryBytes,
            isLive: false,
            lowPowerThermalMode: false
        )
        XCTAssertEqual(queueProps["vd-queue-enable"], "yes")
        XCTAssertEqual(queueProps["ad-queue-enable"], "yes")

        // Direct MP4/MKV streams (non-netdisk, non-HLS, known container) can bypass loopback proxy for libmpv
        XCTAssertTrue(
            CmsClient.canUnwrapDirectFileForMpv(
                originalUrlString: "https://cdn.example/video/episode01.mp4",
                containerHint: "mp4",
                isNetdisk: false,
                isOffline: false,
                hasUnknownFormat: false
            )
        )
        XCTAssertFalse(
            CmsClient.canUnwrapDirectFileForMpv(
                originalUrlString: "https://cdn.example/video/episode01.mp4",
                containerHint: "mp4",
                isNetdisk: true,
                isOffline: false,
                hasUnknownFormat: false
            )
        )
        XCTAssertFalse(
            CmsClient.canUnwrapDirectFileForMpv(
                originalUrlString: "https://cdn.example/hls/index.m3u8",
                containerHint: "m3u8",
                isNetdisk: false,
                isOffline: false,
                hasUnknownFormat: false
            )
        )
    }

    // MARK: - 2. LocalHeaderProxyServer Parallel HLS k+1..k+3 Segment Lookahead Prefetch

    func testLocalHeaderProxyParallelHlsLookaheadPrefetch() async throws {
        let fetchedPaths = V28LockedBox<[String]>([])
        let proxy = LocalHeaderProxyServer { url, _, _ in
            fetchedPaths.withLock { $0.append(url.path) }
            if url.path.hasSuffix(".m3u8") {
                let m3u8 = """
                #EXTM3U
                #EXT-X-VERSION:3
                #EXT-X-TARGETDURATION:4
                #EXTINF:4.0,
                https://cdn.example/vod/seg0.ts
                #EXTINF:4.0,
                https://cdn.example/vod/seg1.ts
                #EXTINF:4.0,
                https://cdn.example/vod/seg2.ts
                #EXTINF:4.0,
                https://cdn.example/vod/seg3.ts
                #EXT-X-ENDLIST
                """
                return ProxyUpstreamResponse(
                    statusCode: 200,
                    headers: ["Content-Type": "application/vnd.apple.mpegurl"],
                    body: Data(m3u8.utf8)
                )
            }
            let payload = Data("SEGMENT_BYTES_\(url.lastPathComponent)".utf8)
            return ProxyUpstreamResponse(
                statusCode: 200,
                headers: ["Content-Type": "video/mp2t"],
                body: payload
            )
        }
        proxy.enableLookaheadPrefetchWithCustomFetcher = true
        defer { proxy.stop() }

        let (_, playlistProxyUrl) = try await proxy.registerStreamWithId(
            url: URL(string: "https://cdn.example/vod/master.m3u8")!,
            headers: ["Referer": "https://site.example/"],
            isLive: false
        )
        let (playlistData, playlistResp) = try await URLSession.shared.marcoData(from: playlistProxyUrl)
        XCTAssertEqual((playlistResp as? HTTPURLResponse)?.statusCode, 200)
        let rewritten = String(decoding: playlistData, as: UTF8.self)
        let segLines = rewritten
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.hasPrefix("http://127.0.0.1:") }
        XCTAssertEqual(segLines.count, 4, "Rewritten HLS playlist must expose 4 proxied segments")

        // Fetch segment 0 -> must automatically trigger parallel k+1..k+3 lookahead prefetch!
        let seg0Url = try XCTUnwrap(URL(string: segLines[0]))
        let (seg0Data, seg0Resp) = try await URLSession.shared.marcoData(from: seg0Url)
        XCTAssertEqual((seg0Resp as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertEqual(String(decoding: seg0Data, as: UTF8.self), "SEGMENT_BYTES_seg0.ts")

        // Wait briefly for detached parallel lookahead tasks to complete
        let deadline = Date().addingTimeInterval(2.5)
        while Date() < deadline {
            let paths = Set(fetchedPaths.value)
            if paths.contains("/vod/seg1.ts") && paths.contains("/vod/seg2.ts") && paths.contains("/vod/seg3.ts") {
                break
            }
            try await Task.sleep(nanoseconds: 40_000_000)
        }
        let allFetched = Set(fetchedPaths.value)
        XCTAssertTrue(allFetched.contains("/vod/seg1.ts"), "Lookahead must prefetch k+1 segment: \(allFetched)")
        XCTAssertTrue(allFetched.contains("/vod/seg2.ts"), "Lookahead must prefetch k+2 segment: \(allFetched)")
        XCTAssertTrue(allFetched.contains("/vod/seg3.ts"), "Lookahead must prefetch k+3 segment: \(allFetched)")
    }

    // MARK: - 3. Non-Cancelling Real-Time AI Subtitle Queue & Rolling Context

    func testRealtimeAiSubtitleTranslatorDoesNotCancelInFlightCuesOnRapidDialogueAdvance() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("marco_v28_live_ai_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let (_, aiService) = try makeUnlockedAiService(storageDir: tempDir)

        V28AiMockURLProtocol.setHandler { req in
            // Simulate 90ms LLM latency (> 25ms cue interval!) so older cancelling implementations would abort 100% of cues
            Thread.sleep(forTimeInterval: 0.09)
            let bodyStr = Self.readBodyString(req)
            if bodyStr.contains("\"items\"") || bodyStr.contains("待精译队列") {
                // Parse micro-batch indices
                var itemsOut: [[String: Any]] = []
                if let reqObj = (try? JSONSerialization.jsonObject(with: Data(bodyStr.utf8))) as? [String: Any],
                   let msgs = reqObj["messages"] as? [[String: Any]],
                   let userStr = msgs.last?["content"] as? String,
                   let start = userStr.firstIndex(of: "["),
                   let end = userStr.lastIndex(of: "]"),
                   let arr = (try? JSONSerialization.jsonObject(with: Data(String(userStr[start...end]).utf8))) as? [[String: Any]]
                {
                    for entry in arr {
                        let idx = (entry["i"] as? NSNumber)?.intValue ?? 0
                        let txt = (entry["t"] as? String) ?? ""
                        itemsOut.append(["i": idx, "t": "译：\(txt)"])
                    }
                }
                let inner = try JSONSerialization.data(withJSONObject: ["items": itemsOut])
                let resp = try JSONSerialization.data(withJSONObject: [
                    "choices": [["message": ["content": String(decoding: inner, as: UTF8.self)]]],
                    "usage": ["prompt_tokens": 20, "completion_tokens": 20],
                ])
                return (200, resp)
            } else {
                var cueLine = "未知"
                if let reqObj = (try? JSONSerialization.jsonObject(with: Data(bodyStr.utf8))) as? [String: Any],
                   let msgs = reqObj["messages"] as? [[String: Any]],
                   let userStr = msgs.last?["content"] as? String,
                   let r = userStr.range(of: "当前台词：\n")
                {
                    cueLine = String(userStr[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                }
                let resp = try JSONSerialization.data(withJSONObject: [
                    "choices": [["message": ["content": "译：\(cueLine)"]]],
                    "usage": ["prompt_tokens": 15, "completion_tokens": 12],
                ])
                return (200, resp)
            }
        }

        let translator = RealtimeAiSubtitleTranslator(aiService: aiService, maxConcurrentWorkers: 2, maxMicroBatchSize: 4)
        let delivered = V28LockedBox<[String: String]>([:])
        let cues = [
            ("Winter is coming.", Int64(1_000)),
            ("Hold the door!", Int64(2_200)),
            ("The North remembers.", Int64(3_400)),
            ("Valar Morghulis.", Int64(4_600)),
        ]

        for (text, ts) in cues {
            _ = translator.enqueueLiveCue(
                rawText: text,
                timestampMs: ts,
                workTitle: "权力的游戏",
                episodeName: "S01E01",
                mode: .replaceMatched,
                style: .bilingualZhTop,
                onDelivered: { delivery in
                    delivered.withLock { $0[delivery.normalizedKey] = delivery.translatedText }
                }
            )
            // Advance dialogue every 20ms while LLM takes 90ms — ZERO cues may be cancelled!
            try await Task.sleep(nanoseconds: 20_000_000)
        }

        let deadline = Date().addingTimeInterval(3.0)
        while Date() < deadline && delivered.value.count < cues.count {
            try await Task.sleep(nanoseconds: 30_000_000)
        }

        let finalMap = delivered.value
        XCTAssertEqual(finalMap.count, 4, "All 4 rapid live subtitle cues MUST finish without self-cancellation: \(finalMap)")
        XCTAssertEqual(finalMap["Winter is coming."], "译：Winter is coming.")
        XCTAssertEqual(finalMap["Valar Morghulis."], "译：Valar Morghulis.")
        XCTAssertEqual(translator.transcriptSnapshot().count, 4)

        // 0ms synchronous cache hit on replay
        let cached = translator.cachedLiveDelivery(
            for: "Hold the door!",
            timestampMs: 2_200,
            style: .bilingualZhTop
        )
        XCTAssertNotNil(cached)
        XCTAssertEqual(cached?.renderedText, "译：Hold the door!\nHold the door!")
    }

    // MARK: - 4. Sliding-Window CJK Polish, Dynamic Seek Re-Anchoring & Contextual Scene / Slang Skills

    func testRealtimeAiSubtitleTranslatorSlidingWindowReanchorsOnSeekAndExplainsSlang() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("marco_v28_doc_ai_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let (_, aiService) = try makeUnlockedAiService(storageDir: tempDir)
        let batchAnchors = V28LockedBox<[[Int]]>([])

        V28AiMockURLProtocol.setHandler { req in
            let bodyStr = Self.readBodyString(req)
            if let reqObj = (try? JSONSerialization.jsonObject(with: Data(bodyStr.utf8))) as? [String: Any],
               let msgs = reqObj["messages"] as? [[String: Any]],
               let userStr = msgs.last?["content"] as? String
            {
                if userStr.contains("字幕片段："),
                   let start = userStr.firstIndex(of: "["),
                   let end = userStr.lastIndex(of: "]"),
                   let arr = (try? JSONSerialization.jsonObject(with: Data(String(userStr[start...end]).utf8))) as? [[String: Any]]
                {
                    Thread.sleep(forTimeInterval: 0.05)
                    var indices: [Int] = []
                    var outItems: [[String: Any]] = []
                    for item in arr {
                        let idx = (item["i"] as? NSNumber)?.intValue ?? 0
                        let txt = (item["t"] as? String) ?? ""
                        indices.append(idx)
                        outItems.append(["i": idx, "t": "润色：\(txt)"])
                    }
                    batchAnchors.withLock { $0.append(indices) }
                    let inner = try JSONSerialization.data(withJSONObject: ["items": outItems])
                    let resp = try JSONSerialization.data(withJSONObject: [
                        "choices": [["message": ["content": String(decoding: inner, as: UTF8.self)]]],
                        "usage": ["prompt_tokens": 25, "completion_tokens": 25],
                    ])
                    return (200, resp)
                }
                if userStr.contains("目标台词：") {
                    let inner = try JSONSerialization.data(withJSONObject: [
                        "literal": "破冰问候",
                        "subtext": "角色试图缓解紧张对峙气氛",
                        "culturalNote": "美剧常见双关冷幽默",
                    ])
                    let resp = try JSONSerialization.data(withJSONObject: [
                        "choices": [["message": ["content": String(decoding: inner, as: UTF8.self)]]],
                        "usage": ["prompt_tokens": 18, "completion_tokens": 22],
                    ])
                    return (200, resp)
                }
                if userStr.contains("刚刚播放的实时对白：") {
                    let inner = try JSONSerialization.data(withJSONObject: [
                        "sceneSummary": "主角在审讯室试探对方底牌",
                        "subtext": "台词停顿暗示幕后另有隐情",
                        "emotionTone": "暗流涌动",
                    ])
                    let resp = try JSONSerialization.data(withJSONObject: [
                        "choices": [["message": ["content": String(decoding: inner, as: UTF8.self)]]],
                        "usage": ["prompt_tokens": 20, "completion_tokens": 24],
                    ])
                    return (200, resp)
                }
            }
            let fallback = try JSONSerialization.data(withJSONObject: [
                "choices": [["message": ["content": "这是一段无剧透的上下文解答。"]]],
                "usage": ["prompt_tokens": 10, "completion_tokens": 10],
            ])
            return (200, fallback)
        }

        // Build 24 ALL-CJK rough machine-translated cues (0s .. 120s, 5s each) — verify overwriteIncomplete + polishWhenAllCjk=true refines all 24!
        var srtLines: [String] = []
        for i in 0..<24 {
            let s = i * 5
            let e = s + 4
            let sm = s / 60, ss = s % 60
            let em = e / 60, es = e % 60
            srtLines.append("\(i + 1)")
            srtLines.append(String(format: "00:%02d:%02d,000 --> 00:%02d:%02d,000", sm, ss, em, es))
            srtLines.append("生硬机翻台词第\(i + 1)句")
            srtLines.append("")
        }
        let rawSrt = srtLines.joined(separator: "\n")

        let translator = RealtimeAiSubtitleTranslator(aiService: aiService)
        let finishedResult = V28LockedBox<AiSubtitleRefinementResult?>(nil)

        translator.startDocumentSlidingWindowTranslation(
            rawSubtitle: rawSrt,
            workTitle: "暗夜追凶",
            episodeName: "第 1 集",
            mode: .overwriteIncomplete,
            style: .bilingualZhTop,
            videoDurationMs: 120_000,
            initialPlayheadMs: 0,
            polishWhenAllCjk: true,
            urgentBatchSize: 4,
            lookaheadBatchSize: 4,
            onBatchProgress: { completed, _, _ in
                if completed == 4 {
                    // Simulate user seeking straight to 01:15 (75,000ms -> cue index 15) right after batch 1!
                    translator.updatePlayheadPosition(75_000)
                }
            },
            onCompleted: { res in
                finishedResult.value = res
            },
            onFailed: { err in
                XCTFail("Sliding window translation failed unexpectedly: \(err)")
            }
        )

        let deadline = Date().addingTimeInterval(4.0)
        while Date() < deadline && finishedResult.value == nil {
            try await Task.sleep(nanoseconds: 30_000_000)
        }

        let res = try XCTUnwrap(finishedResult.value)
        XCTAssertEqual(res.refinedCount, 24, "polishWhenAllCjk=true must refine all 24 CJK lines instead of returning 0")
        let recordedBatches = batchAnchors.value
        XCTAssertGreaterThanOrEqual(recordedBatches.count, 3)
        XCTAssertEqual(recordedBatches[0], [0, 1, 2, 3], "Batch 1 must start at initialPlayheadMs=0")
        XCTAssertTrue(
            recordedBatches.dropFirst().prefix(2).contains(where: { $0.contains(15) }),
            "Seeking to 75,000ms (cue 15) must dynamically re-anchor an upcoming urgent batch to cue 15: \(recordedBatches)"
        )

        let slang = try await translator.explainDialogueCue(
            cueText: "Break the ice.",
            translatedText: "打破僵局。",
            workTitle: "暗夜追凶",
            episodeName: "第 1 集",
            timestampMs: 75_000
        )
        XCTAssertEqual(slang.literalMeaningZh, "破冰问候")
        XCTAssertTrue(slang.culturalOrSlangNoteZh.contains("幽默"))

        let insight = try await translator.analyzeCurrentScene(
            workTitle: "暗夜追凶",
            episodeName: "第 1 集",
            episodeNumber: 1,
            timestampMs: 75_000
        )
        XCTAssertEqual(insight.timestampLabel, "01:15")
        XCTAssertTrue(insight.sceneSummaryZh.contains("审讯室"))
    }
}

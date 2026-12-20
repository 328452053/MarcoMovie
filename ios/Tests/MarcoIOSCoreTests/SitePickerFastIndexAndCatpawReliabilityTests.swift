// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation
import XCTest
@testable import MarcoIOSCore

// MARK: - Deterministic CatPaw Mock Transport & URLProtocol

private final class CatpawReliabilityLockedBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: T

    init(_ value: T) {
        self.storage = value
    }

    var value: T {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    @discardableResult
    func withLock<R>(_ body: (inout T) -> R) -> R {
        lock.lock()
        defer { lock.unlock() }
        return body(&storage)
    }
}

private struct CatpawReliabilityMockReply: Sendable {
    let statusCode: Int
    let body: Data
    let contentType: String

    static func json(_ obj: Any, statusCode: Int = 200) -> CatpawReliabilityMockReply {
        let data = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data("{}".utf8)
        return CatpawReliabilityMockReply(
            statusCode: statusCode,
            body: data,
            contentType: "application/json; charset=utf-8"
        )
    }
}

private final class CatpawReliabilityMockURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) -> CatpawReliabilityMockReply

    private static let lock = NSLock()
    private static var activeHandler: Handler?

    static func setHandler(_ handler: Handler?) {
        lock.lock()
        activeHandler = handler
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        let handler = Self.activeHandler
        Self.lock.unlock()

        guard let handler = handler, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        let reply = handler(request)
        let resp = HTTPURLResponse(
            url: url,
            statusCode: reply.statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": reply.contentType]
        )!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: reply.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class CatpawReliabilityMockTransport: CatpawNativeBridgeTransport, @unchecked Sendable {
    let port: Int
    let secret: String
    private let lock = NSLock()
    private var startedFlag = false

    init(port: Int = 19621, secret: String = String(repeating: "d", count: 64)) {
        self.port = port
        self.secret = secret
    }

    var isAvailable: Bool { true }

    func start(root: String, script: String, ready: String) throws {
        lock.lock()
        startedFlag = true
        lock.unlock()
        let payload: [String: Any] = ["port": port, "secret": secret, "seq": 1]
        let data = try JSONSerialization.data(withJSONObject: payload)
        try data.write(to: URL(fileURLWithPath: ready), options: .atomic)
    }

    func status() -> (started: Bool, exited: Bool) {
        lock.lock()
        defer { lock.unlock() }
        return (startedFlag, false)
    }
}

// MARK: - Adversarial Tests

final class SitePickerFastIndexAndCatpawReliabilityTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("MarcoSitePickerCatpawTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        CatpawReliabilityMockURLProtocol.setHandler(nil)
    }

    override func tearDownWithError() throws {
        CatpawReliabilityMockURLProtocol.setHandler(nil)
        if let root = tempRoot {
            try? FileManager.default.removeItem(at: root)
        }
        try super.tearDownWithError()
    }

    private func makeMockSession() -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [CatpawReliabilityMockURLProtocol.self]
        return URLSession(configuration: cfg)
    }

    // MARK: - 1. SitePickerRemovedIndex Parity & 2000-Site Scale Performance

    func testSitePickerRemovedIndexParityAnd2000SitePerformance() {
        var sites: [CmsSite] = []
        var owners: [SiteOwnershipRecord] = []
        sites.reserveCapacity(2000)
        owners.reserveCapacity(2000)

        for i in 0..<2000 {
            let subId = "sub_\(i % 10)"
            let rawKey = "site_\(i)"
            let canonical = CmsSite.canonicalScopedKey(rawKey: rawKey, subscriptionId: subId)
            let api = "https://api.marco.test/v\(i % 50)/spider"
            let site = CmsSite(
                key: canonical,
                rawKey: rawKey,
                originalKey: "orig_\(i)",
                originalApi: "https://origin.marco.test/s/\(i)",
                name: "片源 \(i) 蓝光4K",
                type: 3,
                api: api,
                group: "分组\(i % 12)",
                subscriptionId: subId
            )
            sites.append(site)
            owners.append(SiteOwnershipRecord(
                canonicalKey: canonical,
                rawKey: rawKey,
                subscriptionId: subId,
                subscriptionName: "订阅\(i % 10)",
                siteName: site.name,
                isEnabled: i % 3 != 0,
                isPrivate: false,
                isSupported: true
            ))
        }

        // Build 500 adversarial removed keys covering every identity encoding + malformed inputs
        var removedKeys: [String] = []
        removedKeys.reserveCapacity(520)
        for i in stride(from: 0, to: 1500, by: 3) {
            let subId = "sub_\(i % 10)"
            let rawKey = "site_\(i)"
            let canonical = CmsSite.canonicalScopedKey(rawKey: rawKey, subscriptionId: subId)
            switch (i / 3) % 6 {
            case 0:
                // JSON 3-tuple with escaped forward slashes (`\/`)
                removedKeys.append("[\"\(subId)\",\"orig_\(i)\",\"https:\\/\\/origin.marco.test\\/s\\/\(i)\"]")
            case 1:
                // Wildcard empty subId tuple matching any subscription
                removedKeys.append("[\"\",\"\(rawKey)\",\"https://origin.marco.test/s/\(i)\"]")
            case 2:
                // Wildcard empty api tuple
                removedKeys.append("[\"\(subId)\",\"\(rawKey)\",\"\"]")
            case 3:
                // Canonical scoped key
                removedKeys.append(canonical)
            case 4:
                // Legacy suffixed key (`rawKey_subId`)
                removedKeys.append("\(rawKey)_\(subId)")
            default:
                // Exact raw key
                removedKeys.append(rawKey)
            }
        }
        // Inject adversarial malformed / empty / wrong-arity entries
        removedKeys.append(contentsOf: [
            "",
            "   \n\t ",
            "[broken_json",
            "[]",
            "[\"only\",\"two\"]",
            "[\"one\",\"two\",\"three\",\"four\"]",
            "[1,2,3]",
            "{\"key\":\"not_an_array\"}",
        ])

        // Reference O(N*M) matcher for exact parity verification
        let removedSet = Set(removedKeys.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })
        let parsedTuples: [(subId: String, siteKey: String, api: String)] = removedSet.compactMap { raw in
            guard raw.hasPrefix("["),
                  let data = raw.data(using: .utf8),
                  let arr = (try? JSONSerialization.jsonObject(with: data)) as? [String],
                  arr.count == 3
            else { return nil }
            return (arr[0], arr[1], arr[2])
        }

        func naiveContainsSite(_ site: CmsSite) -> Bool {
            let ids = IOSStorageManager.sitePickerIdentities(for: site)
            if ids.contains(where: { removedSet.contains($0) }) { return true }
            let subId = site.subscriptionId
            let keys: Set<String> = Set([
                site.key, site.rawKey, site.sourceKey,
                subId.isEmpty ? "" : "\(site.rawKey)_\(subId)",
                subId.isEmpty ? "" : "\(site.sourceKey)_\(subId)",
            ].filter { !$0.isEmpty })
            return parsedTuples.contains { tuple in
                (tuple.subId.isEmpty || tuple.subId == subId)
                    && keys.contains(tuple.siteKey)
                    && (tuple.api.isEmpty || tuple.api == site.sourceApi || tuple.api == site.api)
            }
        }

        func naiveContainsOwner(_ owner: SiteOwnershipRecord) -> Bool {
            let scoped = owner.subscriptionId.isEmpty ? "" : CmsSite.canonicalScopedKey(rawKey: owner.rawKey, subscriptionId: owner.subscriptionId)
            let suffixed = owner.subscriptionId.isEmpty ? "" : "\(owner.rawKey)_\(owner.subscriptionId)"
            if removedSet.contains(owner.canonicalKey) || removedSet.contains(owner.rawKey)
                || (!scoped.isEmpty && removedSet.contains(scoped))
                || (!suffixed.isEmpty && removedSet.contains(suffixed))
            {
                return true
            }
            let ownerKeys = Set([owner.canonicalKey, owner.rawKey, suffixed].filter { !$0.isEmpty })
            return parsedTuples.contains { tuple in
                (tuple.subId.isEmpty || tuple.subId == owner.subscriptionId) && ownerKeys.contains(tuple.siteKey)
            }
        }

        let start = CFAbsoluteTimeGetCurrent()
        let index = SitePickerRemovedIndex(removedKeys: removedKeys)
        var siteMatchCount = 0
        var ownerMatchCount = 0
        for site in sites {
            if index.contains(site: site) { siteMatchCount += 1 }
        }
        for owner in owners {
            if index.contains(owner: owner) { ownerMatchCount += 1 }
        }
        let elapsed = CFAbsoluteTimeGetCurrent() - start

        XCTAssertLessThan(
            elapsed,
            0.25,
            "Building SitePickerRemovedIndex + 4000 lookups must finish well under 250ms (took \(elapsed)s)"
        )
        XCTAssertEqual(siteMatchCount, 500, "Expected exactly 500 removed sites out of 2000")
        XCTAssertGreaterThan(ownerMatchCount, 400, "Expected removed owners to match removed keys")

        // Full 100% parity verification across all 2000 sites & 2000 owners
        for site in sites {
            XCTAssertEqual(
                index.contains(site: site),
                naiveContainsSite(site),
                "SitePickerRemovedIndex.contains(site:) diverged for site \(site.key)"
            )
        }
        for owner in owners {
            XCTAssertEqual(
                index.contains(owner: owner),
                naiveContainsOwner(owner),
                "SitePickerRemovedIndex.contains(owner:) diverged for owner \(owner.canonicalKey)"
            )
        }

        // Unmatched site & owner must return false
        let untouched = sites[1999]
        XCTAssertFalse(index.contains(site: untouched))
        XCTAssertFalse(index.contains(owner: owners[1999]))
    }

    // MARK: - 2. SitePickerHiddenIndex Parity & 2000-Owner Scale Performance

    func testSitePickerHiddenIndexParityAnd2000OwnerPerformance() {
        var owners: [SiteOwnershipRecord] = []
        owners.reserveCapacity(2000)
        for i in 0..<2000 {
            let subId = "sub_\(i % 8)"
            let rawKey = "hidden_site_\(i)"
            let canonical = CmsSite.canonicalScopedKey(rawKey: rawKey, subscriptionId: subId)
            owners.append(SiteOwnershipRecord(
                canonicalKey: canonical,
                rawKey: rawKey,
                subscriptionId: subId,
                subscriptionName: "订阅\(i % 8)",
                siteName: "隐藏源 \(i)",
                isEnabled: false,
                isPrivate: false,
                isSupported: true
            ))
        }

        var overrides: [String: SiteOverride] = [:]
        overrides.reserveCapacity(510)
        for i in stride(from: 0, to: 1500, by: 3) {
            let subId = "sub_\(i % 8)"
            let rawKey = "hidden_site_\(i)"
            let canonical = CmsSite.canonicalScopedKey(rawKey: rawKey, subscriptionId: subId)
            let ov = SiteOverride(hidden: true)
            switch i % 5 {
            case 0:
                overrides["[\"\(subId)\",\"\(rawKey)\",\"https:\\/\\/cdn.test\\/api\"]"] = ov
            case 1:
                overrides["[\"\",\"\(rawKey)\",\"https://cdn.test/api\"]"] = ov
            case 2:
                overrides[canonical] = ov
            case 3:
                overrides["\(rawKey)_\(subId)"] = ov
            default:
                overrides[rawKey] = ov
            }
        }
        overrides["[malformed"] = SiteOverride(hidden: true)
        overrides["[\"short\"]"] = SiteOverride(hidden: true)

        func naiveMatchingHiddenKeys(for owner: SiteOwnershipRecord) -> Set<String> {
            let scoped = CmsSite.canonicalScopedKey(rawKey: owner.rawKey, subscriptionId: owner.subscriptionId)
            let suffixed = "\(owner.rawKey)_\(owner.subscriptionId)"
            var result = Set<String>()
            for rawKey in overrides.keys {
                let clean = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
                if clean == owner.canonicalKey || clean == owner.rawKey || clean == scoped || clean == suffixed {
                    result.insert(rawKey)
                    continue
                }
                if clean.hasPrefix("["),
                   let data = clean.data(using: .utf8),
                   let arr = (try? JSONSerialization.jsonObject(with: data)) as? [String],
                   arr.count == 3,
                   (arr[0].isEmpty || arr[0] == owner.subscriptionId),
                   (arr[1] == owner.canonicalKey || arr[1] == owner.rawKey || arr[1] == suffixed)
                {
                    result.insert(rawKey)
                }
            }
            return result
        }

        let start = CFAbsoluteTimeGetCurrent()
        let hiddenIndex = SitePickerHiddenIndex(hiddenOverrides: overrides)
        var totalHits = 0
        for owner in owners {
            totalHits += hiddenIndex.matchingHiddenKeys(for: owner).count
        }
        let elapsed = CFAbsoluteTimeGetCurrent() - start

        XCTAssertLessThan(
            elapsed,
            0.25,
            "SitePickerHiddenIndex build + 2000 lookups must finish well under 250ms (took \(elapsed)s)"
        )
        XCTAssertEqual(totalHits, 500)

        for owner in owners {
            XCTAssertEqual(
                Set(hiddenIndex.matchingHiddenKeys(for: owner)),
                naiveMatchingHiddenKeys(for: owner),
                "SitePickerHiddenIndex diverged for owner \(owner.canonicalKey)"
            )
        }
    }

    // MARK: - 3. Multi-Token CJK & Latin Search Matcher + Config Version Monotonicity

    func testSitePickerSearchMatcherAndConfigVersionMonotonicity() throws {
        XCTAssertEqual(SitePickerSearchMatcher.normalizedTokens(for: "   \n\t  "), [])
        XCTAssertEqual(
            SitePickerSearchMatcher.normalizedTokens(for: "  豆瓣   4K  Quark  "),
            ["豆瓣", "4k", "quark"]
        )

        let haystack = SitePickerSearchMatcher.buildHaystack([
            "玩偶哥哥 4K",
            "wogg_quark_site",
            "网盘分组",
            "https://wogg.marco.test/vod",
        ])
        XCTAssertTrue(SitePickerSearchMatcher.matches(haystackLower: haystack, tokens: []))
        XCTAssertTrue(SitePickerSearchMatcher.matches(haystackLower: haystack, tokens: ["玩偶", "4k", "网盘"]))
        XCTAssertTrue(SitePickerSearchMatcher.matches(haystackLower: haystack, tokens: ["WOGG".lowercased(), "marco"]))
        XCTAssertFalse(SitePickerSearchMatcher.matches(haystackLower: haystack, tokens: ["玩偶", "不存在"]))
        // Unit separator `\u{1F}` prevents accidental cross-field token concatenation
        XCTAssertFalse(SitePickerSearchMatcher.matches(haystackLower: haystack, tokens: ["4kwogg"]))

        let storageDir = tempRoot.appendingPathComponent("storage", isDirectory: true)
        try FileManager.default.createDirectory(at: storageDir, withIntermediateDirectories: true)
        let storage = IOSStorageManager(storageDirectory: storageDir, keychain: InMemoryKeychainStore())
        let v0 = storage.currentConfigVersion
        storage.saveSiteOverrides(["site_a": SiteOverride(hidden: true)])
        let v1 = storage.currentConfigVersion
        XCTAssertGreaterThan(v1, v0, "Mutating site overrides must monotonically increment currentConfigVersion")
        storage.savePickerRemovedSites(["site_a"])
        let v2 = storage.currentConfigVersion
        XCTAssertGreaterThan(v2, v1, "Mutating removed sites must monotonically increment currentConfigVersion")
    }

    // MARK: - 4. CatPaw 9280 Reliability: Timeouts, 503 Reason Formatting & Single Retry on bundle_timeout

    func testCatpawTimeoutsErrorFormattingAnd503BundleTimeoutSingleRetry() async throws {
        XCTAssertGreaterThanOrEqual(
            CmsClient.catpawInstallTimeoutSeconds,
            60.0,
            "CmsClient.catpawInstallTimeoutSeconds must allow >= 60s for remote-bootstrapping CatPaw bundles"
        )
        XCTAssertGreaterThanOrEqual(
            ChecksumSource.companionConfigProbeTimeoutSeconds,
            5.0,
            "ChecksumSource.companionConfigProbeTimeoutSeconds must allow >= 5s on slow mobile links"
        )

        // Verify allowlisted 503 reason formatting (never strips HTTP status code, always actionable)
        let timeoutMsg = CatpawSourceHost.formatHttpStatusError(
            statusCode: 503,
            responseBody: Data(#"{"error":"source_runtime_unavailable","reason":"bundle_timeout"}"#.utf8)
        )
        XCTAssertTrue(timeoutMsg.contains("CatPaw 接口返回 HTTP 503"))
        XCTAssertTrue(timeoutMsg.contains("启动超时"))

        let startFailedMsg = CatpawSourceHost.formatHttpStatusError(
            statusCode: 503,
            responseBody: Data(#"{"error":"source_runtime_unavailable","reason":"bundle_start_failed"}"#.utf8)
        )
        XCTAssertTrue(startFailedMsg.contains("CatPaw 接口返回 HTTP 503"))
        XCTAssertTrue(startFailedMsg.contains("初始化失败"))

        let exitedMsg = CatpawSourceHost.formatHttpStatusError(
            statusCode: 503,
            responseBody: Data(#"{"error":"source_runtime_unavailable","reason":"bundle_exited"}"#.utf8)
        )
        XCTAssertTrue(exitedMsg.contains("意外退出"))

        let queueMsg = CatpawSourceHost.formatHttpStatusError(
            statusCode: 503,
            responseBody: Data(#"{"error":"source_runtime_unavailable","reason":"runtime_queue_timeout"}"#.utf8)
        )
        XCTAssertTrue(queueMsg.contains("并发已满"))

        let limitMsg = CatpawSourceHost.formatHttpStatusError(
            statusCode: 503,
            responseBody: Data(#"{"error":"source_runtime_unavailable","reason":"runtime_limit"}"#.utf8)
        )
        XCTAssertTrue(limitMsg.contains("并发已满"))

        XCTAssertEqual(
            CatpawSourceHost.formatHttpStatusError(statusCode: 503, responseBody: Data("not-json".utf8)),
            "CatPaw 接口返回 HTTP 503"
        )
        XCTAssertEqual(
            CatpawSourceHost.formatHttpStatusError(statusCode: 503, responseBody: Data()),
            "CatPaw 接口返回 HTTP 503"
        )

        // Minimal CatPaw bundle matching `CatpawSourceHost.isBundle`
        let sampleBundle = """
        'use strict';
        // catpaw-shell remote bootstrap fixture
        async function start() {
            const s = global.catServerFactory((req, res) => { res.end('ok'); });
            s.listen(3000, '127.0.0.1');
        }
        module.exports = { start };
        """
        XCTAssertTrue(CatpawSourceHost.isBundle(sampleBundle))

        // Case A: Attempt 1 returns HTTP 503 bundle_timeout -> installBundle retries ONCE and succeeds on Attempt 2
        let t4AttemptsA = CatpawReliabilityLockedBox<Int>(0)
        CatpawReliabilityMockURLProtocol.setHandler { req in
            let path = req.url?.path ?? ""
            if path.hasSuffix("/health") {
                return .json(["ok": true], statusCode: 200)
            }
            if path.hasSuffix("/t4") {
                let n = t4AttemptsA.withLock { c -> Int in
                    c += 1
                    return c
                }
                if n == 1 {
                    return .json(
                        ["error": "source_runtime_unavailable", "reason": "bundle_timeout"],
                        statusCode: 503
                    )
                }
                return .json([
                    "sites": [
                        [
                            "key": "k9280_demo",
                            "name": "9280 影视测试",
                            "type": 4,
                            "api": "/api/spider/k9280_demo/0",
                        ]
                    ]
                ], statusCode: 200)
            }
            return .json(["error": "not_found"], statusCode: 404)
        }

        let hostRootA = tempRoot.appendingPathComponent("catpaw_retry_ok", isDirectory: true)
        let hostA = CatpawSourceHost(
            transport: CatpawReliabilityMockTransport(port: 19621),
            rootDirectory: hostRootA,
            session: makeMockSession()
        )
        let normalizedT4 = try await hostA.installBundle(
            code: sampleBundle,
            sourceUrl: nil,
            companionConfigCode: nil,
            storage: nil,
            installTimeoutSeconds: 65.0
        )
        XCTAssertEqual(t4AttemptsA.value, 2, "installBundle must retry /t4 exactly once after HTTP 503 bundle_timeout")
        let t4Json = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data(normalizedT4.utf8)) as? [String: Any],
            "Expected valid JSON object from installBundle"
        )
        let t4Sites = try XCTUnwrap(t4Json["sites"] as? [[String: Any]])
        XCTAssertEqual(t4Sites.count, 1)
        XCTAssertEqual(t4Sites.first?["key"] as? String, "paw_k9280_demo")
        let normalizedApi = (t4Sites.first?["api"] as? String) ?? ""
        XCTAssertTrue(
            normalizedApi.hasPrefix("catpaw://") && normalizedApi.hasSuffix("/api/spider/k9280_demo/0"),
            "Expected durable catpaw:// API URL, got '\(normalizedApi)'"
        )

        // Case B: Non-timeout HTTP 503 (bundle_start_failed) must fail fast without blind retry
        let t4AttemptsB = CatpawReliabilityLockedBox<Int>(0)
        CatpawReliabilityMockURLProtocol.setHandler { req in
            let path = req.url?.path ?? ""
            if path.hasSuffix("/health") {
                return .json(["ok": true], statusCode: 200)
            }
            if path.hasSuffix("/t4") {
                t4AttemptsB.withLock { $0 += 1 }
                return .json(
                    ["error": "source_runtime_unavailable", "reason": "bundle_start_failed"],
                    statusCode: 503
                )
            }
            return .json(["error": "not_found"], statusCode: 404)
        }

        let hostRootB = tempRoot.appendingPathComponent("catpaw_fail_fast", isDirectory: true)
        let hostB = CatpawSourceHost(
            transport: CatpawReliabilityMockTransport(port: 19622),
            rootDirectory: hostRootB,
            session: makeMockSession()
        )
        do {
            _ = try await hostB.installBundle(
                code: sampleBundle,
                sourceUrl: nil,
                companionConfigCode: nil,
                storage: nil,
                installTimeoutSeconds: 65.0
            )
            XCTFail("Expected installBundle to fail on bundle_start_failed")
        } catch let err as MarcoError {
            guard case .scriptExecutionFailed(let msg) = err else {
                return XCTFail("Unexpected MarcoError case: \(err)")
            }
            XCTAssertTrue(msg.contains("HTTP 503"))
            XCTAssertTrue(msg.contains("初始化失败"))
        }
        XCTAssertEqual(
            t4AttemptsB.value,
            1,
            "installBundle must NOT blindly retry non-timeout bundle_start_failed HTTP 503"
        )
    }
}

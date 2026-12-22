// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import CryptoKit
import Foundation
import XCTest
@testable import MarcoIOSCore

private final class V28MockURLProtocol: URLProtocol {
    typealias Handler = @Sendable (URLRequest) throws -> (Data, HTTPURLResponse)

    private static let lock = NSLock()
    private static var handler: Handler?

    static func setHandler(_ next: Handler?) {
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
        do {
            let (data, response) = try active(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private final class V28LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count: Int = 0

    func increment() {
        lock.lock()
        count += 1
        lock.unlock()
    }

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

final class NetdiskDanmuApiActorProfileAndAiFixesTests: XCTestCase {
    private func makeMockSession() -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [V28MockURLProtocol.self]
        return URLSession(configuration: cfg)
    }

    private func makeTempDir(prefix: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func makeUnlockedAi(tempDir: URL, session: URLSession? = nil) throws -> (IOSStorageManager, AiService) {
        let storage = IOSStorageManager(storageDirectory: tempDir, keychain: InMemoryKeychainStore())
        var cfg = AiConfig()
        cfg.enabled = true
        cfg.protocolType = .openaiCompatible
        cfg.baseUrl = "https://ai.marco.test/v1"
        cfg.model = "marco-pro"
        cfg.fastModel = "marco-fast"
        storage.saveAiConfig(cfg)
        try storage.setAiSecret("sk-v28-unit-test")

        let ai = AiService(storage: storage, session: session ?? makeMockSession())
        let privKey = Curve25519.Signing.PrivateKey()
        let pubHex = privKey.publicKey.rawRepresentation.map { String(format: "%02x", $0) }.joined()
        ai.labPasscodePublicKeyHex = pubHex
        let token = try AiLabPasscodeVerifier.signForTesting(
            payload: ["v": 1, "tag": "v28-unit", "plat": "ios"],
            privateKey: privKey
        )
        _ = try ai.saveLabPasscode(token, publicKeyHex: pubHex)
        return (storage, ai)
    }

    override func tearDown() {
        V28MockURLProtocol.setHandler(nil)
        super.tearDown()
    }

    // MARK: - 1. `huangxd-/danmu_api` Origin Normalization, Keychain Scrubbing & Protocol Tests

    func testDanmuApiOriginResolutionKeychainScrubbingFongmiAndSegmentComment() async throws {
        // 1. Path TOKEN & accidental endpoint suffix normalization
        var ds = DanmuSettings()
        ds.danmuApiEnabled = true
        ds.danmuApiBaseUrl = "https://danmu.marco.test/api/v2/"
        ds.danmuApiToken = "my_custom_token"
        XCTAssertEqual(
            DanmuService.resolvedDanmuApiOrigin(from: ds),
            "https://danmu.marco.test/my_custom_token"
        )

        // Pre-embedded token in base URL must not double-append
        var embedded = DanmuSettings()
        embedded.danmuApiEnabled = true
        embedded.danmuApiBaseUrl = "http://127.0.0.1:9321/my_custom_token/danmaku"
        embedded.danmuApiToken = "my_custom_token"
        XCTAssertEqual(
            DanmuService.resolvedDanmuApiOrigin(from: embedded),
            "http://127.0.0.1:9321/my_custom_token"
        )

        // Disabled gateway returns nil and falls back solely to serverUrls
        embedded.danmuApiEnabled = false
        embedded.serverUrls = "https://dandan-backup.marco.test"
        XCTAssertNil(DanmuService.resolvedDanmuApiOrigin(from: embedded))
        XCTAssertEqual(
            DanmuService.effectiveConfiguredOrigins(from: embedded),
            ["https://dandan-backup.marco.test"]
        )

        // Enabled gateway prioritizes danmu_api first
        ds.serverUrls = "https://dandan-backup.marco.test"
        XCTAssertEqual(
            DanmuService.effectiveConfiguredOrigins(from: ds),
            ["https://danmu.marco.test/my_custom_token", "https://dandan-backup.marco.test"]
        )

        // Official VOD page URL detection vs raw HLS/MP4 stream rejection
        XCTAssertTrue(DanmuService.isOfficialPlatformPageUrl("https://v.qq.com/x/cover/mzc00200abc/x001.html"))
        XCTAssertFalse(DanmuService.isOfficialPlatformPageUrl("https://cdn.marco.test/stream/index.m3u8"))

        // 2. Keychain storage & plaintext JSON scrubbing + resetAllData wipe
        let tempDir = try makeTempDir(prefix: "marco_danmu_api_kc")
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let keychain = InMemoryKeychainStore()
        let storage = IOSStorageManager(storageDirectory: tempDir, keychain: keychain)
        storage.savePublicDanmuSettings(ds)
        storage.flushPendingDiskWrites()

        let jsonOnDisk = try String(
            contentsOf: tempDir.appendingPathComponent("danmu_settings.json"),
            encoding: .utf8
        )
        XCTAssertFalse(
            jsonOnDisk.contains("my_custom_token"),
            "danmuApiToken must be stored in Keychain and scrubbed from plaintext danmu_settings.json"
        )

        let reloadedStorage = IOSStorageManager(storageDirectory: tempDir, keychain: keychain)
        XCTAssertEqual(reloadedStorage.publicDanmuSettings().danmuApiToken, "my_custom_token")
        XCTAssertEqual(reloadedStorage.publicDanmuSettings().danmuApiBaseUrl, "https://danmu.marco.test/api/v2/")

        _ = try reloadedStorage.importOuterSettingsIntoPrivacySpace(scope: .allSettingsOnly)
        reloadedStorage.flushPendingDiskWrites()
        XCTAssertEqual(reloadedStorage.privateDanmuSettings().danmuApiToken, "my_custom_token")
        let privJsonOnDisk = try String(
            contentsOf: tempDir.appendingPathComponent("private_danmu_settings.json"),
            encoding: .utf8
        )
        XCTAssertFalse(
            privJsonOnDisk.contains("my_custom_token"),
            "private_danmu_settings.json must scrub danmuApiToken and store it in private Keychain"
        )

        try reloadedStorage.resetAllData()
        XCTAssertEqual(reloadedStorage.publicDanmuSettings().danmuApiToken, "")
        XCTAssertEqual(reloadedStorage.privateDanmuSettings().danmuApiToken, "")

        // 3. FongMi multi-platform payload parsing + `segmentList` POST `/api/v2/segmentcomment` + `/api/config` probe
        let fongmiRaw = Data("""
        [
          {"name": "庆余年第二季 - 第05集 【腾讯】", "url": "/my_custom_token/api/v2/comment/1001?format=xml"},
          {"name": "庆余年第二季 - 第05集 【爱奇艺】", "url": "https://danmu.marco.test/my_custom_token/api/v2/comment/2002"}
        ]
        """.utf8)
        let fongmiParsed = DanmuService.parseFongmiCandidatesPayload(
            fongmiRaw,
            baseOrigin: "https://danmu.marco.test"
        )
        XCTAssertEqual(fongmiParsed.count, 2)
        XCTAssertEqual(fongmiParsed[0].platformTag, "腾讯")
        XCTAssertEqual(
            fongmiParsed[0].commentUrl,
            "https://danmu.marco.test/my_custom_token/api/v2/comment/1001?format=xml"
        )
        XCTAssertEqual(fongmiParsed[1].platformTag, "爱奇艺")

        V28MockURLProtocol.setHandler { req in
            let url = req.url!
            let path = url.path
            if path.hasSuffix("/api/config") {
                if path.contains("bad_tok") {
                    return (Data("{}".utf8), HTTPURLResponse(url: url, statusCode: 401, httpVersion: nil, headerFields: nil)!)
                }
                let body = #"{"message":"ok","version":"1.12.2","deployPlatform":"cloudflare","hasPermission":true}"#
                return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            if path.hasSuffix("/api/v2/comment/9988") {
                let segManifest = #"{"segmentList":[{"platform":"qq","bid":"seg1"},{"platform":"qq","bid":"seg2"}]}"#
                return (Data(segManifest.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            if path.hasSuffix("/api/v2/segmentcomment") && req.httpMethod == "POST" {
                let segComments = #"{"comments":[{"p":"10.5,1,16777215,qq","m":"分段弹幕拉取成功"}]}"#
                return (Data(segComments.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            return (Data("{}".utf8), HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)!)
        }

        let service = DanmuService(session: makeMockSession())
        let okReport = await service.probeDanmuApiConnectivity(settings: ds)
        XCTAssertTrue(okReport.isReachable)
        XCTAssertTrue(okReport.isAuthenticated)
        XCTAssertEqual(okReport.deployPlatform, "cloudflare")

        var badTokenSettings = ds
        badTokenSettings.danmuApiToken = "bad_tok"
        let authFailReport = await service.probeDanmuApiConnectivity(settings: badTokenSettings)
        XCTAssertTrue(authFailReport.isReachable)
        XCTAssertFalse(authFailReport.isAuthenticated)

        let segComments = try await service.fetchComments(
            origin: "https://danmu.marco.test/my_custom_token",
            episodeId: "9988",
            settings: ds
        )
        XCTAssertEqual(segComments.count, 2)
        XCTAssertEqual(segComments.first?.text, "分段弹幕拉取成功")
    }

    // MARK: - 2. Actor Profile HD Upgrade, Viewport Aspect Selection, Rotation, Sorting & Privacy Fuse

    func testActorProfileAdaptiveHeroRotationSortingAndPrivacyFuse() async throws {
        // 1. HD URL upgrade & silhouette rejection
        XCTAssertEqual(
            ActorProfileService.upgradeToHdPhotoUrl("https://image.tmdb.org/t/p/w185/abc.jpg", forHero: true),
            "https://image.tmdb.org/t/p/original/abc.jpg"
        )
        XCTAssertEqual(
            ActorProfileService.upgradeToHdPhotoUrl("http://img3.doubanio.com/view/photo/s/public/p12345.webp", forHero: true),
            "https://img3.doubanio.com/view/photo/l/public/p12345.jpg"
        )
        XCTAssertEqual(
            ActorProfileService.upgradeToHdPhotoUrl("http://img3.doubanio.com/view/personage/m/public/db1b7ba236.jpg", forHero: true),
            "https://img3.doubanio.com/view/personage/raw/public/db1b7ba236.jpg"
        )
        XCTAssertEqual(
            ActorProfileService.upgradeToHdPhotoUrl("https://img3.doubanio.com/f/movie/celebrity-default-medium.png"),
            ""
        )

        // 1b. Mainland Chinese Actor Name Pinyin (Chinese order `Surname Givenname`, NEVER English inverted `Given Surname`)
        XCTAssertEqual(
            ActorProfileService.formatActorSubtitleName(
                actorName: "杨昆",
                rawForeignName: "Kun Yang",
                birthplace: "中国,云南,昆明"
            ),
            "Yang Kun"
        )
        XCTAssertEqual(
            ActorProfileService.formatActorSubtitleName(
                actorName: "张云龙",
                rawForeignName: "Yunlong Zhang",
                birthplace: "中国,辽宁,大连"
            ),
            "Zhang Yunlong"
        )
        XCTAssertEqual(
            ActorProfileService.formatActorSubtitleName(
                actorName: "欧阳娜娜",
                rawForeignName: "Nana Ouyang",
                birthplace: "中国江西"
            ),
            "Ouyang Nana"
        )
        XCTAssertEqual(
            ActorProfileService.formatActorSubtitleName(
                actorName: "单依纯",
                rawForeignName: "",
                birthplace: "中国浙江东阳"
            ),
            "Shan Yichun"
        )
        // Non-Mainland international actor keeps clean non-pinyin aliases with Douban `(本名)` / `(昵称)` stripped
        XCTAssertEqual(
            ActorProfileService.formatActorSubtitleName(
                actorName: "柳真",
                rawForeignName: "김유진(本名) / Eugene (昵称) / Kim Yoo-jin (本名) / Gim Yu-jin",
                birthplace: "韩国,首尔"
            ),
            "김유진 · Eugene"
        )

        // 1c. Strict Chinese-only filmography character roles (NEVER Pinyin, English, Hangul, or Kana)
        XCTAssertEqual(ActorProfileService.sanitizeChineseWorkRole("演员 (饰 汪可)"), "饰 汪可")
        XCTAssertEqual(ActorProfileService.sanitizeChineseWorkRole("演员（饰 李大婶）"), "饰 李大婶")
        XCTAssertEqual(ActorProfileService.sanitizeChineseWorkRole("演员 - 自己"), "本人")
        XCTAssertEqual(ActorProfileService.sanitizeChineseWorkRole("Self - Guest"), "本人")
        XCTAssertEqual(ActorProfileService.sanitizeChineseWorkRole("Wang Xudong"), "主演")
        XCTAssertEqual(ActorProfileService.sanitizeChineseWorkRole("饰 Gong Ziyu"), "主演")
        XCTAssertEqual(ActorProfileService.sanitizeChineseWorkRole("오윤희"), "主演")
        XCTAssertEqual(ActorProfileService.sanitizeChineseWorkRole("野原しんのすけ"), "主演")
        XCTAssertEqual(ActorProfileService.sanitizeChineseWorkRole("孙悟空 / Monkey King"), "饰 孙悟空")
        XCTAssertEqual(ActorProfileService.sanitizeChineseWorkRole("程蝶衣 (Cheng Dieyi)"), "饰 程蝶衣")
        XCTAssertEqual(ActorProfileService.sanitizeChineseWorkRole("叶问 (voice)"), "配音 叶问")

        // 1d. Douban Rexxar `entry["work"]` parsing + Extended personal metrics (`身高`/`体重`/`三围`/`血型`/`星座`/`MBTI`/`毕业院校`)
        let doubanWorksRaw = Data("""
        {
          "works": [
            {
              "roles": ["演员 (饰 汪可)"],
              "work": {
                "id": "35154209",
                "title": "在一起",
                "year": "2020",
                "subtype": "tv",
                "rating": {"value": 8.4, "count": 111958},
                "pic": {"large": "https://img2.doubanio.com/view/photo/m_ratio_poster/public/p2606155671.jpg"}
              }
            }
          ]
        }
        """.utf8)
        let parsedDouban = ActorProfileService.parseDoubanCelebrityBundlePayloads(
            infoData: nil,
            worksDataPages: [doubanWorksRaw]
        )
        XCTAssertEqual(parsedDouban.works.count, 1)
        XCTAssertEqual(parsedDouban.works.first?.title, "在一起")
        XCTAssertEqual(parsedDouban.works.first?.subtitleRole, "饰 汪可")

        // Baike `<sup>` citation stripping & extended attributes (`身高`, `体重`, `三围`, `血型`, `星座`, `IMBT`/`MBTI`, `毕业院校`)
        XCTAssertEqual(
            ActorProfileService.cleanBaikeHtmlText("183.5 cm<sup>90</sup><a name=\"ref_90\"></a>"),
            "183.5 cm"
        )
        var attrBundle = ActorProfileService.PartialActorBundle()
        ActorProfileService.ingestMetadataKeyValue(key: "身高", value: "183.5 cm", into: &attrBundle)
        ActorProfileService.ingestMetadataKeyValue(key: "体重", value: "73 kg", into: &attrBundle)
        ActorProfileService.ingestMetadataKeyValue(key: "三围", value: "86-60-88 cm", into: &attrBundle)
        ActorProfileService.ingestMetadataKeyValue(key: "血型", value: "B", into: &attrBundle)
        ActorProfileService.ingestMetadataKeyValue(key: "星座", value: "双鱼座", into: &attrBundle)
        ActorProfileService.ingestMetadataKeyValue(key: "IMBT", value: "enfp-t", into: &attrBundle)
        ActorProfileService.ingestMetadataKeyValue(key: "毕业院校", value: "北京电影学院", into: &attrBundle)
        XCTAssertEqual(attrBundle.height, "183.5 cm")
        XCTAssertEqual(attrBundle.weight, "73 kg")
        XCTAssertEqual(attrBundle.measurements, "86-60-88 cm")
        XCTAssertEqual(attrBundle.bloodType, "B型")
        XCTAssertEqual(attrBundle.constellation, "双鱼座")
        XCTAssertEqual(attrBundle.mbti, "ENFP-T")
        XCTAssertEqual(attrBundle.almaMater, "北京电影学院")
        XCTAssertEqual(ActorProfileService.inferConstellation(fromBirthday: "1988年3月2日"), "双鱼座")

        // TMDB homonym rejection (`"柳真"` search must NEVER accept `"柳海真"`)
        let tmdbCandidates: [[String: Any]] = [
            ["id": 9991, "name": "柳海真", "original_name": "柳海真"],
            ["id": 2223, "name": "柳真", "original_name": "유진"],
        ]
        XCTAssertEqual(
            ActorProfileService.selectMatchingTmdbPersonId(from: tmdbCandidates, targetActorName: "柳真"),
            "2223"
        )

        // 2. Viewport aspect-ratio matching + low-res filtering + full non-repeating deck rotation
        let photos: [ActorHeroPhoto] = [
            ActorHeroPhoto(url: "https://image.tmdb.org/t/p/original/tiny_thumb.jpg", width: 180, height: 240, source: "thumb"),
            ActorHeroPhoto(url: "https://image.tmdb.org/t/p/original/portrait_a.jpg", width: 1000, height: 1500, source: "tmdb-profile"),
            ActorHeroPhoto(url: "https://image.tmdb.org/t/p/original/portrait_b.jpg", width: 1200, height: 1600, source: "tmdb-profile"),
            ActorHeroPhoto(url: "https://image.tmdb.org/t/p/original/portrait_c.jpg", width: 1400, height: 2100, source: "baike-official"),
            ActorHeroPhoto(url: "https://image.tmdb.org/t/p/original/portrait_d.jpg", width: 1080, height: 1620, source: "douban-official"),
            ActorHeroPhoto(url: "https://image.tmdb.org/t/p/original/landscape_a.jpg", width: 1920, height: 1080, source: "tmdb-tagged"),
            ActorHeroPhoto(url: "https://image.tmdb.org/t/p/original/landscape_b.jpg", width: 2560, height: 1440, source: "tmdb-tagged"),
        ]

        let portraitPick1 = try XCTUnwrap(
            ActorProfileService.selectAdaptiveHeroPhoto(
                from: photos,
                viewportAspectRatio: 0.85,
                previousUrl: nil,
                randomIndexSelector: { _ in 0 }
            )
        )
        XCTAssertFalse(portraitPick1.isLandscape, "Portrait iPhone viewport must select portrait HD photo")
        XCTAssertNotEqual(portraitPick1.url, "https://image.tmdb.org/t/p/original/tiny_thumb.jpg")

        let portraitPick2 = try XCTUnwrap(
            ActorProfileService.selectAdaptiveHeroPhoto(
                from: photos,
                viewportAspectRatio: 0.85,
                previousUrl: portraitPick1.url,
                randomIndexSelector: { _ in 0 }
            )
        )
        XCTAssertNotEqual(
            portraitPick2.url,
            portraitPick1.url,
            "Re-entering actor profile must rotate to a different HD portrait than previousUrl"
        )

        let landscapePick = try XCTUnwrap(
            ActorProfileService.selectAdaptiveHeroPhoto(
                from: photos,
                viewportAspectRatio: 1.85,
                previousUrl: nil,
                randomIndexSelector: { _ in 0 }
            )
        )
        XCTAssertTrue(landscapePick.isLandscape, "Wide landscape viewport must select widescreen HD character still")

        // Verify stateful 4-photo portrait deck rotates through ALL 4 distinct portraits before repeating any URL
        let rotationService = ActorProfileService(session: makeMockSession())
        let portraitOnlyDeck = photos.filter { !$0.isLandscape && $0.width >= 1000 }
        var seenCycleUrls: [String] = []
        for _ in 0..<4 {
            let next = await rotationService.pickNextAdaptiveHeroPhoto(
                forActorKey: "cycle_test_actor",
                from: portraitOnlyDeck,
                viewportAspectRatio: 0.75
            )
            if let u = next?.url {
                seenCycleUrls.append(u)
            }
        }
        XCTAssertEqual(
            Set(seenCycleUrls).count,
            4,
            "Stateful hero rotation must cycle through all 4 distinct official HD portraits without repeating back-to-back"
        )

        // 3. 3-mode filmography sorting (时间 / 热度 / 评分)
        let works: [ActorFilmographyItem] = [
            ActorFilmographyItem(id: "w1", title: "早期高分作", year: "2015", releaseDate: "2015-05-01", popularity: 40, rating: 9.3),
            ActorFilmographyItem(id: "w2", title: "最新待映作", year: "2026", releaseDate: "2026-10-01", popularity: 75, rating: 0.0),
            ActorFilmographyItem(id: "w3", title: "现象级爆款", year: "2023", releaseDate: "2023-01-22", popularity: 260, rating: 8.6),
        ]
        XCTAssertEqual(ActorProfileService.sortWorks(works, by: .releaseDate).map(\.id), ["w2", "w3", "w1"])
        XCTAssertEqual(ActorProfileService.sortWorks(works, by: .popularity).map(\.id), ["w3", "w2", "w1"])
        XCTAssertEqual(ActorProfileService.sortWorks(works, by: .rating).map(\.id), ["w1", "w3", "w2"])

        // 4. Hard Privacy Space fuse: zero network requests when isPrivate == true
        let networkCounter = V28LockedCounter()
        V28MockURLProtocol.setHandler { req in
            networkCounter.increment()
            return (Data("{}".utf8), HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let actorService = ActorProfileService(session: makeMockSession())
        let localVideos = [
            CmsVideo(id: "loc1", title: "本地珍藏影片", year: "2024", actor: "张若昀, 李沁"),
            CmsVideo(id: "loc2", title: "无关影片", year: "2022", actor: "其他演员"),
        ]
        let privateProfile = await actorService.fetchActorProfile(
            member: CastMember(name: "张若昀", role: "饰 范闲", doubanCelebrityId: "1274567"),
            tmdbApiKey: "tmdb_fake_key",
            localCatalogVideos: localVideos,
            isPrivate: true
        )
        XCTAssertEqual(networkCounter.value, 0, "Privacy Space must issue ZERO external network requests for ActorProfileService")
        XCTAssertTrue(privateProfile.heroPhotos.isEmpty)
        XCTAssertEqual(privateProfile.works.map(\.title), ["本地珍藏影片"])
    }

    // MARK: - 3. Real-Device AI Subtitle Search, AI Danmu Search & Thinking-Model Refinement Fixes

    func testThinkingModelJsonParsingAssrtRarAvoidanceBilibiliCcAndLazyOpenSubtitles() async throws {
        let tempDir = try makeTempDir(prefix: "marco_v28_ai_fixes")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // 1. Reasoning model `<think>...</think>` + Markdown fences + string index `"0"` parsing
        let rawLlmOutput = """
        <think>
        The user wants me to refine 2 subtitle cues. Note that { "i": 999, "t": "draft" } is inside my thinking trace!
        </think>
        ```json
        {
          "items": [
            {"i": "0", "t": "黎明前必须全员撤离！"},
            {"index": 1, "translation": "收到，立刻执行。"}
          ]
        }
        ```
        """
        let parsedBatch = AiSubtitleRefinementService.parseBatchRefinementJson(rawLlmOutput)
        XCTAssertEqual(parsedBatch[0], "黎明前必须全员撤离！")
        XCTAssertEqual(parsedBatch[1], "收到，立刻执行。")
        XCTAssertNil(parsedBatch[999], "Braces inside <think>...</think> must never leak into JSON extraction")

        // Live cue `<think>` stripping test
        V28MockURLProtocol.setHandler { req in
            let payload: [String: Any] = [
                "choices": [[
                    "message": [
                        "content": "<think>Translating idiom naturally...</think>\n\"愿原力与你同在。\""
                    ]
                ]],
                "usage": ["prompt_tokens": 15, "completion_tokens": 12],
            ]
            let data = try JSONSerialization.data(withJSONObject: payload)
            return (data, HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let (_, aiService) = try makeUnlockedAi(tempDir: tempDir, session: makeMockSession())
        let refiner = AiSubtitleRefinementService(aiService: aiService)
        let liveLines = try await refiner.refineLiveCueLines(
            ["May the Force be with you."],
            workTitle: "星球大战",
            style: .bilingualZhTop
        )
        XCTAssertEqual(liveLines.first, "愿原力与你同在。")
        XCTAssertFalse(liveLines.joined(separator: "\n").contains("<think>"))

        // 2. ASSRT `.rar` archive avoidance in favor of `filelist` direct episode `.ass` URL
        let assrtDetailNode: [String: Any] = [
            "filename": "Shogun.S01.Complete.rar",
            "url": "https://sub.marco.test/archive/Shogun.S01.Complete.rar",
            "filelist": [
                ["f": "Shogun.S01E01.chs&eng.ass", "url": "https://sub.marco.test/files/e01.ass"],
                ["f": "Shogun.S01E02.chs&eng.ass", "url": "https://sub.marco.test/files/e02.ass"],
            ],
        ]
        let pickedAssrt = OnlineSubtitleSearchService.selectBestAssrtDownloadEntry(
            from: assrtDetailNode,
            fallbackFileName: "Shogun.S01.Complete.rar",
            episodeIndex: 2
        )
        XCTAssertEqual(pickedAssrt.url, "https://sub.marco.test/files/e02.ass")
        XCTAssertEqual(pickedAssrt.fileName, "Shogun.S01E02.chs&eng.ass")

        // 3. Bilibili JSON CC subtitle conversion + OpenSubtitles lazy download quota protection & yearless retry
        let openSubDownloadCalls = V28LockedCounter()
        let openSubSearchCalls = V28LockedCounter()
        let biliCcJson = Data("""
        {
          "body": [
            {"from": 1.25, "to": 3.5, "content": "第一句公开CC字幕"},
            {"from": 4.0, "to": 6.8, "content": "第二句公开CC字幕"}
          ]
        }
        """.utf8)

        let subtitleHunter = AiSmartSubtitleHunterService(
            aiService: aiService,
            httpFetcher: { req in
                let url = req.url!
                let u = url.absoluteString
                if u.contains("api.opensubtitles.com/api/v1/subtitles") {
                    openSubSearchCalls.increment()
                    // Simulate year mismatch: query with `year=2025` returns empty, retry without `year` returns 3 items!
                    if u.contains("year=2025") {
                        return (Data(#"{"data":[]}"#.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
                    }
                    let searchBody = """
                    {
                      "data": [
                        {"id": "os1", "attributes": {"release": "Show.S01E01.zh", "language": "zh-cn", "files": [{"file_id": 111, "file_name": "Show.S01E01.srt"}]}},
                        {"id": "os2", "attributes": {"release": "Show.S01E01.en", "language": "en", "files": [{"file_id": 222, "file_name": "Show.S01E01.en.srt"}]}},
                        {"id": "os3", "attributes": {"release": "Show.S01E01.tw", "language": "zh-tw", "files": [{"file_id": 333, "file_name": "Show.S01E01.tw.srt"}]}}
                      ]
                    }
                    """
                    return (Data(searchBody.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
                }
                if u.contains("api.opensubtitles.com/api/v1/download") && req.httpMethod == "POST" {
                    openSubDownloadCalls.increment()
                    let dlJson = #"{"link":"https://dl.marco.test/os_winner.json"}"#
                    return (Data(dlJson.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
                }
                if u == "https://dl.marco.test/os_winner.json" {
                    return (biliCcJson, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
                }
                return (Data(), HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)!)
            },
            outputDirectory: tempDir
        )

        let subResult = try await subtitleHunter.huntAndRefineSubtitle(
            rawTitle: "Show",
            year: "2025",
            seasonNumber: 1,
            episodeIndex: 1,
            enableBilingualRefinement: false,
            openSubtitlesApiKey: "os_test_key"
        )
        XCTAssertEqual(openSubSearchCalls.value, 2, "OpenSubtitles must retry without year when strict year returns 0 results")
        XCTAssertEqual(
            openSubDownloadCalls.value,
            1,
            "OpenSubtitles POST /api/v1/download must be called lazily ONLY ONCE for the selected candidate, not 3 times during search"
        )
        XCTAssertEqual(subResult.cues.count, 2)
        XCTAssertEqual(subResult.cues.first?.text, "第一句公开CC字幕")

        // 4. AI Danmu Hunter: Bilibili `Cookie: buvid3=...` + `Accept-Encoding: identity` + UGC video fallback + `danmu_api` `/api/v2/match`
        var sawIdentityEncodingOnListSo = false
        var sawBuvidCookieOnSearch = false
        let danmuHunter = AiSmartDanmuHunterService(
            aiService: aiService,
            httpFetcher: { req in
                let url = req.url!
                let u = url.absoluteString
                if u.contains("danmu.marco.test/tok88/api/v2/match") && req.httpMethod == "POST" {
                    let matchJson = #"{"isMatched":true,"matches":[{"animeId":1,"animeTitle":"幕府将军","episodeId":"7701","episodeTitle":"第1集"}]}"#
                    return (Data(matchJson.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
                }
                if u.contains("danmu.marco.test/tok88/api/v2/comment/7701") {
                    let cJson = #"{"comments":[{"p":"6.0,1,16777215,tx","m":"聚合网关匹配弹幕成功"}]}"#
                    return (Data(cJson.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
                }
                if u.contains("api.bilibili.com/x/web-interface/search/type") {
                    if (req.value(forHTTPHeaderField: "Cookie") ?? "").contains("buvid3=") {
                        sawBuvidCookieOnSearch = true
                    }
                    if u.contains("search_type=video") {
                        let vSearch = #"{"data":{"result":[{"bvid":"BV1xx411c7mD","title":"幕府将军 第1集","danmaku":320}]}}"#
                        return (Data(vSearch.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
                    }
                    return (Data(#"{"data":{"result":[]}}"#.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
                }
                if u.contains("api.bilibili.com/x/web-interface/view?bvid=BV1xx411c7mD") {
                    let vDetail = #"{"data":{"cid":554433,"pages":[{"cid":554433,"part":"第1集"}]}}"#
                    return (Data(vDetail.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
                }
                if u.contains("api.bilibili.com/x/v1/dm/list.so?oid=554433") {
                    if req.value(forHTTPHeaderField: "Accept-Encoding") == "identity" {
                        sawIdentityEncodingOnListSo = true
                    }
                    let xml = #"<?xml version="1.0" encoding="UTF-8"?><i><d p="8.0,1,25,16777215,1,0,a,1">B站UGC回退弹幕</d></i>"#
                    return (Data(xml.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
                }
                return (Data("{}".utf8), HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)!)
            }
        )

        var huntDs = DanmuSettings()
        huntDs.danmuApiEnabled = true
        huntDs.danmuApiBaseUrl = "https://danmu.marco.test"
        huntDs.danmuApiToken = "tok88"

        let danmuRes = try await danmuHunter.huntAndMountComments(
            rawTitle: "幕府将军",
            episodeIndex: 1,
            settings: huntDs,
            includePublicFallback: false
        )
        XCTAssertTrue(sawBuvidCookieOnSearch, "Bilibili search requests must attach buvid3 cookie to prevent HTTP 412")
        XCTAssertEqual(danmuRes.comments.first?.text, "聚合网关匹配弹幕成功")

        let ugcCand = try XCTUnwrap(danmuRes.candidates.first(where: { $0.sourceKind == .bilibiliPgc && $0.cid == "554433" }))
        let ugcComments = try await danmuHunter.fetchComments(for: ugcCand, settings: huntDs)
        XCTAssertTrue(sawIdentityEncodingOnListSo, "Bilibili list.so must request Accept-Encoding: identity to prevent URLSession -1015")
        XCTAssertEqual(ugcComments.first?.text, "B站UGC回退弹幕")
    }
}

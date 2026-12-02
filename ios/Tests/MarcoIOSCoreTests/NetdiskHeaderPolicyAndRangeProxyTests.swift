// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation
import XCTest
@testable import MarcoIOSCore

// MARK: - Deterministic URLProtocol Mock for Range Proxy Upstream

private final class V14RangeProxyMockProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) -> (statusCode: Int, headers: [String: String], body: Data)

    private static let lock = NSLock()
    private static var activeHandler: Handler?
    private static var recordedRequests: [(method: String, url: String, headers: [String: String])] = []

    static func install(handler: @escaping Handler) {
        lock.lock()
        activeHandler = handler
        recordedRequests.removeAll()
        lock.unlock()
    }

    static func reset() {
        lock.lock()
        activeHandler = nil
        recordedRequests.removeAll()
        lock.unlock()
    }

    static func snapshotRequests() -> [(method: String, url: String, headers: [String: String])] {
        lock.lock()
        defer { lock.unlock() }
        return recordedRequests
    }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let method = (request.httpMethod ?? "GET").uppercased()
        let urlStr = request.url?.absoluteString ?? ""
        let hdrs = request.allHTTPHeaderFields ?? [:]

        Self.lock.lock()
        Self.recordedRequests.append((method: method, url: urlStr, headers: hdrs))
        let handler = Self.activeHandler
        Self.lock.unlock()

        guard let handler = handler, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        let reply = handler(request)
        guard let response = HTTPURLResponse(
            url: url,
            statusCode: reply.statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: reply.headers
        ) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if method != "HEAD" && !reply.body.isEmpty {
            client?.urlProtocol(self, didLoad: reply.body)
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

// MARK: - Tests

final class NetdiskHeaderPolicyAndRangeProxyTests: XCTestCase {
    private func makeUrl(
        scheme: String = "https",
        host: String,
        port: Int? = nil,
        path: String = "/",
        queryItems: [URLQueryItem]? = nil,
        user: String? = nil,
        password: String? = nil
    ) throws -> URL {
        var comps = URLComponents()
        comps.scheme = scheme
        comps.host = host
        comps.port = port
        comps.path = path
        comps.queryItems = queryItems
        comps.user = user
        comps.password = password
        return try XCTUnwrap(comps.url, "Failed to construct URL for host=\(host)")
    }

    func testTrustedDomainsEnrichmentAndCrossSubdomainCredentialPolicy() throws {
        // 1. Verify enriched trustedDomains on NetdiskDriveInfo and exclusion of third-party cloud CDNs
        let aliInfo = try XCTUnwrap(NetdiskDriveInfo.info(for: "ali"))
        XCTAssertTrue(aliInfo.trustedDomains.contains("alipan.com"))
        XCTAssertTrue(aliInfo.trustedDomains.contains("aliyundrive.com"))
        XCTAssertTrue(aliInfo.trustedDomains.contains("aliyundrive.net"))
        XCTAssertTrue(aliInfo.trustedDomains.contains("aliyunpds.com"))
        XCTAssertTrue(aliInfo.trustedDomains.contains("alicloudccp.com"))

        let drive115Info = try XCTUnwrap(NetdiskDriveInfo.info(for: "115"))
        XCTAssertTrue(drive115Info.trustedDomains.contains("115.com"))
        XCTAssertTrue(drive115Info.trustedDomains.contains("115cdn.com"))
        XCTAssertTrue(drive115Info.trustedDomains.contains("115cdn.net"))
        XCTAssertTrue(drive115Info.trustedDomains.contains("anxia.com"))

        let baiduInfo = try XCTUnwrap(NetdiskDriveInfo.info(for: "baidu"))
        XCTAssertTrue(baiduInfo.trustedDomains.contains("baidu.com"))
        XCTAssertTrue(baiduInfo.trustedDomains.contains("baidupcs.com"))

        let pan123Info = try XCTUnwrap(NetdiskDriveInfo.info(for: "pan123"))
        XCTAssertTrue(pan123Info.trustedDomains.contains("123pan.com"))
        XCTAssertTrue(pan123Info.trustedDomains.contains("123pan.cn"))
        XCTAssertTrue(pan123Info.trustedDomains.contains("123684.com"))
        XCTAssertTrue(pan123Info.trustedDomains.contains("123865.com"))
        XCTAssertTrue(pan123Info.trustedDomains.contains("123912.com"))
        XCTAssertTrue(pan123Info.trustedDomains.contains("123592.com"))
        XCTAssertTrue(pan123Info.trustedDomains.contains("cjjd19.com"))

        let xunleiInfo = try XCTUnwrap(NetdiskDriveInfo.info(for: "xunlei"))
        XCTAssertTrue(xunleiInfo.trustedDomains.contains("xunlei.com"))
        XCTAssertTrue(xunleiInfo.trustedDomains.contains("sandai.net"))
        XCTAssertTrue(xunleiInfo.trustedDomains.contains("xunleicdn.com"))

        let quarkInfo = try XCTUnwrap(NetdiskDriveInfo.info(for: "quark"))
        XCTAssertTrue(quarkInfo.trustedDomains.contains("quark.cn"))
        XCTAssertTrue(quarkInfo.trustedDomains.contains("quark.com"))

        let ucInfo = try XCTUnwrap(NetdiskDriveInfo.info(for: "uc"))
        XCTAssertTrue(ucInfo.trustedDomains.contains("uc.cn"))
        XCTAssertTrue(ucInfo.trustedDomains.contains("ucweb.com"))

        let forbiddenThirdPartyCdns = ["myqcloud.com", "aliyuncs.com", "alikunlun.com"]
        for drive in NetdiskDriveInfo.allDrives {
            for cdn in forbiddenThirdPartyCdns {
                XCTAssertFalse(
                    drive.trustedDomains.contains(cdn),
                    "Third-party CDN \(cdn) must NEVER be in \(drive.key) trustedDomains"
                )
            }
        }

        // 2. Cross-subdomain pairs within the same drive's cookieDomains MUST allow credentials over HTTPS
        let aliPolicy = NetdiskHeaderPolicy(
            originUrl: try makeUrl(host: "www.alipan.com", path: "/s/demo"),
            baseHeaders: ["Authorization": "Bearer ali_tok", "Referer": "https://www.alipan.com/"],
            cookieDomains: aliInfo.trustedDomains
        )
        XCTAssertTrue(aliPolicy.shouldSendCredentials(to: try makeUrl(host: "cn-beijing-data.aliyundrive.net", path: "/dl/video.mkv")))
        XCTAssertTrue(aliPolicy.shouldSendCredentials(to: try makeUrl(host: "bj29.cn-beijing.data.alicloudccp.com", path: "/dl/video.mkv")))
        XCTAssertTrue(aliPolicy.shouldSendCredentials(to: try makeUrl(host: "bj29.api.aliyunpds.com", path: "/v2/file/get")))

        let baiduPolicy = NetdiskHeaderPolicy(
            originUrl: try makeUrl(host: "pan.baidu.com", path: "/s/1demo"),
            baseHeaders: ["Cookie": "BDUSS=secret_bduss"],
            cookieDomains: baiduInfo.trustedDomains
        )
        XCTAssertTrue(baiduPolicy.shouldSendCredentials(to: try makeUrl(host: "qdall01.baidupcs.com", path: "/file/movie.mp4")))
        XCTAssertTrue(baiduPolicy.shouldSendCredentials(to: try makeUrl(host: "d.pcs.baidu.com", path: "/file/movie.mp4")))

        let drive115Policy = NetdiskHeaderPolicy(
            originUrl: try makeUrl(host: "115.com", path: "/s/sw123"),
            baseHeaders: ["Cookie": "UID=1; CID=2; SEID=3"],
            cookieDomains: drive115Info.trustedDomains
        )
        XCTAssertTrue(drive115Policy.shouldSendCredentials(to: try makeUrl(host: "cdnfhnfile.115cdn.com", path: "/media/video.mkv")))
        XCTAssertTrue(drive115Policy.shouldSendCredentials(to: try makeUrl(host: "dl.115cdn.net", path: "/media/video.mkv")))

        let pan123Policy = NetdiskHeaderPolicy(
            originUrl: try makeUrl(host: "www.123pan.com", path: "/s/abc"),
            baseHeaders: ["Authorization": "Bearer tok123"],
            cookieDomains: pan123Info.trustedDomains
        )
        XCTAssertTrue(pan123Policy.shouldSendCredentials(to: try makeUrl(host: "dl.123684.com", path: "/download/clip.mp4")))
        XCTAssertTrue(pan123Policy.shouldSendCredentials(to: try makeUrl(host: "edge.cjjd19.com", path: "/download/clip.mp4")))

        // 3. Security protections MUST reject HTTP downgrade, userinfo URLs, third-party CDNs, and untrusted hosts
        XCTAssertFalse(aliPolicy.shouldSendCredentials(to: try makeUrl(scheme: "http", host: "cn-beijing-data.aliyundrive.net", path: "/dl/video.mkv")))
        XCTAssertFalse(aliPolicy.shouldSendCredentials(to: try makeUrl(host: "cn-beijing-data.aliyundrive.net", path: "/dl/video.mkv", user: "attacker", password: "pw")))
        XCTAssertFalse(aliPolicy.shouldSendCredentials(to: try makeUrl(host: "bucket.oss-cn-hangzhou.aliyuncs.com", path: "/video.mkv")))
        XCTAssertFalse(baiduPolicy.shouldSendCredentials(to: try makeUrl(host: "cos-sh.myqcloud.com", path: "/video.mkv")))
        XCTAssertFalse(drive115Policy.shouldSendCredentials(to: try makeUrl(host: "cdn-edge.other.test", path: "/video.mkv")))
    }

    func testThirdPartyCloudStorageCdnStripsSecretsPreservesPureOriginAndKeepsUntrustedIsolated() throws {
        let quarkOrigin = try makeUrl(host: "drive-pc.quark.cn", path: "/1/clouddrive/file/download")
        let refererWithSecretPath = try makeUrl(
            host: "pan.quark.cn",
            path: "/s/private_share_secret",
            queryItems: [URLQueryItem(name: "pwd", value: "9999"), URLQueryItem(name: "token", value: "topsecret")]
        ).absoluteString

        let policy = NetdiskHeaderPolicy(
            originUrl: quarkOrigin,
            baseHeaders: [
                "Cookie": "__pus=secret_cookie; __puus=secret_puus",
                "Authorization": "Bearer secret_bearer",
                "Proxy-Authorization": "Basic c2VjcmV0",
                "X-Emby-Token": "emby-secret",
                "X-Plex-Token": "plex-secret",
                "X-Ali-Refresh-Token": "ali-refresh-secret",
                "Referer": refererWithSecretPath,
                "Origin": "https://pan.quark.cn/extra/path?leak=1",
                "User-Agent": "MarcoV14TestUA",
                "Accept-Encoding": "gzip, br",
            ],
            cookieDomains: ["quark.cn", "quark.com"],
            isGeneralCmsStream: false
        )

        let cdnTargets: [URL] = [
            try makeUrl(host: "media-1250000.cos.ap-shanghai.myqcloud.com", path: "/chunk/ep01"),
            try makeUrl(host: "vod-bucket.oss-cn-beijing.aliyuncs.com", path: "/chunk/ep01"),
            try makeUrl(host: "dl-edge.alikunlun.com", path: "/chunk/ep01"),
            try makeUrl(host: "edge.cdngslb.com", path: "/chunk/ep01"),
            try makeUrl(host: "node.ctyunxs.cn", path: "/chunk/ep01"),
        ]

        for target in cdnTargets {
            XCTAssertTrue(NetdiskHeaderPolicy.isThirdPartyCloudStorageCdn(target), "Expected CDN match for \(target.host ?? "")")
            XCTAssertFalse(policy.shouldSendCredentials(to: target))

            let headers = policy.headers(for: target, range: "bytes=0-1023")
            XCTAssertNil(headers["Cookie"], "Cookie MUST be stripped on CDN \(target.host ?? "")")
            XCTAssertNil(headers["Authorization"], "Authorization MUST be stripped on CDN \(target.host ?? "")")
            XCTAssertNil(headers["Proxy-Authorization"])
            XCTAssertNil(headers["X-Emby-Token"])
            XCTAssertNil(headers["X-Plex-Token"])
            XCTAssertNil(headers["X-Ali-Refresh-Token"])
            XCTAssertEqual(headers["Referer"], "https://pan.quark.cn/", "Referer MUST be sanitized pure Origin with trailing slash")
            XCTAssertEqual(headers["Origin"], "https://pan.quark.cn", "Origin MUST be sanitized pure Origin without path/query")
            XCTAssertEqual(headers["User-Agent"], "MarcoV14TestUA")
            XCTAssertEqual(headers["Accept-Encoding"], "identity")
            XCTAssertEqual(headers["Range"], "bytes=0-1023")
        }

        // When baseHeaders omits Referer/Origin, CDN fallback derives sanitized pure Origin from originUrl
        let minimalPolicy = NetdiskHeaderPolicy(
            originUrl: quarkOrigin,
            baseHeaders: ["Cookie": "__pus=secret", "User-Agent": "MarcoMinimalUA"],
            cookieDomains: ["quark.cn"],
            isGeneralCmsStream: false
        )
        let cosTarget = try makeUrl(host: "media.myqcloud.com", path: "/v/stream")
        let derivedHeaders = minimalPolicy.headers(for: cosTarget)
        XCTAssertNil(derivedHeaders["Cookie"])
        XCTAssertEqual(derivedHeaders["Referer"], "https://drive-pc.quark.cn/")
        XCTAssertEqual(derivedHeaders["Origin"], "https://drive-pc.quark.cn")

        // Arbitrary untrusted non-CDN host MUST still strip Referer & Origin (preserves existing isolation tests!)
        let untrustedTarget = try makeUrl(host: "cdn-edge.other.test", path: "/chunk.mkv")
        XCTAssertFalse(NetdiskHeaderPolicy.isThirdPartyCloudStorageCdn(untrustedTarget))
        let untrustedHeaders = policy.headers(for: untrustedTarget)
        XCTAssertNil(untrustedHeaders["Cookie"])
        XCTAssertNil(untrustedHeaders["Authorization"])
        XCTAssertNil(untrustedHeaders["Referer"])
        XCTAssertNil(untrustedHeaders["Origin"])
        XCTAssertEqual(untrustedHeaders["User-Agent"], "MarcoV14TestUA")

        // Pure-origin sanitizer edge cases (port preservation, userinfo stripping, non-http rejection)
        let withPortAndUser = try makeUrl(
            host: "media.marco.test",
            port: 8443,
            path: "/secret/path",
            queryItems: [URLQueryItem(name: "sig", value: "abc")],
            user: "bob",
            password: "pw"
        ).absoluteString
        XCTAssertEqual(
            NetdiskHeaderPolicy.sanitizedPureOrigin(from: withPortAndUser, trailingSlash: true),
            "https://media.marco.test:8443/"
        )
        XCTAssertEqual(
            NetdiskHeaderPolicy.sanitizedPureOrigin(from: withPortAndUser, trailingSlash: false),
            "https://media.marco.test:8443"
        )
        XCTAssertNil(NetdiskHeaderPolicy.sanitizedPureOrigin(from: "javascript:alert(1)", trailingSlash: false))
    }

    func testInferMediaContentTypeAndExtensionIgnoresGenericDisguisedMime() throws {
        let genericUrl = try makeUrl(host: "cdn.marco.test", path: "/dl/opaque_blob_id")

        // 1. Disguised application/octet-stream + Content-Disposition filename=
        let fromCd = NetdiskRangeProxyServer.inferMediaContentTypeAndExtension(
            contentTypeHint: nil,
            upstreamContentType: "application/octet-stream",
            contentDisposition: #"attachment; filename="Episode.01.4K.mkv""#,
            url: genericUrl
        )
        XCTAssertEqual(fromCd.mimeType, "video/x-matroska")
        XCTAssertEqual(fromCd.fileExtension, "mkv")

        // 2. Disguised binary/octet-stream + RFC 5987 filename*=UTF-8''
        let fromCdStar = NetdiskRangeProxyServer.inferMediaContentTypeAndExtension(
            contentTypeHint: "application/force-download",
            upstreamContentType: "binary/octet-stream",
            contentDisposition: "attachment; filename*=UTF-8''%E6%B5%8B%E8%AF%95%E7%94%B5%E5%BD%B1.2160p.mp4",
            url: genericUrl
        )
        XCTAssertEqual(fromCdStar.mimeType, "video/mp4")
        XCTAssertEqual(fromCdStar.fileExtension, "mp4")

        // 3. Disguised text/plain + URL query response-content-disposition
        let queryDispUrl = try makeUrl(
            host: "cdn.marco.test",
            path: "/signed/file",
            queryItems: [
                URLQueryItem(
                    name: "response-content-disposition",
                    value: "attachment; filename=\"Remux.2026.mov\""
                ),
            ]
        )
        let fromQueryDisp = NetdiskRangeProxyServer.inferMediaContentTypeAndExtension(
            contentTypeHint: nil,
            upstreamContentType: "text/plain; charset=utf-8",
            contentDisposition: nil,
            url: queryDispUrl
        )
        XCTAssertEqual(fromQueryDisp.mimeType, "video/quicktime")
        XCTAssertEqual(fromQueryDisp.fileExtension, "mov")

        // 4. URL query fname / filename
        let fnameUrl = try makeUrl(
            host: "cdn.marco.test",
            path: "/download",
            queryItems: [URLQueryItem(name: "fname", value: "live_stream.ts")]
        )
        let fromFname = NetdiskRangeProxyServer.inferMediaContentTypeAndExtension(
            contentTypeHint: nil,
            upstreamContentType: "application/x-download",
            contentDisposition: nil,
            url: fnameUrl
        )
        XCTAssertEqual(fromFname.mimeType, "video/mp2t")
        XCTAssertEqual(fromFname.fileExtension, "ts")

        // 5. originalFileName beats disguised upstream MIME
        let fromOriginalName = NetdiskRangeProxyServer.inferMediaContentTypeAndExtension(
            contentTypeHint: nil,
            upstreamContentType: "application/octet-stream",
            contentDisposition: nil,
            url: genericUrl,
            originalFileName: "Dune.Part.Two.2160p.HEVC.mkv"
        )
        XCTAssertEqual(fromOriginalName.mimeType, "video/x-matroska")
        XCTAssertEqual(fromOriginalName.fileExtension, "mkv")

        // 6. Explicit contentTypeHint (extension or real MIME) wins top priority
        let fromHint = NetdiskRangeProxyServer.inferMediaContentTypeAndExtension(
            contentTypeHint: "m3u8",
            upstreamContentType: "application/octet-stream",
            contentDisposition: #"attachment; filename="source.mkv""#,
            url: genericUrl,
            originalFileName: "source.mkv"
        )
        XCTAssertEqual(fromHint.mimeType, "application/vnd.apple.mpegurl")
        XCTAssertEqual(fromHint.fileExtension, "m3u8")

        // 7. Extensionless HLS URL query (type=m3u8)
        let hlsQueryUrl = try makeUrl(
            host: "cdn.marco.test",
            path: "/play/stream",
            queryItems: [URLQueryItem(name: "type", value: "m3u8")]
        )
        let fromHlsQuery = NetdiskRangeProxyServer.inferMediaContentTypeAndExtension(
            contentTypeHint: nil,
            upstreamContentType: "application/octet-stream",
            contentDisposition: nil,
            url: hlsQueryUrl
        )
        XCTAssertEqual(fromHlsQuery.mimeType, "application/vnd.apple.mpegurl")
        XCTAssertEqual(fromHlsQuery.fileExtension, "m3u8")

        // 8. Real upstreamContentType (video/webm) used when URL & filename have no extension
        let fromRealUpstream = NetdiskRangeProxyServer.inferMediaContentTypeAndExtension(
            contentTypeHint: nil,
            upstreamContentType: "video/webm; codecs=vp9",
            contentDisposition: nil,
            url: genericUrl
        )
        XCTAssertEqual(fromRealUpstream.mimeType, "video/webm")
        XCTAssertEqual(fromRealUpstream.fileExtension, "webm")

        // 9. Unknown fallback
        let unknown = NetdiskRangeProxyServer.inferMediaContentTypeAndExtension(
            contentTypeHint: nil,
            upstreamContentType: "application/octet-stream",
            contentDisposition: nil,
            url: genericUrl
        )
        XCTAssertEqual(unknown.mimeType, "application/octet-stream")
        XCTAssertNil(unknown.fileExtension)
    }

    func testNetdiskRangeProxyLoopbackExtensionContentTypeAndNoHeadAfterProbe() async throws {
        let payload = Data((0..<256).map { UInt8($0 & 0xFF) })
        let upstreamUrl = try makeUrl(host: "dl-signed.marco.test", path: "/blob/stream_without_ext")
        let forbiddenUrl = try makeUrl(host: "dl-signed.marco.test", path: "/blob/get_only_403")

        V14RangeProxyMockProtocol.install { request in
            let path = request.url?.path ?? ""
            if path == "/blob/get_only_403" {
                return (
                    403,
                    ["Content-Type": "application/json"],
                    Data(#"{"error":"forbidden"}"#.utf8)
                )
            }
            let rangeHdr = request.value(forHTTPHeaderField: "Range") ?? ""
            var start = 0
            var end = payload.count - 1
            if rangeHdr.lowercased().hasPrefix("bytes=") {
                let spec = String(rangeHdr.dropFirst(6))
                let parts = spec.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
                if let s = parts.first.flatMap({ Int($0) }) { start = max(0, min(s, payload.count - 1)) }
                if parts.count > 1, !parts[1].isEmpty, let e = Int(parts[1]) {
                    end = max(start, min(e, payload.count - 1))
                }
            }
            let slice = payload.subdata(in: start..<(end + 1))
            return (
                206,
                [
                    "Content-Type": "application/octet-stream",
                    "Content-Disposition": "attachment; filename*=UTF-8''Dune.4K.HDR.mkv",
                    "Content-Range": "bytes \(start)-\(end)/\(payload.count)",
                    "Content-Length": "\(slice.count)",
                    "Accept-Ranges": "bytes",
                ],
                slice
            )
        }
        defer { V14RangeProxyMockProtocol.reset() }

        let upstreamConfig = URLSessionConfiguration.ephemeral
        upstreamConfig.protocolClasses = [V14RangeProxyMockProtocol.self]
        upstreamConfig.httpShouldSetCookies = false

        let proxy = NetdiskRangeProxyServer(
            workers: 2,
            chunkSize: 65_536,
            sessionConfiguration: upstreamConfig
        )
        defer { proxy.stop() }

        let policy = NetdiskHeaderPolicy(
            originUrl: try makeUrl(host: "pan.quark.cn", path: "/"),
            baseHeaders: ["User-Agent": "MarcoProxyTestUA"],
            cookieDomains: ["quark.cn"]
        )

        // 1. Register streams and verify loopback URL container suffixes
        let (_, mkvProxyUrl) = try await proxy.registerStream(
            url: upstreamUrl,
            policy: policy,
            contentTypeHint: nil,
            originalFileName: "Dune.4K.HDR.mkv"
        )
        XCTAssertTrue(mkvProxyUrl.path.hasSuffix("/media.mkv"), "Expected /media.mkv suffix, got \(mkvProxyUrl.path)")

        let (_, mp4ProxyUrl) = try await proxy.registerStream(
            url: try makeUrl(host: "dl-signed.marco.test", path: "/video/sample.mp4"),
            policy: policy
        )
        XCTAssertTrue(mp4ProxyUrl.path.hasSuffix("/media.mp4"), "Expected /media.mp4 suffix, got \(mp4ProxyUrl.path)")

        let (_, m3u8ProxyUrl) = try await proxy.registerStream(
            url: upstreamUrl,
            policy: policy,
            contentTypeHint: "m3u8"
        )
        XCTAssertTrue(m3u8ProxyUrl.path.hasSuffix("/media.m3u8"), "Expected /media.m3u8 suffix, got \(m3u8ProxyUrl.path)")

        // 2. Real loopback Range request -> verifies Content-Type overrides application/octet-stream to video/x-matroska
        let clientSession = URLSession(configuration: .ephemeral)
        defer { clientSession.invalidateAndCancel() }

        var req = URLRequest(url: mkvProxyUrl)
        req.httpMethod = "GET"
        req.setValue("bytes=0-63", forHTTPHeaderField: "Range")
        let (data, response) = try await clientSession.marcoData(for: req)
        let http = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(http.statusCode, 206)
        XCTAssertEqual(http.value(forHTTPHeaderField: "Content-Type"), "video/x-matroska")
        XCTAssertEqual(data, payload.subdata(in: 0..<64))

        let recordedAfterOk = V14RangeProxyMockProtocol.snapshotRequests()
        XCTAssertFalse(recordedAfterOk.isEmpty)
        XCTAssertTrue(
            recordedAfterOk.allSatisfy { $0.method != "HEAD" },
            "Proxy MUST NOT send HEAD after 206 GET bytes=0-0 probe; got methods: \(recordedAfterOk.map(\.method))"
        )

        // 3. Upstream HTTP 403 on GET-only signed URL MUST NOT trigger a redundant HEAD fallback
        let (_, forbiddenProxyUrl) = try await proxy.registerStream(
            url: forbiddenUrl,
            policy: policy,
            originalFileName: "locked.mp4"
        )
        var req403 = URLRequest(url: forbiddenProxyUrl)
        req403.httpMethod = "GET"
        req403.setValue("bytes=0-15", forHTTPHeaderField: "Range")
        let (_, resp403) = try await clientSession.marcoData(for: req403)
        let http403 = try XCTUnwrap(resp403 as? HTTPURLResponse)
        XCTAssertEqual(http403.statusCode, 502)

        let forbiddenRequests = V14RangeProxyMockProtocol.snapshotRequests().filter {
            $0.url.contains("/blob/get_only_403")
        }
        XCTAssertFalse(forbiddenRequests.isEmpty)
        XCTAssertTrue(
            forbiddenRequests.allSatisfy { $0.method != "HEAD" },
            "Proxy MUST NOT issue HEAD after upstream HTTP 403 on GET-only signed URL"
        )
    }
}

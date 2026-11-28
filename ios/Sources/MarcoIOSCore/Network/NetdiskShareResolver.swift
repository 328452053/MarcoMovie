// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// Resolves Netdisk share links across all 5 drives (Quark, UC, Baidu, AliyunDrive, 115)
/// into multi-episode listings (anonymous share tree walk via `CloudShareClient`) and
/// playable 4K/1080P media streams backed by `NetdiskRangeProxyServer` or `LocalHeaderProxyServer`
/// with origin-isolated credentials.
public final class NetdiskShareResolver: @unchecked Sendable {
    private let session: URLSession
    private let cloudShareClient: CloudShareClient

    public init(session: URLSession? = nil) {
        if let session = session {
            self.session = session
            self.cloudShareClient = CloudShareClient(session: session)
        } else {
            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = 18
            cfg.timeoutIntervalForResource = 40
            cfg.httpShouldSetCookies = false
            cfg.httpCookieAcceptPolicy = .never
            let created = URLSession(configuration: cfg)
            self.session = created
            self.cloudShareClient = CloudShareClient(httpClient: ResilientHttpClient.shared)
        }
    }

    public init(cloudShareClient: CloudShareClient) {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 18
        cfg.timeoutIntervalForResource = 40
        cfg.httpShouldSetCookies = false
        cfg.httpCookieAcceptPolicy = .never
        self.session = URLSession(configuration: cfg)
        self.cloudShareClient = cloudShareClient
    }

    // MARK: - Detection & Policy

    public static func detectDriveKey(for rawUrl: String, lineName: String = "") -> String? {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if let normalizedProvider = CloudShareUrlNormalizer.cloudProviderForUrl(trimmed) {
            return normalizedProvider
        }

        let lowerUrl = trimmed.lowercased()
        if lowerUrl.hasPrefix("mmquark://") || lowerUrl.hasPrefix("mmwogg://quark") || lowerUrl.hasPrefix("mmcloud://quark") || lowerUrl.contains("quark.cn/") {
            return "quark"
        }
        if lowerUrl.hasPrefix("mmwogg://uc") || lowerUrl.hasPrefix("mmcloud://uc") || lowerUrl.contains("drive.uc.cn/") || lowerUrl.contains("fast.uc.cn/") || lowerUrl.contains(".uc.cn/") {
            return "uc"
        }
        if lowerUrl.hasPrefix("mmwogg://baidu") || lowerUrl.hasPrefix("mmcloud://baidu") || lowerUrl.contains("pan.baidu.com/") || lowerUrl.contains(".baidu.com/") || lowerUrl.contains("baidupcs.com/") {
            return "baidu"
        }
        if lowerUrl.hasPrefix("mmwogg://ali") || lowerUrl.hasPrefix("mmcloud://ali")
            || lowerUrl.contains("alipan.com/")
            || lowerUrl.contains("aliyundrive.com/")
            || lowerUrl.contains("aliyundrive.net/")
            || lowerUrl.contains("aliyunpds.com/")
        {
            return "ali"
        }
        if lowerUrl.hasPrefix("mm115://")
            || lowerUrl.hasPrefix("mmwogg://115")
            || lowerUrl.hasPrefix("mmcloud://115")
            || lowerUrl.contains("115.com/s/")
            || lowerUrl.contains("115cdn.com/s/")
            || lowerUrl.contains("anxia.com/s/")
        {
            return "115"
        }

        let lowerLine = lineName.lowercased()
        if lowerLine.contains("夸父") || lowerLine.contains("夸克") { return "quark" }
        if lowerLine.contains("优汐") { return "uc" }
        if lowerLine.contains("嘟嘟") { return "baidu" }
        if lowerLine.contains("阿狸") { return "ali" }
        if lowerLine.contains("115") { return "115" }
        return nil
    }

    public static func isSharePageOrCustomScheme(_ rawUrl: String) -> Bool {
        let lower = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.hasPrefix("mmquark://")
            || lower.hasPrefix("mmwogg://")
            || lower.hasPrefix("mmcloud://")
            || lower.hasPrefix("mmshare://")
            || lower.hasPrefix("mm115://")
            || lower.hasPrefix("push://")
        {
            return true
        }
        if CloudShareUrlNormalizer.cloudProviderForShare(rawUrl) != nil {
            return true
        }
        let sharePatterns = [
            "pan.quark.cn/s/",
            "drive.uc.cn/s/",
            "fast.uc.cn/s/",
            "pan.baidu.com/s/",
            "pan.baidu.com/share/init",
            "alipan.com/s/",
            "aliyundrive.com/s/",
            "115.com/s/",
            "115cdn.com/s/",
            "anxia.com/s/",
        ]
        return sharePatterns.contains { lower.contains($0) }
    }

    public static func buildPolicy(
        driveKey: String,
        credential: String,
        extraHeaders: [String: String] = [:]
    ) -> NetdiskHeaderPolicy? {
        guard let driveInfo = NetdiskDriveInfo.info(for: driveKey),
              let originUrl = URL(string: driveInfo.defaultOrigin)
        else {
            return nil
        }

        var headers = extraHeaders.filter { key, _ in
            let lower = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if lower == "x-ali-refresh-token" || lower == "refresh-token" || lower == "x-refresh-token" {
                return false
            }
            if driveKey == "ali" && lower == "authorization" {
                return false
            }
            return true
        }

        if driveKey == "ali" {
            headers["Referer"] = "https://www.aliyundrive.com/"
            headers["User-Agent"] = "Mozilla/5.0"
        } else {
            if headers.keys.allSatisfy({ $0.lowercased() != "origin" }) {
                headers["Origin"] = driveInfo.defaultOrigin
            }
            if headers.keys.allSatisfy({ $0.lowercased() != "referer" }) {
                headers["Referer"] = "\(driveInfo.defaultOrigin)/"
            }
            if headers.keys.allSatisfy({ $0.lowercased() != "user-agent" }) {
                headers["User-Agent"] = defaultUserAgent(for: driveKey)
            }
            let cookieHeader = NetdiskSessionValidator.extractCookieHeader(driveKey: driveKey, credential: credential)
            if !cookieHeader.isEmpty && headers.keys.allSatisfy({ $0.lowercased() != "cookie" }) {
                headers["Cookie"] = cookieHeader
            }
        }

        return NetdiskHeaderPolicy(
            originUrl: originUrl,
            baseHeaders: headers,
            cookieDomains: driveInfo.trustedDomains,
            defaultUserAgent: defaultUserAgent(for: driveKey)
        )
    }

    // MARK: - Anonymous Share Listing Delegation

    public func listShareFiles(
        rawUrl: String,
        storage: IOSStorageManager? = nil
    ) async throws -> CloudShareListResult {
        try await cloudShareClient.listShare(
            rawUrl: rawUrl,
            cookieProvider: storage.map { store in
                { provider in
                    let cred = store.netdiskCredential(for: provider)
                    return cred.isEmpty ? nil : cred
                }
            }
        )
    }

    public func listShareEpisodes(
        rawUrl: String,
        storage: IOSStorageManager? = nil
    ) async throws -> [CmsEpisode] {
        let listing = try await listShareFiles(rawUrl: rawUrl, storage: storage)
        return cloudShareClient.toEpisodes(listing)
    }

    // MARK: - Main Playback Resolution Entrypoint

    public func resolvePlayback(
        rawUrl: String,
        lineName: String = "",
        extraHeaders: [String: String] = [:],
        qualityPreference: String = "auto",
        playerKernel: String = "range_proxy",
        storage: IOSStorageManager,
        rangeProxy: NetdiskRangeProxyServer?,
        headerProxy: LocalHeaderProxyServer? = nil
    ) async throws -> ResolvedPlayback {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let driveKey = Self.detectDriveKey(for: trimmed, lineName: lineName),
              let driveInfo = NetdiskDriveInfo.info(for: driveKey)
        else {
            throw MarcoError.invalidFormat("无法识别的网盘分享地址")
        }

        let resolvedTarget: (streamUrl: URL, policy: NetdiskHeaderPolicy, badge: String)

        if Self.isSharePageOrCustomScheme(trimmed) {
            // Note: UC supports anonymous guest fast-download before falling back to account login.
            if driveKey != "uc" {
                let credential = storage.netdiskCredential(for: driveKey)
                guard NetdiskSessionValidator.isUsable(driveKey: driveKey, credential: credential) else {
                    throw MarcoError.unsupportedSite("请先在「设置 -> 4K 网盘账号」登录\(driveInfo.tvName)（\(driveInfo.providerName)）")
                }
            }

            let upstream = try await cloudShareClient.resolvePlayback(
                rawUrl: trimmed,
                storage: storage,
                preferredQuality: qualityPreference
            )

            var mergedHeaders = extraHeaders.filter { key, _ in
                let lower = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if lower == "x-ali-refresh-token" || lower == "refresh-token" || lower == "x-refresh-token" {
                    return false
                }
                if driveKey == "ali" && lower == "authorization" {
                    return false
                }
                return true
            }
            for (k, v) in upstream.headers {
                if driveKey == "ali" && k.lowercased() == "authorization" { continue }
                mergedHeaders[k] = v
            }

            let originUrl = URL(string: driveInfo.defaultOrigin) ?? upstream.playableUrl
            let ua = mergedHeaders.first(where: { $0.key.lowercased() == "user-agent" })?.value
                ?? Self.defaultUserAgent(for: driveKey)
            let policy = NetdiskHeaderPolicy(
                originUrl: originUrl,
                baseHeaders: mergedHeaders,
                cookieDomains: driveInfo.trustedDomains,
                defaultUserAgent: ua
            )
            resolvedTarget = (upstream.playableUrl, policy, upstream.resolutionBadge)
        } else {
            let credential = storage.netdiskCredential(for: driveKey)
            guard NetdiskSessionValidator.isUsable(driveKey: driveKey, credential: credential) else {
                throw MarcoError.unsupportedSite("请先在「设置 -> 4K 网盘账号」登录\(driveInfo.tvName)（\(driveInfo.providerName)）")
            }
            guard let directUrl = URL(string: CmsParser.normalizeUrl(trimmed)),
                  let policy = Self.buildPolicy(driveKey: driveKey, credential: credential, extraHeaders: extraHeaders)
            else {
                throw MarcoError.invalidFormat("无效的网盘直链地址")
            }
            let inferredBadge = Self.inferResolutionBadge(from: trimmed, fallbackQuality: qualityPreference)
            resolvedTarget = (directUrl, policy, inferredBadge)
        }

        let isHls = resolvedTarget.streamUrl.path.lowercased().hasSuffix(".m3u8")
            || resolvedTarget.streamUrl.absoluteString.lowercased().contains(".m3u8")

        if isHls, let headerProxy = headerProxy {
            let outbound = resolvedTarget.policy.headers(for: resolvedTarget.streamUrl)
            let (sessionId, loopback) = try await headerProxy.registerStreamWithId(
                url: resolvedTarget.streamUrl,
                policy: resolvedTarget.policy
            )
            return ResolvedPlayback(
                originalUrl: resolvedTarget.streamUrl.absoluteString,
                playableUrl: loopback,
                headers: outbound,
                isProxied: true,
                kernelLabel: "HLS 代理硬解",
                resolutionBadge: resolvedTarget.badge.isEmpty ? "HLS" : resolvedTarget.badge,
                headerProxySessionId: sessionId
            )
        }

        if playerKernel != "avkit", let rangeProxy = rangeProxy {
            let (resourceId, proxyUrl) = try await rangeProxy.registerStream(
                url: resolvedTarget.streamUrl,
                policy: resolvedTarget.policy
            )
            return ResolvedPlayback(
                originalUrl: resolvedTarget.streamUrl.absoluteString,
                playableUrl: proxyUrl,
                headers: [:],
                isProxied: true,
                kernelLabel: "\(rangeProxy.workers) 线程分片代理",
                resolutionBadge: resolvedTarget.badge,
                rangeProxyResourceId: resourceId
            )
        }

        let fallbackHeaders = resolvedTarget.policy.headers(for: resolvedTarget.streamUrl)
        if let headerProxy = headerProxy {
            let (sessionId, loopback) = try await headerProxy.registerStreamWithId(
                url: resolvedTarget.streamUrl,
                policy: resolvedTarget.policy
            )
            return ResolvedPlayback(
                originalUrl: resolvedTarget.streamUrl.absoluteString,
                playableUrl: loopback,
                headers: fallbackHeaders,
                isProxied: true,
                kernelLabel: "AVPlayer 硬解",
                resolutionBadge: resolvedTarget.badge,
                headerProxySessionId: sessionId
            )
        }

        return ResolvedPlayback(
            originalUrl: resolvedTarget.streamUrl.absoluteString,
            playableUrl: resolvedTarget.streamUrl,
            headers: fallbackHeaders,
            isProxied: false,
            kernelLabel: "AVPlayer 硬解",
            resolutionBadge: resolvedTarget.badge
        )
    }

    // MARK: - Descriptor & Badge Helpers

    public static func parseShareDescriptor(_ rawUrl: String) -> (shareId: String, passcode: String, fid: String) {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = (try? CloudShareUrlNormalizer.normalizeCloudShareUrl(trimmed)) ?? trimmed
        guard let comps = URLComponents(string: normalized) else { return ("", "", "") }
        let qItems = comps.queryItems ?? []
        func qVal(_ names: [String]) -> String {
            for n in names {
                if let v = qItems.first(where: { $0.name.lowercased() == n })?.value, !v.isEmpty { return v }
            }
            return ""
        }

        // Unwrap nested `share=` query param in `mmcloud://` references
        if let innerShare = qItems.first(where: { $0.name.lowercased() == "share" })?.value, !innerShare.isEmpty {
            let inner = parseShareDescriptor(innerShare)
            let outerFid = qVal(["fid", "file_id", "fs_id", "pc", "pick_code"])
            return (inner.shareId, inner.passcode, outerFid.isEmpty ? inner.fid : outerFid)
        }

        var shareId = qVal(["pwd_id", "share_id", "share_code", "surl", "shorturl", "id"])
        let passcode = qVal(["pwd", "passcode", "share_pwd", "receive_code", "password", "code"])
        var fid = qVal(["fid", "file_id", "fs_id", "pc", "pick_code"])

        if shareId.isEmpty {
            let parts = comps.path.split(separator: "/").map(String.init)
            if let sIdx = parts.firstIndex(of: "s"), sIdx + 1 < parts.count {
                shareId = parts[sIdx + 1]
            } else if comps.scheme?.lowercased() == "mm115", let last = parts.last, !last.isEmpty {
                shareId = last
            }
        }
        if fid.isEmpty, let fragment = comps.fragment {
            let fragParts = fragment.split(separator: "/").map(String.init)
            if let last = fragParts.last, last.count >= 8 && last != "share" && last != "list" {
                fid = last.components(separatedBy: "-").first ?? last
            }
        }
        return (shareId, passcode, fid)
    }

    public static func inferResolutionBadge(from text: String, fallbackQuality: String) -> String {
        let lower = text.lowercased()
        if lower.contains("2160p") || lower.contains("4k") || lower.contains("uhd") {
            if lower.contains("dv") || lower.contains("dovi") || lower.contains("hdr") || text.contains("杜比") {
                return "4K HDR"
            }
            return "4K"
        }
        if lower.contains("1440p") || lower.contains("2k") { return "2K" }
        if lower.contains("1080p") || lower.contains("fhd") { return "1080P" }
        if lower.contains(".m3u8") { return "HLS" }
        if fallbackQuality == "4k_hdr" { return "4K HDR" }
        if fallbackQuality == "1080p" { return "1080P" }
        return ""
    }

    private static func defaultUserAgent(for driveKey: String) -> String {
        switch driveKey {
        case "quark": return QuarkDriveClient.electronUserAgent
        case "uc": return CloudShareClient.ucMediaUA
        case "baidu": return CloudShareClient.baiduMediaUA
        case "ali": return "Mozilla/5.0"
        default: return NetdiskService.desktopChromeUA
        }
    }
}

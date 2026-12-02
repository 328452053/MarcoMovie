// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Darwin
import Foundation

/// Normalizes and classifies cloud share links across Quark, UC, Baidu, AliyunDrive, and 115.
public enum CloudShareUrlNormalizer {
    private static let maxInputBytes = 16 * 1024

    private static let quarkHosts: Set<String> = [
        "pan.quark.cn",
        "drive.quark.cn",
        "pan.quark.com",
        "quark.cn",
    ]

    private static let aliHosts: Set<String> = [
        "www.alipan.com",
        "alipan.com",
        "www.aliyundrive.com",
        "aliyundrive.com",
    ]

    private static let drive115Hosts: Set<String> = [
        "115.com",
        "www.115.com",
        "115cdn.com",
        "www.115cdn.com",
        "anxia.com",
        "www.anxia.com",
    ]

    public static func cloudProviderForHost(_ host: String) -> String? {
        let normalized = DohResolver.stripHostBrackets(host)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if quarkHosts.contains(normalized) { return "quark" }
        if normalized == "drive.uc.cn" || normalized == "fast.uc.cn" { return "uc" }
        if normalized == "pan.baidu.com" { return "baidu" }
        if aliHosts.contains(normalized) { return "ali" }
        if drive115Hosts.contains(normalized) { return "115" }
        return extraSixCloudProviderForHost(normalized)
    }

    public static func cloudProviderForUrl(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("mmquark://") || lower.hasPrefix("mmwogg://quark") || lower.hasPrefix("mmcloud://quark") {
            return "quark"
        }
        if lower.hasPrefix("mmwogg://uc") || lower.hasPrefix("mmcloud://uc") {
            return "uc"
        }
        if lower.hasPrefix("mmwogg://baidu") || lower.hasPrefix("mmcloud://baidu") {
            return "baidu"
        }
        if lower.hasPrefix("mmwogg://ali") || lower.hasPrefix("mmcloud://ali") {
            return "ali"
        }
        if lower.hasPrefix("mm115://") || lower.hasPrefix("mmwogg://115") || lower.hasPrefix("mmcloud://115") {
            return "115"
        }
        if let extra = extraSixCloudProviderForCustomScheme(lower) {
            return extra
        }
        if let normalized = try? normalizeCloudShareUrl(trimmed),
           let url = URL(string: normalized),
           let host = url.host
        {
            return cloudProviderForHost(host)
        }
        if let url = URL(string: trimmed), let host = url.host {
            return cloudProviderForHost(host)
        }
        return nil
    }

    /// Strict share-only provider check matching Flutter's `ResilientHttpClient.cloudProviderForShare`.
    public static func cloudProviderForShare(_ raw: String) -> String? {
        guard let normalized = try? normalizeCloudShareUrl(raw),
              let url = URL(string: normalized),
              let host = url.host
        else {
            return nil
        }
        return cloudProviderForHost(host)
    }

    /// Extracts and normalizes a supported netdisk share URL (including optional 4-char passcode
    /// such as `提取码: xxxx`, `pwd=xxxx`, `#pwd=xxxx`, Baidu `/share/init?surl=...` -> `/s/1...`,
    /// and Quark/UC `#/list/share/<dir>` fragments).
    public static func normalizeCloudShareUrl(
        _ raw: String,
        strictClipboard: Bool = false
    ) throws -> String? {
        if raw.utf8.count > maxInputBytes {
            if strictClipboard { throw MarcoError.invalidFormat("分享信息过长") }
            return nil
        }

        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if !strictClipboard {
            for _ in 0..<4 {
                let lowerText = text.lowercased()
                if lowerText.hasPrefix("mmshare://") {
                    let body = String(text.dropFirst("mmshare://".count)).trimmingCharacters(in: .whitespacesAndNewlines)
                    let decoded = Self.percentDecodeEmbeddedSchemeIfNeeded(body)
                    if let unwrapped = Self.unwrapWrappedShareQueryUrl(scheme: "mmshare", body: decoded) {
                        text = unwrapped
                    } else {
                        text = decoded
                    }
                    continue
                }
                if lowerText.hasPrefix("push://") {
                    let body = String(text.dropFirst("push://".count)).trimmingCharacters(in: .whitespacesAndNewlines)
                    let decoded = Self.percentDecodeEmbeddedSchemeIfNeeded(body)
                    if let unwrapped = Self.unwrapWrappedShareQueryUrl(scheme: "push", body: decoded) {
                        text = unwrapped
                    } else {
                        text = decoded
                    }
                    continue
                }
                if lowerText.hasPrefix("mmquark://") {
                    if let unwrapped = Self.unwrapMmQuarkUrl(text) {
                        text = unwrapped
                        continue
                    }
                }
                break
            }
        }

        let schemeRegex = try NSRegularExpression(pattern: #"https?://"#, options: [.caseInsensitive])
        let fullRange = NSRange(text.startIndex..., in: text)
        let schemeMatches = schemeRegex.matches(in: text, range: fullRange)
        if schemeMatches.isEmpty { return nil }
        if strictClipboard && schemeMatches.count != 1 {
            throw MarcoError.invalidFormat("分享链接不明确")
        }

        let urlRegex = try NSRegularExpression(
            pattern: #"https?://[^\s<>"'\u4e00-\u9fff，。；！？（）【】]+"#,
            options: [.caseInsensitive]
        )
        guard let urlMatch = urlRegex.firstMatch(in: text, range: fullRange),
              let urlRange = Range(urlMatch.range, in: text)
        else {
            if strictClipboard { throw MarcoError.invalidFormat("分享地址或提取码不明确") }
            return nil
        }

        var candidateLink = String(text[urlRange])
        while let last = candidateLink.last, ",;.|".contains(last) {
            candidateLink.removeLast()
        }
        guard !candidateLink.isEmpty,
              let comps = URLComponents(string: candidateLink),
              let scheme = comps.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = comps.host, !host.isEmpty,
              (comps.user ?? "").isEmpty,
              (comps.password ?? "").isEmpty,
              (comps.port == nil || comps.port == 80 || comps.port == 443)
        else {
            if strictClipboard { throw MarcoError.invalidFormat("分享地址或提取码不明确") }
            return nil
        }

        guard let provider = cloudProviderForHost(host) else {
            return strictClipboard ? raw : nil
        }

        let tailAfterUrl = String(text[urlRange.upperBound...])
        let labelRegex = try NSRegularExpression(
            pattern: #"(?:^|[\s,;|])(?:pwd|passcode|password)\s*[:：=]"#,
            options: [.caseInsensitive]
        )
        let hasCodeLabel = text.contains("提取码")
            || labelRegex.firstMatch(in: tailAfterUrl, range: NSRange(tailAfterUrl.startIndex..., in: tailAfterUrl)) != nil

        let codeRegex = try NSRegularExpression(
            pattern: #"(?:提取码|(?:^|[\s,;|])(?:pwd|passcode|password))\s*[:：=]?\s*([A-Za-z0-9]{4})(?![A-Za-z0-9])"#,
            options: [.caseInsensitive]
        )
        let codeMatches = codeRegex.matches(in: text, range: fullRange)

        if strictClipboard && text.contains("提取码") && codeMatches.count != 1 {
            throw MarcoError.invalidFormat("分享地址或提取码不明确")
        }
        let pwdQueryItems = (comps.queryItems ?? []).filter { $0.name.lowercased() == "pwd" }
        if strictClipboard && pwdQueryItems.count > 1 {
            throw MarcoError.invalidFormat("分享地址或提取码不明确")
        }

        var extraPwd: String?
        if codeMatches.count == 1, let r = Range(codeMatches[0].range(at: 1), in: text) {
            extraPwd = String(text[r])
        }
        if extraPwd == nil, let fragment = comps.fragment, !fragment.isEmpty {
            let fragPwdRe = try NSRegularExpression(
                pattern: #"(?:^|[?&#])(?:pwd|passcode|password)=([A-Za-z0-9]{4})(?:&|$)"#,
                options: [.caseInsensitive]
            )
            if let fm = fragPwdRe.firstMatch(in: fragment, range: NSRange(fragment.startIndex..., in: fragment)),
               let fr = Range(fm.range(at: 1), in: fragment)
            {
                extraPwd = String(fragment[fr])
            }
        }

        var normalized = comps
        let originalPath = comps.path

        if provider == "baidu" && originalPath == "/share/init" {
            let surl = (comps.queryItems ?? [])
                .first(where: { $0.name == "surl" })?.value?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard Self.matchesFull(surl, pattern: #"^[A-Za-z0-9_-]{3,80}$"#) else {
                if strictClipboard { throw MarcoError.invalidFormat("分享地址或提取码不明确") }
                return nil
            }
            let fullId = surl.hasPrefix("1") ? surl : "1\(surl)"
            normalized.path = "/s/\(fullId)"
            let remaining = (comps.queryItems ?? []).filter { $0.name != "surl" }
            normalized.queryItems = remaining.isEmpty ? nil : remaining
        } else if provider == "ali" {
            let segs = originalPath.split(separator: "/").map(String.init)
            let validAliPath = segs.count >= 2
                && segs[0] == "s"
                && Self.matchesFull(segs[1], pattern: #"^[A-Za-z0-9_-]{1,160}$"#)
                && (segs.count == 2
                    || (segs.count == 4
                        && segs[2] == "folder"
                        && Self.matchesFull(segs[3], pattern: #"^[A-Za-z0-9_-]{1,160}$"#)))
            if !validAliPath {
                if strictClipboard { throw MarcoError.invalidFormat("分享地址或提取码不明确") }
                return nil
            }
        } else if provider == "115" {
            guard Self.matchesFull(originalPath, pattern: #"^/s/[A-Za-z0-9_-]{1,128}/?$"#) else {
                if strictClipboard { throw MarcoError.invalidFormat("分享地址或提取码不明确") }
                return nil
            }
        } else if ["xunlei", "guangya", "tianyi", "yidong", "pan123", "pikpak"].contains(provider) {
            guard Self.isValidExtraSixCloudSharePath(provider: provider, comps: comps) else {
                if strictClipboard { throw MarcoError.invalidFormat("分享地址或提取码不明确") }
                return nil
            }
        } else {
            guard Self.matchesFull(
                originalPath,
                pattern: #"^/s/[A-Za-z0-9_-]{1,128}(?:/folder/[A-Za-z0-9_-]{1,128})?/?$"#
            ) else {
                if strictClipboard { throw MarcoError.invalidFormat("分享地址或提取码不明确") }
                return nil
            }
        }

        let currentItems = normalized.queryItems ?? []
        let existingPwd = currentItems.first(where: { $0.name == "pwd" })?.value
            ?? currentItems.first(where: { $0.name == "passcode" })?.value
            ?? currentItems.first(where: { $0.name == "password" })?.value
            ?? currentItems.first(where: { $0.name.lowercased() == "accesscode" })?.value

        if let extraPwd = extraPwd, !extraPwd.isEmpty {
            if let existing = existingPwd, !existing.isEmpty, existing != extraPwd {
                if strictClipboard { throw MarcoError.invalidFormat("分享提取码不一致") }
                return nil
            }
            if existingPwd == nil || existingPwd?.isEmpty == true {
                var items = currentItems
                items.append(URLQueryItem(name: "pwd", value: extraPwd))
                normalized.queryItems = items
            }
        } else if hasCodeLabel && strictClipboard && (existingPwd ?? "").isEmpty {
            throw MarcoError.invalidFormat("分享地址或提取码不明确")
        }

        let trimmedRaw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if candidateLink == trimmedRaw && extraPwd == nil && normalized.path == originalPath {
            return candidateLink
        }

        if let fragment = comps.fragment, !fragment.isEmpty, (provider == "quark" || provider == "uc") {
            let subFragRe = try NSRegularExpression(
                pattern: #"^(/list/share/[A-Za-z0-9_-]{1,128})(?:-[^?&#]*)?$"#,
                options: []
            )
            if let m = subFragRe.firstMatch(in: fragment, range: NSRange(fragment.startIndex..., in: fragment)),
               let r = Range(m.range(at: 1), in: fragment)
            {
                normalized.fragment = String(fragment[r])
                return normalized.url?.absoluteString
            }
        }

        let keepTianyiFragment: Bool = {
            guard provider == "tianyi", let frag = comps.fragment, !frag.isEmpty else { return false }
            let lower = frag.lowercased()
            return lower.contains("/t/") || lower.contains("code=")
        }()
        if provider != "yidong" && provider != "guangya" && !keepTianyiFragment {
            normalized.fragment = nil
        }
        return normalized.url?.absoluteString
    }

    private static func percentDecodeEmbeddedSchemeIfNeeded(_ raw: String) -> String {
        var current = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for _ in 0..<2 {
            let lower = current.lowercased()
            let looksEncodedScheme = lower.hasPrefix("http%3a")
                || lower.hasPrefix("https%3a")
                || lower.hasPrefix("mmwogg%3a")
                || lower.hasPrefix("mmcloud%3a")
                || lower.hasPrefix("mmquark%3a")
                || lower.hasPrefix("mmshare%3a")
                || lower.hasPrefix("push%3a")
                || lower.contains("%3a%2f%2f")
            guard looksEncodedScheme,
                  let decoded = current.removingPercentEncoding?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !decoded.isEmpty,
                  decoded != current
            else {
                break
            }
            current = decoded
        }
        return current
    }

    private static func unwrapWrappedShareQueryUrl(scheme: String, body: String) -> String? {
        let lowerBody = body.lowercased()
        if lowerBody.hasPrefix("http://") || lowerBody.hasPrefix("https://") {
            return nil
        }
        guard let comps = URLComponents(string: "\(scheme)://\(body)"),
              let items = comps.queryItems
        else {
            return nil
        }
        for key in ["share", "url"] {
            if let rawVal = items.first(where: { $0.name.lowercased() == key })?.value?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !rawVal.isEmpty
            {
                let decoded = percentDecodeEmbeddedSchemeIfNeeded(rawVal)
                if decoded.contains("://") {
                    return decoded
                }
            }
        }
        return nil
    }

    private static func unwrapMmQuarkUrl(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("mmquark://") else { return nil }
        let body = String(trimmed.dropFirst("mmquark://".count)).trimmingCharacters(in: .whitespacesAndNewlines)
        let decodedBody = percentDecodeEmbeddedSchemeIfNeeded(body)
        let lowerDecoded = decodedBody.lowercased()
        if lowerDecoded.hasPrefix("http://")
            || lowerDecoded.hasPrefix("https://")
            || lowerDecoded.hasPrefix("mmshare://")
            || lowerDecoded.hasPrefix("push://")
            || lowerDecoded.hasPrefix("mmwogg://")
            || lowerDecoded.hasPrefix("mmcloud://")
        {
            return decodedBody
        }
        guard let comps = URLComponents(string: trimmed) else { return nil }
        let items = comps.queryItems ?? []
        func qVal(_ names: [String]) -> String {
            for name in names {
                if let val = items.first(where: { $0.name.lowercased() == name })?.value?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                   !val.isEmpty
                {
                    return val
                }
            }
            return ""
        }
        let inner = qVal(["share", "url"])
        if !inner.isEmpty {
            let decodedInner = percentDecodeEmbeddedSchemeIfNeeded(inner)
            if decodedInner.contains("://") {
                return decodedInner
            }
        }
        var pwdId = qVal(["pwd_id", "share_id", "id"])
        if pwdId.isEmpty {
            let parts = comps.path.split(separator: "/").map(String.init)
            if let idx = parts.firstIndex(where: { ["s", "share"].contains($0.lowercased()) }), idx + 1 < parts.count {
                pwdId = parts[idx + 1]
            } else if let last = parts.last, !last.isEmpty {
                pwdId = last
            }
        }
        if pwdId.isEmpty, let host = comps.host, !host.isEmpty {
            let lowerHost = host.lowercased()
            if !["quark", "share", "play", "file"].contains(lowerHost) {
                pwdId = host
            }
        }
        guard matchesFull(pwdId, pattern: #"^[A-Za-z0-9_-]{1,128}$"#) else { return nil }
        let passcode = qVal(["passcode", "pwd", "password", "code"])
        var canonical = "https://pan.quark.cn/s/\(pwdId)"
        if !passcode.isEmpty {
            canonical += "?pwd=\(passcode)"
        }
        return canonical
    }

    private static func matchesFull(_ value: String, pattern: String) -> Bool {
        guard let re = try? NSRegularExpression(pattern: pattern, options: []) else { return false }
        return re.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) != nil
    }
}

private final class ResilientNoRedirectDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let allowUntrustedTls: Bool

    init(allowUntrustedTls: Bool = false) {
        self.allowUntrustedTls = allowUntrustedTls
        super.init()
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        handleAuthChallenge(challenge, completionHandler: completionHandler)
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        handleAuthChallenge(challenge, completionHandler: completionHandler)
    }

    private func handleAuthChallenge(
        _ challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if allowUntrustedTls,
           challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust,
           ResilientHttpClient.allowsRelaxedTls(forHost: challenge.protectionSpace.host)
        {
            completionHandler(.useCredential, URLCredential(trust: trust))
            return
        }
        completionHandler(.performDefaultHandling, nil)
    }
}

/// Resilient HTTP client with manual cross-origin credential-stripping redirect loops,
/// dead loopback system proxy direct fallback, strict-first relaxed TLS fallback for third-party
/// media/spider hosts, DoH direct-IP fallback on DNS failure, and optional User-Agent retry fallback.
public final class ResilientHttpClient: @unchecked Sendable {
    public static let shared = ResilientHttpClient()

    private static let sensitiveCrossOriginHeaders: Set<String> = [
        "authorization",
        "cookie",
        "cookie2",
        "proxy-authorization",
    ]

    public static let fallbackUserAgents: [String] = [
        "okhttp/3.15",
        "okhttp/4.12.0",
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
    ]

    private static let tlsCertificateErrorCodes: Set<Int> = [
        NSURLErrorServerCertificateHasBadDate,       // -1201
        NSURLErrorServerCertificateUntrusted,        // -1202
        NSURLErrorServerCertificateHasUnknownRoot,   // -1203
        NSURLErrorServerCertificateNotYetValid,      // -1204
        NSURLErrorClientCertificateRejected,         // -1205
        NSURLErrorClientCertificateRequired,         // -1206
    ]

    /// Hosts and parent domains where strict system TLS verification is ALWAYS mandatory
    /// (GitHub, WebDAV, official netdisk auth/API domains, and AI API providers).
    private static let strictTlsDomainSuffixes: [String] = [
        "github.com",
        "githubusercontent.com",
        "jianguoyun.com",
        "quark.cn",
        "uc.cn",
        "baidu.com",
        "baidupcs.com",
        "aliyundrive.com",
        "alipan.com",
        "aliyunpds.com",
        "115.com",
        "115cdn.com",
        "anxia.com",
        "xunlei.com",
        "guangyapan.com",
        "189.cn",
        "139.com",
        "123pan.com",
        "123pan.cn",
        "123684.com",
        "123865.com",
        "123912.com",
        "mypikpak.com",
        "openai.com",
        "anthropic.com",
        "googleapis.com",
        "deepseek.com",
        "aliyuncs.com",
        "moonshot.cn",
        "bigmodel.cn",
        "siliconflow.cn",
        "openrouter.ai",
        "kimi.com",
    ]

    public static let fastDirectProbeTimeoutSeconds: TimeInterval = 3.5

    private static let builtInProtocolClassNames: Set<String> = {
        var names = Set<String>()
        for cls in URLSessionConfiguration.ephemeral.protocolClasses ?? [] {
            names.insert(NSStringFromClass(cls))
        }
        for cls in URLSessionConfiguration.default.protocolClasses ?? [] {
            names.insert(NSStringFromClass(cls))
        }
        return names
    }()

    private static let fakeIpRegex: NSRegularExpression = {
        try! NSRegularExpression(pattern: #"(?:^|[^0-9])198\.(?:18|19)\.\d{1,3}\.\d{1,3}(?:[^0-9]|$)"#)
    }()

    private let customSessionInjected: Bool
    private let requestTimeout: TimeInterval
    private let resourceTimeout: TimeInterval
    private let redirectDelegate = ResilientNoRedirectDelegate(allowUntrustedTls: false)
    private let relaxedTlsDelegate = ResilientNoRedirectDelegate(allowUntrustedTls: true)
    private let dohResolver: DohResolver
    private let networkCoordinator: NetworkPathTransitionCoordinator
    private var networkTransitionToken: UUID?

    private let stateLock = NSLock()
    private var primarySessionStorage: URLSession
    private var directSessionStorage: URLSession?
    private var relaxedTlsSessionStorage: URLSession?
    private var relaxedTlsDirectSessionStorage: URLSession?
    private var preferDirect = false
    private var sessionGenerationStorage: UInt64 = 0
    private var lastInvalidatedCountStorage: Int = 0

    public init(
        session: URLSession? = nil,
        dohResolver: DohResolver = .shared,
        requestTimeout: TimeInterval = 15,
        resourceTimeout: TimeInterval = 35,
        networkCoordinator: NetworkPathTransitionCoordinator = .shared
    ) {
        self.dohResolver = dohResolver
        self.networkCoordinator = networkCoordinator
        if let session = session {
            let cfgTimeoutReq = session.configuration.timeoutIntervalForRequest
            let cfgTimeoutRes = session.configuration.timeoutIntervalForResource
            self.requestTimeout = cfgTimeoutReq > 0 ? cfgTimeoutReq : requestTimeout
            self.resourceTimeout = cfgTimeoutRes > 0 ? cfgTimeoutRes : resourceTimeout
            let hasCustomProtocol = Self.hasCustomUrlProtocol(session)
            if session.delegate == nil {
                self.primarySessionStorage = URLSession(
                    configuration: session.configuration,
                    delegate: redirectDelegate,
                    delegateQueue: nil
                )
                self.customSessionInjected = hasCustomProtocol
            } else {
                self.primarySessionStorage = session
                self.customSessionInjected = true
            }
        } else {
            self.requestTimeout = requestTimeout
            self.resourceTimeout = resourceTimeout
            self.primarySessionStorage = Self.makeEphemeralSession(
                requestTimeout: requestTimeout,
                resourceTimeout: resourceTimeout,
                directOnly: false,
                delegate: redirectDelegate
            )
            self.customSessionInjected = false
        }

        self.networkTransitionToken = networkCoordinator.registerTransitionHandler { [weak self] _ in
            self?.rotateSessionsOnNetworkTransition()
        }
    }

    deinit {
        if let token = networkTransitionToken {
            networkCoordinator.unregisterTransitionHandler(token)
        }
        if !customSessionInjected {
            stateLock.lock()
            let owned = [
                primarySessionStorage,
                directSessionStorage,
                relaxedTlsSessionStorage,
                relaxedTlsDirectSessionStorage,
            ].compactMap { $0 }
            directSessionStorage = nil
            relaxedTlsSessionStorage = nil
            relaxedTlsDirectSessionStorage = nil
            stateLock.unlock()
            for sess in owned {
                sess.invalidateAndCancel()
            }
        }
    }

    /// Atomically rotates all owned `URLSession` pools, resets `preferDirect = false`,
    /// and invokes `invalidateAndCancel()` on every previous session to immediately sever
    /// half-open HTTP/2 streams stuck on torn-down VPN `utun` interfaces or dead local proxies.
    public func rotateSessionsOnNetworkTransition() {
        var oldSessions: [URLSession] = []
        stateLock.lock()
        preferDirect = false
        sessionGenerationStorage &+= 1
        if !customSessionInjected {
            oldSessions.append(primarySessionStorage)
            if let d = directSessionStorage { oldSessions.append(d) }
            if let r = relaxedTlsSessionStorage { oldSessions.append(r) }
            if let rd = relaxedTlsDirectSessionStorage { oldSessions.append(rd) }
            primarySessionStorage = Self.makeEphemeralSession(
                requestTimeout: requestTimeout,
                resourceTimeout: resourceTimeout,
                directOnly: false,
                delegate: redirectDelegate
            )
            directSessionStorage = nil
            relaxedTlsSessionStorage = nil
            relaxedTlsDirectSessionStorage = nil
            lastInvalidatedCountStorage = oldSessions.count
        }
        stateLock.unlock()

        for old in oldSessions {
            old.invalidateAndCancel()
        }
    }

    public var currentSessionGeneration: UInt64 {
        stateLock.lock()
        defer { stateLock.unlock() }
        return sessionGenerationStorage
    }

    public var primarySessionIdentityForTesting: ObjectIdentifier {
        stateLock.lock()
        defer { stateLock.unlock() }
        return ObjectIdentifier(primarySessionStorage)
    }

    public var isPreferDirectForTesting: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return preferDirect
    }

    public var lastInvalidatedSessionCountForTesting: Int {
        stateLock.lock()
        defer { stateLock.unlock() }
        return lastInvalidatedCountStorage
    }

    private func currentPrimarySession() -> URLSession {
        stateLock.lock()
        defer { stateLock.unlock() }
        return primarySessionStorage
    }

    private static func makeEphemeralSession(
        requestTimeout: TimeInterval,
        resourceTimeout: TimeInterval,
        directOnly: Bool,
        delegate: URLSessionDelegate
    ) -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = requestTimeout
        cfg.timeoutIntervalForResource = resourceTimeout
        cfg.httpShouldSetCookies = false
        cfg.httpCookieAcceptPolicy = .never
        if directOnly {
            cfg.connectionProxyDictionary = [:]
        }
        return URLSession(configuration: cfg, delegate: delegate, delegateQueue: nil)
    }

    // MARK: - Classification Helpers

    public static func hasCustomUrlProtocol(_ session: URLSession) -> Bool {
        guard let classes = session.configuration.protocolClasses, !classes.isEmpty else {
            return false
        }
        for cls in classes {
            let name = NSStringFromClass(cls)
            if !builtInProtocolClassNames.contains(name) {
                return true
            }
        }
        return false
    }

    public static func isTlsCertificateError(_ error: Error) -> Bool {
        return isTlsCertificateError(error as NSError, depth: 0)
    }

    private static func isTlsCertificateError(_ nsError: NSError, depth: Int) -> Bool {
        guard depth < 6 else { return false }
        if (nsError.domain == NSURLErrorDomain || nsError.domain == "kCFErrorDomainCFNetwork"),
           tlsCertificateErrorCodes.contains(nsError.code)
        {
            return true
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError,
           isTlsCertificateError(underlying, depth: depth + 1)
        {
            return true
        }
        return false
    }

    public static func allowsRelaxedTls(for url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" else {
            return false
        }
        let lowerPath = url.path.lowercased()
        if lowerPath.contains("webdav") || lowerPath.hasPrefix("/dav/") || lowerPath == "/dav" {
            return false
        }
        guard let host = url.host, !host.isEmpty else {
            return false
        }
        return allowsRelaxedTls(forHost: host)
    }

    public static func allowsRelaxedTls(forHost host: String) -> Bool {
        let clean = DohResolver.stripHostBrackets(host)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !clean.isEmpty else { return false }
        if clean.hasPrefix("dav.") || clean.hasPrefix("webdav.") || clean.contains(".webdav.") {
            return false
        }
        for suffix in strictTlsDomainSuffixes {
            if clean == suffix || clean.hasSuffix("." + suffix) {
                return false
            }
        }
        return true
    }

    public static func isLoopbackHost(_ host: String) -> Bool {
        let clean = DohResolver.stripHostBrackets(host)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !clean.isEmpty else { return false }
        if clean == "localhost" || clean.hasSuffix(".localhost") || clean == "::1" || clean == "127.0.0.1" {
            return true
        }
        if clean.hasPrefix("127.") {
            return DohResolver.isIPv4Literal(clean)
        }
        return false
    }

    public static func isSameOrigin(_ lhs: URL, _ rhs: URL) -> Bool {
        guard let ls = lhs.scheme?.lowercased(),
              let rs = rhs.scheme?.lowercased(),
              ls == rs,
              let lh = lhs.host?.lowercased(),
              let rh = rhs.host?.lowercased(),
              lh == rh
        else {
            return false
        }
        let lp = lhs.port ?? (ls == "https" ? 443 : 80)
        let rp = rhs.port ?? (rs == "https" ? 443 : 80)
        return lp == rp
    }

    /// Returns `true` if `ip` lies inside RFC 2544 `198.18.0.0/15` (Clash / Shadowrocket Fake-IP pool).
    public static func isFakeIpAddress(_ ip: String) -> Bool {
        DohResolver.isFakeIp(ip)
    }

    /// Returns `true` when `text` references an RFC 2544 `198.18.0.0/15` Fake-IP address.
    public static func containsFakeIpAddress(in text: String) -> Bool {
        guard !text.isEmpty else { return false }
        let range = NSRange(text.startIndex..., in: text)
        return fakeIpRegex.firstMatch(in: text, range: range) != nil
    }

    public static func containsFakeIpError(_ error: Error) -> Bool {
        containsFakeIpError(error as NSError, depth: 0)
    }

    private static func containsFakeIpError(_ nsError: NSError, depth: Int) -> Bool {
        guard depth < 6 else { return false }
        let msg = "\(nsError.localizedDescription) \(nsError.userInfo)"
        if containsFakeIpAddress(in: msg) {
            return true
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError,
           containsFakeIpError(underlying, depth: depth + 1)
        {
            return true
        }
        return false
    }

    public static func isDeadLocalSystemProxyError(targetUrl: URL, error: Error) -> Bool {
        if let host = targetUrl.host, isLoopbackHost(host) {
            return false
        }
        let nsError = error as NSError
        let msg = "\(nsError.localizedDescription) \(nsError.userInfo)"
        let hitsLoopback = msg.contains("127.0.0.1") || msg.contains("::1") || msg.lowercased().contains("localhost")
        let refused = nsError.code == NSURLErrorCannotConnectToHost
            || msg.contains("Connection refused")
            || msg.contains("errno = 61")
            || msg.contains("errno = 111")
            || msg.contains("ECONNREFUSED")
        return hitsLoopback && refused
    }

    /// Detects errors caused by a dead local proxy, torn-down VPN tunnel (`ENETDOWN`, `ENETUNREACH`,
    /// `EADDRNOTAVAIL`, `ECONNRESET`, `NSURLErrorNetworkConnectionLost`), or stale `198.18.0.0/15` Fake-IP route.
    public static func isDeadTunnelOrProxyError(targetUrl: URL, error: Error) -> Bool {
        if let host = targetUrl.host, isLoopbackHost(host) {
            return false
        }
        if isDeadLocalSystemProxyError(targetUrl: targetUrl, error: error) {
            return true
        }
        return matchesDeadTunnelError(error as NSError, depth: 0)
    }

    private static func matchesDeadTunnelError(_ nsError: NSError, depth: Int) -> Bool {
        guard depth < 6 else { return false }
        if (nsError.domain == NSURLErrorDomain || nsError.domain == "kCFErrorDomainCFNetwork"),
           nsError.code == NSURLErrorNetworkConnectionLost
        {
            return true
        }
        if nsError.domain == NSPOSIXErrorDomain {
            switch nsError.code {
            case Int(ENETDOWN), Int(ENETUNREACH), Int(EADDRNOTAVAIL), Int(ECONNRESET):
                return true
            default:
                break
            }
        }
        let rawMsg = "\(nsError.localizedDescription) \(nsError.userInfo)"
        if containsFakeIpAddress(in: rawMsg) {
            return true
        }
        let lower = rawMsg.lowercased()
        if lower.contains("enetdown")
            || lower.contains("enetunreach")
            || lower.contains("eaddrnotavail")
            || lower.contains("econnreset")
            || lower.contains("network is down")
            || lower.contains("no route to host")
            || lower.contains("can't assign requested address")
            || lower.contains("connection reset by peer")
            || lower.contains("network connection was lost")
        {
            return true
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError,
           matchesDeadTunnelError(underlying, depth: depth + 1)
        {
            return true
        }
        return false
    }

    /// Detects timeout or connect errors consistent with iOS `mDNSResponder` holding a stale
    /// `198.18.x.x` Fake-IP cache entry after VPN shutoff (often surfaced as `-1001 TimedOut`
    /// or `-1004 CannotConnectToHost` instead of `-1003 CannotFindHost`).
    public static func isStaleFakeIpTimeoutOrConnectError(_ error: Error) -> Bool {
        matchesStaleFakeIpTimeoutOrConnect(error as NSError, depth: 0)
    }

    private static func matchesStaleFakeIpTimeoutOrConnect(_ nsError: NSError, depth: Int) -> Bool {
        guard depth < 6 else { return false }
        if nsError.domain == NSURLErrorDomain || nsError.domain == "kCFErrorDomainCFNetwork" {
            switch nsError.code {
            case NSURLErrorTimedOut,
                 NSURLErrorCannotConnectToHost,
                 NSURLErrorNetworkConnectionLost,
                 NSURLErrorCannotLoadFromNetwork:
                return true
            default:
                break
            }
        }
        if nsError.domain == NSPOSIXErrorDomain {
            switch nsError.code {
            case Int(ETIMEDOUT), Int(ENETDOWN), Int(ENETUNREACH), Int(EHOSTUNREACH),
                 Int(EADDRNOTAVAIL), Int(ECONNRESET):
                return true
            default:
                break
            }
        }
        let msg = "\(nsError.localizedDescription) \(nsError.userInfo)"
        if containsFakeIpAddress(in: msg) {
            return true
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError,
           matchesStaleFakeIpTimeoutOrConnect(underlying, depth: depth + 1)
        {
            return true
        }
        return false
    }

    public static func isDnsResolutionError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            if nsError.code == NSURLErrorCannotFindHost
                || nsError.code == NSURLErrorDNSLookupFailed
            {
                return true
            }
        }
        let desc = nsError.localizedDescription.lowercased()
        return desc.contains("cannot find host")
            || desc.contains("could not be found")
            || desc.contains("dns")
            || desc.contains("nodename nor servname")
    }

    // MARK: - Main Send Loop

    public func send(
        _ request: URLRequest,
        maxRedirects: Int = 5,
        followRedirects: Bool = true,
        retryWithDoh: Bool = true,
        retryUaFallback: Bool = false,
        isPrivate: Bool = false,
        storage: IOSStorageManager = .shared
    ) async throws -> (Data, HTTPURLResponse, URL) {
        try Task.checkCancellation()
        guard let initialUrl = request.url else {
            throw MarcoError.invalidFormat("请求缺少 URL")
        }

        if !isPrivate,
           let virtual = NetdiskCredentialSyncBridge.virtualLocalConfigResponse(
               for: initialUrl.absoluteString,
               storage: storage
           ),
           let synthetic = Self.makeVirtualLocalConfigResponse(url: initialUrl, payload: virtual)
        {
            return (virtual.data, synthetic, initialUrl)
        }

        var currentRequest = request
        currentRequest.httpShouldHandleCookies = false
        var currentUrl = initialUrl
        var redirects = 0

        while true {
            try Task.checkCancellation()
            var (data, http) = try await performSingleAttempt(
                currentRequest,
                retryWithDoh: retryWithDoh,
                isPrivate: isPrivate,
                storage: storage
            )

            if retryUaFallback && Self.shouldRetryWithFallbackUa(statusCode: http.statusCode, data: data) {
                let existingUa = currentRequest.value(forHTTPHeaderField: "User-Agent") ?? ""
                for candidateUa in Self.fallbackUserAgents where candidateUa != existingUa {
                    try Task.checkCancellation()
                    var retryReq = currentRequest
                    retryReq.setValue(candidateUa, forHTTPHeaderField: "User-Agent")
                    if let (retryData, retryHttp) = try? await performSingleAttempt(
                        retryReq,
                        retryWithDoh: retryWithDoh,
                        isPrivate: isPrivate,
                        storage: storage
                    ) {
                        data = retryData
                        http = retryHttp
                        if (200...399).contains(retryHttp.statusCode) {
                            currentRequest.setValue(candidateUa, forHTTPHeaderField: "User-Agent")
                            break
                        }
                    }
                }
            }

            let isRedirect = [301, 302, 303, 307, 308].contains(http.statusCode)
            if followRedirects && isRedirect && redirects < maxRedirects {
                let location = Self.headerValue(in: http, named: "location")
                if let location = location,
                   !location.isEmpty,
                   let nextUrl = URL(string: location, relativeTo: currentUrl)?.absoluteURL,
                   let nextScheme = nextUrl.scheme?.lowercased(),
                   (nextScheme == "http"
                       || nextScheme == "https"
                       || (!isPrivate && NetdiskCredentialSyncBridge.isVirtualLocalConfigUrl(nextUrl.absoluteString)))
                {
                    let sameOrigin = Self.isSameOrigin(currentUrl, nextUrl)
                    var nextRequest = URLRequest(
                        url: nextUrl,
                        cachePolicy: currentRequest.cachePolicy,
                        timeoutInterval: currentRequest.timeoutInterval
                    )
                    nextRequest.httpShouldHandleCookies = false

                    let oldMethod = (currentRequest.httpMethod ?? "GET").uppercased()
                    if http.statusCode == 303 || ((http.statusCode == 301 || http.statusCode == 302) && oldMethod == "POST") {
                        nextRequest.httpMethod = "GET"
                        nextRequest.httpBody = nil
                    } else {
                        nextRequest.httpMethod = oldMethod
                        nextRequest.httpBody = currentRequest.httpBody
                    }

                    let downgradingScheme = (currentUrl.scheme?.lowercased() == "https" && nextScheme == "http")
                    if let fields = currentRequest.allHTTPHeaderFields {
                        for (k, v) in fields {
                            let lk = k.lowercased()
                            if !sameOrigin && Self.sensitiveCrossOriginHeaders.contains(lk) {
                                continue
                            }
                            if downgradingScheme && lk == "referer" {
                                continue
                            }
                            if nextRequest.httpMethod == "GET" && (lk == "content-length" || lk == "content-type") {
                                continue
                            }
                            nextRequest.setValue(v, forHTTPHeaderField: k)
                        }
                    }

                    currentRequest = nextRequest
                    currentUrl = nextUrl
                    redirects += 1
                    continue
                }
            }

            if !isPrivate,
               (200...299).contains(http.statusCode),
               currentUrl != initialUrl,
               !NetdiskCredentialSyncBridge.isRemoteNetdiskConfigUrl(currentUrl.absoluteString),
               NetdiskCredentialSyncBridge.isRemoteNetdiskConfigUrl(initialUrl.absoluteString)
            {
                data = NetdiskCredentialSyncBridge.overlayRemoteConfigData(
                    data,
                    urlString: initialUrl.absoluteString,
                    isPrivate: false,
                    storage: storage
                )
            }
            return (data, http, currentUrl)
        }
    }

    // MARK: - Internal Execution

    private static func makeVirtualLocalConfigResponse(
        url: URL,
        payload: VirtualLocalConfigPayload
    ) -> HTTPURLResponse? {
        let headers = [
            "Content-Type": payload.contentType,
            "Content-Length": "\(payload.data.count)",
            "Cache-Control": "no-store",
        ]
        if let resp = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: headers
        ) {
            return resp
        }
        let fallbackUrl = URL(string: "http://127.0.0.1:9978/file/") ?? url
        return HTTPURLResponse(
            url: fallbackUrl,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: headers
        )
    }

    private func applyRemoteConfigOverlayIfNeeded(
        data: Data,
        http: HTTPURLResponse,
        requestUrl: URL,
        isPrivate: Bool,
        storage: IOSStorageManager
    ) -> Data {
        guard !isPrivate, (200...299).contains(http.statusCode) else {
            return data
        }
        let reqUrlStr = requestUrl.absoluteString
        if NetdiskCredentialSyncBridge.isRemoteNetdiskConfigUrl(reqUrlStr) {
            return NetdiskCredentialSyncBridge.overlayRemoteConfigData(
                data,
                urlString: reqUrlStr,
                isPrivate: false,
                storage: storage
            )
        }
        if let respUrlStr = http.url?.absoluteString,
           respUrlStr != reqUrlStr,
           NetdiskCredentialSyncBridge.isRemoteNetdiskConfigUrl(respUrlStr)
        {
            return NetdiskCredentialSyncBridge.overlayRemoteConfigData(
                data,
                urlString: respUrlStr,
                isPrivate: false,
                storage: storage
            )
        }
        return data
    }

    private func performSingleAttempt(
        _ request: URLRequest,
        retryWithDoh: Bool,
        isPrivate: Bool = false,
        storage: IOSStorageManager = .shared
    ) async throws -> (Data, HTTPURLResponse) {
        guard let url = request.url else {
            throw MarcoError.invalidFormat("请求缺少 URL")
        }
        if !isPrivate,
           let virtual = NetdiskCredentialSyncBridge.virtualLocalConfigResponse(
               for: url.absoluteString,
               storage: storage
           ),
           let synthetic = Self.makeVirtualLocalConfigResponse(url: url, payload: virtual)
        {
            return (virtual.data, synthetic)
        }
        let host = url.host ?? ""
        let isLoopback = Self.isLoopbackHost(host)

        let useDirectFirst: Bool = {
            if customSessionInjected || isLoopback { return false }
            stateLock.lock()
            defer { stateLock.unlock() }
            return preferDirect
        }()

        let activeSession = useDirectFirst ? getOrCreateDirectSession() : currentPrimarySession()
        let vpnInactive = !networkCoordinator.isVpnOrProxyActive
        let isPublicHostname = !isLoopback && !host.isEmpty && !DohResolver.isIpLiteral(host)
        let shouldCapFastProbe = !customSessionInjected
            && retryWithDoh
            && vpnInactive
            && isPublicHostname
            && !DohResolver.isPrivateOrLocalHost(host)

        var initialRequest = request
        let baseTimeout = request.timeoutInterval > 0 ? request.timeoutInterval : requestTimeout
        let initialProbeTimeout = shouldCapFastProbe
            ? min(baseTimeout, Self.fastDirectProbeTimeoutSeconds)
            : baseTimeout
        if shouldCapFastProbe {
            initialRequest.timeoutInterval = initialProbeTimeout
        }

        do {
            let (data, resp): (Data, URLResponse)
            if shouldCapFastProbe {
                let reqCopy = initialRequest
                (data, resp) = try await marcoWithHardTimeout(
                    seconds: initialProbeTimeout,
                    timeoutError: { URLError(.timedOut) }
                ) {
                    try await activeSession.marcoData(for: reqCopy)
                }
            } else {
                (data, resp) = try await activeSession.marcoData(for: initialRequest)
            }
            guard let http = resp as? HTTPURLResponse else {
                throw MarcoError.networkFailure("服务器未返回有效的 HTTP 响应")
            }
            let overlaid = applyRemoteConfigOverlayIfNeeded(
                data: data,
                http: http,
                requestUrl: url,
                isPrivate: isPrivate,
                storage: storage
            )
            return (overlaid, http)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            var lastError: Error = error
            var usedDirect = useDirectFirst

            // 1. Dead local proxy, torn-down VPN tunnel (`ENETDOWN`/`ENETUNREACH`/`EADDRNOTAVAIL`/
            //    `ECONNRESET`/`NSURLErrorNetworkConnectionLost`), or stale `198.18.0.0/15` Fake-IP
            //    -> switch immediately to `directSession` (`connectionProxyDictionary = [:]`).
            if !customSessionInjected && !useDirectFirst && !isLoopback
                && Self.isDeadTunnelOrProxyError(targetUrl: url, error: error)
            {
                markPreferDirect()
                usedDirect = true
                let direct = getOrCreateDirectSession()
                var directReq = request
                let directTimeout = shouldCapFastProbe
                    ? min(baseTimeout, Self.fastDirectProbeTimeoutSeconds)
                    : baseTimeout
                if shouldCapFastProbe {
                    directReq.timeoutInterval = directTimeout
                }
                do {
                    let (data, resp): (Data, URLResponse)
                    if shouldCapFastProbe {
                        let reqCopy = directReq
                        (data, resp) = try await marcoWithHardTimeout(
                            seconds: directTimeout,
                            timeoutError: { URLError(.timedOut) }
                        ) {
                            try await direct.marcoData(for: reqCopy)
                        }
                    } else {
                        (data, resp) = try await direct.marcoData(for: directReq)
                    }
                    guard let http = resp as? HTTPURLResponse else {
                        throw MarcoError.networkFailure("服务器未返回有效的 HTTP 响应")
                    }
                    let overlaid = applyRemoteConfigOverlayIfNeeded(
                        data: data,
                        http: http,
                        requestUrl: url,
                        isPrivate: isPrivate,
                        storage: storage
                    )
                    return (overlaid, http)
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    lastError = error
                }
            }

            // 2. Strict-first relaxed TLS retry for third-party CMS/spider/parse hosts
            //    (strictly skipped for GitHub, WebDAV, official netdisk auth/API & AI providers,
            //    and never overrides injected mock URLProtocol sessions).
            if !customSessionInjected
                && Self.allowsRelaxedTls(for: url)
                && Self.isTlsCertificateError(lastError)
            {
                let relaxedSession = usedDirect
                    ? getOrCreateRelaxedTlsDirectSession()
                    : getOrCreateRelaxedTlsSession()
                do {
                    let (data, resp) = try await relaxedSession.marcoData(for: request)
                    guard let http = resp as? HTTPURLResponse else {
                        throw MarcoError.networkFailure("服务器未返回有效的 HTTP 响应")
                    }
                    let overlaid = applyRemoteConfigOverlayIfNeeded(
                        data: data,
                        http: http,
                        requestUrl: url,
                        isPrivate: isPrivate,
                        storage: storage
                    )
                    return (overlaid, http)
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    lastError = error
                }
            }

            // 3. DoH direct-IP escape on DNS failure, explicit `198.18.0.0/15` Fake-IP error,
            //    or VPN-off timeout / cannot-connect (when iOS `mDNSResponder` still serves
            //    a cached `198.18.x.x` Fake-IP that manifests as `-1001 TimedOut` rather than `-1003`).
            let shouldEscapeViaDoh = retryWithDoh
                && isPublicHostname
                && (Self.isDnsResolutionError(lastError)
                    || Self.containsFakeIpError(lastError)
                    || (vpnInactive && Self.isStaleFakeIpTimeoutOrConnectError(lastError)))

            if shouldEscapeViaDoh {
                let dohIps = await dohResolver.resolveViaDohOnly(host: host)
                if !dohIps.isEmpty {
                    let timeout = request.timeoutInterval > 0 ? request.timeoutInterval : 12
                    let (data, http) = try await dohResolver.fetchOverResolvedIp(
                        request: request,
                        ips: dohIps,
                        timeoutSeconds: timeout
                    )
                    let overlaid = applyRemoteConfigOverlayIfNeeded(
                        data: data,
                        http: http,
                        requestUrl: url,
                        isPrivate: isPrivate,
                        storage: storage
                    )
                    return (overlaid, http)
                }
            }

            throw lastError
        }
    }

    private func markPreferDirect() {
        stateLock.lock()
        preferDirect = true
        stateLock.unlock()
    }

    private func getOrCreateDirectSession() -> URLSession {
        stateLock.lock()
        defer { stateLock.unlock() }
        if let existing = directSessionStorage {
            return existing
        }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = requestTimeout
        cfg.timeoutIntervalForResource = resourceTimeout
        cfg.httpShouldSetCookies = false
        cfg.httpCookieAcceptPolicy = .never
        cfg.connectionProxyDictionary = [:]
        let created = URLSession(configuration: cfg, delegate: redirectDelegate, delegateQueue: nil)
        directSessionStorage = created
        return created
    }

    private func getOrCreateRelaxedTlsSession() -> URLSession {
        stateLock.lock()
        defer { stateLock.unlock() }
        if let existing = relaxedTlsSessionStorage {
            return existing
        }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = requestTimeout
        cfg.timeoutIntervalForResource = resourceTimeout
        cfg.httpShouldSetCookies = false
        cfg.httpCookieAcceptPolicy = .never
        let created = URLSession(configuration: cfg, delegate: relaxedTlsDelegate, delegateQueue: nil)
        relaxedTlsSessionStorage = created
        return created
    }

    private func getOrCreateRelaxedTlsDirectSession() -> URLSession {
        stateLock.lock()
        defer { stateLock.unlock() }
        if let existing = relaxedTlsDirectSessionStorage {
            return existing
        }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = requestTimeout
        cfg.timeoutIntervalForResource = resourceTimeout
        cfg.httpShouldSetCookies = false
        cfg.httpCookieAcceptPolicy = .never
        cfg.connectionProxyDictionary = [:]
        let created = URLSession(configuration: cfg, delegate: relaxedTlsDelegate, delegateQueue: nil)
        relaxedTlsDirectSessionStorage = created
        return created
    }

    public static func shouldRetryWithFallbackUa(statusCode: Int, data: Data) -> Bool {
        _ = data
        return statusCode == 403 || statusCode == 406 || statusCode == 418 || statusCode == 503
    }

    private static func headerValue(in response: HTTPURLResponse, named target: String) -> String? {
        let lower = target.lowercased()
        for (k, v) in response.allHeaderFields {
            if String(describing: k).lowercased() == lower {
                return String(describing: v).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }
}

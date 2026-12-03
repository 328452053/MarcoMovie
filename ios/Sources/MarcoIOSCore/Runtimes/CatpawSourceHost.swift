// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import CryptoKit
import Foundation
#if canImport(MarcoNativeBridges)
import MarcoNativeBridges
#endif

public struct CatpawRuntimeStatus: Equatable, Sendable {
    public let available: Bool
    public let started: Bool
    public let exited: Bool
    public let baseUrl: String?

    public init(available: Bool, started: Bool, exited: Bool, baseUrl: String? = nil) {
        self.available = available
        self.started = started
        self.exited = exited
        self.baseUrl = baseUrl
    }
}

public protocol CatpawNativeBridgeTransport: Sendable {
    var isAvailable: Bool { get }
    func start(root: String, script: String, ready: String) throws
    func status() -> (started: Bool, exited: Bool)
}

#if canImport(MarcoNativeBridges)
private final class NativeBridgeCatpawTransport: CatpawNativeBridgeTransport {
    var isAvailable: Bool {
        MMCatpawNativeBridge.isRuntimeAvailable()
    }

    func start(root: String, script: String, ready: String) throws {
        guard isAvailable else {
            throw MarcoError.unsupported("当前构建未包含 CatPaw Node.js 本机运行时，请安装完整版 IPA")
        }
        try MMCatpawNativeBridge.start(withRoot: root, script: script, ready: ready)
    }

    func status() -> (started: Bool, exited: Bool) {
        guard isAvailable else { return (false, false) }
        let dict = MMCatpawNativeBridge.status()
        let started = dict["started"]?.boolValue ?? false
        let exited = dict["exited"]?.boolValue ?? false
        return (started, exited)
    }
}
#endif

private final class UnavailableCatpawTransport: CatpawNativeBridgeTransport {
    var isAvailable: Bool { false }
    func start(root: String, script: String, ready: String) throws {
        throw MarcoError.unsupported("当前构建未包含 CatPaw Node.js 本机运行时")
    }
    func status() -> (started: Bool, exited: Bool) { (false, false) }
}

private final class CatpawTransitionRegistrationBox: @unchecked Sendable {
    private let lock = NSLock()
    private weak var coordinator: NetworkPathTransitionCoordinator?
    private var token: UUID?

    func attach(coordinator: NetworkPathTransitionCoordinator, token: UUID) {
        lock.lock()
        self.coordinator = coordinator
        self.token = token
        lock.unlock()
    }

    deinit {
        lock.lock()
        let coord = coordinator
        let tok = token
        coordinator = nil
        token = nil
        lock.unlock()
        if let coord = coord, let tok = tok {
            coord.unregisterTransitionHandler(tok)
        }
    }
}

/// Pure-Swift host managing the embedded NodeMobile (`MMCatpawNativeBridge`) loopback server
/// for `catpaw://` bundles, including asset staging, `ready.json` handshake, `wexfnwconfig.json`
/// netdisk credential sync, and post-background XNU socket rebind recovery.
public actor CatpawSourceHost {
    public static let shared = CatpawSourceHost()

    public typealias BundleSourceFetcher = @Sendable (_ url: String) async throws -> Data

    private let transport: CatpawNativeBridgeTransport
    private let rootDirectory: URL
    private let legacyBundleRootsOverride: [URL]?
    private let customSessionInjected: Bool
    private let transitionRegistration = CatpawTransitionRegistrationBox()
    private var session: URLSession
    private var bundleFetcher: BundleSourceFetcher?
    private var baseUrl: URL?
    private var rebindSeq: Int = 0
    private var networkResetCount: Int = 0
    private var didRunStartupLegacyMigration: Bool = false
    private var inFlightHeals: [String: Task<String, Error>] = [:]
    private var resolvedHashAliases: [String: String] = [:]

    private static func makeLoopbackSession() -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 45
        cfg.httpShouldSetCookies = false
        return URLSession(configuration: cfg)
    }

    public init(
        transport: CatpawNativeBridgeTransport? = nil,
        rootDirectory: URL? = nil,
        session: URLSession? = nil,
        networkCoordinator: NetworkPathTransitionCoordinator = .shared,
        legacyBundleRoots: [URL]? = nil,
        bundleFetcher: BundleSourceFetcher? = nil
    ) {
        if let custom = transport {
            self.transport = custom
        } else {
            #if canImport(MarcoNativeBridges)
            self.transport = NativeBridgeCatpawTransport()
            #else
            self.transport = UnavailableCatpawTransport()
            #endif
        }
        if let customRoot = rootDirectory {
            self.rootDirectory = customRoot
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.rootDirectory = appSupport.appendingPathComponent("MarcoMovie/catpaw", isDirectory: true)
        }
        self.legacyBundleRootsOverride = legacyBundleRoots
        self.bundleFetcher = bundleFetcher
        if let session = session {
            self.session = session
            self.customSessionInjected = ResilientHttpClient.hasCustomUrlProtocol(session) || session.delegate != nil
        } else {
            self.session = Self.makeLoopbackSession()
            self.customSessionInjected = false
        }

        let regBox = self.transitionRegistration
        let tok = networkCoordinator.registerTransitionHandler { [weak self] _ in
            Task.detached(priority: .userInitiated) { [weak self] in
                await self?.resetNetworkPools()
            }
        }
        regBox.attach(coordinator: networkCoordinator, token: tok)
    }

    public func setBundleFetcher(_ fetcher: BundleSourceFetcher?) {
        self.bundleFetcher = fetcher
    }

    public func resolvedBundleHashAlias(for hash: String) -> String? {
        resolvedHashAliases[hash.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()]
    }

    public func sessionIdentityForTesting() -> ObjectIdentifier {
        ObjectIdentifier(session)
    }

    public func networkResetCountForTesting() -> Int {
        networkResetCount
    }

    /// Rotates the Swift loopback `URLSession` and signals the embedded Node.js `host.cjs`
    /// (`POST /<secret>/_reset_network`) to destroy `http.globalAgent`, `https.globalAgent`,
    /// and `undici` idle keep-alive sockets across the main thread and every active worker isolate.
    public func resetNetworkPools() async {
        networkResetCount += 1
        if !customSessionInjected {
            let old = session
            session = Self.makeLoopbackSession()
            old.invalidateAndCancel()
        }
        guard let activeBase = baseUrl,
              let resetUrl = URL(string: "\(activeBase.absoluteString)/_reset_network")
        else {
            return
        }
        let activeSession = session
        var req = URLRequest(url: resetUrl, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 2.0)
        req.httpMethod = "POST"
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data("{}".utf8)
        _ = try? await marcoWithHardTimeout(
            seconds: 2.0,
            timeoutError: { URLError(.timedOut) }
        ) {
            try await activeSession.marcoData(for: req)
        }
    }

    public nonisolated var isRuntimeAvailable: Bool {
        transport.isAvailable
    }

    public func runtimeStatus() -> CatpawRuntimeStatus {
        let st = transport.status()
        return CatpawRuntimeStatus(
            available: transport.isAvailable,
            started: st.started,
            exited: st.exited,
            baseUrl: baseUrl?.absoluteString
        )
    }

    /// Parses `ready.json` (`{"port": 12345, "secret": "<64-hex>", "seq": 1}`) written by `host.cjs`.
    public static func parseReadyJson(_ rawText: String) -> (base: URL, seq: Int)? {
        guard let data = rawText.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let port = (obj["port"] as? NSNumber)?.intValue,
              port > 0 && port < 65536,
              let secret = obj["secret"] as? String,
              secret.count == 64,
              secret.utf8.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) }),
              let url = URL(string: "http://127.0.0.1:\(port)/\(secret)")
        else {
            return nil
        }
        let seq = (obj["seq"] as? NSNumber)?.intValue ?? 0
        return (url, seq)
    }

    /// Syncs clean raw netdisk credentials across all 11 netdisk drives into `tokenm.json`, `token.json`,
    /// `tokentemplate.json`, `wexfnwconfig.json`, `config_center.json` (`root`, `root/TVBox/`, and `<bundle>/state/`),
    /// plus all 11 plain-text credential files and `pan_order.txt`. When the embedded Node runtime is already active,
    /// fires a non-blocking `POST /<secret>/_reload_config` notification so running spiders reload credentials immediately.
    @discardableResult
    public func syncNetdiskConfig(from storage: IOSStorageManager) -> Int {
        let fm = FileManager.default
        let tvboxDirectory = rootDirectory.appendingPathComponent("TVBox", isDirectory: true)
        try? fm.createDirectory(at: rootDirectory, withIntermediateDirectories: true)

        let activeMap = NetdiskCredentialSyncBridge.activeCredentialMap(storage: storage)

        func resolveCleanCredential(
            provider: NetdiskProvider,
            aliases: [String],
            isAli: Bool = false,
            isToken: Bool = false
        ) -> String {
            var candidates: [String] = []
            if let direct = activeMap[provider.rawValue], !direct.isEmpty {
                candidates.append(direct)
            }
            for alias in aliases {
                if let hit = activeMap[alias], !hit.isEmpty {
                    candidates.append(hit)
                }
            }
            let directStored = storage.netdiskCredential(for: provider.rawValue)
            if !directStored.isEmpty {
                candidates.append(directStored)
            }
            for alias in aliases where alias != provider.rawValue {
                let stored = storage.netdiskCredential(for: alias)
                if !stored.isEmpty {
                    candidates.append(stored)
                }
            }
            for raw in candidates {
                let cleaned: String
                if isAli {
                    cleaned = Self.extractCleanAliToken(raw: raw)
                } else if isToken {
                    cleaned = Self.extractCleanToken(raw: raw)
                } else {
                    cleaned = Self.extractCleanCookie(driveKey: provider.rawValue, raw: raw)
                }
                if !cleaned.isEmpty {
                    return cleaned
                }
            }
            return ""
        }

        let quarkCookie = resolveCleanCredential(provider: .quark, aliases: ["quark", "quark_cookie"])
        let ucCookie = resolveCleanCredential(provider: .uc, aliases: ["uc", "uc_cookie"])
        let aliToken = resolveCleanCredential(provider: .ali, aliases: ["ali", "alipan", "aliyundrive", "ali_token"], isAli: true)
        let baiduCookie = resolveCleanCredential(provider: .baidu, aliases: ["baidu", "baidu_cookie"])
        let drive115Cookie = resolveCleanCredential(provider: .drive115, aliases: ["115", "drive115", "115_cookie"])
        let xunleiCookie = resolveCleanCredential(provider: .xunlei, aliases: ["xunlei", "thunder", "xunlei_cookie"])
        let guangyaCookie = resolveCleanCredential(provider: .guangya, aliases: ["guangya", "guangya_cookie"])
        let tianyiCookie = resolveCleanCredential(provider: .tianyi, aliases: ["tianyi", "189", "cloud189", "189_cookie", "tianyi_cookie"])
        let yidongCookie = resolveCleanCredential(provider: .yidong, aliases: ["yidong", "139", "yun139", "139_cookie", "yidong_cookie"])
        let pan123Cookie = resolveCleanCredential(provider: .pan123, aliases: ["123", "pan123", "123pan", "123_cookie", "pan123_cookie"])
        let pikpakToken = resolveCleanCredential(provider: .pikpak, aliases: ["pikpak", "pikpak_token", "pikpak_cookie"], isToken: true)

        let rawOrder = storage.preferences().netdiskDriveOrder
        let order = rawOrder.isEmpty ? NetdiskProvider.defaultOrder.map(\.rawValue) : rawOrder

        let jsonConfigNames = [
            "tokenm.json",
            "token.json",
            "tokentemplate.json",
            "wexfnwconfig.json",
            "config_center.json",
        ]
        let compatFiles: [(String, String)] = [
            ("quark_cookie.txt", quarkCookie),
            ("uc_cookie.txt", ucCookie),
            ("ali_token.txt", aliToken),
            ("token.txt", aliToken),
            ("baidu_cookie.txt", baiduCookie),
            ("115_cookie.txt", drive115Cookie),
            ("xunlei_cookie.txt", xunleiCookie),
            ("guangya_cookie.txt", guangyaCookie),
            ("tianyi_cookie.txt", tianyiCookie),
            ("189_cookie.txt", tianyiCookie),
            ("yidong_cookie.txt", yidongCookie),
            ("139_cookie.txt", yidongCookie),
            ("pan123_cookie.txt", pan123Cookie),
            ("123_cookie.txt", pan123Cookie),
            ("pikpak_token.txt", pikpakToken),
            ("pan_order.txt", order.joined(separator: ",")),
        ]

        let allCredValues = [
            quarkCookie, ucCookie, aliToken, baiduCookie, drive115Cookie,
            xunleiCookie, guangyaCookie, tianyiCookie, yidongCookie, pan123Cookie, pikpakToken,
        ]
        let hasAnyCred = allCredValues.contains(where: { !$0.isEmpty }) || !activeMap.isEmpty
        let anyExisting = jsonConfigNames.contains {
            fm.fileExists(atPath: rootDirectory.appendingPathComponent($0).path)
                || fm.fileExists(atPath: tvboxDirectory.appendingPathComponent($0).path)
        } || compatFiles.contains {
            fm.fileExists(atPath: rootDirectory.appendingPathComponent($0.0).path)
                || fm.fileExists(atPath: tvboxDirectory.appendingPathComponent($0.0).path)
        }
        if !hasAnyCred && !anyExisting {
            return 0
        }
        try? fm.createDirectory(at: tvboxDirectory, withIntermediateDirectories: true)

        var payload = NetdiskCredentialSyncBridge.buildCombinedConfigObject(storage: storage)
        var panObj = (payload["pan"] as? [String: Any]) ?? [:]
        func mergePan(_ key: String, entries: [String: String]) {
            var existing = (panObj[key] as? [String: Any]) ?? [:]
            for (k, v) in entries {
                existing[k] = v
            }
            panObj[key] = existing
        }
        mergePan("quark", entries: ["cookie": quarkCookie, "token": quarkCookie])
        mergePan("uc", entries: ["cookie": ucCookie, "token": ucCookie])
        mergePan("baidu", entries: ["cookie": baiduCookie, "token": baiduCookie])
        mergePan("ali", entries: ["token": aliToken, "cookie": aliToken])
        mergePan("115", entries: ["cookie": drive115Cookie, "token": drive115Cookie])
        mergePan("xunlei", entries: ["cookie": xunleiCookie, "token": xunleiCookie])
        mergePan("guangya", entries: ["cookie": guangyaCookie, "token": guangyaCookie])
        mergePan("tianyi", entries: ["cookie": tianyiCookie, "token": tianyiCookie])
        mergePan("189", entries: ["cookie": tianyiCookie, "token": tianyiCookie])
        mergePan("yidong", entries: ["cookie": yidongCookie, "token": yidongCookie])
        mergePan("139", entries: ["cookie": yidongCookie, "token": yidongCookie])
        mergePan("123", entries: ["cookie": pan123Cookie, "token": pan123Cookie])
        mergePan("pan123", entries: ["cookie": pan123Cookie, "token": pan123Cookie])
        mergePan("pikpak", entries: ["token": pikpakToken, "cookie": pikpakToken])
        payload["pan"] = panObj
        payload["order"] = order
        payload["panOrder"] = order.joined(separator: ",")

        var bundleStateDirs: [URL] = []
        if let children = try? fm.contentsOfDirectory(
            at: rootDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for child in children {
                let isDir = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                guard isDir, child.lastPathComponent != "TVBox" else { continue }
                let stateDir = child.appendingPathComponent("state", isDirectory: true)
                var stateIsDir: ObjCBool = false
                if fm.fileExists(atPath: stateDir.path, isDirectory: &stateIsDir), stateIsDir.boolValue {
                    bundleStateDirs.append(stateDir)
                }
            }
        }

        let allTargetDirs = [rootDirectory, tvboxDirectory] + bundleStateDirs
        var syncedFileCount = 0

        if JSONSerialization.isValidJSONObject(payload),
           let jsonData = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        {
            var lineData = jsonData
            lineData.append(0x0A)
            for dir in allTargetDirs {
                for name in jsonConfigNames {
                    let target = dir.appendingPathComponent(name)
                    if (try? lineData.write(to: target, options: [.atomic])) != nil {
                        syncedFileCount += 1
                    }
                }
            }
        }

        for (fileName, value) in compatFiles {
            for dir in allTargetDirs {
                let fileUrl = dir.appendingPathComponent(fileName)
                if value.isEmpty {
                    if fm.fileExists(atPath: fileUrl.path) {
                        try? fm.removeItem(at: fileUrl)
                    }
                } else {
                    if (try? Data(value.utf8).write(to: fileUrl, options: [.atomic])) != nil {
                        syncedFileCount += 1
                    }
                }
            }
        }

        if let activeBase = baseUrl,
           let reloadUrl = URL(string: "\(activeBase.absoluteString)/_reload_config")
        {
            let sessionRef = self.session
            Task.detached(priority: .utility) {
                var req = URLRequest(url: reloadUrl, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 2.0)
                req.httpMethod = "POST"
                req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
                req.httpBody = Data("{}".utf8)
                _ = try? await sessionRef.marcoData(for: req)
            }
        }

        return syncedFileCount
    }

    private static func extractCleanCookie(driveKey: String, raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let clean = NetdiskSessionValidator.extractCleanCredential(driveKey: driveKey, credential: trimmed)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !clean.isEmpty && !(clean.hasPrefix("{") && clean.hasSuffix("}")) {
            return clean
        }
        if trimmed.hasPrefix("{"),
           let data = trimmed.data(using: .utf8),
           let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        {
            let fields = ["cookie", "token", "refresh_token", "refreshToken", "access_token", "accessToken", "authorization"]
            for field in fields {
                if let val = (json[field] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !val.isEmpty,
                   !(val.hasPrefix("{") && val.hasSuffix("}"))
                {
                    return val
                }
            }
            return ""
        }
        let extracted = NetdiskSessionValidator.extractCookieHeader(driveKey: driveKey, credential: trimmed)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if extracted.hasPrefix("{") && extracted.hasSuffix("}") {
            return ""
        }
        return extracted
    }

    private static func extractCleanToken(raw: String) -> String {
        var candidate = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty else { return "" }
        if candidate.hasPrefix("{"),
           let data = candidate.data(using: .utf8),
           let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        {
            candidate = (
                (json["token"] as? String)
                    ?? (json["refresh_token"] as? String)
                    ?? (json["refreshToken"] as? String)
                    ?? (json["access_token"] as? String)
                    ?? (json["accessToken"] as? String)
                    ?? (json["authorization"] as? String)
                    ?? (json["cookie"] as? String)
                    ?? ""
            ).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if candidate.hasPrefix("{") && candidate.hasSuffix("}") {
            return ""
        }
        return candidate
    }

    private static func extractCleanAliToken(raw: String) -> String {
        var candidate = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty else { return "" }
        if candidate.hasPrefix("{"),
           let data = candidate.data(using: .utf8),
           let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        {
            candidate = (
                (json["token"] as? String)
                    ?? (json["refresh_token"] as? String)
                    ?? (json["refreshToken"] as? String)
                    ?? (json["cookie"] as? String)
                    ?? ""
            ).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let clean = NetdiskSessionValidator.extractAliRefreshToken(from: candidate) {
            return clean
        }
        if candidate.lowercased().hasPrefix("ali_token=") {
            candidate = String(candidate.dropFirst("ali_token=".count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if candidate.hasPrefix("{") && candidate.hasSuffix("}") {
            return ""
        }
        return candidate
    }

    /// Returns `true` when `code` is a packaged CatPawJS server bundle (`index.cjs` / `index.js`).
    public static func isBundle(_ code: String) -> Bool {
        code.contains("catServerFactory") && code.contains("catDartServerPort")
    }

    /// Validates whether `value` is a canonical 64-character lowercase SHA-256 hex digest.
    public static func isValidBundleHash(_ value: String) -> Bool {
        let lower = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard lower.count == 64 else { return false }
        return lower.utf8.allSatisfy { ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) }
    }

    public static func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func md5Hex(_ data: Data) -> String {
        let digest = Insecure.MD5.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// If `rawUrl` points to a `.md5` companion file (e.g. `.../index.js.md5` or `.../index.cjs.md5`),
    /// returns the sibling script URL with the trailing `.md5` suffix stripped; otherwise `nil`.
    public static func deriveMd5CompanionScriptUrl(from rawUrl: String) -> String? {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if var comps = URLComponents(string: trimmed) {
            let path = comps.percentEncodedPath
            guard path.lowercased().hasSuffix(".md5") else { return nil }
            let strippedPath = String(path.dropLast(4))
            guard !strippedPath.isEmpty && strippedPath != "/" else { return nil }
            comps.percentEncodedPath = strippedPath
            return comps.string
        }
        guard trimmed.lowercased().hasSuffix(".md5") else { return nil }
        let stripped = String(trimmed.dropLast(4))
        return stripped.isEmpty ? nil : stripped
    }

    /// Parses a 32-hex lowercase MD5 digest from the first whitespace-delimited token of `rawText`.
    public static func parseMd5Digest(_ rawText: String) -> String? {
        let cleaned = rawText
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        let firstToken = cleaned.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).first.map(String.init) ?? ""
        let lower = firstToken.lowercased()
        guard lower.count == 32 else { return nil }
        guard lower.utf8.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) }) else {
            return nil
        }
        return lower
    }

    /// Returns candidate legacy CatPaw bundle roots under Application Support for transparent sandbox migration:
    /// 1. `<Application Support>/catpaw`
    /// 2. `<Application Support>/<bundleId>/catpaw` (and canonical `com.pilipala.marcoMovie/catpaw`)
    /// 3. `<Application Support>/data/catpaw`
    public static func defaultLegacyBundleRoots(
        applicationSupportDirectory: URL? = nil,
        bundleIdentifier: String? = Bundle.main.bundleIdentifier
    ) -> [URL] {
        guard let appSupport = applicationSupportDirectory
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else {
            return []
        }
        var candidates: [URL] = [
            appSupport.appendingPathComponent("catpaw", isDirectory: true),
        ]
        if let bid = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines), !bid.isEmpty {
            candidates.append(
                appSupport
                    .appendingPathComponent(bid, isDirectory: true)
                    .appendingPathComponent("catpaw", isDirectory: true)
            )
        }
        candidates.append(
            appSupport
                .appendingPathComponent("com.pilipala.marcoMovie", isDirectory: true)
                .appendingPathComponent("catpaw", isDirectory: true)
        )
        candidates.append(
            appSupport
                .appendingPathComponent("data", isDirectory: true)
                .appendingPathComponent("catpaw", isDirectory: true)
        )
        var seen = Set<String>()
        var deduped: [URL] = []
        for url in candidates {
            let key = url.standardizedFileURL.path
            if seen.insert(key).inserted {
                deduped.append(url)
            }
        }
        return deduped
    }

    /// Verifies that a CatPaw endpoint/proxy path contains no path traversal (`..` / `.`),
    /// backslashes, NUL bytes, or ASCII control characters (raw or percent-decoded).
    public static func hasSafeProxyPath(_ rawPath: String) -> Bool {
        guard !rawPath.isEmpty else { return false }
        let lower = rawPath.lowercased()
        if lower.contains("%00") || lower.contains("%5c") {
            return false
        }
        func hasUnsafeChars(_ str: String) -> Bool {
            for b in str.utf8 {
                if b <= 0x1F || b == 0x7F || b == 0x5C {
                    return true
                }
            }
            return false
        }
        if hasUnsafeChars(rawPath) { return false }
        for rawSeg in rawPath.split(separator: "/", omittingEmptySubsequences: false) {
            let segStr = String(rawSeg)
            if segStr == "." || segStr == ".." {
                return false
            }
            guard let decoded = segStr.removingPercentEncoding else {
                return false
            }
            if hasUnsafeChars(decoded) { return false }
            for sub in decoded.split(separator: "/", omittingEmptySubsequences: false) {
                if sub == "." || sub == ".." {
                    return false
                }
            }
        }
        return true
    }

    /// Synchronously resolves a `catpaw://<hash>/...`, stale `http://127.0.0.1:<oldPort>/<oldSecret>/<hash>/...`,
    /// or relative CatPaw proxy path (`/proxy?...`, `/api/proxy?...`, `/spider/.../proxy/...`, `/videos/...`, `/stream/...`)
    /// to an active loopback URL rooted at `activeBaseUrl`. Returns `nil` if `rawUrl` is not a CatPaw proxy URL.
    public static func resolveLocalProxyUrlSync(
        _ rawUrl: String,
        activeBaseUrl: URL,
        defaultBundleHash: String? = nil
    ) -> String? {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let baseRaw = activeBaseUrl.absoluteString
        let baseStr = baseRaw.hasSuffix("/") ? String(baseRaw.dropLast()) : baseRaw
        let lower = trimmed.lowercased()

        // 1. `catpaw://<64-hex>/<path>[?<query>]`
        if lower.hasPrefix("catpaw://") {
            guard let comps = URLComponents(string: trimmed),
                  let host = comps.host?.lowercased(),
                  isValidBundleHash(host)
            else {
                return nil
            }
            let encodedPath = comps.percentEncodedPath.isEmpty ? "/" : comps.percentEncodedPath
            guard hasSafeProxyPath(encodedPath), hasSafeProxyPath(comps.path.isEmpty ? "/" : comps.path) else {
                return nil
            }
            var out = "\(baseStr)/\(host)\(encodedPath.hasPrefix("/") ? encodedPath : "/\(encodedPath)")"
            if let query = comps.percentEncodedQuery, !query.isEmpty {
                out += "?\(query)"
            }
            return out
        }

        // 2. Stale loopback `http://127.0.0.1:<port>/<64-hex-secret>/<64-hex-hash>/<tail>` (or `localhost`)
        if lower.hasPrefix("http://127.0.0.1:") || lower.hasPrefix("http://localhost:") {
            guard let comps = URLComponents(string: trimmed) else { return nil }
            let encodedPath = comps.percentEncodedPath
            let segments = encodedPath.split(separator: "/", omittingEmptySubsequences: true)
            guard segments.count >= 3 else { return nil }
            let seg0 = String(segments[0]).lowercased()
            let seg1 = String(segments[1]).lowercased()
            guard isValidBundleHash(seg0), isValidBundleHash(seg1) else {
                return nil
            }
            let prefixToDrop = "/\(segments[0])/\(segments[1])"
            let tail: String
            if encodedPath.hasPrefix(prefixToDrop) {
                let rem = String(encodedPath.dropFirst(prefixToDrop.count))
                tail = rem.isEmpty ? "/" : rem
            } else {
                tail = "/" + segments.dropFirst(2).joined(separator: "/")
            }
            guard hasSafeProxyPath(tail) else { return nil }
            var out = "\(baseStr)/\(seg1)\(tail.hasPrefix("/") ? tail : "/\(tail)")"
            if let query = comps.percentEncodedQuery, !query.isEmpty {
                out += "?\(query)"
            }
            return out
        }

        // 3. Relative CatPaw proxy paths (`/proxy?...`, `/api/proxy?...`, `/spider/.../proxy/...`, `/<hash>/...`, `/videos/...`, `/stream/...`)
        if trimmed.hasPrefix("/") {
            let withoutFragment: String
            if let hashIdx = trimmed.firstIndex(of: "#") {
                withoutFragment = String(trimmed[..<hashIdx])
            } else {
                withoutFragment = trimmed
            }
            let rawPath: String
            let querySuffix: String
            if let qIdx = withoutFragment.firstIndex(of: "?") {
                rawPath = String(withoutFragment[..<qIdx])
                querySuffix = String(withoutFragment[qIdx...])
            } else {
                rawPath = withoutFragment
                querySuffix = ""
            }
            guard hasSafeProxyPath(rawPath) else { return nil }

            let segments = rawPath.split(separator: "/", omittingEmptySubsequences: true)
            if let first = segments.first, isValidBundleHash(String(first).lowercased()), segments.count >= 2 {
                let firstLower = String(first).lowercased()
                let tailStart = "/\(first)"
                let tail = rawPath.hasPrefix(tailStart) ? String(rawPath.dropFirst(tailStart.count)) : ("/" + segments.dropFirst().joined(separator: "/"))
                guard hasSafeProxyPath(tail) else { return nil }
                return "\(baseStr)/\(firstLower)\(tail.hasPrefix("/") ? tail : "/\(tail)")\(querySuffix)"
            }

            let lowerPath = rawPath.lowercased()
            let isRelativeCatpawProxy = lowerPath == "/proxy"
                || lowerPath.hasPrefix("/proxy/")
                || lowerPath == "/api/proxy"
                || lowerPath.hasPrefix("/api/proxy/")
                || lowerPath.hasPrefix("/spider/")
                || lowerPath.hasPrefix("/api/spider/")
                || lowerPath.hasPrefix("/videos/")
                || lowerPath == "/stream"
                || lowerPath.hasPrefix("/stream/")
            guard isRelativeCatpawProxy,
                  let defaultHash = defaultBundleHash?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                  isValidBundleHash(defaultHash)
            else {
                return nil
            }
            return "\(baseStr)/\(defaultHash)\(rawPath)\(querySuffix)"
        }

        return nil
    }

    private static func extractTargetHashForProxy(_ rawUrl: String, defaultBundleHash: String?) -> String? {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower.hasPrefix("catpaw://"),
           let comps = URLComponents(string: trimmed),
           let host = comps.host?.lowercased(),
           isValidBundleHash(host)
        {
            return host
        }
        if lower.hasPrefix("http://127.0.0.1:") || lower.hasPrefix("http://localhost:"),
           let comps = URLComponents(string: trimmed)
        {
            let segs = comps.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: true)
            if segs.count >= 3, isValidBundleHash(String(segs[0])), isValidBundleHash(String(segs[1])) {
                return String(segs[1]).lowercased()
            }
        }
        if trimmed.hasPrefix("/") {
            let rawPath = trimmed.split(separator: "?", maxSplits: 1).first.map(String.init) ?? trimmed
            let segs = rawPath.split(separator: "/", omittingEmptySubsequences: true)
            if let first = segs.first, isValidBundleHash(String(first).lowercased()) {
                return String(first).lowercased()
            }
        }
        if let fallback = defaultBundleHash?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           isValidBundleHash(fallback)
        {
            return fallback
        }
        return nil
    }

    /// Normalizes a CatPaw `/<bundleHash>/t4` JSON payload into standard TVBox config JSON (`{"sites": [...]}`),
    /// rewriting site APIs to `catpaw://<bundleHash>/api/...`, enforcing `"paw_"` key prefix & `type: 4`,
    /// and preserving optional `spider`/`lives`/`parses`/`rules`/`ads` entries.
    public static func normalizeT4Config(_ rawT4: String, bundleHash: String) throws -> String {
        let lowerHash = bundleHash.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard isValidBundleHash(lowerHash) else {
            throw MarcoError.invalidFormat("无效的 CatPaw Bundle Hash")
        }
        guard let data = rawT4.data(using: .utf8),
              let configObj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let rawSites = configObj["sites"] as? [Any]
        else {
            throw MarcoError.invalidFormat("CatPaw 没有返回线路列表")
        }

        func normalizeSiteApi(_ rawApi: String) -> (api: String, path: String)? {
            let trimmed = rawApi.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            let lower = trimmed.lowercased()

            if lower.hasPrefix("catpaw://") {
                guard let comps = URLComponents(string: trimmed),
                      let host = comps.host?.lowercased(),
                      host == lowerHash
                else {
                    return nil
                }
                let encodedPath = comps.percentEncodedPath
                guard encodedPath.hasPrefix("/api/"), hasSafeProxyPath(encodedPath), hasSafeProxyPath(comps.path) else {
                    return nil
                }
                var full = "catpaw://\(lowerHash)\(encodedPath)"
                if let q = comps.percentEncodedQuery, !q.isEmpty {
                    full += "?\(q)"
                }
                return (full, comps.path)
            }

            if lower.hasPrefix("http://127.0.0.1:") || lower.hasPrefix("http://localhost:") {
                guard let comps = URLComponents(string: trimmed) else { return nil }
                let encodedPath = comps.percentEncodedPath
                let segs = encodedPath.split(separator: "/", omittingEmptySubsequences: true)
                let apiTail: String
                if segs.count >= 4, isValidBundleHash(String(segs[0])), String(segs[1]).lowercased() == lowerHash {
                    let dropPrefix = "/\(segs[0])/\(segs[1])"
                    apiTail = encodedPath.hasPrefix(dropPrefix)
                        ? String(encodedPath.dropFirst(dropPrefix.count))
                        : ("/" + segs.dropFirst(2).joined(separator: "/"))
                } else if segs.count >= 3, String(segs[0]).lowercased() == lowerHash {
                    let dropPrefix = "/\(segs[0])"
                    apiTail = encodedPath.hasPrefix(dropPrefix)
                        ? String(encodedPath.dropFirst(dropPrefix.count))
                        : ("/" + segs.dropFirst(1).joined(separator: "/"))
                } else if encodedPath.hasPrefix("/api/") {
                    apiTail = encodedPath
                } else {
                    return nil
                }
                guard apiTail.hasPrefix("/api/"), hasSafeProxyPath(apiTail) else { return nil }
                var full = "catpaw://\(lowerHash)\(apiTail)"
                if let q = comps.percentEncodedQuery, !q.isEmpty {
                    full += "?\(q)"
                }
                return (full, apiTail)
            }

            if trimmed.hasPrefix("/api/") {
                let rawPath: String
                let querySuffix: String
                if let qIdx = trimmed.firstIndex(of: "?") {
                    rawPath = String(trimmed[..<qIdx])
                    querySuffix = String(trimmed[qIdx...])
                } else {
                    rawPath = trimmed
                    querySuffix = ""
                }
                guard hasSafeProxyPath(rawPath) else { return nil }
                return ("catpaw://\(lowerHash)\(rawPath)\(querySuffix)", rawPath)
            }

            return nil
        }

        func normalizeFlagInt(_ value: Any?, defaultValue: Int) -> Int {
            if let b = value as? Bool { return b ? 1 : 0 }
            if let n = value as? NSNumber { return n.intValue != 0 ? 1 : 0 }
            if let s = value as? String {
                let lower = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if lower == "1" || lower == "true" { return 1 }
                if lower == "0" || lower == "false" { return 0 }
            }
            return defaultValue
        }

        var normalizedSites: [[String: Any]] = []
        for item in rawSites {
            guard var row = item as? [String: Any] else { continue }
            guard let rawApi = row["api"] as? String,
                  let resolved = normalizeSiteApi(rawApi)
            else {
                continue
            }
            let rawKey = (row["key"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let baseKey = rawKey.isEmpty ? resolved.path : rawKey
            let normalizedKey = baseKey.hasPrefix("paw_") ? baseKey : "paw_\(baseKey)"
            let rawName = (row["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let normalizedName = rawName.isEmpty ? normalizedKey : rawName

            row["key"] = normalizedKey
            row["name"] = normalizedName
            row["type"] = 4
            row["api"] = resolved.api
            row["searchable"] = normalizeFlagInt(row["searchable"], defaultValue: 1)
            row["quickSearch"] = normalizeFlagInt(row["quickSearch"], defaultValue: 1)
            row["filterable"] = normalizeFlagInt(row["filterable"], defaultValue: 1)
            if row["ext"] == nil || row["ext"] is NSNull {
                row["ext"] = ""
            }
            normalizedSites.append(row)
        }

        guard !normalizedSites.isEmpty else {
            throw MarcoError.invalidFormat("CatPaw 没有可用的本机线路")
        }

        var out: [String: Any] = ["sites": normalizedSites]
        for optionalKey in ["spider", "lives", "parses", "rules", "ads", "wallpaper"] {
            if let val = configObj[optionalKey], !(val is NSNull) {
                out[optionalKey] = val
            }
        }
        let encoded = try JSONSerialization.data(withJSONObject: out, options: [.sortedKeys])
        return String(decoding: encoded, as: UTF8.self)
    }

    /// Scans legacy sandbox directories (`<AppSupport>/catpaw/`, `<AppSupport>/<bundleId>/catpaw/`,
    /// `<AppSupport>/data/catpaw/`) and atomically migrates verified `<64-hex>` CatPaw bundles into `rootDirectory`.
    @discardableResult
    public func migrateLegacyBundlesIfNeeded(legacyRoots: [URL]? = nil) -> Int {
        let roots = legacyRoots ?? legacyBundleRootsOverride ?? Self.defaultLegacyBundleRoots()
        if legacyRoots == nil {
            didRunStartupLegacyMigration = true
        }
        let fm = FileManager.default
        try? fm.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        let selfRootPath = rootDirectory.standardizedFileURL.path

        var migratedCount = 0
        for legacyRoot in roots {
            let legacyPath = legacyRoot.standardizedFileURL.path
            guard legacyPath != selfRootPath else { continue }
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: legacyPath, isDirectory: &isDir), isDir.boolValue else { continue }
            guard let children = try? fm.contentsOfDirectory(
                at: legacyRoot,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }
            for child in children {
                let childIsDir = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                guard childIsDir else { continue }
                let hash = child.lastPathComponent.lowercased()
                guard Self.isValidBundleHash(hash) else { continue }
                if migrateSingleLegacyBundle(hash: hash, from: child) {
                    migratedCount += 1
                }
            }
        }
        return migratedCount
    }

    private func hasLocalStagedBundle(hash: String) -> Bool {
        let fm = FileManager.default
        let bundleDir = rootDirectory.appendingPathComponent(hash, isDirectory: true)
        let indexFile = bundleDir.appendingPathComponent("index.cjs")
        if fm.fileExists(atPath: indexFile.path),
           let bytes = try? Data(contentsOf: indexFile),
           !bytes.isEmpty,
           Self.sha256Hex(bytes) == hash
        {
            return true
        }
        let drpyFile = bundleDir.appendingPathComponent("drpy.json")
        if fm.fileExists(atPath: drpyFile.path),
           let bytes = try? Data(contentsOf: drpyFile),
           !bytes.isEmpty
        {
            return true
        }
        return false
    }

    private func copyLegacyStateDirectory(from legacyBundleDir: URL, to targetBundleDir: URL) {
        let fm = FileManager.default
        let srcState = legacyBundleDir.appendingPathComponent("state", isDirectory: true)
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: srcState.path, isDirectory: &isDir), isDir.boolValue else { return }
        let dstState = targetBundleDir.appendingPathComponent("state", isDirectory: true)
        try? fm.createDirectory(at: dstState, withIntermediateDirectories: true)
        guard let items = try? fm.contentsOfDirectory(
            at: srcState,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        for item in items {
            let isFile = (try? item.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
            guard isFile else { continue }
            let dstFile = dstState.appendingPathComponent(item.lastPathComponent)
            guard !fm.fileExists(atPath: dstFile.path),
                  let data = try? Data(contentsOf: item)
            else {
                continue
            }
            try? data.write(to: dstFile, options: [.atomic])
        }
    }

    private func migrateSingleLegacyBundle(hash: String, from legacyBundleDir: URL) -> Bool {
        let fm = FileManager.default
        let targetDir = rootDirectory.appendingPathComponent(hash, isDirectory: true)
        let targetIndex = targetDir.appendingPathComponent("index.cjs")
        let targetDrpy = targetDir.appendingPathComponent("drpy.json")

        let legacyIndex = legacyBundleDir.appendingPathComponent("index.cjs")
        let legacyDrpy = legacyBundleDir.appendingPathComponent("drpy.json")

        // Case 1: `index.cjs` present in legacy folder — require strict SHA-256 == <64-hex> match.
        if fm.fileExists(atPath: legacyIndex.path) {
            if fm.fileExists(atPath: targetIndex.path),
               let existing = try? Data(contentsOf: targetIndex),
               Self.sha256Hex(existing) == hash
            {
                return false
            }
            guard let bytes = try? Data(contentsOf: legacyIndex),
                  !bytes.isEmpty,
                  bytes.count <= 16 * 1024 * 1024,
                  Self.sha256Hex(bytes) == hash
            else {
                return false
            }
            let targetState = targetDir.appendingPathComponent("state", isDirectory: true)
            do {
                try fm.createDirectory(at: targetState, withIntermediateDirectories: true)
                try bytes.write(to: targetIndex, options: [.atomic])
            } catch {
                return false
            }
            if fm.fileExists(atPath: legacyDrpy.path),
               !fm.fileExists(atPath: targetDrpy.path),
               let drpyBytes = try? Data(contentsOf: legacyDrpy),
               !drpyBytes.isEmpty,
               drpyBytes.count <= 16 * 1024 * 1024,
               (try? JSONSerialization.jsonObject(with: drpyBytes)) != nil
            {
                try? drpyBytes.write(to: targetDrpy, options: [.atomic])
            }
            copyLegacyStateDirectory(from: legacyBundleDir, to: targetDir)
            return true
        }

        // Case 2: `drpy.json` without `index.cjs` — verify valid JSON before copying.
        if fm.fileExists(atPath: legacyDrpy.path) {
            if fm.fileExists(atPath: targetDrpy.path),
               let existing = try? Data(contentsOf: targetDrpy),
               !existing.isEmpty,
               (try? JSONSerialization.jsonObject(with: existing)) != nil
            {
                return false
            }
            guard let drpyBytes = try? Data(contentsOf: legacyDrpy),
                  !drpyBytes.isEmpty,
                  drpyBytes.count <= 16 * 1024 * 1024,
                  (try? JSONSerialization.jsonObject(with: drpyBytes)) != nil
            else {
                return false
            }
            let targetState = targetDir.appendingPathComponent("state", isDirectory: true)
            do {
                try fm.createDirectory(at: targetState, withIntermediateDirectories: true)
                try drpyBytes.write(to: targetDrpy, options: [.atomic])
            } catch {
                return false
            }
            copyLegacyStateDirectory(from: legacyBundleDir, to: targetDir)
            return true
        }

        return false
    }

    /// Checks whether `<hash>` exists under `rootDirectory`, performing lazy per-hash migration
    /// from legacy sandbox directories if it is missing locally.
    public func ensureBundleAvailable(hash: String, legacyRoots: [URL]? = nil) -> Bool {
        let lower = hash.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.isValidBundleHash(lower) else { return false }
        if hasLocalStagedBundle(hash: lower) {
            return true
        }
        let roots = legacyRoots ?? legacyBundleRootsOverride ?? Self.defaultLegacyBundleRoots()
        let fm = FileManager.default
        let selfRootPath = rootDirectory.standardizedFileURL.path
        for legacyRoot in roots {
            guard legacyRoot.standardizedFileURL.path != selfRootPath else { continue }
            let candidateDir = legacyRoot.appendingPathComponent(lower, isDirectory: true)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: candidateDir.path, isDirectory: &isDir), isDir.boolValue {
                if migrateSingleLegacyBundle(hash: lower, from: candidateDir) {
                    return true
                }
            }
        }
        return hasLocalStagedBundle(hash: lower)
    }

    /// Stages a CatPaw bundle script, queries `GET /<sha256>/t4` against the embedded Node runtime,
    /// and returns a normalized standard TVBox JSON string (`{"sites": [...]}`).
    public func installBundle(code: String, storage: IOSStorageManager? = nil) async throws -> String {
        guard Self.isBundle(code) else {
            throw MarcoError.invalidFormat("脚本不是有效的 CatPawJS 服务包")
        }
        let hash = try stageCatpawBundle(code: code)
        let rawT4 = try await callEndpoint(path: "/\(hash)/t4", body: [:], storage: storage)
        return try Self.normalizeT4Config(rawT4, bundleHash: hash)
    }

    /// Resolves a `catpaw://<hash>/...`, stale loopback proxy URL, or relative CatPaw proxy path
    /// into an active loopback URL after ensuring the CatPaw Node runtime is running.
    public func resolveLocalProxyUrl(
        _ rawUrl: String,
        defaultBundleHash: String? = nil,
        storage: IOSStorageManager? = nil
    ) async throws -> String? {
        let dummyBase = URL(string: "http://127.0.0.1:1/\(String(repeating: "0", count: 64))")!
        guard Self.resolveLocalProxyUrlSync(rawUrl, activeBaseUrl: dummyBase, defaultBundleHash: defaultBundleHash) != nil else {
            return nil
        }

        var effectiveRaw = rawUrl
        var effectiveDefaultHash = defaultBundleHash?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let targetHash = Self.extractTargetHashForProxy(rawUrl, defaultBundleHash: effectiveDefaultHash) {
            let resolvedHash = try await resolveOrHealBundleHash(
                targetHash,
                subscriptionId: nil,
                storage: storage,
                fetcher: nil,
                allowMissingForMockSession: customSessionInjected
            )
            if resolvedHash != targetHash {
                effectiveRaw = effectiveRaw.replacingOccurrences(
                    of: targetHash,
                    with: resolvedHash,
                    options: .caseInsensitive
                )
                if effectiveDefaultHash == targetHash {
                    effectiveDefaultHash = resolvedHash
                }
            }
        }

        let activeBase = try await ensureRunning(storage: storage)
        return Self.resolveLocalProxyUrlSync(
            effectiveRaw,
            activeBaseUrl: activeBase,
            defaultBundleHash: effectiveDefaultHash
        )
    }

    /// Returns ordered candidate subscription URLs for self-healing a missing `<missingHash>` bundle.
    public static func candidateSelfHealUrls(
        forMissingHash missingHash: String,
        subscriptionId: String?,
        subscriptions: [SubscriptionEntry]
    ) -> [(url: String, isPrimaryMatch: Bool)] {
        let lowerHash = missingHash.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let targetSubId = subscriptionId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var ordered: [(url: String, isPrimaryMatch: Bool)] = []
        var seen = Set<String>()

        func appendIfHttp(_ raw: String, primary: Bool) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = trimmed.lowercased()
            guard lower.hasPrefix("http://") || lower.hasPrefix("https://") else { return }
            if seen.insert(trimmed).inserted {
                ordered.append((trimmed, primary))
            }
        }

        // Priority 1: Exact subscriptionId match
        if !targetSubId.isEmpty {
            for entry in subscriptions where entry.id == targetSubId {
                appendIfHttp(entry.url, primary: true)
                appendIfHttp(entry.activeDepotUrl, primary: true)
            }
        }

        // Priority 2: Subscription rawContent references `catpaw://<missingHash>`
        if !lowerHash.isEmpty {
            let needle = "catpaw://\(lowerHash)"
            for entry in subscriptions where entry.rawContent.lowercased().contains(needle) {
                appendIfHttp(entry.url, primary: true)
                appendIfHttp(entry.activeDepotUrl, primary: true)
            }
        }

        // Priority 3: Subscriptions whose URL looks like a CatPaw script / `.md5` companion
        func looksLikeCatpawSourceUrl(_ raw: String) -> Bool {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return false }
            let lower = trimmed.lowercased()
            let pathLower = URLComponents(string: trimmed)?.path.lowercased() ?? lower
            return pathLower.hasSuffix(".js")
                || pathLower.hasSuffix(".cjs")
                || pathLower.hasSuffix(".js.md5")
                || pathLower.hasSuffix(".cjs.md5")
                || lower.contains("catpaw")
        }

        for entry in subscriptions {
            if looksLikeCatpawSourceUrl(entry.url) {
                appendIfHttp(entry.url, primary: false)
            }
            if looksLikeCatpawSourceUrl(entry.activeDepotUrl) {
                appendIfHttp(entry.activeDepotUrl, primary: false)
            }
        }

        return ordered
    }

    /// Single-flight self-healing re-downloader when `<rootDirectory>/<hash>/index.cjs` is missing
    /// (even after checking legacy sandbox migration). Concurrent requests for the same `<hash>`
    /// coalesce on the same in-flight task so the upstream bundle is downloaded only once.
    public func healMissingBundleIfNeeded(
        hash: String,
        subscriptionId: String? = nil,
        storage: IOSStorageManager? = nil,
        fetcher: BundleSourceFetcher? = nil
    ) async throws -> String {
        let lower = hash.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.isValidBundleHash(lower) else {
            throw MarcoError.invalidFormat("无效的 CatPaw Bundle Hash")
        }
        if let aliased = resolvedHashAliases[lower], ensureBundleAvailable(hash: aliased) {
            return aliased
        }
        if ensureBundleAvailable(hash: lower) {
            return lower
        }
        if let existingTask = inFlightHeals[lower] {
            return try await existingTask.value
        }

        let task = Task<String, Error> {
            try await self.performBundleSelfHeal(
                missingHash: lower,
                subscriptionId: subscriptionId,
                storage: storage,
                fetcher: fetcher
            )
        }
        inFlightHeals[lower] = task
        defer {
            inFlightHeals.removeValue(forKey: lower)
        }
        return try await task.value
    }

    private func fetchBundleSourceData(
        urlString: String,
        fetcher: BundleSourceFetcher?
    ) async throws -> Data {
        if let activeFetcher = fetcher ?? self.bundleFetcher {
            return try await activeFetcher(urlString)
        }
        guard let url = URL(string: urlString) else {
            throw MarcoError.invalidFormat("无效的 CatPaw 服务包地址：\(urlString)")
        }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = "GET"
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await session.marcoData(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw MarcoError.networkFailure("下载 CatPaw 服务包失败：HTTP \(http.statusCode)")
        }
        return data
    }

    private func performBundleSelfHeal(
        missingHash: String,
        subscriptionId: String?,
        storage: IOSStorageManager?,
        fetcher: BundleSourceFetcher?
    ) async throws -> String {
        let subscriptions = storage?.subscriptions() ?? []
        let candidates = Self.candidateSelfHealUrls(
            forMissingHash: missingHash,
            subscriptionId: subscriptionId,
            subscriptions: subscriptions
        )
        guard !candidates.isEmpty else {
            throw MarcoError.storageError("CatPaw 服务包缺失且未找到可恢复的订阅源")
        }

        var lastError: Error?
        var fallbackAliasedHash: String?

        for candidate in candidates {
            try Task.checkCancellation()
            do {
                let scriptText: String
                if let companionScriptUrl = Self.deriveMd5CompanionScriptUrl(from: candidate.url) {
                    let md5Data = try await fetchBundleSourceData(urlString: candidate.url, fetcher: fetcher)
                    let md5Raw = ConfigDecoder.decodeText(md5Data)
                    guard let expectedMd5 = Self.parseMd5Digest(md5Raw) else {
                        throw MarcoError.invalidFormat("CatPaw MD5 校验文件格式无效")
                    }
                    let scriptData = try await fetchBundleSourceData(urlString: companionScriptUrl, fetcher: fetcher)
                    let actualMd5 = Self.md5Hex(scriptData)
                    guard actualMd5 == expectedMd5 else {
                        throw MarcoError.invalidFormat("CatPaw 服务包 MD5 校验失败（期望 \(expectedMd5)，实际 \(actualMd5)）")
                    }
                    scriptText = ConfigDecoder.decodeText(scriptData)
                } else {
                    let scriptData = try await fetchBundleSourceData(urlString: candidate.url, fetcher: fetcher)
                    scriptText = ConfigDecoder.decodeText(scriptData)
                }

                guard Self.isBundle(scriptText) else {
                    continue
                }
                let stagedHash = try stageCatpawBundle(code: scriptText)
                if stagedHash == missingHash {
                    return stagedHash
                }
                resolvedHashAliases[missingHash] = stagedHash
                if candidate.isPrimaryMatch {
                    return stagedHash
                }
                if fallbackAliasedHash == nil {
                    fallbackAliasedHash = stagedHash
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
            }
        }

        if let fallbackAliasedHash {
            resolvedHashAliases[missingHash] = fallbackAliasedHash
            return fallbackAliasedHash
        }
        throw lastError ?? MarcoError.storageError("CatPaw 服务包自动恢复失败，请手动刷新订阅")
    }

    private func resolveOrHealBundleHash(
        _ requestedHash: String,
        subscriptionId: String?,
        storage: IOSStorageManager?,
        fetcher: BundleSourceFetcher?,
        allowMissingForMockSession: Bool
    ) async throws -> String {
        let lower = requestedHash.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.isValidBundleHash(lower) else {
            return lower
        }
        if let aliased = resolvedHashAliases[lower], ensureBundleAvailable(hash: aliased) {
            return aliased
        }
        if ensureBundleAvailable(hash: lower) {
            return lower
        }
        let hasHealCandidates = !(Self.candidateSelfHealUrls(
            forMissingHash: lower,
            subscriptionId: subscriptionId,
            subscriptions: storage?.subscriptions() ?? []
        ).isEmpty)
        if hasHealCandidates {
            return try await healMissingBundleIfNeeded(
                hash: lower,
                subscriptionId: subscriptionId,
                storage: storage,
                fetcher: fetcher
            )
        }
        if allowMissingForMockSession {
            return lower
        }
        throw MarcoError.storageError("CatPaw 服务包缺失（\(lower.prefix(8))），请刷新订阅后重试")
    }

    /// Stages a CatPaw JS bundle at `<rootDirectory>/<sha256>/index.cjs` and returns its 64-hex `bundleHash`.
    public func stageCatpawBundle(code: String) throws -> String {
        let data = Data(code.utf8)
        guard !data.isEmpty, data.count <= 16 * 1024 * 1024 else {
            throw MarcoError.invalidFormat("CatPaw 服务包为空或超过 16 MB 限制")
        }
        let hash = Self.sha256Hex(data)
        let fm = FileManager.default
        let bundleDir = rootDirectory.appendingPathComponent(hash, isDirectory: true)
        let stateDir = bundleDir.appendingPathComponent("state", isDirectory: true)
        try fm.createDirectory(at: stateDir, withIntermediateDirectories: true)
        let targetFile = bundleDir.appendingPathComponent("index.cjs")
        let needsWrite: Bool = {
            guard fm.fileExists(atPath: targetFile.path),
                  let existing = try? Data(contentsOf: targetFile)
            else {
                return true
            }
            return existing != data
        }()
        if needsWrite {
            try data.write(to: targetFile, options: [.atomic])
        }
        return hash
    }

    /// Stages a DRPY JSON manifest at `<rootDirectory>/<sha256>/drpy.json` and returns its 64-hex `bundleHash`.
    public func stageDrpyManifest(manifestData: Data) throws -> String {
        guard !manifestData.isEmpty, manifestData.count <= 16 * 1024 * 1024 else {
            throw MarcoError.invalidFormat("DRPY 清单为空或超过 16 MB 限制")
        }
        let hash = Self.sha256Hex(manifestData)
        let fm = FileManager.default
        let bundleDir = rootDirectory.appendingPathComponent(hash, isDirectory: true)
        let stateDir = bundleDir.appendingPathComponent("state", isDirectory: true)
        try fm.createDirectory(at: stateDir, withIntermediateDirectories: true)
        let targetFile = bundleDir.appendingPathComponent("drpy.json")
        let needsWrite: Bool = {
            guard fm.fileExists(atPath: targetFile.path),
                  let existing = try? Data(contentsOf: targetFile)
            else {
                return true
            }
            return existing != manifestData
        }()
        if needsWrite {
            try manifestData.write(to: targetFile, options: [.atomic])
        }
        return hash
    }

    /// Parses `<bundleHash>`, endpoint path, and optional `spiderPath` from either `path` or `body["site"]["api"]`.
    public static func resolveBundleRoute(
        path: String,
        body: [String: Any]
    ) -> (bundleHash: String?, endpointPath: String, spiderPath: String?) {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedPath = trimmed.hasPrefix("/") ? trimmed : "/\(trimmed)"

        // 1. Direct `catpaw://<64-hex>/...` path
        if trimmed.lowercased().hasPrefix("catpaw://"),
           let comps = URLComponents(string: trimmed),
           let host = comps.host?.lowercased(),
           isValidBundleHash(host)
        {
            var tail = comps.percentEncodedPath.isEmpty ? "/t4" : comps.percentEncodedPath
            if let query = comps.percentEncodedQuery, !query.isEmpty {
                tail += "?\(query)"
            }
            return (host, tail.hasPrefix("/") ? tail : "/\(tail)", nil)
        }

        // 2. Direct `/<64-hex>/...` path
        let pathSegments = normalizedPath.split(separator: "/", maxSplits: 2, omittingEmptySubsequences: true)
        if let first = pathSegments.first {
            let candidate = String(first).lowercased()
            if isValidBundleHash(candidate) {
                let prefixLen = 1 + first.count
                let remainder = normalizedPath.count > prefixLen
                    ? String(normalizedPath.dropFirst(prefixLen))
                    : "/t4"
                let tail = remainder.hasPrefix("/") ? remainder : "/\(remainder)"
                return (candidate, tail, nil)
            }
        }

        // 3. Extract from `body["site"]` (`catpaw://<64-hex>/api/spider/...`) or explicit `bundleHash`
        var resolvedHash: String?
        var resolvedSpiderPath: String?
        if let bodyHash = (body["bundleHash"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           isValidBundleHash(bodyHash)
        {
            resolvedHash = bodyHash
        }
        if let explicitSpider = (body["spiderPath"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !explicitSpider.isEmpty
        {
            resolvedSpiderPath = explicitSpider
        }

        if let siteDict = body["site"] as? [String: Any] {
            if resolvedHash == nil,
               let siteHash = (siteDict["bundleHash"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
               isValidBundleHash(siteHash)
            {
                resolvedHash = siteHash
            }
            if let siteApi = (siteDict["api"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !siteApi.isEmpty
            {
                if siteApi.lowercased().hasPrefix("catpaw://"),
                   let comps = URLComponents(string: siteApi)
                {
                    if resolvedHash == nil,
                       let host = comps.host?.lowercased(),
                       isValidBundleHash(host)
                    {
                        resolvedHash = host
                    }
                    let apiPath = comps.percentEncodedPath
                    if resolvedSpiderPath == nil, !apiPath.isEmpty, apiPath != "/" {
                        resolvedSpiderPath = apiPath
                    }
                } else if resolvedSpiderPath == nil,
                          (siteApi.hasPrefix("/spider/") || siteApi.hasPrefix("/api/spider/"))
                {
                    resolvedSpiderPath = siteApi
                }
            }
        }

        return (resolvedHash, normalizedPath, resolvedSpiderPath)
    }

    /// Returns `true` ONLY for real transport/socket errors where XNU loopback socket recovery is warranted.
    /// HTTP 4xx/5xx application responses MUST NEVER trigger `recoverLoopback`.
    public static func isLoopbackTransportError(_ error: Error) -> Bool {
        if error is CancellationError { return false }
        if error is MarcoError { return false }
        let nsError = error as NSError
        guard nsError.domain == NSURLErrorDomain else { return false }
        switch nsError.code {
        case NSURLErrorCannotConnectToHost,
             NSURLErrorNetworkConnectionLost,
             NSURLErrorTimedOut,
             NSURLErrorCannotFindHost,
             NSURLErrorNotConnectedToInternet,
             NSURLErrorBadServerResponse:
            return true
        default:
            return false
        }
    }

    private func discoverStagedBundleHash(preferredAlias: String? = nil) -> String? {
        let fm = FileManager.default
        if let alias = preferredAlias?.trimmingCharacters(in: .whitespacesAndNewlines), !alias.isEmpty {
            let aliasScript = rootDirectory.appendingPathComponent(alias, isDirectory: true).appendingPathComponent("index.cjs")
            if fm.fileExists(atPath: aliasScript.path),
               let raw = try? String(contentsOf: aliasScript, encoding: .utf8),
               let staged = try? stageCatpawBundle(code: raw)
            {
                return staged
            }
            let aliasDrpy = rootDirectory.appendingPathComponent(alias, isDirectory: true).appendingPathComponent("drpy.json")
            if fm.fileExists(atPath: aliasDrpy.path),
               let raw = try? Data(contentsOf: aliasDrpy),
               let staged = try? stageDrpyManifest(manifestData: raw)
            {
                return staged
            }
        }
        guard let children = try? fm.contentsOfDirectory(
            at: rootDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        for child in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let name = child.lastPathComponent.lowercased()
            guard Self.isValidBundleHash(name) else { continue }
            let indexFile = child.appendingPathComponent("index.cjs")
            if fm.fileExists(atPath: indexFile.path),
               let bytes = try? Data(contentsOf: indexFile),
               Self.sha256Hex(bytes) == name
            {
                return name
            }
            let drpyFile = child.appendingPathComponent("drpy.json")
            if fm.fileExists(atPath: drpyFile.path),
               let bytes = try? Data(contentsOf: drpyFile),
               Self.sha256Hex(bytes) == name
            {
                return name
            }
        }
        return nil
    }

    /// Ensures the embedded NodeMobile CatPaw host is started and healthy on loopback.
    public func ensureRunning(storage: IOSStorageManager? = nil) async throws -> URL {
        if !didRunStartupLegacyMigration {
            _ = migrateLegacyBundlesIfNeeded()
        }
        if let current = baseUrl, await probeHealth(base: current) {
            return current
        }
        guard transport.isAvailable else {
            throw MarcoError.unsupported("当前构建未包含 CatPaw Node.js 本机运行时，请安装完整版 IPA")
        }

        try FileManager.default.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        try stageBundledAssets()
        if let storage = storage {
            syncNetdiskConfig(from: storage)
        }

        let hostScript = rootDirectory.appendingPathComponent("host.cjs")
        let readyFile = rootDirectory.appendingPathComponent("ready.json")

        let st = transport.status()
        if st.exited {
            baseUrl = nil
            throw MarcoError.scriptExecutionFailed("CatPaw 本机服务已退出，请彻底关闭并重新打开应用")
        }
        if !st.started {
            try? FileManager.default.removeItem(at: readyFile)
            try transport.start(root: rootDirectory.path, script: hostScript.path, ready: readyFile.path)
        }

        let deadline = Date().addingTimeInterval(12.0)
        while Date() < deadline {
            try Task.checkCancellation()
            if FileManager.default.fileExists(atPath: readyFile.path),
               let raw = try? String(contentsOf: readyFile, encoding: .utf8),
               let parsed = Self.parseReadyJson(raw)
            {
                if parsed.seq > rebindSeq { rebindSeq = parsed.seq }
                if await probeHealth(base: parsed.base) {
                    baseUrl = parsed.base
                    return parsed.base
                }
            }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        throw MarcoError.scriptExecutionFailed("CatPaw 本机服务启动超时")
    }

    /// Proactively recovers the loopback socket after iOS background suspension (XNU socket defuncting).
    public func onAppResumed() async {
        guard let current = baseUrl else { return }
        if await probeHealth(base: current) { return }
        _ = try? await recoverLoopback(failedBase: current)
    }

    private func recoverLoopback(failedBase: URL) async throws -> URL {
        let readyFile = rootDirectory.appendingPathComponent("ready.json")
        let rebindFile = rootDirectory.appendingPathComponent("rebind.json")
        rebindSeq += 1
        let targetSeq = rebindSeq
        var body: [String: Any] = ["version": 1, "seq": targetSeq]
        if let port = failedBase.port { body["failedPort"] = port }
        if let data = try? JSONSerialization.data(withJSONObject: body) {
            try? data.write(to: rebindFile, options: [.atomic])
        }

        let deadline = Date().addingTimeInterval(6.0)
        while Date() < deadline {
            try Task.checkCancellation()
            if FileManager.default.fileExists(atPath: readyFile.path),
               let raw = try? String(contentsOf: readyFile, encoding: .utf8),
               let parsed = Self.parseReadyJson(raw),
               (parsed.seq >= targetSeq || parsed.base != failedBase),
               await probeHealth(base: parsed.base)
            {
                if parsed.seq > rebindSeq { rebindSeq = parsed.seq }
                baseUrl = parsed.base
                return parsed.base
            }
            try await Task.sleep(nanoseconds: 35_000_000)
        }
        baseUrl = nil
        throw MarcoError.scriptExecutionFailed("CatPaw 本机服务连接已中断，请重试")
    }

    /// Invokes a CatPaw Spider HTTP endpoint (`home`, `homeVod`, `category`, `detail`, `search`, `play`, `verify`)
    /// or direct bundle route (`/<bundleHash>/t4`, `/<bundleHash>/api/...`).
    public func callEndpoint(
        path: String,
        body: [String: Any],
        storage: IOSStorageManager? = nil,
        subscriptionId: String? = nil,
        isPrivate: Bool? = nil,
        bundleFetcher: BundleSourceFetcher? = nil
    ) async throws -> String {
        let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        let isPrivateRequest: Bool = {
            if let isPrivate, isPrivate { return true }
            if let b = body["isPrivate"] as? Bool, b { return true }
            if let siteDict = body["site"] as? [String: Any],
               let b = siteDict["isPrivate"] as? Bool, b
            {
                return true
            }
            return false
        }()
        let effectiveSubscriptionId: String? = {
            if let sub = subscriptionId?.trimmingCharacters(in: .whitespacesAndNewlines), !sub.isEmpty {
                return sub
            }
            if let sub = (body["subscriptionId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !sub.isEmpty {
                return sub
            }
            if let siteDict = body["site"] as? [String: Any],
               let sub = (siteDict["subscriptionId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !sub.isEmpty
            {
                return sub
            }
            return nil
        }()

        // Respect `site["isPrivate"]` strictly BEFORE virtual local config URL interception.
        if !isPrivateRequest {
            let virtualLookupUrl: String? = {
                if NetdiskCredentialSyncBridge.isVirtualLocalConfigUrl(trimmedPath) {
                    return trimmedPath
                }
                let lower = trimmedPath.lowercased()
                if lower.hasPrefix("/file/") {
                    return "http://127.0.0.1:9978\(trimmedPath)"
                }
                if lower.hasPrefix("file/") {
                    return "http://127.0.0.1:9978/\(trimmedPath)"
                }
                if let bodyUrl = body["url"] as? String,
                   NetdiskCredentialSyncBridge.isVirtualLocalConfigUrl(bodyUrl)
                {
                    return bodyUrl.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                return nil
            }()
            if let lookupUrl = virtualLookupUrl {
                let virtual: VirtualLocalConfigPayload?
                if let storage = storage {
                    virtual = NetdiskCredentialSyncBridge.virtualLocalConfigResponse(for: lookupUrl, storage: storage)
                } else {
                    virtual = NetdiskCredentialSyncBridge.virtualLocalConfigResponse(for: lookupUrl)
                }
                if let virtual = virtual {
                    return ConfigDecoder.decodeText(virtual.data, contentType: virtual.contentType)
                }
            }
        }

        var effectiveBody = body
        var siteAliasHost: String?
        if var siteDict = effectiveBody["site"] as? [String: Any] {
            let siteKey = (siteDict["key"] as? String) ?? ""
            let siteName = (siteDict["name"] as? String) ?? ""
            let siteApi = (siteDict["api"] as? String) ?? ""
            let siteType = (siteDict["type"] as? NSNumber)?.intValue ?? 3
            let siteGroup = (siteDict["group"] as? String) ?? "默认分组"
            let siteIsPrivate = (siteDict["isPrivate"] as? Bool) ?? false
            let siteJar = (siteDict["jar"] as? String) ?? ""
            let siteSpider = (siteDict["spider"] as? String) ?? ""

            if siteApi.lowercased().hasPrefix("catpaw://"),
               let comps = URLComponents(string: siteApi),
               let host = comps.host, !host.isEmpty
            {
                siteAliasHost = host
            }

            let rawExtString: String
            let wasExtDict: Bool
            if let s = siteDict["ext"] as? String {
                rawExtString = s
                wasExtDict = false
            } else if let obj = siteDict["ext"],
                      !(obj is NSNull),
                      JSONSerialization.isValidJSONObject(obj),
                      let d = try? JSONSerialization.data(withJSONObject: obj)
            {
                rawExtString = String(decoding: d, as: UTF8.self)
                wasExtDict = obj is [String: Any]
            } else {
                rawExtString = ""
                wasExtDict = false
            }

            let tempSite = CmsSite(
                key: siteKey,
                name: siteName,
                type: siteType,
                api: siteApi,
                ext: rawExtString,
                rawExtension: rawExtString.isEmpty ? nil : rawExtString,
                jar: siteJar,
                spider: siteSpider,
                group: siteGroup,
                isPrivate: siteIsPrivate
            )
            let injectedSite: CmsSite
            if let storage = storage {
                injectedSite = NetdiskCredentialSyncBridge.injectNetdiskCredentials(into: tempSite, storage: storage)
            } else {
                injectedSite = NetdiskCredentialSyncBridge.injectNetdiskCredentials(into: tempSite)
            }
            let injectedExt: String
            if let raw = injectedSite.rawExtension, !raw.isEmpty {
                injectedExt = (raw == tempSite.rawExtension && injectedSite.ext != tempSite.ext) ? injectedSite.ext : raw
            } else {
                injectedExt = injectedSite.ext
            }
            if wasExtDict,
               let data = injectedExt.data(using: .utf8),
               let parsedObj = try? JSONSerialization.jsonObject(with: data)
            {
                siteDict["ext"] = parsedObj
            } else {
                siteDict["ext"] = injectedExt
            }
            siteDict.removeValue(forKey: "isPrivate")
            effectiveBody["site"] = siteDict
        }

        if !didRunStartupLegacyMigration {
            _ = migrateLegacyBundlesIfNeeded()
        }

        let parsedRoute = Self.resolveBundleRoute(path: trimmedPath, body: effectiveBody)
        var resolvedHash = parsedRoute.bundleHash
        let endpointPath = parsedRoute.endpointPath
        if let sp = parsedRoute.spiderPath, effectiveBody["spiderPath"] == nil {
            effectiveBody["spiderPath"] = sp
        }

        let hostControlRoutes: Set<String> = ["/_reload_config", "/_reset_network", "/_reset", "/_port-bootstrap", "/health"]
        let isHostControl = hostControlRoutes.contains(endpointPath)

        if !isHostControl {
            if resolvedHash == nil {
                if let code = (effectiveBody["code"] as? String) ?? ((effectiveBody["site"] as? [String: Any])?["code"] as? String),
                   !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                {
                    resolvedHash = try stageCatpawBundle(code: code)
                } else if let manifestData = effectiveBody["drpyManifest"] as? Data, !manifestData.isEmpty {
                    resolvedHash = try stageDrpyManifest(manifestData: manifestData)
                } else if let manifestObj = effectiveBody["drpyManifest"],
                          JSONSerialization.isValidJSONObject(manifestObj),
                          let manifestData = try? JSONSerialization.data(withJSONObject: manifestObj)
                {
                    resolvedHash = try stageDrpyManifest(manifestData: manifestData)
                } else {
                    resolvedHash = discoverStagedBundleHash(preferredAlias: siteAliasHost)
                }
            } else if let targetHash = resolvedHash {
                resolvedHash = try await resolveOrHealBundleHash(
                    targetHash,
                    subscriptionId: effectiveSubscriptionId,
                    storage: storage,
                    fetcher: self.bundleFetcher ?? bundleFetcher,
                    allowMissingForMockSession: customSessionInjected
                )
            }
        }
        effectiveBody.removeValue(forKey: "code")
        effectiveBody.removeValue(forKey: "drpyManifest")
        if var siteDict = effectiveBody["site"] as? [String: Any], siteDict["code"] != nil {
            siteDict.removeValue(forKey: "code")
            effectiveBody["site"] = siteDict
        }

        let base = try await ensureRunning(storage: isPrivateRequest ? nil : storage)

        let finalRoutePath: String
        if let hash = resolvedHash {
            finalRoutePath = "/\(hash)\(endpointPath)"
        } else if isHostControl {
            finalRoutePath = endpointPath
        } else {
            throw MarcoError.invalidFormat("CatPaw 站点缺少有效的 64 位 Bundle Hash 或已部署脚本包")
        }

        guard let url = URL(string: base.absoluteString + finalRoutePath) else {
            throw MarcoError.invalidFormat("无效的 CatPaw 接口路径")
        }

        let useGet = endpointPath == "/health"
            || endpointPath == "/t4"
            || endpointPath.hasPrefix("/t4?")
            || ((endpointPath == "/api" || endpointPath.hasPrefix("/api/") || endpointPath.hasPrefix("/api?")) && effectiveBody.isEmpty)

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        req.httpMethod = useGet ? "GET" : "POST"
        if !useGet {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: effectiveBody)
        }

        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await session.marcoData(for: req)
        } catch {
            guard Self.isLoopbackTransportError(error) else {
                throw error
            }
            // Attempt one loopback socket rebind retry strictly on real transport/socket errors
            let recovered = try await recoverLoopback(failedBase: base)
            guard let retryUrl = URL(string: recovered.absoluteString + finalRoutePath) else {
                throw error
            }
            req.url = retryUrl
            (data, resp) = try await session.marcoData(for: req)
        }

        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw MarcoError.scriptExecutionFailed("CatPaw 接口返回 HTTP \(http.statusCode)")
        }
        return String(decoding: data, as: UTF8.self)
    }

    private func probeHealth(base: URL) async -> Bool {
        guard let healthUrl = URL(string: "\(base.absoluteString)/health") else { return false }
        var req = URLRequest(url: healthUrl, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 1.5)
        req.httpMethod = "GET"
        guard let (_, resp) = try? await session.marcoData(for: req),
              let http = resp as? HTTPURLResponse
        else { return false }
        return http.statusCode == 200
    }

    /// Recursively stages all bundled `Resources/catpaw/` files (`host.cjs`, `fetch.cjs`,
    /// `drpy-assets.json`, and every `drpy-*.cjs` / `.js` / `.json` / `.txt` asset) into `rootDirectory`.
    public func stageBundledAssets() throws {
        guard let bundledDir = CatPawAssetLoader.bundledCatpawDirectory() else {
            throw MarcoError.storageError("未找到内置 CatPaw 运行时资源目录 (catpaw/)")
        }

        let fm = FileManager.default
        let sourceRoot = bundledDir.resolvingSymlinksInPath()
        let rootPrefix = sourceRoot.path.hasSuffix("/") ? sourceRoot.path : (sourceRoot.path + "/")

        do {
            try fm.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        } catch {
            throw MarcoError.storageError("无法创建 CatPaw 运行时目录：\(error.localizedDescription)")
        }

        guard let enumerator = fm.enumerator(
            at: sourceRoot,
            includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey],
            options: []
        ) else {
            throw MarcoError.storageError("无法枚举内置 CatPaw 运行时资源目录")
        }

        var stagedFiles = Set<String>()
        while let rawObj = enumerator.nextObject() {
            guard let itemUrl = rawObj as? URL else { continue }
            let resolvedItem = itemUrl.resolvingSymlinksInPath()
            guard resolvedItem.path.hasPrefix(rootPrefix) else { continue }
            let relativePath = String(resolvedItem.path.dropFirst(rootPrefix.count))
            guard !relativePath.isEmpty, resolvedItem.lastPathComponent != ".DS_Store" else { continue }

            let values: URLResourceValues
            do {
                values = try resolvedItem.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
            } catch {
                throw MarcoError.storageError("读取 CatPaw 资源属性失败（\(relativePath)）：\(error.localizedDescription)")
            }

            let targetUrl = rootDirectory.appendingPathComponent(relativePath)
            if values.isDirectory == true {
                do {
                    try fm.createDirectory(at: targetUrl, withIntermediateDirectories: true)
                } catch {
                    throw MarcoError.storageError("创建 CatPaw 资源子目录失败（\(relativePath)）：\(error.localizedDescription)")
                }
                continue
            }

            if values.isRegularFile == true {
                do {
                    try fm.createDirectory(at: targetUrl.deletingLastPathComponent(), withIntermediateDirectories: true)
                    let data = try Data(contentsOf: resolvedItem)
                    let needsWrite: Bool = {
                        guard fm.fileExists(atPath: targetUrl.path),
                              let existing = try? Data(contentsOf: targetUrl)
                        else {
                            return true
                        }
                        return existing != data
                    }()
                    if needsWrite {
                        try data.write(to: targetUrl, options: [.atomic])
                    }
                    stagedFiles.insert(relativePath)
                } catch {
                    throw MarcoError.storageError("复制 CatPaw 资源文件失败（\(relativePath)）：\(error.localizedDescription)")
                }
            }
        }

        let requiredCoreFiles = ["host.cjs", "fetch.cjs", "drpy-assets.json"]
        let missing = requiredCoreFiles.filter { !stagedFiles.contains($0) }
        guard !stagedFiles.isEmpty && missing.isEmpty else {
            let detail = missing.isEmpty ? "目录为空" : "缺少 \(missing.joined(separator: ", "))"
            throw MarcoError.storageError("CatPaw 运行时资源不完整（\(detail)）")
        }
    }
}

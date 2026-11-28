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

/// Pure-Swift host managing the embedded NodeMobile (`MMCatpawNativeBridge`) loopback server
/// for `catpaw://` bundles, including asset staging, `ready.json` handshake, `wexfnwconfig.json`
/// netdisk credential sync, and post-background XNU socket rebind recovery.
public actor CatpawSourceHost {
    public static let shared = CatpawSourceHost()

    private let transport: CatpawNativeBridgeTransport
    private let rootDirectory: URL
    private let session: URLSession
    private var baseUrl: URL?
    private var rebindSeq: Int = 0

    public init(
        transport: CatpawNativeBridgeTransport? = nil,
        rootDirectory: URL? = nil,
        session: URLSession? = nil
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
        if let session = session {
            self.session = session
        } else {
            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = 20
            cfg.timeoutIntervalForResource = 45
            cfg.httpShouldSetCookies = false
            self.session = URLSession(configuration: cfg)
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

    /// Syncs clean raw netdisk credentials into `wexfnwconfig.json`, `config_center.json`,
    /// and legacy compat text files (`quark_cookie.txt`, `uc_cookie.txt`, `baidu_cookie.txt`,
    /// `ali_token.txt`, `pan_order.txt`) inside CatPaw's sandbox directory.
    public func syncNetdiskConfig(from storage: IOSStorageManager) {
        let fm = FileManager.default
        try? fm.createDirectory(at: rootDirectory, withIntermediateDirectories: true)

        let quarkCookie = Self.extractCleanCookie(driveKey: "quark", raw: storage.netdiskCredential(for: "quark"))
        let ucCookie = Self.extractCleanCookie(driveKey: "uc", raw: storage.netdiskCredential(for: "uc"))
        let baiduCookie = Self.extractCleanCookie(driveKey: "baidu", raw: storage.netdiskCredential(for: "baidu"))
        let aliToken = Self.extractCleanAliToken(raw: storage.netdiskCredential(for: "ali"))
        let drive115Cookie = Self.extractCleanCookie(driveKey: "115", raw: storage.netdiskCredential(for: "115"))
        let order = storage.preferences().netdiskDriveOrder

        let cfgUrl = rootDirectory.appendingPathComponent("wexfnwconfig.json")
        let centerUrl = rootDirectory.appendingPathComponent("config_center.json")
        let compatFiles = [
            ("quark_cookie.txt", quarkCookie),
            ("uc_cookie.txt", ucCookie),
            ("baidu_cookie.txt", baiduCookie),
            ("ali_token.txt", aliToken),
            ("pan_order.txt", order.joined(separator: ",")),
        ]

        let hasAnyCred = !quarkCookie.isEmpty || !ucCookie.isEmpty || !baiduCookie.isEmpty || !aliToken.isEmpty || !drive115Cookie.isEmpty
        let anyExisting = fm.fileExists(atPath: cfgUrl.path)
            || fm.fileExists(atPath: centerUrl.path)
            || compatFiles.contains { fm.fileExists(atPath: rootDirectory.appendingPathComponent($0.0).path) }
        if !hasAnyCred && !anyExisting {
            return
        }

        let payload: [String: Any] = [
            "pan": [
                "quark": ["cookie": quarkCookie],
                "uc": ["cookie": ucCookie],
                "baidu": ["cookie": baiduCookie],
                "ali": ["token": aliToken, "cookie": aliToken],
                "115": ["cookie": drive115Cookie],
            ],
            "order": order,
            "panOrder": order.joined(separator: ","),
        ]

        if let jsonData = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]) {
            var lineData = jsonData
            lineData.append(0x0A)
            try? lineData.write(to: cfgUrl, options: [.atomic])
            try? lineData.write(to: centerUrl, options: [.atomic])

            if let children = try? fm.contentsOfDirectory(
                at: rootDirectory,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) {
                for child in children {
                    let isDir = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                    guard isDir else { continue }
                    let stateDir = child.appendingPathComponent("state", isDirectory: true)
                    var stateIsDir: ObjCBool = false
                    if fm.fileExists(atPath: stateDir.path, isDirectory: &stateIsDir), stateIsDir.boolValue {
                        try? lineData.write(to: stateDir.appendingPathComponent("wexfnwconfig.json"), options: [.atomic])
                        try? lineData.write(to: stateDir.appendingPathComponent("config_center.json"), options: [.atomic])
                    }
                }
            }
        }

        for (fileName, value) in compatFiles {
            let fileUrl = rootDirectory.appendingPathComponent(fileName)
            if value.isEmpty {
                if fm.fileExists(atPath: fileUrl.path) {
                    try? fm.removeItem(at: fileUrl)
                }
            } else {
                try? Data(value.utf8).write(to: fileUrl, options: [.atomic])
            }
        }
    }

    private static func extractCleanCookie(driveKey: String, raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let extracted = NetdiskSessionValidator.extractCookieHeader(driveKey: driveKey, credential: trimmed)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if extracted.hasPrefix("{") && extracted.hasSuffix("}") {
            return ""
        }
        return extracted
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

    /// Ensures the embedded NodeMobile CatPaw host is started and healthy on loopback.
    public func ensureRunning(storage: IOSStorageManager? = nil) async throws -> URL {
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

    /// Invokes a CatPaw Spider HTTP endpoint (`home`, `category`, `detail`, `search`, `play`).
    public func callEndpoint(
        path: String,
        body: [String: Any],
        storage: IOSStorageManager? = nil
    ) async throws -> String {
        let base = try await ensureRunning(storage: storage)
        let cleanPath = path.hasPrefix("/") ? path : "/\(path)"
        guard let url = URL(string: base.absoluteString + cleanPath) else {
            throw MarcoError.invalidFormat("无效的 CatPaw 接口路径")
        }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        req.httpMethod = "POST"
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        do {
            let (data, resp) = try await session.marcoData(for: req)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw MarcoError.scriptExecutionFailed("CatPaw 接口返回 HTTP \(http.statusCode)")
            }
            return String(decoding: data, as: UTF8.self)
        } catch {
            // Attempt one loopback socket rebind retry on transport error
            let recovered = try await recoverLoopback(failedBase: base)
            guard let retryUrl = URL(string: recovered.absoluteString + cleanPath) else { throw error }
            req.url = retryUrl
            let (data, resp) = try await session.marcoData(for: req)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw MarcoError.scriptExecutionFailed("CatPaw 接口返回 HTTP \(http.statusCode)")
            }
            return String(decoding: data, as: UTF8.self)
        }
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

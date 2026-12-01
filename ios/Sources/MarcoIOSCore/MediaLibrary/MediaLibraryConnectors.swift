// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation

private final class AllowInvalidCertSessionDelegate: NSObject, URLSessionDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust
        {
            completionHandler(.useCredential, URLCredential(trust: trust))
            return
        }
        completionHandler(.performDefaultHandling, nil)
    }
}

public typealias EmbyAuthResult = ExternalMediaLibraryDispatcher.EmbyAuthResult

/// Unified external media library protocol dispatcher supporting Emby, Jellyfin, Plex,
/// WebDAV media folders, AList/OpenList NAS, SMB2 NAS shares, and local on-device folders.
public enum ExternalMediaLibraryDispatcher {
    public struct EmbyAuthResult: Equatable, Sendable {
        public let userId: String
        public let accessToken: String
        public let serverName: String?

        public init(userId: String, accessToken: String, serverName: String? = nil) {
            self.userId = userId
            self.accessToken = accessToken
            self.serverName = serverName
        }
    }

    public static let embyPrefix = "emby://account/"
    public static let jellyfinPrefix = "jellyfin://account/"
    public static let plexPrefix = "plex://account/"
    public static let webdavPrefix = "webdavlib://account/"
    public static let alistPrefix = "alist://account/"
    public static let smbPrefix = "smbnas://account/"
    public static let localPrefix = "localfile://account/"
    public static let cloudPrefix = "cloudlib://account/"
    public static let folderTag = "media-folder"

    public static let videoExtensions: Set<String> = [
        "mp4", "mkv", "mov", "m4v", "avi", "ts", "m2ts", "flv", "webm", "wmv", "rmvb", "m3u8", "iso",
    ]

    private static let defaultConnectorSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 60
        cfg.httpShouldSetCookies = false
        return URLSession(configuration: cfg)
    }()

    private static let invalidCertDelegate = AllowInvalidCertSessionDelegate()
    private static let insecureTlsSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 60
        cfg.httpShouldSetCookies = false
        return URLSession(configuration: cfg, delegate: invalidCertDelegate, delegateQueue: nil)
    }()

    /// Returns a URLSession trusting self-signed TLS certificates when `allowInvalidCert == true`,
    /// while preserving custom test `URLProtocol` sessions when injected.
    public static func sessionFor(allowInvalidCert: Bool, fallback: URLSession? = nil) -> URLSession {
        let base = fallback ?? defaultConnectorSession
        guard allowInvalidCert else { return base }
        let hasCustomProtocol = (base.configuration.protocolClasses ?? []).contains { cls in
            let name = NSStringFromClass(cls)
            return !name.hasPrefix("_") && !name.hasPrefix("NS")
        }
        if hasCustomProtocol {
            return base
        }
        return insecureTlsSession
    }

    private static func resolvedEmbyToken(for account: EmbyAccount, storage: IOSStorageManager) -> String {
        let inlineToken = account.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if !inlineToken.isEmpty {
            return inlineToken
        }
        return storage.embyAccessToken(forAccountId: account.id)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    public static func isVideoFileName(_ name: String) -> Bool {
        let ext = (name as NSString).pathExtension.lowercased()
        return videoExtensions.contains(ext)
    }

    public static func cleanMediaTitle(_ fileName: String) -> String {
        let decoded = fileName.removingPercentEncoding ?? fileName
        let leaf = (decoded as NSString).lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        let ext = (leaf as NSString).pathExtension.lowercased()
        if videoExtensions.contains(ext) {
            return (leaf as NSString).deletingPathExtension.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return leaf
    }

    public static func home(
        site: CmsSite,
        storage: IOSStorageManager,
        session: URLSession
    ) async throws -> SiteHomePayload {
        if site.api.hasPrefix(embyPrefix) {
            let key = String(site.api.dropFirst(embyPrefix.count))
            guard let account = storage.embyAccounts().first(where: { $0.key == key }) else {
                throw MarcoError.unsupportedSite("未找到对应的 Emby 账号配置")
            }
            let effectiveSession = sessionFor(allowInvalidCert: account.allowInvalidCert, fallback: session)
            let token = resolvedEmbyToken(for: account, storage: storage)
            return try await embyOrJellyfinHome(
                baseUrl: account.baseUrl,
                userId: account.userId,
                token: token,
                isJellyfin: false,
                session: effectiveSession
            )
        }
        if site.api.hasPrefix(jellyfinPrefix) {
            let key = String(site.api.dropFirst(jellyfinPrefix.count))
            guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .jellyfin && $0.key == key }) else {
                throw MarcoError.unsupportedSite("未找到对应的 Jellyfin 账号配置")
            }
            let token = storage.mediaLibrarySecret(for: acc)
            let effectiveSession = sessionFor(allowInvalidCert: acc.allowInvalidCert, fallback: session)
            return try await embyOrJellyfinHome(
                baseUrl: acc.baseUrl,
                userId: acc.userId,
                token: token,
                isJellyfin: true,
                session: effectiveSession
            )
        }
        if site.api.hasPrefix(plexPrefix) {
            let key = String(site.api.dropFirst(plexPrefix.count))
            guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .plex && $0.key == key }) else {
                throw MarcoError.unsupportedSite("未找到对应的 Plex 账号配置")
            }
            let token = storage.mediaLibrarySecret(for: acc)
            let effectiveSession = sessionFor(allowInvalidCert: acc.allowInvalidCert, fallback: session)
            return try await plexHome(baseUrl: acc.baseUrl, token: token, session: effectiveSession)
        }
        if site.api.hasPrefix(webdavPrefix) {
            let key = String(site.api.dropFirst(webdavPrefix.count))
            guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .webdav && $0.key == key }) else {
                throw MarcoError.unsupportedSite("未找到对应的 WebDAV 媒体库配置")
            }
            let pass = storage.mediaLibrarySecret(for: acc)
            let effectiveSession = sessionFor(allowInvalidCert: acc.allowInvalidCert, fallback: session)
            let listing = try await webdavList(account: acc, password: pass, subPath: acc.path, query: "", session: effectiveSession)
            return SiteHomePayload(categories: [CmsCategory(id: acc.path, name: "根目录")], listing: listing)
        }
        if site.api.hasPrefix(alistPrefix) {
            let key = String(site.api.dropFirst(alistPrefix.count))
            guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .alist && $0.key == key }) else {
                throw MarcoError.unsupportedSite("未找到对应的 AList 媒体库配置")
            }
            let token = storage.mediaLibrarySecret(for: acc)
            let effectiveSession = sessionFor(allowInvalidCert: acc.allowInvalidCert, fallback: session)
            let listing = try await alistList(account: acc, token: token, path: acc.path.isEmpty ? "/" : acc.path, page: 1, session: effectiveSession)
            return SiteHomePayload(categories: [CmsCategory(id: acc.path.isEmpty ? "/" : acc.path, name: "根目录")], listing: listing)
        }
        if site.api.hasPrefix(smbPrefix) {
            let key = String(site.api.dropFirst(smbPrefix.count))
            guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .smb2 && $0.key == key }) else {
                throw MarcoError.unsupportedSite("未找到对应的 SMB 共享配置")
            }
            let pass = storage.mediaLibrarySecret(for: acc)
            let listing = try await smbList(account: acc, password: pass, relativePath: acc.path)
            return SiteHomePayload(categories: [CmsCategory(id: acc.path, name: acc.shareName.isEmpty ? "共享目录" : acc.shareName)], listing: listing)
        }
        if site.api.hasPrefix(localPrefix) {
            let key = String(site.api.dropFirst(localPrefix.count))
            guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .local && $0.key == key }) else {
                throw MarcoError.unsupportedSite("未找到对应的本机媒体目录配置")
            }
            let listing = localList(rootPath: acc.path, subPath: "")
            return SiteHomePayload(categories: [CmsCategory(id: "", name: acc.label)], listing: listing)
        }
        if site.api.hasPrefix(cloudPrefix) {
            let key = String(site.api.dropFirst(cloudPrefix.count))
            guard let acc = resolveCloudAccount(key: key, storage: storage) else {
                throw MarcoError.unsupportedSite("未找到对应的个人网盘配置")
            }
            let lib = PersonalNetdiskLibrary(storage: storage, session: session)
            let pageResult = try await lib.listFolder(
                provider: acc.provider,
                folderId: acc.rootFolderId,
                page: 1,
                driveId: acc.driveId
            )
            let listing = cloudPageToListing(pageResult, query: "")
            return SiteHomePayload(
                categories: [CmsCategory(id: acc.rootFolderId, name: acc.displayName)],
                listing: listing
            )
        }
        throw MarcoError.unsupportedSite("不支持的外部媒体库协议")
    }

    public static func list(
        site: CmsSite,
        categoryId: String,
        query: String,
        page: Int,
        storage: IOSStorageManager,
        session: URLSession
    ) async throws -> CmsListing {
        if site.api.hasPrefix(embyPrefix) {
            let key = String(site.api.dropFirst(embyPrefix.count))
            guard let acc = storage.embyAccounts().first(where: { $0.key == key }) else { return CmsListing() }
            let effectiveSession = sessionFor(allowInvalidCert: acc.allowInvalidCert, fallback: session)
            let token = resolvedEmbyToken(for: acc, storage: storage)
            return try await embyOrJellyfinList(
                baseUrl: acc.baseUrl,
                userId: acc.userId,
                token: token,
                parentId: categoryId,
                query: query,
                page: page,
                session: effectiveSession
            )
        }
        if site.api.hasPrefix(jellyfinPrefix) {
            let key = String(site.api.dropFirst(jellyfinPrefix.count))
            guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .jellyfin && $0.key == key }) else { return CmsListing() }
            let effectiveSession = sessionFor(allowInvalidCert: acc.allowInvalidCert, fallback: session)
            return try await embyOrJellyfinList(
                baseUrl: acc.baseUrl,
                userId: acc.userId,
                token: storage.mediaLibrarySecret(for: acc),
                parentId: categoryId,
                query: query,
                page: page,
                session: effectiveSession
            )
        }
        if site.api.hasPrefix(plexPrefix) {
            let key = String(site.api.dropFirst(plexPrefix.count))
            guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .plex && $0.key == key }) else { return CmsListing() }
            let effectiveSession = sessionFor(allowInvalidCert: acc.allowInvalidCert, fallback: session)
            return try await plexList(
                baseUrl: acc.baseUrl,
                token: storage.mediaLibrarySecret(for: acc),
                sectionKey: categoryId,
                query: query,
                session: effectiveSession
            )
        }
        if site.api.hasPrefix(webdavPrefix) {
            let key = String(site.api.dropFirst(webdavPrefix.count))
            guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .webdav && $0.key == key }) else { return CmsListing() }
            let effectiveSession = sessionFor(allowInvalidCert: acc.allowInvalidCert, fallback: session)
            return try await webdavList(
                account: acc,
                password: storage.mediaLibrarySecret(for: acc),
                subPath: categoryId,
                query: query,
                session: effectiveSession
            )
        }
        if site.api.hasPrefix(alistPrefix) {
            let key = String(site.api.dropFirst(alistPrefix.count))
            guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .alist && $0.key == key }) else { return CmsListing() }
            let effectiveSession = sessionFor(allowInvalidCert: acc.allowInvalidCert, fallback: session)
            return try await alistList(
                account: acc,
                token: storage.mediaLibrarySecret(for: acc),
                path: categoryId.isEmpty ? "/" : categoryId,
                page: page,
                session: effectiveSession
            )
        }
        if site.api.hasPrefix(smbPrefix) {
            let key = String(site.api.dropFirst(smbPrefix.count))
            guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .smb2 && $0.key == key }) else { return CmsListing() }
            return try await smbList(account: acc, password: storage.mediaLibrarySecret(for: acc), relativePath: categoryId)
        }
        if site.api.hasPrefix(localPrefix) {
            let key = String(site.api.dropFirst(localPrefix.count))
            guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .local && $0.key == key }) else { return CmsListing() }
            return localList(rootPath: acc.path, subPath: categoryId)
        }
        if site.api.hasPrefix(cloudPrefix) {
            let key = String(site.api.dropFirst(cloudPrefix.count))
            guard let acc = resolveCloudAccount(key: key, storage: storage) else { return CmsListing() }
            let targetFolder = categoryId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? acc.rootFolderId
                : categoryId.trimmingCharacters(in: .whitespacesAndNewlines)
            let lib = PersonalNetdiskLibrary(storage: storage, session: session)
            let pageResult = try await lib.listFolder(
                provider: acc.provider,
                folderId: targetFolder,
                page: max(1, page),
                driveId: acc.driveId
            )
            return cloudPageToListing(pageResult, query: query)
        }
        return CmsListing()
    }

    public static func detail(
        site: CmsSite,
        fallback: CmsVideo,
        storage: IOSStorageManager,
        session: URLSession
    ) async throws -> CmsVideo {
        if site.api.hasPrefix(embyPrefix) {
            let key = String(site.api.dropFirst(embyPrefix.count))
            guard let acc = storage.embyAccounts().first(where: { $0.key == key }) else { return fallback }
            let effectiveSession = sessionFor(allowInvalidCert: acc.allowInvalidCert, fallback: session)
            let token = resolvedEmbyToken(for: acc, storage: storage)
            return try await embyOrJellyfinDetail(
                baseUrl: acc.baseUrl,
                userId: acc.userId,
                token: token,
                fallback: fallback,
                scheme: "mmemby",
                accountKey: key,
                session: effectiveSession
            )
        }
        if site.api.hasPrefix(jellyfinPrefix) {
            let key = String(site.api.dropFirst(jellyfinPrefix.count))
            guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .jellyfin && $0.key == key }) else { return fallback }
            let effectiveSession = sessionFor(allowInvalidCert: acc.allowInvalidCert, fallback: session)
            return try await embyOrJellyfinDetail(
                baseUrl: acc.baseUrl,
                userId: acc.userId,
                token: storage.mediaLibrarySecret(for: acc),
                fallback: fallback,
                scheme: "mmjellyfin",
                accountKey: key,
                session: effectiveSession
            )
        }
        if site.api.hasPrefix(plexPrefix) {
            let key = String(site.api.dropFirst(plexPrefix.count))
            guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .plex && $0.key == key }) else { return fallback }
            let token = storage.mediaLibrarySecret(for: acc)
            let effectiveSession = sessionFor(allowInvalidCert: acc.allowInvalidCert, fallback: session)
            return try await plexDetail(
                baseUrl: acc.baseUrl,
                token: token,
                fallback: fallback,
                session: effectiveSession
            )
        }
        if site.api.hasPrefix(cloudPrefix) {
            if !fallback.lines.isEmpty && fallback.lines.contains(where: { !$0.episodes.isEmpty }) {
                return fallback
            }
            let key = String(site.api.dropFirst(cloudPrefix.count))
            guard let acc = resolveCloudAccount(key: key, storage: storage), !fallback.id.isEmpty else {
                return fallback
            }
            let playUrl = buildCloudEpisodeUrl(
                provider: acc.provider,
                fileId: fallback.id,
                name: fallback.title,
                driveId: acc.driveId
            )
            let epTitle = fallback.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let line = CmsLine(
                name: "\(acc.provider.displayName)原画",
                episodes: [CmsEpisode(name: epTitle.isEmpty ? "正片" : epTitle, url: playUrl)]
            )
            return CmsVideo(
                id: fallback.id,
                title: fallback.title,
                poster: fallback.poster,
                remarks: fallback.remarks,
                year: fallback.year,
                area: fallback.area,
                actor: fallback.actor,
                director: fallback.director,
                description: fallback.description,
                tag: fallback.tag,
                doubanScore: fallback.doubanScore,
                rtScore: fallback.rtScore,
                lines: [line],
                sourceWarnings: fallback.sourceWarnings,
                backdropUrl: fallback.backdropUrl,
                logoUrl: fallback.logoUrl
            )
        }
        return fallback
    }

    public static func resolve(
        site: CmsSite,
        episode: CmsEpisode,
        storage: IOSStorageManager,
        session: URLSession,
        rangeProxy: NetdiskRangeProxyServer? = nil,
        headerProxy: LocalHeaderProxyServer? = nil
    ) async throws -> CmsEpisode {
        let lower = episode.url.lowercased()
        if lower.hasPrefix("mmemby://play?") || lower.hasPrefix("mmjellyfin://play?") {
            let isJf = lower.hasPrefix("mmjellyfin://")
            guard let comps = URLComponents(string: episode.url),
                  let key = comps.queryItems?.first(where: { $0.name == "key" })?.value,
                  let itemId = comps.queryItems?.first(where: { $0.name == "id" })?.value
            else { return episode }
            let baseUrl: String
            let token: String
            if isJf {
                guard let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .jellyfin && $0.key == key }) else { return episode }
                baseUrl = acc.baseUrl
                token = storage.mediaLibrarySecret(for: acc)
            } else {
                guard let acc = storage.embyAccounts().first(where: { $0.key == key }) else { return episode }
                baseUrl = acc.baseUrl
                token = resolvedEmbyToken(for: acc, storage: storage)
            }
            let cleanBase = baseUrl.hasSuffix("/") ? String(baseUrl.dropLast()) : baseUrl
            let tokenQuery = token.isEmpty ? "" : "&api_key=\(qEnc(token))"
            let direct = "\(cleanBase)/Videos/\(itemId)/stream?static=true\(tokenQuery)"
            return CmsEpisode(name: episode.name, url: direct, headers: token.isEmpty ? [:] : ["X-Emby-Token": token])
        }
        if lower.hasPrefix("mmalist://play?") {
            guard let comps = URLComponents(string: episode.url),
                  let key = comps.queryItems?.first(where: { $0.name == "key" })?.value,
                  let path = comps.queryItems?.first(where: { $0.name == "path" })?.value,
                  let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .alist && $0.key == key })
            else { return episode }
            let cleanBase = acc.baseUrl.hasSuffix("/") ? String(acc.baseUrl.dropLast()) : acc.baseUrl
            let token = storage.mediaLibrarySecret(for: acc)
            let effectiveSession = sessionFor(allowInvalidCert: acc.allowInvalidCert, fallback: session)
            let obj = try await postJson(
                urlString: "\(cleanBase)/api/fs/get",
                headers: token.isEmpty ? [:] : ["Authorization": token],
                payload: ["path": path, "password": ""],
                session: effectiveSession
            )
            if let dataMap = obj["data"] as? [String: Any],
               let rawUrl = dataMap["raw_url"] as? String, !rawUrl.isEmpty
            {
                return CmsEpisode(name: episode.name, url: rawUrl)
            }
        }
        if lower.hasPrefix("mmsmb://play?") {
            guard let comps = URLComponents(string: episode.url),
                  let key = comps.queryItems?.first(where: { $0.name == "key" })?.value,
                  let path = comps.queryItems?.first(where: { $0.name == "path" })?.value,
                  let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .smb2 && $0.key == key })
            else {
                throw MarcoError.unsupportedSite("未找到对应的 SMB 共享配置")
            }
            let password = storage.mediaLibrarySecret(for: acc)
            let registered = try await SmbMediaStreamProxy.shared.registerFile(
                host: acc.host,
                port: UInt16(acc.port ?? 445),
                share: acc.shareName,
                username: acc.username,
                password: password,
                domain: acc.domain,
                relativePath: path
            )
            return CmsEpisode(name: episode.name, url: registered.proxyUrl.absoluteString)
        }
        if lower.hasPrefix("mmlocal://play?") {
            if let comps = URLComponents(string: episode.url),
               let path = comps.queryItems?.first(where: { $0.name == "path" })?.value
            {
                return CmsEpisode(name: episode.name, url: URL(fileURLWithPath: path).absoluteString)
            }
        }
        if lower.hasPrefix("mmcloudlib://") || site.api.hasPrefix(cloudPrefix) {
            if let parsed = parseCloudEpisodeUrl(episode.url, fallbackName: episode.name) {
                let lib = PersonalNetdiskLibrary(storage: storage, session: session)
                let resolved = try await lib.resolveFile(
                    parsed,
                    rangeProxy: rangeProxy,
                    headerProxy: headerProxy
                )
                return CmsEpisode(
                    name: episode.name,
                    url: resolved.playableUrl.absoluteString,
                    headers: resolved.headers
                )
            }
            if lower.hasPrefix("mmcloudlib://") {
                throw MarcoError.invalidFormat("无效的个人网盘播放地址")
            }
        }
        return episode
    }

    // MARK: - Production Authentication & Connectivity Verification Helpers

    private static func normalizeHttpBaseUrl(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        return trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
    }

    /// Authenticates against an Emby or Jellyfin server using `/Users/AuthenticateByName`
    /// and returns the real server-issued `User.Id` and `AccessToken`.
    public static func authenticateEmbyOrJellyfin(
        baseUrl: String,
        username: String,
        password: String,
        isJellyfin: Bool = false,
        allowInvalidCert: Bool = false,
        session: URLSession? = nil
    ) async throws -> EmbyAuthResult {
        let cleanBase = normalizeHttpBaseUrl(baseUrl)
        let serviceLabel = isJellyfin ? "Jellyfin" : "Emby"
        guard !cleanBase.isEmpty,
              let url = URL(string: "\(cleanBase)/Users/AuthenticateByName"),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
        else {
            throw MarcoError.invalidFormat("无效的 \(serviceLabel) 服务器地址")
        }
        let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanUser.isEmpty else {
            throw MarcoError.invalidFormat("请输入 \(serviceLabel) 用户名")
        }

        let effectiveSession = sessionFor(allowInvalidCert: allowInvalidCert, fallback: session)
        let authHeader = #"MediaBrowser Client="Marco Movie", Device="iOS", DeviceId="marco-ios-v6", Version="0.8.0""#
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(authHeader, forHTTPHeaderField: "X-Emby-Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "Username": cleanUser,
            "Pw": password,
        ])

        let (data, resp) = try await effectiveSession.marcoData(for: req)
        if let http = resp as? HTTPURLResponse {
            if http.statusCode == 401 || http.statusCode == 403 {
                throw MarcoError.networkFailure("\(serviceLabel) 认证失败（HTTP \(http.statusCode)），请检查用户名或密码")
            }
            if !(200...299).contains(http.statusCode) {
                throw MarcoError.networkFailure("\(serviceLabel) 认证接口返回 HTTP \(http.statusCode)")
            }
        }
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw MarcoError.networkFailure("\(serviceLabel) 认证响应格式无效")
        }
        let accessToken = (obj["AccessToken"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let userObj = obj["User"] as? [String: Any]
        let userId = (userObj?["Id"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !accessToken.isEmpty, !userId.isEmpty else {
            throw MarcoError.networkFailure("\(serviceLabel) 认证响应缺少 AccessToken 或 User.Id")
        }

        let serverNameCandidates: [String?] = [
            obj["ServerName"] as? String,
            obj["ServerId"] as? String,
            userObj?["Name"] as? String,
        ]
        let serverName = serverNameCandidates
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty })

        return EmbyAuthResult(userId: userId, accessToken: accessToken, serverName: serverName)
    }

    /// Authenticates against an AList / OpenList server using `POST /api/auth/login` and extracts `data.token`.
    public static func authenticateAList(
        baseUrl: String,
        username: String,
        password: String,
        allowInvalidCert: Bool = false,
        session: URLSession? = nil
    ) async throws -> String {
        let cleanBase = normalizeHttpBaseUrl(baseUrl)
        guard !cleanBase.isEmpty,
              let url = URL(string: "\(cleanBase)/api/auth/login"),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
        else {
            throw MarcoError.invalidFormat("无效的 AList 服务器地址")
        }
        let effectiveSession = sessionFor(allowInvalidCert: allowInvalidCert, fallback: session)
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "username": username.trimmingCharacters(in: .whitespacesAndNewlines),
            "password": password,
        ])
        let (data, resp) = try await effectiveSession.marcoData(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw MarcoError.networkFailure("AList 登录返回 HTTP \(http.statusCode)")
        }
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw MarcoError.networkFailure("AList 登录响应不是有效 JSON")
        }
        if let code = (obj["code"] as? NSNumber)?.intValue, code != 200 {
            let msg = (obj["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw MarcoError.networkFailure(msg.isEmpty ? "AList 登录失败（错误码 \(code)）" : msg)
        }
        let token = ((obj["data"] as? [String: Any])?["token"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !token.isEmpty else {
            throw MarcoError.networkFailure("AList 登录未返回有效 Token")
        }
        return token
    }

    /// Verifies live connectivity & credentials for any supported external media library backend.
    public static func testConnectivity(
        kind: MediaLibraryKind,
        hostUrl: String,
        username: String,
        secret: String,
        shareName: String = "",
        rootPath: String = "/",
        port: Int = 445,
        allowInvalidCert: Bool = false,
        session: URLSession? = nil
    ) async throws -> String {
        let effectiveSession = sessionFor(allowInvalidCert: allowInvalidCert, fallback: session)
        let cleanBase = normalizeHttpBaseUrl(hostUrl)
        let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSecret = secret.trimmingCharacters(in: .whitespacesAndNewlines)

        switch kind {
        case .emby, .jellyfin:
            let label = (kind == .jellyfin) ? "Jellyfin" : "Emby"
            guard !cleanBase.isEmpty else {
                throw MarcoError.invalidFormat("请输入 \(label) 服务器地址")
            }
            if !cleanUser.isEmpty && !cleanSecret.isEmpty {
                do {
                    let auth = try await authenticateEmbyOrJellyfin(
                        baseUrl: cleanBase,
                        username: cleanUser,
                        password: secret,
                        isJellyfin: kind == .jellyfin,
                        allowInvalidCert: allowInvalidCert,
                        session: effectiveSession
                    )
                    let viewsObj = try await getJson(
                        urlString: "\(cleanBase)/Users/\(qEnc(auth.userId))/Views",
                        headers: ["X-Emby-Token": auth.accessToken],
                        session: effectiveSession
                    )
                    let items = (viewsObj["Items"] as? [[String: Any]]) ?? []
                    return "连接成功 · 发现 \(items.count) 个媒体库"
                } catch let authError {
                    // Fallback when caller supplied existing `(userId, accessToken)` directly instead of password.
                    if let viewsObj = try? await getJson(
                        urlString: "\(cleanBase)/Users/\(qEnc(cleanUser))/Views",
                        headers: ["X-Emby-Token": cleanSecret],
                        session: effectiveSession
                    ),
                        let items = viewsObj["Items"] as? [[String: Any]]
                    {
                        return "连接成功 · 发现 \(items.count) 个媒体库"
                    }
                    throw authError
                }
            } else if !cleanSecret.isEmpty {
                let infoObj = try await getJson(
                    urlString: "\(cleanBase)/System/Info/Public",
                    headers: ["X-Emby-Token": cleanSecret],
                    session: effectiveSession
                )
                let serverName = (infoObj["ServerName"] as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if let foldersUrl = URL(string: "\(cleanBase)/Library/VirtualFolders") {
                    var req = URLRequest(url: foldersUrl, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
                    req.httpMethod = "GET"
                    req.setValue(cleanSecret, forHTTPHeaderField: "X-Emby-Token")
                    if let (fData, fResp) = try? await effectiveSession.marcoData(for: req),
                       let fHttp = fResp as? HTTPURLResponse,
                       (200...299).contains(fHttp.statusCode),
                       let parsed = try? JSONSerialization.jsonObject(with: fData)
                    {
                        if let arr = parsed as? [[String: Any]] {
                            return "连接成功 · 发现 \(arr.count) 个媒体库"
                        }
                        if let dict = parsed as? [String: Any], let items = dict["Items"] as? [[String: Any]] {
                            return "连接成功 · 发现 \(items.count) 个媒体库"
                        }
                    }
                }
                return serverName.isEmpty ? "连接成功 · \(label) 服务在线" : "连接成功 · \(serverName)"
            } else {
                let infoObj = try await getJson(
                    urlString: "\(cleanBase)/System/Info/Public",
                    headers: [:],
                    session: effectiveSession
                )
                let serverName = (infoObj["ServerName"] as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return serverName.isEmpty ? "连接成功 · \(label) 服务在线" : "连接成功 · \(serverName)"
            }

        case .plex:
            guard !cleanBase.isEmpty else {
                throw MarcoError.invalidFormat("请输入 Plex 服务器地址")
            }
            let obj = try await getJson(
                urlString: "\(cleanBase)/library/sections",
                headers: [
                    "X-Plex-Token": cleanSecret,
                    "Accept": "application/json",
                ],
                session: effectiveSession
            )
            let mc = (obj["MediaContainer"] as? [String: Any]) ?? [:]
            let dirs = (mc["Directory"] as? [[String: Any]]) ?? []
            return "连接成功 · 发现 \(dirs.count) 个媒体库"

        case .webdav:
            guard !cleanBase.isEmpty else {
                throw MarcoError.invalidFormat("请输入 WebDAV 服务器地址")
            }
            let probeAccount = MediaLibraryAccount(
                kind: .webdav,
                key: "probe",
                label: "WebDAV",
                baseUrl: cleanBase,
                path: rootPath,
                username: cleanUser,
                allowInvalidCert: allowInvalidCert
            )
            let listing = try await webdavList(
                account: probeAccount,
                password: secret,
                subPath: rootPath,
                query: "",
                session: effectiveSession
            )
            return "WebDAV 连接成功 · 发现 \(listing.videos.count) 项"

        case .alist:
            guard !cleanBase.isEmpty else {
                throw MarcoError.invalidFormat("请输入 AList 服务器地址")
            }
            let effectiveToken: String
            if !cleanUser.isEmpty && !cleanSecret.isEmpty {
                effectiveToken = try await authenticateAList(
                    baseUrl: cleanBase,
                    username: cleanUser,
                    password: secret,
                    allowInvalidCert: allowInvalidCert,
                    session: effectiveSession
                )
            } else {
                effectiveToken = cleanSecret
            }
            let targetPath = rootPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "/" : rootPath
            let obj = try await postJson(
                urlString: "\(cleanBase)/api/fs/list",
                headers: effectiveToken.isEmpty ? [:] : ["Authorization": effectiveToken],
                payload: ["path": targetPath, "password": "", "page": 1, "per_page": 100, "refresh": false],
                session: effectiveSession
            )
            if let code = (obj["code"] as? NSNumber)?.intValue, code != 200 {
                let msg = (obj["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                throw MarcoError.networkFailure(msg.isEmpty ? "AList 目录访问失败（错误码 \(code)）" : msg)
            }
            let dataMap = (obj["data"] as? [String: Any]) ?? [:]
            let content = (dataMap["content"] as? [[String: Any]]) ?? []
            return "AList 连接成功 · 发现 \(content.count) 项"

        case .smb2:
            var parsedHost = cleanBase
            var parsedPort = port > 0 ? port : 445
            var parsedShare = shareName.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: cleanBase), let h = url.host, !h.isEmpty {
                parsedHost = h
                if let p = url.port, p > 0 { parsedPort = p }
                if parsedShare.isEmpty {
                    let comps = url.path.split(separator: "/").map(String.init)
                    if let first = comps.first, !first.isEmpty {
                        parsedShare = first
                    }
                }
            } else if parsedHost.lowercased().hasPrefix("smb://") {
                parsedHost = String(parsedHost.dropFirst("smb://".count))
                    .split(separator: "/").first.map(String.init) ?? ""
            }
            parsedHost = parsedHost.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !parsedHost.isEmpty else {
                throw MarcoError.invalidFormat("请输入 SMB 服务器主机地址")
            }
            guard !parsedShare.isEmpty else {
                throw MarcoError.invalidFormat("请输入 SMB 共享名称")
            }
            let client = try await Smb2Client.connect(
                host: parsedHost,
                port: UInt16(clamping: parsedPort),
                share: parsedShare,
                username: cleanUser,
                password: secret,
                domain: ""
            )
            let entries: [Smb2Entry]
            do {
                let cleanRel = rootPath.trimmingCharacters(in: CharacterSet(charactersIn: "/\\"))
                entries = try await client.listDirectory(cleanRel)
                await client.close()
            } catch {
                await client.close()
                throw error
            }
            return "SMB2 连接成功 · 发现 \(entries.count) 项"

        case .local:
            let path = rootPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? cleanBase : rootPath
            var isDir: ObjCBool = false
            guard !path.isEmpty, FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else {
                throw MarcoError.invalidFormat("本地媒体目录不存在或不可访问")
            }
            let listing = localList(rootPath: path, subPath: "")
            return "本地目录可用 · 发现 \(listing.videos.count) 项"

        case .personalCloud:
            return "个人网盘库就绪"
        }
    }

    // MARK: - Emby / Jellyfin

    public static func embyImageUrl(
        baseUrl: String,
        itemId: String,
        imageType: String = "Primary",
        maxHeight: Int = 600,
        token: String
    ) -> String {
        let cleanBase = baseUrl.hasSuffix("/") ? String(baseUrl.dropLast()) : baseUrl
        let tokenParam = token.isEmpty ? "" : "&api_key=\(qEnc(token))"
        return "\(cleanBase)/Items/\(itemId)/Images/\(imageType)?maxHeight=\(maxHeight)\(tokenParam)"
    }

    private static func embyOrJellyfinHome(
        baseUrl: String,
        userId: String,
        token: String,
        isJellyfin: Bool,
        session: URLSession
    ) async throws -> SiteHomePayload {
        let cleanBase = baseUrl.hasSuffix("/") ? String(baseUrl.dropLast()) : baseUrl
        let viewsObj = try await getJson(
            urlString: "\(cleanBase)/Users/\(userId)/Views",
            headers: ["X-Emby-Token": token],
            session: session
        )
        let items = (viewsObj["Items"] as? [[String: Any]]) ?? []
        let cats: [CmsCategory] = items.compactMap { item in
            guard let id = item["Id"] as? String, let name = item["Name"] as? String else { return nil }
            return CmsCategory(id: id, name: name)
        }
        let firstListing: CmsListing
        if let first = cats.first {
            firstListing = try await embyOrJellyfinList(baseUrl: cleanBase, userId: userId, token: token, parentId: first.id, query: "", page: 1, session: session)
        } else {
            firstListing = CmsListing()
        }
        return SiteHomePayload(categories: cats, listing: firstListing)
    }

    private static func embyEnsureApiKey(_ url: String, cleanBase: String, token: String) -> String {
        guard !url.isEmpty else { return "" }
        if !token.isEmpty && !url.lowercased().contains("api_key=") && url.hasPrefix(cleanBase) {
            let sep = url.contains("?") ? "&" : "?"
            return "\(url)\(sep)api_key=\(qEnc(token))"
        }
        return url
    }

    private static func embyBackdropAndLogo(
        item: [String: Any],
        itemId: String,
        cleanBase: String,
        token: String,
        fallbackBackdrop: String = "",
        fallbackLogo: String = ""
    ) -> (backdropUrl: String, logoUrl: String) {
        let imageTags = item["ImageTags"] as? [String: Any]
        let hasBackdrop = ((item["BackdropImageTags"] as? [String])?.isEmpty == false)
        let parentBackdropId = (item["ParentBackdropItemId"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let backdropUrl: String
        if hasBackdrop {
            backdropUrl = embyImageUrl(
                baseUrl: cleanBase,
                itemId: itemId,
                imageType: "Backdrop",
                maxHeight: 1080,
                token: token
            )
        } else if !parentBackdropId.isEmpty {
            backdropUrl = embyImageUrl(
                baseUrl: cleanBase,
                itemId: parentBackdropId,
                imageType: "Backdrop",
                maxHeight: 1080,
                token: token
            )
        } else {
            backdropUrl = embyEnsureApiKey(fallbackBackdrop, cleanBase: cleanBase, token: token)
        }

        let hasLogo = (imageTags?["Logo"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty == false
        let parentLogoId = (item["ParentLogoItemId"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let logoUrl: String
        if hasLogo {
            logoUrl = embyImageUrl(
                baseUrl: cleanBase,
                itemId: itemId,
                imageType: "Logo",
                maxHeight: 400,
                token: token
            )
        } else if !parentLogoId.isEmpty {
            logoUrl = embyImageUrl(
                baseUrl: cleanBase,
                itemId: parentLogoId,
                imageType: "Logo",
                maxHeight: 400,
                token: token
            )
        } else {
            logoUrl = embyEnsureApiKey(fallbackLogo, cleanBase: cleanBase, token: token)
        }

        return (backdropUrl, logoUrl)
    }

    private static func embyOrJellyfinList(
        baseUrl: String,
        userId: String,
        token: String,
        parentId: String,
        query: String,
        page: Int,
        session: URLSession
    ) async throws -> CmsListing {
        let cleanBase = baseUrl.hasSuffix("/") ? String(baseUrl.dropLast()) : baseUrl
        let limit = 40
        let startIdx = max(0, (page - 1) * limit)
        var urlStr = "\(cleanBase)/Users/\(userId)/Items?Recursive=true&IncludeItemTypes=Movie,Series&Fields=Overview,ProductionYear,CommunityRating&Limit=\(limit)&StartIndex=\(startIdx)&SortBy=DateCreated&SortOrder=Descending"
        if !parentId.isEmpty { urlStr += "&ParentId=\(qEnc(parentId))" }
        if !query.isEmpty { urlStr += "&SearchTerm=\(qEnc(query))" }

        let obj = try await getJson(urlString: urlStr, headers: ["X-Emby-Token": token], session: session)
        let total = (obj["TotalRecordCount"] as? NSNumber)?.intValue ?? 0
        let items = (obj["Items"] as? [[String: Any]]) ?? []
        let videos: [CmsVideo] = items.compactMap { item in
            guard let id = item["Id"] as? String, let name = item["Name"] as? String else { return nil }
            let imageTags = item["ImageTags"] as? [String: Any]
            let hasPrimary = (imageTags?["Primary"] as? String)?.isEmpty == false
            let hasBackdrop = ((item["BackdropImageTags"] as? [String])?.isEmpty == false)
            let imageType = (!hasPrimary && hasBackdrop) ? "Backdrop" : "Primary"
            let poster = embyImageUrl(baseUrl: cleanBase, itemId: id, imageType: imageType, maxHeight: 600, token: token)
            let artwork = embyBackdropAndLogo(
                item: item,
                itemId: id,
                cleanBase: cleanBase,
                token: token
            )
            let year = (item["ProductionYear"] as? NSNumber)?.stringValue ?? ""
            let overview = (item["Overview"] as? String) ?? ""
            let score = (item["CommunityRating"] as? NSNumber)?.doubleValue
            let typeName = (item["Type"] as? String) ?? ""
            return CmsVideo(
                id: id,
                title: name,
                poster: poster,
                remarks: typeName == "Series" ? "剧集" : "电影",
                year: year,
                description: overview,
                doubanScore: score,
                backdropUrl: artwork.backdropUrl,
                logoUrl: artwork.logoUrl
            )
        }
        return CmsListing(page: max(1, page), pageCount: max(1, (total + limit - 1) / limit), videos: videos)
    }

    private static func embyOrJellyfinDetail(
        baseUrl: String,
        userId: String,
        token: String,
        fallback: CmsVideo,
        scheme: String,
        accountKey: String,
        session: URLSession
    ) async throws -> CmsVideo {
        let cleanBase = baseUrl.hasSuffix("/") ? String(baseUrl.dropLast()) : baseUrl
        let item = try await getJson(
            urlString: "\(cleanBase)/Users/\(userId)/Items/\(fallback.id)",
            headers: ["X-Emby-Token": token],
            session: session
        )
        let itemType = (item["Type"] as? String) ?? ""
        var lines: [CmsLine] = []
        if itemType == "Series" {
            let epsObj = try await getJson(
                urlString: "\(cleanBase)/Shows/\(fallback.id)/Episodes?UserId=\(userId)",
                headers: ["X-Emby-Token": token],
                session: session
            )
            let epsList = (epsObj["Items"] as? [[String: Any]]) ?? []
            var bySeason: [Int: [CmsEpisode]] = [:]
            for ep in epsList {
                guard let epId = ep["Id"] as? String else { continue }
                let seasonNum = (ep["ParentIndexNumber"] as? NSNumber)?.intValue ?? 1
                let epNum = (ep["IndexNumber"] as? NSNumber)?.intValue ?? 0
                let epTitle = (ep["Name"] as? String) ?? "第 \(epNum) 集"
                let label = epNum > 0 ? "第\(epNum)集 \(epTitle)" : epTitle
                let playUrl = "\(scheme)://play?key=\(qEnc(accountKey))&id=\(qEnc(epId))"
                bySeason[seasonNum, default: []].append(CmsEpisode(name: label, url: playUrl))
            }
            for seasonNum in bySeason.keys.sorted() {
                lines.append(CmsLine(name: "第 \(seasonNum) 季", episodes: bySeason[seasonNum] ?? []))
            }
        } else {
            let playUrl = "\(scheme)://play?key=\(qEnc(accountKey))&id=\(qEnc(fallback.id))"
            lines = [CmsLine(name: "直连原画", episodes: [CmsEpisode(name: "正片", url: playUrl)])]
        }

        let poster: String = {
            if !fallback.poster.isEmpty {
                return embyEnsureApiKey(fallback.poster, cleanBase: cleanBase, token: token)
            }
            return embyImageUrl(baseUrl: cleanBase, itemId: fallback.id, imageType: "Primary", maxHeight: 600, token: token)
        }()
        let artwork = embyBackdropAndLogo(
            item: item,
            itemId: fallback.id,
            cleanBase: cleanBase,
            token: token,
            fallbackBackdrop: fallback.backdropUrl,
            fallbackLogo: fallback.logoUrl
        )

        return CmsVideo(
            id: fallback.id,
            title: (item["Name"] as? String) ?? fallback.title,
            poster: poster,
            remarks: fallback.remarks,
            year: (item["ProductionYear"] as? NSNumber)?.stringValue ?? fallback.year,
            description: (item["Overview"] as? String) ?? fallback.description,
            doubanScore: (item["CommunityRating"] as? NSNumber)?.doubleValue ?? fallback.doubanScore,
            lines: lines,
            backdropUrl: artwork.backdropUrl,
            logoUrl: artwork.logoUrl
        )
    }

    // MARK: - Plex

    private static func plexHome(baseUrl: String, token: String, session: URLSession) async throws -> SiteHomePayload {
        let cleanBase = baseUrl.hasSuffix("/") ? String(baseUrl.dropLast()) : baseUrl
        let obj = try await getJson(
            urlString: "\(cleanBase)/library/sections",
            headers: ["X-Plex-Token": token, "Accept": "application/json"],
            session: session
        )
        let mc = (obj["MediaContainer"] as? [String: Any]) ?? [:]
        let dirs = (mc["Directory"] as? [[String: Any]]) ?? []
        let cats: [CmsCategory] = dirs.compactMap { d in
            guard let k = d["key"] as? String, let t = d["title"] as? String else { return nil }
            return CmsCategory(id: k, name: t)
        }
        let listing = cats.first != nil
            ? (try await plexList(baseUrl: cleanBase, token: token, sectionKey: cats[0].id, query: "", session: session))
            : CmsListing()
        return SiteHomePayload(categories: cats, listing: listing)
    }

    private static func plexImageUrl(cleanBase: String, rawPath: String, token: String) -> String {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let lower = trimmed.lowercased()
        let full: String
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            full = trimmed
        } else if trimmed.hasPrefix("/") {
            full = "\(cleanBase)\(trimmed)"
        } else {
            full = "\(cleanBase)/\(trimmed)"
        }
        guard !token.isEmpty,
              full.hasPrefix(cleanBase),
              !full.lowercased().contains("x-plex-token=")
        else {
            return full
        }
        let sep = full.contains("?") ? "&" : "?"
        return "\(full)\(sep)X-Plex-Token=\(qEnc(token))"
    }

    private static func plexBackdropUrl(from item: [String: Any], cleanBase: String, token: String) -> String {
        guard let art = item["art"] as? String else { return "" }
        return plexImageUrl(cleanBase: cleanBase, rawPath: art, token: token)
    }

    private static func plexLogoUrl(from item: [String: Any], cleanBase: String, token: String) -> String {
        if let images = item["Image"] as? [[String: Any]] {
            for img in images {
                let kind = ((img["type"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if kind == "clearlogo", let rawUrl = img["url"] as? String {
                    let resolved = plexImageUrl(cleanBase: cleanBase, rawPath: rawUrl, token: token)
                    if !resolved.isEmpty { return resolved }
                }
            }
        }
        if let direct = (item["clearLogo"] as? String) ?? (item["clearlogo"] as? String) {
            return plexImageUrl(cleanBase: cleanBase, rawPath: direct, token: token)
        }
        return ""
    }

    private static func plexList(
        baseUrl: String,
        token: String,
        sectionKey: String,
        query: String,
        session: URLSession
    ) async throws -> CmsListing {
        let cleanBase = baseUrl.hasSuffix("/") ? String(baseUrl.dropLast()) : baseUrl
        let urlStr = query.isEmpty
            ? "\(cleanBase)/library/sections/\(sectionKey)/all"
            : "\(cleanBase)/search?query=\(qEnc(query))"
        let obj = try await getJson(
            urlString: urlStr,
            headers: ["X-Plex-Token": token, "Accept": "application/json"],
            session: session
        )
        let mc = (obj["MediaContainer"] as? [String: Any]) ?? [:]
        let items = (mc["Metadata"] as? [[String: Any]]) ?? []
        let plexHeaders: [String: String] = token.isEmpty ? [:] : ["X-Plex-Token": token]
        let videos: [CmsVideo] = items.compactMap { item in
            guard let rk = item["ratingKey"] as? String, let title = item["title"] as? String else { return nil }
            let thumb = (item["thumb"] as? String).map { "\(cleanBase)\($0)?X-Plex-Token=\(qEnc(token))" } ?? ""
            let backdropUrl = plexBackdropUrl(from: item, cleanBase: cleanBase, token: token)
            let logoUrl = plexLogoUrl(from: item, cleanBase: cleanBase, token: token)
            let itemType = ((item["type"] as? String) ?? "").lowercased()
            var lines: [CmsLine] = []
            if let medias = item["Media"] as? [[String: Any]],
               let firstPart = (medias.first?["Part"] as? [[String: Any]])?.first,
               let partKey = firstPart["key"] as? String
            {
                let playUrl = "\(cleanBase)\(partKey)?X-Plex-Token=\(qEnc(token))"
                lines = [CmsLine(name: "Plex 原画", episodes: [CmsEpisode(name: "正片", url: playUrl, headers: plexHeaders)])]
            }
            let leafCount = (item["leafCount"] as? NSNumber)?.intValue ?? 0
            let remarks: String = {
                if itemType == "show" { return leafCount > 0 ? "共 \(leafCount) 集" : "剧集" }
                if itemType == "season" { return leafCount > 0 ? "共 \(leafCount) 集" : "季" }
                return "电影"
            }()
            return CmsVideo(
                id: rk,
                title: title,
                poster: thumb,
                remarks: remarks,
                year: (item["year"] as? NSNumber)?.stringValue ?? "",
                description: (item["summary"] as? String) ?? "",
                doubanScore: (item["audienceRating"] as? NSNumber)?.doubleValue ?? (item["rating"] as? NSNumber)?.doubleValue,
                lines: lines,
                backdropUrl: backdropUrl,
                logoUrl: logoUrl
            )
        }
        return CmsListing(page: 1, pageCount: 1, videos: videos)
    }

    private static func plexDetail(
        baseUrl: String,
        token: String,
        fallback: CmsVideo,
        session: URLSession
    ) async throws -> CmsVideo {
        let cleanBase = baseUrl.hasSuffix("/") ? String(baseUrl.dropLast()) : baseUrl
        let reqHeaders = ["X-Plex-Token": token, "Accept": "application/json"]
        let playHeaders: [String: String] = token.isEmpty ? [:] : ["X-Plex-Token": token]

        let metaObj = try await getJson(
            urlString: "\(cleanBase)/library/metadata/\(qEnc(fallback.id))",
            headers: reqHeaders,
            session: session
        )
        let mc = (metaObj["MediaContainer"] as? [String: Any]) ?? [:]
        let meta = (mc["Metadata"] as? [[String: Any]])?.first ?? [:]
        let itemType = ((meta["type"] as? String) ?? "").lowercased()
        let childCount = (meta["childCount"] as? NSNumber)?.intValue ?? 0
        let leafCount = (meta["leafCount"] as? NSNumber)?.intValue ?? 0
        let isSeriesOrContainer = itemType == "show" || itemType == "season" || childCount > 0 || leafCount > 0

        var lines: [CmsLine] = []
        if isSeriesOrContainer {
            let leavesObj = try await getJson(
                urlString: "\(cleanBase)/library/metadata/\(qEnc(fallback.id))/allLeaves",
                headers: reqHeaders,
                session: session
            )
            let leavesMc = (leavesObj["MediaContainer"] as? [String: Any]) ?? [:]
            let episodes = (leavesMc["Metadata"] as? [[String: Any]]) ?? []
            var bySeason: [Int: [(epIndex: Int, episode: CmsEpisode)]] = [:]

            for ep in episodes {
                guard let medias = ep["Media"] as? [[String: Any]],
                      let firstPart = (medias.first?["Part"] as? [[String: Any]])?.first,
                      let partKey = firstPart["key"] as? String
                else { continue }
                let seasonNum = (ep["parentIndex"] as? NSNumber)?.intValue ?? 1
                let epNum = (ep["index"] as? NSNumber)?.intValue ?? 0
                let epTitle = (ep["title"] as? String) ?? "第 \(epNum) 集"
                let label = epNum > 0 ? "第\(epNum)集 \(epTitle)" : epTitle
                let playUrl = "\(cleanBase)\(partKey)?X-Plex-Token=\(qEnc(token))"
                bySeason[seasonNum, default: []].append(
                    (epNum, CmsEpisode(name: label, url: playUrl, headers: playHeaders))
                )
            }

            for seasonNum in bySeason.keys.sorted() {
                let sortedEps = (bySeason[seasonNum] ?? [])
                    .sorted { lhs, rhs in
                        if lhs.epIndex != rhs.epIndex { return lhs.epIndex < rhs.epIndex }
                        return lhs.episode.name < rhs.episode.name
                    }
                    .map(\.episode)
                if !sortedEps.isEmpty {
                    lines.append(CmsLine(name: "第 \(seasonNum) 季", episodes: sortedEps))
                }
            }
        }

        if lines.isEmpty,
           let medias = meta["Media"] as? [[String: Any]],
           let firstPart = (medias.first?["Part"] as? [[String: Any]])?.first,
           let partKey = firstPart["key"] as? String
        {
            let playUrl = "\(cleanBase)\(partKey)?X-Plex-Token=\(qEnc(token))"
            lines = [CmsLine(name: "Plex 原画", episodes: [CmsEpisode(name: "正片", url: playUrl, headers: playHeaders)])]
        }
        if lines.isEmpty {
            lines = fallback.lines
        }

        let poster = (meta["thumb"] as? String).map { "\(cleanBase)\($0)?X-Plex-Token=\(qEnc(token))" } ?? fallback.poster
        let parsedBackdrop = plexBackdropUrl(from: meta, cleanBase: cleanBase, token: token)
        let backdropUrl = !parsedBackdrop.isEmpty ? parsedBackdrop : fallback.backdropUrl
        let parsedLogo = plexLogoUrl(from: meta, cleanBase: cleanBase, token: token)
        let logoUrl = !parsedLogo.isEmpty ? parsedLogo : fallback.logoUrl
        let title = (meta["title"] as? String) ?? fallback.title
        let year = (meta["year"] as? NSNumber)?.stringValue ?? fallback.year
        let summary = (meta["summary"] as? String) ?? fallback.description
        let score = (meta["audienceRating"] as? NSNumber)?.doubleValue
            ?? (meta["rating"] as? NSNumber)?.doubleValue
            ?? fallback.doubanScore

        return CmsVideo(
            id: fallback.id,
            title: title,
            poster: poster,
            remarks: fallback.remarks,
            year: year,
            description: summary,
            doubanScore: score,
            lines: lines,
            backdropUrl: backdropUrl,
            logoUrl: logoUrl
        )
    }

    // MARK: - WebDAV Media Folder

    private static func webdavList(
        account: MediaLibraryAccount,
        password: String,
        subPath: String,
        query: String,
        session: URLSession
    ) async throws -> CmsListing {
        let cleanBase = account.baseUrl.hasSuffix("/") ? String(account.baseUrl.dropLast()) : account.baseUrl
        let cleanSub = subPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let encodedSub: String = cleanSub
            .split(separator: "/")
            .map { seg -> String in
                let raw = String(seg)
                let decoded = raw.removingPercentEncoding ?? raw
                var allowed = CharacterSet.urlPathAllowed
                allowed.remove(charactersIn: "/?#")
                return decoded.addingPercentEncoding(withAllowedCharacters: allowed) ?? raw
            }
            .joined(separator: "/")
        let targetStr = encodedSub.isEmpty ? "\(cleanBase)/" : "\(cleanBase)/\(encodedSub)/"
        guard let url = URL(string: targetStr) else { throw MarcoError.invalidFormat("无效的 WebDAV 目录地址") }

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = "PROPFIND"
        req.setValue("1", forHTTPHeaderField: "Depth")
        req.setValue("application/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data(
            """
            <?xml version="1.0" encoding="utf-8"?>
            <D:propfind xmlns:D="DAV:"><D:prop><D:displayname/><D:resourcetype/><D:getcontentlength/></D:prop></D:propfind>
            """.utf8
        )
        var authHeaders: [String: String] = [:]
        if !account.username.isEmpty || !password.isEmpty {
            let auth = "Basic \(Data("\(account.username):\(password)".utf8).base64EncodedString())"
            req.setValue(auth, forHTTPHeaderField: "Authorization")
            authHeaders["Authorization"] = auth
        }
        let (data, resp) = try await session.marcoData(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw MarcoError.networkFailure("WebDAV PROPFIND 返回 HTTP \(http.statusCode)")
        }
        let xml = String(decoding: data, as: UTF8.self)
        var videos = webdavParsePropfindXml(
            xml,
            baseUrl: cleanBase,
            targetUrlString: targetStr,
            currentSubPath: cleanSub,
            authHeaders: authHeaders
        )
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !trimmedQuery.isEmpty {
            videos = videos.filter { $0.title.lowercased().contains(trimmedQuery) }
        }
        return CmsListing(page: 1, pageCount: 1, videos: videos)
    }

    /// Parses a WebDAV `PROPFIND` XML multistatus response with namespace-agnostic `<*:collection`
    /// folder detection and returns sorted folder + playable video entries.
    public static func webdavParsePropfindXml(
        _ xml: String,
        baseUrl: String,
        targetUrlString: String,
        currentSubPath: String,
        authHeaders: [String: String]
    ) -> [CmsVideo] {
        guard let responseRe = try? NSRegularExpression(
            pattern: #"<(?:[a-zA-Z0-9_-]+:)?response\b[^>]*>([\s\S]*?)</(?:[a-zA-Z0-9_-]+:)?response>"#,
            options: [.caseInsensitive]
        ),
            let hrefRe = try? NSRegularExpression(
                pattern: #"<(?:[a-zA-Z0-9_-]+:)?href\b[^>]*>([^<]+)</(?:[a-zA-Z0-9_-]+:)?href>"#,
                options: [.caseInsensitive]
            ),
            let collectionRe = try? NSRegularExpression(
                pattern: #"<(?:[a-zA-Z0-9_-]+:)?collection\b[^>]*/?>"#,
                options: [.caseInsensitive]
            )
        else {
            return []
        }

        let cleanBase = baseUrl.hasSuffix("/") ? String(baseUrl.dropLast()) : baseUrl
        let basePath = normalizeDavPath(URL(string: cleanBase)?.path ?? "")
        let targetPath = normalizeDavPath(URL(string: targetUrlString)?.path ?? "")

        var folders: [CmsVideo] = []
        var files: [CmsVideo] = []
        var seenIds = Set<String>()

        let matches = responseRe.matches(in: xml, range: NSRange(xml.startIndex..., in: xml))
        let blocks: [String]
        if !matches.isEmpty {
            blocks = matches.compactMap { m in
                Range(m.range(at: 1), in: xml).map { String(xml[$0]) }
            }
        } else {
            // Fallback for non-standard servers omitting <response> wrapper
            blocks = hrefRe.matches(in: xml, range: NSRange(xml.startIndex..., in: xml)).compactMap { m in
                Range(m.range, in: xml).map { String(xml[$0]) }
            }
        }

        for block in blocks {
            guard let hrefMatch = hrefRe.firstMatch(in: block, range: NSRange(block.startIndex..., in: block)),
                  let hrefRange = Range(hrefMatch.range(at: 1), in: block)
            else { continue }

            let rawHref = decodeXmlEntities(String(block[hrefRange])).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawHref.isEmpty else { continue }

            let fullUrl = CmsParser.resolveUrl(base: targetUrlString, relative: rawHref)
            let fullPath = normalizeDavPath(URL(string: fullUrl)?.path ?? rawHref)

            // Skip self directory entry
            if fullPath == targetPath ||
                fullUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/")) == targetUrlString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            {
                continue
            }

            let decodedLeaf = (fullPath as NSString).lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !decodedLeaf.isEmpty, decodedLeaf != ".", decodedLeaf != ".." else { continue }

            let isCollection = collectionRe.firstMatch(in: block, range: NSRange(block.startIndex..., in: block)) != nil
                || rawHref.hasSuffix("/")

            if isCollection {
                let childSubPath: String = {
                    if !basePath.isEmpty && fullPath.hasPrefix(basePath + "/") {
                        return String(fullPath.dropFirst(basePath.count + 1))
                    }
                    if basePath.isEmpty && !fullPath.isEmpty {
                        return fullPath
                    }
                    return currentSubPath.isEmpty ? decodedLeaf : "\(currentSubPath)/\(decodedLeaf)"
                }()
                guard !childSubPath.isEmpty, seenIds.insert("dir:\(childSubPath)").inserted else { continue }
                folders.append(
                    CmsVideo(
                        id: childSubPath,
                        title: decodedLeaf,
                        remarks: "WebDAV 文件夹",
                        tag: folderTag
                    )
                )
            } else if isVideoFileName(decodedLeaf) {
                guard seenIds.insert("file:\(fullUrl)").inserted else { continue }
                files.append(
                    CmsVideo(
                        id: fullUrl,
                        title: cleanMediaTitle(decodedLeaf),
                        remarks: (decodedLeaf as NSString).pathExtension.uppercased(),
                        lines: [CmsLine(name: "WebDAV 原画", episodes: [CmsEpisode(name: "正片", url: fullUrl, headers: authHeaders)])]
                    )
                )
            }
        }

        folders.sort { $0.title.lowercased() < $1.title.lowercased() }
        files.sort { $0.title.lowercased() < $1.title.lowercased() }
        return folders + files
    }

    private static func normalizeDavPath(_ raw: String) -> String {
        let decoded = raw.removingPercentEncoding ?? raw
        return decoded.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private static func decodeXmlEntities(_ s: String) -> String {
        s.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
    }

    // MARK: - AList / OpenList

    private static func alistList(
        account: MediaLibraryAccount,
        token: String,
        path: String,
        page: Int,
        session: URLSession
    ) async throws -> CmsListing {
        let cleanBase = account.baseUrl.hasSuffix("/") ? String(account.baseUrl.dropLast()) : account.baseUrl
        let obj = try await postJson(
            urlString: "\(cleanBase)/api/fs/list",
            headers: token.isEmpty ? [:] : ["Authorization": token],
            payload: ["path": path, "password": "", "page": max(1, page), "per_page": 100, "refresh": false],
            session: session
        )
        let dataMap = (obj["data"] as? [String: Any]) ?? [:]
        let content = (dataMap["content"] as? [[String: Any]]) ?? []
        let cleanParent = path == "/" ? "" : (path.hasSuffix("/") ? String(path.dropLast()) : path)
        var videos: [CmsVideo] = []
        for entry in content {
            guard let name = entry["name"] as? String, !name.isEmpty else { continue }
            let isDir = (entry["is_dir"] as? Bool) ?? false
            let fullPath = "\(cleanParent)/\(name)"
            if isDir {
                videos.append(CmsVideo(id: fullPath, title: name, remarks: "文件夹", tag: folderTag))
            } else if isVideoFileName(name) {
                let playUrl = "mmalist://play?key=\(qEnc(account.key))&path=\(qEnc(fullPath))"
                videos.append(
                    CmsVideo(
                        id: fullPath,
                        title: cleanMediaTitle(name),
                        poster: (entry["thumb"] as? String) ?? "",
                        remarks: (name as NSString).pathExtension.uppercased(),
                        lines: [CmsLine(name: "AList 原画", episodes: [CmsEpisode(name: "正片", url: playUrl)])]
                    )
                )
            }
        }
        return CmsListing(page: max(1, page), pageCount: 1, videos: videos)
    }

    // MARK: - SMB2 & Local

    private static func smbList(account: MediaLibraryAccount, password: String, relativePath: String) async throws -> CmsListing {
        let client = try await Smb2Client.connect(
            host: account.host,
            port: UInt16(account.port ?? 445),
            share: account.shareName,
            username: account.username,
            password: password,
            domain: account.domain
        )
        let entries: [Smb2Entry]
        do {
            entries = try await client.listDirectory(relativePath)
            await client.close()
        } catch {
            await client.close()
            throw error
        }
        let videos: [CmsVideo] = entries.compactMap { entry in
            if entry.isDir {
                return CmsVideo(id: entry.relativePath, title: entry.name, remarks: "SMB 文件夹", tag: folderTag)
            }
            guard isVideoFileName(entry.name) else { return nil }
            let playUrl = "mmsmb://play?key=\(qEnc(account.key))&path=\(qEnc(entry.relativePath))"
            return CmsVideo(
                id: entry.relativePath,
                title: cleanMediaTitle(entry.name),
                remarks: (entry.name as NSString).pathExtension.uppercased(),
                lines: [CmsLine(name: "SMB2 直连", episodes: [CmsEpisode(name: "正片", url: playUrl)])]
            )
        }
        return CmsListing(page: 1, pageCount: 1, videos: videos)
    }

    private static func localList(rootPath: String, subPath: String) -> CmsListing {
        let targetDir = subPath.isEmpty ? rootPath : (rootPath as NSString).appendingPathComponent(subPath)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: targetDir) else {
            return CmsListing()
        }
        var videos: [CmsVideo] = []
        for name in names.sorted() where !name.hasPrefix(".") {
            let full = (targetDir as NSString).appendingPathComponent(name)
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: full, isDirectory: &isDir)
            if isDir.boolValue {
                let rel = subPath.isEmpty ? name : "\(subPath)/\(name)"
                videos.append(CmsVideo(id: rel, title: name, remarks: "本地文件夹", tag: folderTag))
            } else if isVideoFileName(name) {
                let playUrl = "mmlocal://play?path=\(qEnc(full))"
                videos.append(
                    CmsVideo(
                        id: full,
                        title: cleanMediaTitle(name),
                        remarks: (name as NSString).pathExtension.uppercased(),
                        lines: [CmsLine(name: "本地原画", episodes: [CmsEpisode(name: "正片", url: playUrl)])]
                    )
                )
            }
        }
        return CmsListing(page: 1, pageCount: 1, videos: videos)
    }

    // MARK: - Personal Cloud Netdisk Library

    private static func resolveCloudAccount(
        key rawKey: String,
        storage: IOSStorageManager
    ) -> (provider: NetdiskProvider, rootFolderId: String, displayName: String, driveId: String)? {
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        if let acc = storage.personalCloudAccounts().first(where: { $0.id == key }) {
            let root = acc.rootFolderId.trimmingCharacters(in: .whitespacesAndNewlines)
            return (
                provider: acc.provider,
                rootFolderId: root.isEmpty ? acc.provider.rootFolderId : root,
                displayName: acc.label.isEmpty ? acc.provider.displayName : acc.label,
                driveId: acc.driveId
            )
        }
        if let provider = NetdiskProvider.fromKey(key) {
            return (
                provider: provider,
                rootFolderId: provider.rootFolderId,
                displayName: provider.displayName,
                driveId: ""
            )
        }
        if let acc = storage.mediaLibraryAccounts().first(where: { $0.kind == .personalCloud && $0.key == key }) {
            let providerRaw = acc.extra["provider"] ?? acc.key
            if let provider = NetdiskProvider.fromKey(providerRaw) {
                let root = acc.path.trimmingCharacters(in: .whitespacesAndNewlines)
                return (
                    provider: provider,
                    rootFolderId: root.isEmpty ? provider.rootFolderId : root,
                    displayName: acc.label.isEmpty ? provider.displayName : acc.label,
                    driveId: acc.extra["driveId"] ?? ""
                )
            }
        }
        return nil
    }

    private static func cloudPageToListing(_ pageResult: PersonalCloudPageResult, query: String) -> CmsListing {
        var folders: [CmsVideo] = []
        var videos: [CmsVideo] = []
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        for file in pageResult.items {
            if file.isDir {
                if !trimmedQuery.isEmpty && !file.name.lowercased().contains(trimmedQuery) {
                    continue
                }
                let folderId = (file.provider == .baidu && !file.path.isEmpty) ? file.path : file.id
                folders.append(
                    CmsVideo(
                        id: folderId,
                        title: file.name,
                        poster: CmsParser.cleanPosterUrl(file.thumbnail),
                        remarks: "\(file.provider.displayName)文件夹",
                        tag: folderTag
                    )
                )
            } else if isVideoFileName(file.name) {
                let displayTitle = cleanMediaTitle(file.name)
                if !trimmedQuery.isEmpty
                    && !displayTitle.lowercased().contains(trimmedQuery)
                    && !file.name.lowercased().contains(trimmedQuery)
                {
                    continue
                }
                let ext = (file.name as NSString).pathExtension.uppercased()
                let sizeLabel = formatByteSize(file.size)
                let remarks = [ext, sizeLabel].filter { !$0.isEmpty }.joined(separator: " · ")
                let effectiveDriveId = file.driveId.isEmpty ? pageResult.driveId : file.driveId
                let playUrl = buildCloudEpisodeUrl(
                    provider: file.provider,
                    fileId: file.id,
                    name: file.name,
                    driveId: effectiveDriveId,
                    path: file.path,
                    pickCode: file.pickCode
                )
                videos.append(
                    CmsVideo(
                        id: file.id,
                        title: displayTitle,
                        poster: CmsParser.cleanPosterUrl(file.thumbnail),
                        remarks: remarks,
                        lines: [
                            CmsLine(
                                name: "\(file.provider.displayName)原画",
                                episodes: [CmsEpisode(name: file.name, url: playUrl)]
                            ),
                        ]
                    )
                )
            }
        }

        let currentPage = max(1, pageResult.page)
        let pageCount = pageResult.hasMore ? max(currentPage + 1, 2) : currentPage
        return CmsListing(page: currentPage, pageCount: pageCount, videos: folders + videos)
    }

    internal static func buildCloudEpisodeUrl(
        provider: NetdiskProvider,
        fileId: String,
        name: String,
        driveId: String = "",
        path: String = "",
        pickCode: String = ""
    ) -> String {
        var queryParts: [String] = []
        if !name.isEmpty { queryParts.append("name=\(qEnc(name))") }
        if !driveId.isEmpty { queryParts.append("driveId=\(qEnc(driveId))") }
        if !path.isEmpty { queryParts.append("path=\(qEnc(path))") }
        if !pickCode.isEmpty { queryParts.append("pickCode=\(qEnc(pickCode))") }
        let base = "mmcloudlib://\(provider.rawValue)/\(qEnc(fileId))"
        return queryParts.isEmpty ? base : "\(base)?\(queryParts.joined(separator: "&"))"
    }

    internal static func parseCloudEpisodeUrl(_ rawUrl: String, fallbackName: String) -> PersonalCloudFile? {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("mmcloudlib://") else { return nil }
        let rest = String(trimmed.dropFirst("mmcloudlib://".count))
        let querySplit = rest.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let pathPart = String(querySplit[0])
        let queryPart = querySplit.count > 1 ? String(querySplit[1]) : ""

        var queryMap: [String: String] = [:]
        for pair in queryPart.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let k = String(kv[0]).removingPercentEncoding ?? String(kv[0])
            let v = kv.count > 1 ? (String(kv[1]).removingPercentEncoding ?? String(kv[1])) : ""
            if !k.isEmpty { queryMap[k] = v }
        }

        let slashParts = pathPart.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        let rawHost = slashParts.first.map(String.init) ?? ""
        let rawPathId = slashParts.count > 1
            ? (String(slashParts[1]).removingPercentEncoding ?? String(slashParts[1]))
            : ""

        let providerKey = rawHost.lowercased() == "play" ? (queryMap["provider"] ?? "") : rawHost
        guard let provider = NetdiskProvider.fromKey(providerKey) else { return nil }

        let fileId = !rawPathId.isEmpty ? rawPathId : (queryMap["id"] ?? "")
        let pickCode = queryMap["pickCode"] ?? ""
        let path = queryMap["path"] ?? ""
        let driveId = queryMap["driveId"] ?? ""
        guard !fileId.isEmpty || !pickCode.isEmpty || !path.isEmpty else { return nil }

        let fileName = (queryMap["name"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return PersonalCloudFile(
            id: fileId.isEmpty ? pickCode : fileId,
            provider: provider,
            name: fileName.isEmpty ? fallbackName : fileName,
            isDir: false,
            driveId: driveId,
            path: path,
            pickCode: pickCode
        )
    }

    private static func formatByteSize(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "" }
        let kb: Double = 1024
        let mb = kb * 1024
        let gb = mb * 1024
        let val = Double(bytes)
        if val >= gb { return String(format: "%.2f GB", val / gb) }
        if val >= mb { return String(format: "%.1f MB", val / mb) }
        if val >= kb { return String(format: "%.0f KB", val / kb) }
        return "\(bytes) B"
    }

    // MARK: - HTTP Helpers

    private static func getJson(urlString: String, headers: [String: String], session: URLSession) async throws -> [String: Any] {
        guard let url = URL(string: urlString) else { throw MarcoError.invalidFormat("无效的媒体库请求地址") }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = "GET"
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, resp) = try await session.marcoData(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw MarcoError.networkFailure("媒体库返回 HTTP \(http.statusCode)")
        }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    private static func postJson(urlString: String, headers: [String: String], payload: [String: Any], session: URLSession) async throws -> [String: Any] {
        guard let url = URL(string: urlString) else { throw MarcoError.invalidFormat("无效的媒体库请求地址") }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let (data, resp) = try await session.marcoData(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw MarcoError.networkFailure("媒体库返回 HTTP \(http.statusCode)")
        }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    private static func qEnc(_ s: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#/")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }
}

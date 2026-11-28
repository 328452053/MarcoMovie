// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation

public struct PersonalCloudPageResult: Hashable, Sendable {
    public let provider: NetdiskProvider
    public let folderId: String
    public let items: [PersonalCloudFile]
    public let page: Int
    public let hasMore: Bool
    public let nextMarker: String
    public let driveId: String

    public init(
        provider: NetdiskProvider,
        folderId: String,
        items: [PersonalCloudFile],
        page: Int,
        hasMore: Bool,
        nextMarker: String = "",
        driveId: String = ""
    ) {
        self.provider = provider
        self.folderId = folderId
        self.items = items
        self.page = page
        self.hasMore = hasMore
        self.nextMarker = nextMarker
        self.driveId = driveId
    }
}

/// Unified personal cloud drive browser & playback resolver for all 5 providers:
/// Quark, UC, Baidu, AliyunDrive, and 115.
public final class PersonalNetdiskLibrary: @unchecked Sendable {
    private static let ucUA =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) uc-cloud-drive/2.5.20 Chrome/100.0.4896.160 Safari/537.36"

    private let storage: IOSStorageManager
    private let session: URLSession

    public init(storage: IOSStorageManager, session: URLSession? = nil) {
        self.storage = storage
        if let session = session {
            self.session = session
        } else {
            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = 20
            cfg.timeoutIntervalForResource = 45
            cfg.httpShouldSetCookies = false
            cfg.httpCookieAcceptPolicy = .never
            self.session = URLSession(configuration: cfg)
        }
    }

    public func listFolder(
        provider: NetdiskProvider,
        folderId: String = "",
        page: Int = 1,
        marker: String = "",
        driveId: String = ""
    ) async throws -> PersonalCloudPageResult {
        let cred = storage.netdiskCredential(for: provider.rawValue)
        guard NetdiskSessionValidator.isUsable(driveKey: provider.rawValue, credential: cred) else {
            throw MarcoError.unsupportedSite("请先登录\(provider.displayName)账号后再浏览个人网盘")
        }
        let targetFolder = folderId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? provider.rootFolderId
            : folderId.trimmingCharacters(in: .whitespacesAndNewlines)

        switch provider {
        case .quark:
            return try await listQuarkFolder(cookie: NetdiskSessionValidator.extractCookieHeader(driveKey: "quark", credential: cred), folderId: targetFolder, page: max(1, page))
        case .uc:
            return try await listUcFolder(cookie: NetdiskSessionValidator.extractCookieHeader(driveKey: "uc", credential: cred), folderId: targetFolder, page: max(1, page))
        case .baidu:
            return try await listBaiduFolder(cookie: NetdiskSessionValidator.extractCookieHeader(driveKey: "baidu", credential: cred), folderPath: targetFolder, page: max(1, page))
        case .ali:
            guard let refresh = NetdiskSessionValidator.extractAliRefreshToken(from: cred) else {
                throw MarcoError.unsupportedSite("阿里云盘刷新令牌无效，请重新扫码登录")
            }
            return try await listAliFolder(refreshToken: refresh, folderId: targetFolder, page: max(1, page), marker: marker, driveId: driveId)
        case .drive115:
            return try await list115Folder(cookie: NetdiskSessionValidator.extractCookieHeader(driveKey: "115", credential: cred), cid: targetFolder, page: max(1, page))
        }
    }

    public func resolveFile(
        _ file: PersonalCloudFile,
        rangeProxy: NetdiskRangeProxyServer? = nil,
        headerProxy: LocalHeaderProxyServer? = nil
    ) async throws -> ResolvedPlayback {
        let cred = storage.netdiskCredential(for: file.provider.rawValue)
        guard NetdiskSessionValidator.isUsable(driveKey: file.provider.rawValue, credential: cred) else {
            throw MarcoError.unsupportedSite("请先登录\(file.provider.displayName)账号")
        }

        let resolved: (url: URL, policy: NetdiskHeaderPolicy)
        switch file.provider {
        case .quark:
            resolved = try await resolveQuarkFile(cookie: NetdiskSessionValidator.extractCookieHeader(driveKey: "quark", credential: cred), fid: file.id)
        case .uc:
            resolved = try await resolveUcFile(cookie: NetdiskSessionValidator.extractCookieHeader(driveKey: "uc", credential: cred), fid: file.id)
        case .baidu:
            resolved = try await resolveBaiduFile(
                cookie: NetdiskSessionValidator.extractCookieHeader(driveKey: "baidu", credential: cred),
                fsId: file.id,
                path: file.path
            )
        case .ali:
            guard let refresh = NetdiskSessionValidator.extractAliRefreshToken(from: cred) else {
                throw MarcoError.unsupportedSite("阿里云盘刷新令牌无效")
            }
            resolved = try await resolveAliFile(refreshToken: refresh, fileId: file.id, driveId: file.driveId)
        case .drive115:
            resolved = try await resolve115File(
                cookie: NetdiskSessionValidator.extractCookieHeader(driveKey: "115", credential: cred),
                pickCode: file.pickCode.isEmpty ? file.id : file.pickCode
            )
        }

        let badge = NetdiskShareResolver.inferResolutionBadge(from: file.name, fallbackQuality: "auto")
        let isHls = resolved.url.path.lowercased().hasSuffix(".m3u8")
        if isHls, let headerProxy = headerProxy {
            let (sid, loopback) = try await headerProxy.registerStreamWithId(url: resolved.url, policy: resolved.policy)
            return ResolvedPlayback(
                originalUrl: resolved.url.absoluteString,
                playableUrl: loopback,
                headers: resolved.policy.headers(for: resolved.url),
                isProxied: true,
                kernelLabel: "HLS 代理硬解",
                resolutionBadge: badge.isEmpty ? "HLS" : badge,
                headerProxySessionId: sid
            )
        }
        if let rangeProxy = rangeProxy {
            let (rid, loopback) = try await rangeProxy.registerStream(url: resolved.url, policy: resolved.policy)
            return ResolvedPlayback(
                originalUrl: resolved.url.absoluteString,
                playableUrl: loopback,
                headers: [:],
                isProxied: true,
                kernelLabel: "\(rangeProxy.workers) 线程分片代理",
                resolutionBadge: badge,
                rangeProxyResourceId: rid
            )
        }
        return ResolvedPlayback(
            originalUrl: resolved.url.absoluteString,
            playableUrl: resolved.url,
            headers: resolved.policy.headers(for: resolved.url),
            isProxied: false,
            kernelLabel: "AVPlayer 硬解",
            resolutionBadge: badge
        )
    }

    // MARK: - Provider Directory Implementations

    private func listQuarkFolder(cookie: String, folderId: String, page: Int) async throws -> PersonalCloudPageResult {
        let urlStr = "https://drive-pc.quark.cn/1/clouddrive/file/sort?pr=ucpro&fr=pc&pdir_fid=\(qEnc(folderId))&_page=\(page)&_size=100&_fetch_total=1&_sort=file_type:asc,file_name:asc"
        let root = try await getJson(
            urlString: urlStr,
            headers: ["Origin": "https://pan.quark.cn", "Referer": "https://pan.quark.cn/", "Cookie": cookie]
        )
        let dataMap = (root["data"] as? [String: Any]) ?? [:]
        let list = (dataMap["list"] as? [[String: Any]]) ?? []
        let items: [PersonalCloudFile] = list.compactMap { item in
            let fid = str(item["fid"])
            let name = str(item["file_name"])
            guard !fid.isEmpty, !name.isEmpty else { return nil }
            let isDir = ((item["dir"] as? Bool) == true) || ((item["file_type"] as? NSNumber)?.intValue == 0)
            return PersonalCloudFile(
                id: fid,
                provider: .quark,
                name: name,
                isDir: isDir,
                size: (item["size"] as? NSNumber)?.int64Value ?? 0,
                thumbnail: str(item["preview_url"])
            )
        }
        let total = ((root["metadata"] as? [String: Any])?["_total"] as? NSNumber)?.intValue ?? items.count
        return PersonalCloudPageResult(provider: .quark, folderId: folderId, items: items, page: page, hasMore: page * 100 < total)
    }

    private func resolveQuarkFile(cookie: String, fid: String) async throws -> (url: URL, policy: NetdiskHeaderPolicy) {
        let resp = try await postJson(
            urlString: "https://drive-pc.quark.cn/1/clouddrive/file/download?pr=ucpro&fr=pc",
            headers: [
                "Content-Type": "application/json;charset=UTF-8",
                "Origin": "https://pan.quark.cn",
                "Referer": "https://pan.quark.cn/",
                "Cookie": cookie,
            ],
            payload: ["fids": [fid]]
        )
        guard let list = resp["data"] as? [[String: Any]],
              let first = list.first,
              let dl = first["download_url"] as? String,
              let url = URL(string: dl)
        else {
            throw MarcoError.networkFailure("夸克个人网盘未返回下载地址")
        }
        let policy = NetdiskHeaderPolicy(
            originUrl: URL(string: "https://pan.quark.cn")!,
            baseHeaders: ["Cookie": cookie, "Origin": "https://pan.quark.cn", "Referer": "https://pan.quark.cn/"],
            cookieDomains: ["quark.cn"]
        )
        return (url, policy)
    }

    private func prepareUcCookies(_ rawCookie: String) async throws -> String {
        var cookies = NetdiskSessionValidator.parseCookiePairs(rawCookie)
        if cookies["__pus"] != nil {
            cookies.removeValue(forKey: "__puus")
        }
        let (_, resp) = try await getJsonWithResponse(
            urlString: "https://pc-api.uc.cn/1/clouddrive/config?pr=UCBrowser&fr=pc",
            headers: [
                "User-Agent": Self.ucUA,
                "Origin": "https://drive.uc.cn",
                "Referer": "https://drive.uc.cn/",
                "Cookie": formatCookieHeader(cookies),
            ]
        )
        absorbSetCookies(from: resp, into: &cookies)
        return formatCookieHeader(cookies)
    }

    private func listUcFolder(cookie: String, folderId: String, page: Int) async throws -> PersonalCloudPageResult {
        let activeCookie = try await prepareUcCookies(cookie)
        let urlStr = "https://pc-api.uc.cn/1/clouddrive/file/sort?pr=UCBrowser&fr=pc&pdir_fid=\(qEnc(folderId))&_page=\(page)&_size=100&_fetch_total=1&_sort=file_type:asc,file_name:asc"
        let root = try await getJson(
            urlString: urlStr,
            headers: [
                "User-Agent": Self.ucUA,
                "Origin": "https://drive.uc.cn",
                "Referer": "https://drive.uc.cn/",
                "Cookie": activeCookie,
            ]
        )
        let dataMap = (root["data"] as? [String: Any]) ?? [:]
        let list = (dataMap["list"] as? [[String: Any]]) ?? []
        let items: [PersonalCloudFile] = list.compactMap { item in
            let fid = str(item["fid"])
            let name = str(item["file_name"])
            guard !fid.isEmpty, !name.isEmpty else { return nil }
            let isDir = ((item["dir"] as? Bool) == true) || ((item["file_type"] as? NSNumber)?.intValue == 0)
            return PersonalCloudFile(id: fid, provider: .uc, name: name, isDir: isDir, size: (item["size"] as? NSNumber)?.int64Value ?? 0)
        }
        let total = ((root["metadata"] as? [String: Any])?["_total"] as? NSNumber)?.intValue ?? items.count
        return PersonalCloudPageResult(provider: .uc, folderId: folderId, items: items, page: page, hasMore: page * 100 < total)
    }

    private func resolveUcFile(cookie: String, fid: String) async throws -> (url: URL, policy: NetdiskHeaderPolicy) {
        var cookies = NetdiskSessionValidator.parseCookiePairs(try await prepareUcCookies(cookie))
        var resolvedUrl: URL?

        if let (resp, httpResp) = try? await postJsonWithResponse(
            urlString: "https://pc-api.uc.cn/1/clouddrive/file/download?pr=UCBrowser&fr=pc",
            headers: [
                "User-Agent": Self.ucUA,
                "Content-Type": "application/json;charset=UTF-8",
                "Origin": "https://drive.uc.cn",
                "Referer": "https://drive.uc.cn/",
                "Cookie": formatCookieHeader(cookies),
            ],
            payload: ["fids": [fid]]
        ) {
            absorbSetCookies(from: httpResp, into: &cookies)
            if let list = resp["data"] as? [[String: Any]],
               let first = list.first,
               let dl = first["download_url"] as? String,
               let url = URL(string: dl)
            {
                resolvedUrl = url
            }
        }

        if resolvedUrl == nil,
           let (playResp, httpResp) = try? await postJsonWithResponse(
               urlString: "https://pc-api.uc.cn/1/clouddrive/file/v2/play?pr=UCBrowser&fr=pc",
               headers: [
                   "User-Agent": Self.ucUA,
                   "Content-Type": "application/json;charset=UTF-8",
                   "Origin": "https://drive.uc.cn",
                   "Referer": "https://drive.uc.cn/",
                   "Cookie": formatCookieHeader(cookies),
               ],
               payload: [
                   "fid": fid,
                   "resolutions": "normal,low,high,super,2k,4k",
                   "supports": "fmp4,m3u8",
               ]
           )
        {
            absorbSetCookies(from: httpResp, into: &cookies)
            if let dataObj = playResp["data"] as? [String: Any],
               let list = dataObj["video_list"] as? [[String: Any]]
            {
                for item in list {
                    if (item["available"] as? Bool) == false { continue }
                    let vInfo = (item["video_info"] as? [String: Any]) ?? item
                    if (vInfo["available"] as? Bool) == false { continue }
                    if let raw = vInfo["url"] as? String, let u = URL(string: raw) {
                        resolvedUrl = u
                        break
                    }
                }
            }
        }

        guard let finalUrl = resolvedUrl else {
            throw MarcoError.networkFailure("UC 个人网盘未返回下载地址")
        }
        let accountCookie = formatCookieHeader(cookies.filter { $0.key == "__pus" || $0.key == "__puus" })
        let finalCookie = accountCookie.isEmpty ? formatCookieHeader(cookies) : accountCookie
        let policy = NetdiskHeaderPolicy(
            originUrl: URL(string: "https://drive.uc.cn")!,
            baseHeaders: ["Cookie": finalCookie, "User-Agent": Self.ucUA, "Origin": "https://drive.uc.cn", "Referer": "https://drive.uc.cn/"],
            cookieDomains: ["uc.cn"],
            defaultUserAgent: Self.ucUA
        )
        return (finalUrl, policy)
    }

    private func listBaiduFolder(cookie: String, folderPath: String, page: Int) async throws -> PersonalCloudPageResult {
        let urlStr = "https://pan.baidu.com/api/list?dir=\(qEnc(folderPath))&order=name&desc=0&web=1&page=\(page)&num=100&channel=chunlei&clienttype=0"
        let root = try await getJson(
            urlString: urlStr,
            headers: ["Referer": "https://pan.baidu.com/disk/main", "Cookie": cookie]
        )
        let list = (root["list"] as? [[String: Any]]) ?? []
        let items: [PersonalCloudFile] = list.compactMap { item in
            let fsId = str(item["fs_id"])
            let name = str(item["server_filename"])
            let path = str(item["path"])
            guard !fsId.isEmpty, !name.isEmpty else { return nil }
            let isDir = ((item["isdir"] as? NSNumber)?.intValue ?? 0) == 1
            return PersonalCloudFile(
                id: fsId,
                provider: .baidu,
                name: name,
                isDir: isDir,
                size: (item["size"] as? NSNumber)?.int64Value ?? 0,
                path: path
            )
        }
        return PersonalCloudPageResult(provider: .baidu, folderId: folderPath, items: items, page: page, hasMore: items.count >= 100)
    }

    private func resolveBaiduFile(cookie: String, fsId: String, path: String) async throws -> (url: URL, policy: NetdiskHeaderPolicy) {
        let baiduMediaUA = CloudShareClient.baiduInfoUA
        let baiduHeaders: [String: String] = [
            "User-Agent": baiduMediaUA,
            "Referer": "https://pan.baidu.com/",
            "Cookie": cookie,
        ]
        var chosenUrl: URL?

        // 1. Original quality via /api/filemetas?dlink=1 when numeric fs_id is available
        if !fsId.isEmpty && fsId.allSatisfy(\.isNumber) {
            if let metas = try? await getJson(
                urlString: "https://pan.baidu.com/api/filemetas?dlink=1&fsids=\(qEnc("[\(fsId)]"))",
                headers: baiduHeaders
            ),
               let rows = (metas["info"] as? [[String: Any]]) ?? (metas["list"] as? [[String: Any]])
            {
                for row in rows {
                    let dlink = str(row["dlink"])
                    if !dlink.isEmpty, let u = URL(string: dlink), u.scheme?.lowercased() == "https" {
                        chosenUrl = u
                        break
                    }
                }
            }
        }

        // 2. Original quality via d.pcs.baidu.com/rest/2.0/pcs/file?method=locatedownload
        if chosenUrl == nil && !path.isEmpty {
            let locateUrl = "https://d.pcs.baidu.com/rest/2.0/pcs/file?method=locatedownload&app_id=250528&ver=4.0&path=\(qEnc(path))"
            if let loc = try? await getJson(urlString: locateUrl, headers: baiduHeaders),
               let urls = loc["urls"] as? [[String: Any]]
            {
                for row in urls {
                    let raw = str(row["url"])
                    if !raw.isEmpty, let u = URL(string: raw), u.scheme?.lowercased() == "https" {
                        chosenUrl = u
                        break
                    }
                }
            }
        }

        // 3. Fallback to HLS transcoding stream
        if chosenUrl == nil {
            guard !path.isEmpty else { throw MarcoError.invalidFormat("百度网盘文件路径为空") }
            let streamStr = "https://pan.baidu.com/api/streaming?path=\(qEnc(path))&app_id=250528&clienttype=0&type=M3U8_AUTO_1080&vip=2"
            guard let url = URL(string: streamStr) else { throw MarcoError.invalidFormat("百度网盘流地址无效") }
            chosenUrl = url
        }

        guard let finalUrl = chosenUrl else {
            throw MarcoError.networkFailure("百度网盘未返回可用的播放地址")
        }
        let policy = NetdiskHeaderPolicy(
            originUrl: URL(string: "https://pan.baidu.com")!,
            baseHeaders: ["Cookie": cookie, "User-Agent": baiduMediaUA, "Referer": "https://pan.baidu.com/"],
            cookieDomains: ["baidu.com", "baidupcs.com"],
            defaultUserAgent: baiduMediaUA
        )
        return (finalUrl, policy)
    }

    private func exchangeAliToken(refreshToken: String) async throws -> (accessToken: String, driveId: String, deviceId: String) {
        let resp = try await postJson(
            urlString: "https://auth.aliyundrive.com/v2/account/token",
            headers: [
                "Content-Type": "application/json;charset=UTF-8",
                "Referer": "https://www.aliyundrive.com/",
                "User-Agent": "Mozilla/5.0",
                "X-Canary": AliShareClient.canaryHeader,
            ],
            payload: ["refresh_token": refreshToken, "grant_type": "refresh_token"]
        )
        let accessToken = str(resp["access_token"])
        var driveId = str(resp["resource_drive_id"])
        if driveId.isEmpty || driveId == "NO_ID" {
            driveId = str(resp["default_drive_id"])
        }
        if driveId.isEmpty {
            driveId = str(resp["backup_drive_id"])
        }
        let deviceId = str(resp["device_id"])
        guard !accessToken.isEmpty, !driveId.isEmpty else {
            throw MarcoError.networkFailure("阿里云盘访问令牌刷新失败")
        }
        let rotated = str(resp["refresh_token"])
        if !rotated.isEmpty && rotated != refreshToken && !rotated.contains(" ") && !rotated.contains(";") {
            try? storage.setNetdiskCredential("ali_token=\(rotated)", for: "ali")
        }
        return (accessToken, driveId, deviceId)
    }

    private func listAliFolder(refreshToken: String, folderId: String, page: Int, marker: String, driveId: String) async throws -> PersonalCloudPageResult {
        let sessionInfo = try await exchangeAliToken(refreshToken: refreshToken)
        let activeDrive = driveId.isEmpty ? sessionInfo.driveId : driveId
        var payload: [String: Any] = [
            "drive_id": activeDrive,
            "parent_file_id": folderId,
            "limit": 100,
            "order_by": "name",
            "order_direction": "ASC",
        ]
        if !marker.isEmpty { payload["marker"] = marker }
        var headers: [String: String] = [
            "Content-Type": "application/json;charset=UTF-8",
            "Authorization": "Bearer \(sessionInfo.accessToken)",
            "Referer": "https://www.aliyundrive.com/",
            "User-Agent": "Mozilla/5.0",
            "X-Canary": AliShareClient.canaryHeader,
        ]
        if !sessionInfo.deviceId.isEmpty { headers["x-device-id"] = sessionInfo.deviceId }
        let root = try await postJson(
            urlString: "https://api.aliyundrive.com/adrive/v3/file/list",
            headers: headers,
            payload: payload
        )
        let list = (root["items"] as? [[String: Any]]) ?? []
        let items: [PersonalCloudFile] = list.compactMap { item in
            let fid = str(item["file_id"])
            let name = str(item["name"])
            guard !fid.isEmpty, !name.isEmpty else { return nil }
            let isDir = str(item["type"]).lowercased() == "folder"
            return PersonalCloudFile(
                id: fid,
                provider: .ali,
                name: name,
                isDir: isDir,
                size: (item["size"] as? NSNumber)?.int64Value ?? 0,
                thumbnail: str(item["thumbnail"]),
                driveId: activeDrive
            )
        }
        let nextMarker = str(root["next_marker"])
        return PersonalCloudPageResult(
            provider: .ali,
            folderId: folderId,
            items: items,
            page: page,
            hasMore: !nextMarker.isEmpty,
            nextMarker: nextMarker,
            driveId: activeDrive
        )
    }

    private func resolveAliFile(refreshToken: String, fileId: String, driveId: String) async throws -> (url: URL, policy: NetdiskHeaderPolicy) {
        let sessionInfo = try await exchangeAliToken(refreshToken: refreshToken)
        let activeDrive = driveId.isEmpty ? sessionInfo.driveId : driveId
        var apiHeaders: [String: String] = [
            "Content-Type": "application/json;charset=UTF-8",
            "Authorization": "Bearer \(sessionInfo.accessToken)",
            "Referer": "https://www.aliyundrive.com/",
            "User-Agent": "Mozilla/5.0",
            "X-Canary": AliShareClient.canaryHeader,
        ]
        if !sessionInfo.deviceId.isEmpty { apiHeaders["x-device-id"] = sessionInfo.deviceId }

        var chosenUrl: URL?

        // 1. Original quality via bj29.api.aliyunpds.com/v2/file/get_download_url
        if let resp = try? await postJson(
            urlString: "https://bj29.api.aliyunpds.com/v2/file/get_download_url",
            headers: apiHeaders,
            payload: ["drive_id": activeDrive, "file_id": fileId, "expire_sec": 14400]
        ),
           let urlStr = resp["url"] as? String,
           let url = URL(string: urlStr.trimmingCharacters(in: .whitespacesAndNewlines)),
           url.scheme?.lowercased() == "https"
        {
            chosenUrl = url
        }

        // 2. Fallback to live_transcoding preview stream
        if chosenUrl == nil,
           let preview = try? await postJson(
               urlString: "https://api.aliyundrive.com/v2/file/get_video_preview_play_info",
               headers: apiHeaders,
               payload: [
                   "drive_id": activeDrive,
                   "file_id": fileId,
                   "category": "live_transcoding",
                   "get_subtitle_info": true,
                   "url_expire_sec": 14400,
               ]
           )
        {
            let info = (preview["video_preview_play_info"] as? [String: Any]) ?? preview
            if let tasks = info["live_transcoding_task_list"] as? [[String: Any]] {
                let ready = tasks.filter { task in
                    let st = str(task["status"]).lowercased()
                    return (st.isEmpty || st == "finished") && !str(task["url"]).isEmpty
                }.sorted {
                    ((($0["template_height"] as? NSNumber)?.intValue) ?? 0) > ((($1["template_height"] as? NSNumber)?.intValue) ?? 0)
                }
                if let first = ready.first, let u = URL(string: str(first["url"])) {
                    chosenUrl = u
                }
            }
        }

        guard let finalUrl = chosenUrl else {
            throw MarcoError.networkFailure("阿里云盘未返回有效文件下载地址")
        }

        // Strip Authorization on CDN media requests; CDN requires ONLY Referer + User-Agent!
        let policy = NetdiskHeaderPolicy(
            originUrl: URL(string: "https://www.aliyundrive.com")!,
            baseHeaders: ["Referer": "https://www.aliyundrive.com/", "User-Agent": "Mozilla/5.0"],
            cookieDomains: ["alipan.com", "aliyundrive.com", "aliyundrive.net", "aliyunpds.com"],
            defaultUserAgent: "Mozilla/5.0"
        )
        return (finalUrl, policy)
    }

    private func list115Folder(cookie: String, cid: String, page: Int) async throws -> PersonalCloudPageResult {
        let offset = max(0, (page - 1) * 100)
        let urlStr = "https://webapi.115.com/files?aid=1&cid=\(qEnc(cid))&o=file_name&asc=1&offset=\(offset)&limit=100&show_dir=1&format=json"
        let root = try await getJson(
            urlString: urlStr,
            headers: ["Referer": "https://115.com/", "Cookie": cookie]
        )
        let list = (root["data"] as? [[String: Any]]) ?? []
        let items: [PersonalCloudFile] = list.compactMap { item in
            let fid = str(item["fid"])
            let childCid = str(item["cid"])
            let name = str(item["n"])
            guard !name.isEmpty else { return nil }
            let isDir = fid.isEmpty
            let id = isDir ? childCid : fid
            guard !id.isEmpty else { return nil }
            return PersonalCloudFile(
                id: id,
                provider: .drive115,
                name: name,
                isDir: isDir,
                size: (item["s"] as? NSNumber)?.int64Value ?? 0,
                pickCode: str(item["pc"])
            )
        }
        let total = (root["count"] as? NSNumber)?.intValue ?? items.count
        return PersonalCloudPageResult(provider: .drive115, folderId: cid, items: items, page: page, hasMore: offset + items.count < total)
    }

    private func resolve115File(cookie: String, pickCode: String) async throws -> (url: URL, policy: NetdiskHeaderPolicy) {
        let resp = try await getJson(
            urlString: "https://webapi.115.com/files/download?pickcode=\(qEnc(pickCode))",
            headers: ["Referer": "https://115.com/", "Cookie": cookie]
        )
        let urlStr = str(resp["file_url"])
        guard !urlStr.isEmpty, let url = URL(string: urlStr) else {
            throw MarcoError.networkFailure("115 个人网盘未返回下载地址")
        }
        let policy = NetdiskHeaderPolicy(
            originUrl: URL(string: "https://115.com")!,
            baseHeaders: ["Cookie": cookie, "Origin": "https://115.com", "Referer": "https://115.com/"],
            cookieDomains: ["115.com", "115cdn.com", "anxia.com"]
        )
        return (url, policy)
    }

    // MARK: - HTTP Helpers

    private func getJson(urlString: String, headers: [String: String]) async throws -> [String: Any] {
        try await getJsonWithResponse(urlString: urlString, headers: headers).0
    }

    private func getJsonWithResponse(urlString: String, headers: [String: String]) async throws -> ([String: Any], HTTPURLResponse?) {
        guard let url = URL(string: urlString) else { throw MarcoError.invalidFormat("无效的个人网盘请求地址") }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = "GET"
        req.httpShouldHandleCookies = false
        req.setValue(NetdiskService.desktopChromeUA, forHTTPHeaderField: "User-Agent")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, resp) = try await session.marcoData(for: req)
        let http = resp as? HTTPURLResponse
        if let http = http, !(200...299).contains(http.statusCode) {
            throw MarcoError.networkFailure("网盘接口返回 HTTP \(http.statusCode)")
        }
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw MarcoError.invalidFormat("网盘接口未返回有效 JSON")
        }
        return (obj, http)
    }

    private func postJson(urlString: String, headers: [String: String], payload: [String: Any]) async throws -> [String: Any] {
        try await postJsonWithResponse(urlString: urlString, headers: headers, payload: payload).0
    }

    private func postJsonWithResponse(urlString: String, headers: [String: String], payload: [String: Any]) async throws -> ([String: Any], HTTPURLResponse?) {
        guard let url = URL(string: urlString) else { throw MarcoError.invalidFormat("无效的个人网盘请求地址") }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.httpShouldHandleCookies = false
        req.setValue(NetdiskService.desktopChromeUA, forHTTPHeaderField: "User-Agent")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let (data, resp) = try await session.marcoData(for: req)
        let http = resp as? HTTPURLResponse
        if let http = http, !(200...299).contains(http.statusCode) {
            throw MarcoError.networkFailure("网盘接口返回 HTTP \(http.statusCode)")
        }
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw MarcoError.invalidFormat("网盘接口未返回有效 JSON")
        }
        return (obj, http)
    }

    private func absorbSetCookies(from response: HTTPURLResponse?, into jar: inout [String: String]) {
        guard let response = response else { return }
        var stringHeaders: [String: String] = [:]
        for (k, v) in response.allHeaderFields {
            stringHeaders[String(describing: k)] = String(describing: v)
        }
        if let url = response.url {
            for cookie in HTTPCookie.cookies(withResponseHeaderFields: stringHeaders, for: url) {
                if !cookie.name.isEmpty && !cookie.value.isEmpty { jar[cookie.name] = cookie.value }
            }
        }
        let attrs: Set<String> = ["path", "domain", "expires", "max-age", "samesite", "secure", "httponly", "version", "priority"]
        for (k, v) in stringHeaders where k.lowercased() == "set-cookie" {
            for seg in v.components(separatedBy: CharacterSet(charactersIn: ";\n")) {
                let piece = seg.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let eq = piece.firstIndex(of: "=") else { continue }
                let rawName = String(piece[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines)
                let cleanName: String
                if let comma = rawName.lastIndex(of: ",") {
                    cleanName = String(rawName[rawName.index(after: comma)...]).trimmingCharacters(in: .whitespaces)
                } else {
                    cleanName = rawName
                }
                let val = String(piece[piece.index(after: eq)...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanName.isEmpty && !val.isEmpty && !attrs.contains(cleanName.lowercased()) {
                    jar[cleanName] = val
                }
            }
        }
    }

    private func formatCookieHeader(_ cookies: [String: String]) -> String {
        cookies.keys.sorted().compactMap { k in
            guard let v = cookies[k], !v.isEmpty else { return nil }
            return "\(k)=\(v)"
        }.joined(separator: "; ")
    }

    private func qEnc(_ s: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#/")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    private func str(_ any: Any?) -> String {
        guard let any = any, !(any is NSNull) else { return "" }
        if let s = any as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let n = any as? NSNumber { return n.stringValue }
        return ""
    }
}

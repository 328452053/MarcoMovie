// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import CryptoKit
import Foundation

/// Unified 5-drive cloud share coordinator (Quark, UC, Baidu, AliyunDrive, 115) supporting
/// anonymous public share directory listing, sibling subtitle matching, ad/promo filtering,
/// spec badge extraction, natural episode sorting, and provider-native playback resolution.
public final class CloudShareClient: @unchecked Sendable {
    public static let shared = CloudShareClient()

    public static let ucBrowserUA =
        "Mozilla/5.0 (Linux; U; Android 13; zh-CN; V2118A Build/TP1A.220624.014) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/100.0.4896.58 UCBrowser/15.5.8.1238 Mobile Safari/537.36"
    public static let ucMediaUA =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) uc-cloud-drive/2.5.20 Chrome/100.0.4896.160 Electron/18.3.5.4-b478491100 Safari/537.36 Channel/pckk_other_ch"
    public static let baiduShareUA =
        "netdisk;12.24.6;V2118A;android-android;12;JSbridge4.4.0;jointBridge;1.1.0"
    public static let baiduMediaUA = "netdisk;P2SP;2.2.91.136;android-android;"
    public static let baiduInfoUA = "netdisk;P2SP;2.2.91.136;android-android"

    private static let ucDecoyMd5 = "ffc6341c056de41cf4ab95343d9c22fe"
    private static let baiduDlnaDevice = "73CED981D0F186D12BC18CAE1684FFD5|VSRCQTF6W"
    private static let playbackFolder115 = "MarcoMovie分享播放"

    private static let pageSize = 100
    private static let maxDirectories = 256
    private static let maxFiles = 20_000
    private static let maxResponseBytes = 4 * 1024 * 1024
    private static let mp3MinBytes: Int64 = 15 * 1024 * 1024

    private static let drive115Hosts: Set<String> = [
        "115.com",
        "www.115.com",
        "115cdn.com",
        "www.115cdn.com",
        "anxia.com",
        "www.anxia.com",
    ]

    private let httpClient: ResilientHttpClient
    private let quarkClient: QuarkDriveClient
    private let aliClient: AliShareClient
    private let ucApiBaseUrl: String
    private let baiduBaseUrl: String
    private let baiduMbdBaseUrl: String
    private let drive115ApiBaseUrl: String

    public init(
        httpClient: ResilientHttpClient = .shared,
        quarkClient: QuarkDriveClient? = nil,
        aliClient: AliShareClient? = nil,
        ucApiBaseUrl: String = "https://pc-api.uc.cn",
        baiduBaseUrl: String = "https://pan.baidu.com",
        baiduMbdBaseUrl: String = "https://mbd.baidu.com",
        drive115ApiBaseUrl: String = "https://webapi.115.com"
    ) {
        self.httpClient = httpClient
        self.quarkClient = quarkClient ?? QuarkDriveClient(httpClient: httpClient)
        self.aliClient = aliClient ?? AliShareClient(httpClient: httpClient)
        self.ucApiBaseUrl = ucApiBaseUrl.hasSuffix("/") ? String(ucApiBaseUrl.dropLast()) : ucApiBaseUrl
        self.baiduBaseUrl = baiduBaseUrl.hasSuffix("/") ? String(baiduBaseUrl.dropLast()) : baiduBaseUrl
        self.baiduMbdBaseUrl = baiduMbdBaseUrl.hasSuffix("/") ? String(baiduMbdBaseUrl.dropLast()) : baiduMbdBaseUrl
        self.drive115ApiBaseUrl = drive115ApiBaseUrl.hasSuffix("/") ? String(drive115ApiBaseUrl.dropLast()) : drive115ApiBaseUrl
    }

    public convenience init(
        session: URLSession,
        quarkClient: QuarkDriveClient? = nil,
        aliClient: AliShareClient? = nil,
        ucApiBaseUrl: String = "https://pc-api.uc.cn",
        baiduBaseUrl: String = "https://pan.baidu.com",
        baiduMbdBaseUrl: String = "https://mbd.baidu.com",
        drive115ApiBaseUrl: String = "https://webapi.115.com"
    ) {
        let client = ResilientHttpClient(session: session)
        self.init(
            httpClient: client,
            quarkClient: quarkClient ?? QuarkDriveClient(httpClient: client),
            aliClient: aliClient ?? AliShareClient(httpClient: client),
            ucApiBaseUrl: ucApiBaseUrl,
            baiduBaseUrl: baiduBaseUrl,
            baiduMbdBaseUrl: baiduMbdBaseUrl,
            drive115ApiBaseUrl: drive115ApiBaseUrl
        )
    }

    // MARK: - 1. Unified 5-Drive Anonymous Share Listing

    public func listShare(
        rawUrl: String,
        cookieProvider: ((String) -> String?)? = nil
    ) async throws -> CloudShareListResult {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw MarcoError.invalidFormat("网盘分享链接为空")
        }
        let normalized = (try? CloudShareUrlNormalizer.normalizeCloudShareUrl(trimmed)) ?? trimmed
        guard let provider = CloudShareUrlNormalizer.cloudProviderForUrl(normalized) else {
            throw MarcoError.invalidFormat("不支持的网盘分享地址")
        }

        let rawResult: CloudShareListResult
        switch provider {
        case "quark":
            rawResult = try await quarkClient.listShare(shareUrl: normalized)
        case "ali":
            rawResult = try await aliClient.listShare(shareUrl: normalized)
        case "uc":
            let ucListing = try await listUcShareInternal(shareUrl: normalized)
            rawResult = ucListing.result
        case "baidu":
            let bdListing = try await listBaiduShareInternal(shareUrl: normalized, cookieProvider: cookieProvider)
            rawResult = bdListing.result
        case "115":
            rawResult = try await list115ShareInternal(shareUrl: normalized, cookieProvider: cookieProvider)
        default:
            throw MarcoError.unsupportedSite("暂不支持该网盘类型：\(provider)")
        }

        return Self.postProcessListResult(rawResult)
    }

    // MARK: - 2. Convert Listing To Episodes

    public func toEpisodes(_ result: CloudShareListResult) -> [CmsEpisode] {
        let processed = Self.postProcessListResult(result)
        let files = processed.files
        guard !files.isEmpty else { return [] }

        let useMultiVersionSpecSuffix = files.count <= 8
            && files.allSatisfy { Self.extractEpisodeOrderKey(from: $0.fileName) == nil }

        var usedNames: [String: Int] = [:]
        return files.map { entry in
            var displayName = Self.cleanDisplayEpisodeName(
                entry.fileName,
                specTags: useMultiVersionSpecSuffix ? entry.specTags : [],
                isSpecial: entry.isSpecial
            )
            let count = usedNames[displayName, default: 0] + 1
            usedNames[displayName] = count
            if count > 1 {
                if !entry.directoryPath.isEmpty {
                    let folderLeaf = entry.directoryPath.split(separator: "/").last.map(String.init) ?? ""
                    if !folderLeaf.isEmpty && !displayName.contains(folderLeaf) {
                        displayName = "\(folderLeaf) · \(displayName)"
                    } else {
                        displayName = "\(displayName) (\(count))"
                    }
                } else {
                    displayName = "\(displayName) (\(count))"
                }
            }

            return CmsEpisode(
                name: displayName,
                url: entry.playUrl.isEmpty ? entry.shareUrl : entry.playUrl,
                headers: [:],
                originalFileName: entry.fileName,
                directoryPath: entry.directoryPath,
                nameIsGenerated: false,
                subtitleUrls: entry.subtitleUrls
            )
        }
    }

    // MARK: - 3. Unified 5-Drive Playback Resolution

    public func resolvePlayback(
        rawUrl: String,
        storage: IOSStorageManager?,
        preferredQuality: String = "auto"
    ) async throws -> ResolvedPlayback {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let provider = CloudShareUrlNormalizer.cloudProviderForUrl(trimmed) else {
            throw MarcoError.invalidFormat("无法识别的网盘播放链接")
        }

        switch provider {
        case "quark":
            let cookie = storage?.netdiskCredential(for: "quark") ?? ""
            guard NetdiskSessionValidator.isUsable(driveKey: "quark", credential: cookie) else {
                throw MarcoError.unsupportedSite("请先在「设置 -> 4K 网盘账号」登录我的夸父（夸克网盘）")
            }
            let parsed = QuarkDriveClient.parseShareUrl(trimmed)
            return try await quarkClient.resolvePlayback(
                shareUrl: trimmed,
                fid: parsed?.fid ?? "",
                pdirFid: parsed?.initialPdirFid ?? "0",
                passcode: parsed?.passcode ?? "",
                cookie: cookie,
                preferredQuality: preferredQuality,
                onCookieRotated: { rotated in
                    if let storage = storage {
                        try? storage.setNetdiskCredential(rotated, for: "quark")
                    }
                }
            )

        case "ali":
            let cred = storage?.netdiskCredential(for: "ali") ?? ""
            guard NetdiskSessionValidator.isUsable(driveKey: "ali", credential: cred) else {
                throw MarcoError.unsupportedSite("请先在「设置 -> 4K 网盘账号」登录我的阿狸（阿里云盘）")
            }
            let parsed = AliShareClient.parseShareUrl(trimmed)
            return try await aliClient.resolvePlayback(
                shareUrl: trimmed,
                fid: parsed?.fid ?? "",
                passcode: parsed?.passcode ?? "",
                refreshToken: cred,
                preferredQuality: preferredQuality,
                onTokenRotated: { rotated in
                    if let storage = storage {
                        try? storage.setNetdiskCredential(rotated, for: "ali")
                    }
                }
            )

        case "uc":
            return try await resolveUcPlayback(rawUrl: trimmed, storage: storage)

        case "baidu":
            return try await resolveBaiduPlayback(rawUrl: trimmed, storage: storage)

        case "115":
            return try await resolve115Playback(rawUrl: trimmed, storage: storage)

        default:
            throw MarcoError.unsupportedSite("暂不支持该网盘类型：\(provider)")
        }
    }

    // MARK: - UC Anonymous Listing & Guest/Authed Resolution

    private struct UcShareContext {
        let pwdId: String
        let passcode: String
        let stoken: String
        let result: CloudShareListResult
    }

    private func listUcShareInternal(shareUrl: String) async throws -> UcShareContext {
        let parsed = try parseUcDescriptor(shareUrl)

        let tokenUrl = try buildUrl(
            base: ucApiBaseUrl,
            path: "/1/clouddrive/share/sharepage/token",
            query: ucCommonQuery()
        )
        let (tokenObj, _) = try await sendJsonRequest(
            url: tokenUrl,
            method: "POST",
            headers: [
                "User-Agent": Self.ucBrowserUA,
                "Referer": "https://drive.uc.cn/",
                "Accept": "application/json",
                "Content-Type": "application/json",
            ],
            jsonBody: ["pwd_id": parsed.pwdId, "passcode": parsed.passcode]
        )
        try checkUcPayload(tokenObj)
        let stoken = Self.str((tokenObj["data"] as? [String: Any])?["stoken"])
        guard !stoken.isEmpty else {
            throw MarcoError.networkFailure("UC 分享未返回访问凭据")
        }

        var walked = try await walkUcShare(
            parsed: parsed,
            stoken: stoken,
            rootId: parsed.initialPdirFid
        )
        if walked.files.isEmpty && parsed.initialPdirFid != "0" {
            walked = try await walkUcShare(
                parsed: parsed,
                stoken: stoken,
                rootId: "0"
            )
        }
        if walked.files.isEmpty && walked.archiveSeen {
            throw MarcoError.unsupported("原 UC 分享内仅含压缩包，暂无可直播视频")
        }

        let listResult = CloudShareListResult(
            provider: "uc",
            normalizedShareUrl: parsed.normalizedShareUrl,
            shareTitle: walked.shareTitle,
            files: walked.files,
            subtitles: walked.subtitles
        )
        return UcShareContext(pwdId: parsed.pwdId, passcode: parsed.passcode, stoken: stoken, result: listResult)
    }

    private func walkUcShare(
        parsed: UcDescriptor,
        stoken: String,
        rootId: String
    ) async throws -> (files: [CloudShareFileEntry], subtitles: [CloudShareFileEntry], shareTitle: String, archiveSeen: Bool) {
        var files: [CloudShareFileEntry] = []
        var subtitles: [CloudShareFileEntry] = []
        var shareTitle = ""
        var archiveSeen = false
        var pending: [(id: String, path: String)] = [(rootId, "")]
        var visited = Set<String>()
        var seenFiles = Set<String>()

        var cursor = 0
        while cursor < pending.count {
            try Task.checkCancellation()
            if cursor >= Self.maxDirectories {
                throw MarcoError.networkFailure("UC 分享目录过多，请打开更具体的分享目录")
            }
            let dir = pending[cursor]
            cursor += 1
            guard visited.insert(dir.id).inserted else { continue }

            var fetched = 0
            var pageFingerprints = Set<String>()

            for page in 1...200 {
                try Task.checkCancellation()
                var query = ucCommonQuery()
                query["pwd_id"] = parsed.pwdId
                query["stoken"] = stoken
                query["pdir_fid"] = dir.id
                query["force"] = "0"
                query["_page"] = "\(page)"
                query["_size"] = "\(Self.pageSize)"
                query["_fetch_banner"] = "0"
                query["_fetch_share"] = (dir.id == rootId && page == 1) ? "1" : "0"
                query["_fetch_total"] = "1"
                query["_sort"] = "file_type:asc,file_name:asc"

                let detailUrl = try buildUrl(
                    base: ucApiBaseUrl,
                    path: "/1/clouddrive/share/sharepage/detail",
                    query: query
                )
                let (detailObj, _) = try await sendJsonRequest(
                    url: detailUrl,
                    method: "GET",
                    headers: [
                        "User-Agent": Self.ucBrowserUA,
                        "Referer": "https://drive.uc.cn/",
                        "Accept": "application/json",
                    ]
                )
                try checkUcPayload(detailObj)
                guard let dataObj = detailObj["data"] as? [String: Any],
                      let rows = dataObj["list"] as? [[String: Any]]
                else {
                    throw MarcoError.invalidFormat("UC 分享目录响应无效")
                }
                if shareTitle.isEmpty, let shareMeta = dataObj["share"] as? [String: Any] {
                    shareTitle = Self.str(shareMeta["title"])
                }

                if !rows.isEmpty {
                    let fingerprint = rows.map { Self.str($0["fid"]) }.joined(separator: "|")
                    if !pageFingerprints.insert(fingerprint).inserted {
                        throw MarcoError.networkFailure("UC 分享分页重复，无法完整读取目录")
                    }
                }

                for row in rows {
                    let fid = Self.str(row["fid"])
                    let name = Self.str(row["file_name"])
                    guard !fid.isEmpty, !name.isEmpty else { continue }
                    let fullPath = dir.path.isEmpty ? name : "\(dir.path)/\(name)"
                    let isDir = ((row["dir"] as? Bool) == true) || (Self.optInt(row["file_type"]) == 0)
                    let size = Self.int64Val(row["size"])
                    let ext = (name as NSString).pathExtension.lowercased()
                    let fileToken = Self.str(row["share_fid_token"])

                    if isDir {
                        if !visited.contains(fid) && !pending.contains(where: { $0.id == fid }) {
                            pending.append((fid, fullPath))
                        }
                    } else if Self.isVideoRow(row, fileName: name, size: size) && seenFiles.insert(fid).inserted {
                        let playUri = Self.buildMmCloudUri(
                            provider: "uc",
                            shareUrl: parsed.normalizedShareUrl,
                            fid: fid,
                            parent: dir.id,
                            name: name,
                            size: size,
                            path: fullPath
                        )
                        files.append(CloudShareFileEntry(
                            provider: "uc",
                            fid: fid,
                            fileName: name,
                            parentDirId: dir.id,
                            directoryPath: dir.path,
                            size: size,
                            shareFidToken: fileToken,
                            passcode: parsed.passcode,
                            shareUrl: parsed.normalizedShareUrl,
                            playUrl: playUri
                        ))
                    } else if QuarkDriveClient.subtitleExtensions.contains(ext) && seenFiles.insert("sub:\(fid)").inserted {
                        let subUri = Self.buildMmCloudUri(
                            provider: "uc",
                            shareUrl: parsed.normalizedShareUrl,
                            fid: fid,
                            parent: dir.id,
                            name: name,
                            size: size,
                            path: fullPath
                        )
                        subtitles.append(CloudShareFileEntry(
                            provider: "uc",
                            fid: fid,
                            fileName: name,
                            parentDirId: dir.id,
                            directoryPath: dir.path,
                            size: size,
                            shareFidToken: fileToken,
                            passcode: parsed.passcode,
                            shareUrl: parsed.normalizedShareUrl,
                            playUrl: subUri
                        ))
                    } else if QuarkDriveClient.archiveExtensions.contains(ext) {
                        archiveSeen = true
                    }
                }

                fetched += rows.count
                if files.count > Self.maxFiles {
                    throw MarcoError.networkFailure("UC 分享视频过多，请打开更具体的分享目录")
                }
                let total = Self.intVal((detailObj["metadata"] as? [String: Any])?["_total"])
                if rows.isEmpty || (total > 0 && fetched >= total) || (total <= 0 && rows.count < Self.pageSize) {
                    break
                }
                if page == 200 {
                    throw MarcoError.networkFailure("UC 分享分页没有继续返回内容")
                }
            }
        }
        return (files, subtitles, shareTitle, archiveSeen)
    }

    private func resolveUcPlayback(rawUrl: String, storage: IOSStorageManager?) async throws -> ResolvedPlayback {
        let descriptor = try parseUcDescriptor(rawUrl)
        let ctx = try await listUcShareInternal(shareUrl: descriptor.normalizedShareUrl)
        let selected = (!descriptor.fid.isEmpty
            ? ctx.result.files.first(where: { $0.fid == descriptor.fid })
            : ctx.result.files.max(by: { $0.size < $1.size })) ?? ctx.result.files.first

        guard let file = selected else {
            throw MarcoError.networkFailure("原 UC 分享中已找不到此视频")
        }
        guard !file.shareFidToken.isEmpty else {
            throw MarcoError.networkFailure("UC 分享缺少文件访问凭据")
        }

        let dlUrl = try buildUrl(
            base: ucApiBaseUrl,
            path: "/1/clouddrive/file/download",
            query: ["entry": "ft", "fr": "pc", "pr": "UCBrowser"]
        )
        let payload: [String: Any] = [
            "fids": [file.fid],
            "pwd_id": ctx.pwdId,
            "stoken": ctx.stoken,
            "fids_token": [file.shareFidToken],
        ]

        // 1. Guest fast-download first (no login required!)
        var guestError: Error?
        do {
            let (respObj, http) = try await sendJsonRequest(
                url: dlUrl,
                method: "POST",
                headers: [
                    "User-Agent": Self.ucMediaUA,
                    "Referer": "https://fast.uc.cn/",
                    "Accept": "application/json",
                    "Content-Type": "application/json",
                    "Sec-Ch-Ua": "\"Not=A?Brand\";v=\"99\", \"Chromium\";v=\"100\", \"Google Chrome\";v=\"100\"",
                ],
                jsonBody: payload
            )
            let code = Self.optInt(respObj["code"])
            let status = Self.optInt(respObj["status"])
            if (code == nil || code == 0) && (status == nil || status == 200),
               let dataArr = respObj["data"] as? [[String: Any]],
               let row = dataArr.first,
               !Self.isUcDecoyDownloadRow(row, expectedFid: file.fid, expectedSize: file.size),
               let mediaUrl = Self.validMediaUrl(Self.str(row["download_url"]))
            {
                var headers: [String: String] = [
                    "User-Agent": Self.ucMediaUA,
                    "Referer": "https://drive.uc.cn/",
                ]
                let cookies = Self.extractSetCookies(from: http)
                if let pugs = cookies["__pugs"], !pugs.isEmpty {
                    headers["Cookie"] = "__pugs=\(pugs)"
                }
                let badge = NetdiskShareResolver.inferResolutionBadge(from: file.fileName, fallbackQuality: "auto")
                return ResolvedPlayback(
                    originalUrl: mediaUrl.absoluteString,
                    playableUrl: mediaUrl,
                    headers: headers,
                    isProxied: false,
                    kernelLabel: "UC 游客极速原画",
                    resolutionBadge: badge.isEmpty ? "UC 原画" : badge
                )
            }
        } catch {
            guestError = error
        }

        // 2. Authenticated fallback: refresh __puus via /1/clouddrive/config then download
        let rawCred = storage?.netdiskCredential(for: "uc") ?? ""
        let cleanCred = NetdiskSessionValidator.extractCookieHeader(driveKey: "uc", credential: rawCred)
        var cookies = NetdiskSessionValidator.parseCookiePairs(cleanCred).filter { $0.key == "__pus" || $0.key == "__puus" }
        guard !cookies.isEmpty else {
            if let guestError = guestError {
                throw MarcoError.unsupportedSite("此 UC 视频需要已登录账号（游客直链不可用：\(guestError.localizedDescription)），请在设置中扫码登录")
            }
            throw MarcoError.unsupportedSite("此 UC 视频需要已登录账号，请在「设置 -> 4K 网盘账号」登录优汐（UC 网盘）")
        }
        if cookies["__pus"] != nil {
            cookies.removeValue(forKey: "__puus")
        }

        let cfgUrl = try buildUrl(
            base: ucApiBaseUrl,
            path: "/1/clouddrive/config",
            query: ["pr": "UCBrowser", "fr": "pc"]
        )
        let (cfgObj, cfgHttp) = try await sendJsonRequest(
            url: cfgUrl,
            method: "GET",
            headers: [
                "User-Agent": Self.ucMediaUA,
                "Referer": "https://drive.uc.cn/",
                "Origin": "https://drive.uc.cn",
                "Accept": "application/json",
                "Cookie": Self.formatCookieMap(cookies),
            ]
        )
        try checkUcPayload(cfgObj)
        for (k, v) in Self.extractSetCookies(from: cfgHttp) where (k == "__pus" || k == "__puus") && !v.isEmpty {
            cookies[k] = v
        }

        let (authObj, authHttp) = try await sendJsonRequest(
            url: dlUrl,
            method: "POST",
            headers: [
                "User-Agent": Self.ucMediaUA,
                "Referer": "https://drive.uc.cn/",
                "Origin": "https://drive.uc.cn",
                "Accept": "application/json",
                "Content-Type": "application/json",
                "Cookie": Self.formatCookieMap(cookies),
                "Sec-Ch-Ua": "\"Not=A?Brand\";v=\"99\", \"Chromium\";v=\"100\", \"Google Chrome\";v=\"100\"",
            ],
            jsonBody: payload
        )
        try checkUcPayload(authObj)
        for (k, v) in Self.extractSetCookies(from: authHttp) where (k == "__pus" || k == "__puus") && !v.isEmpty {
            cookies[k] = v
        }
        guard let dataArr = authObj["data"] as? [[String: Any]],
              let row = dataArr.first,
              !Self.isUcDecoyDownloadRow(row, expectedFid: file.fid, expectedSize: file.size),
              let mediaUrl = Self.validMediaUrl(Self.str(row["download_url"]))
        else {
            throw MarcoError.networkFailure("UC 登录后仍未返回原始文件，请检查账号权限")
        }

        let accountCookie = Self.formatCookieMap(cookies)
        let badge = NetdiskShareResolver.inferResolutionBadge(from: file.fileName, fallbackQuality: "auto")
        return ResolvedPlayback(
            originalUrl: mediaUrl.absoluteString,
            playableUrl: mediaUrl,
            headers: [
                "Cookie": accountCookie,
                "User-Agent": Self.ucMediaUA,
                "Referer": "https://drive.uc.cn/",
                "Origin": "https://drive.uc.cn",
            ],
            isProxied: false,
            kernelLabel: "UC 账号原画",
            resolutionBadge: badge.isEmpty ? "UC 原画" : badge
        )
    }

    // MARK: - Baidu Anonymous Listing & DLNA Playback Resolution

    private struct BaiduShareContext {
        let shareId: String
        let uk: String
        let sekey: String
        let result: CloudShareListResult
    }

    private final class CookieJarBox {
        var map: [String: String] = [:]
    }

    private func listBaiduShareInternal(
        shareUrl: String,
        cookieProvider: ((String) -> String?)?
    ) async throws -> BaiduShareContext {
        let parsed = try parseBaiduDescriptor(shareUrl)
        let cookieJar = CookieJarBox()
        var sekey = ""

        // Step 1: Landing GET /s/<id> to absorb visitor cookies (BDCLND / BAIDUID)
        var landingQuery: [String: String] = [:]
        if !parsed.passcode.isEmpty { landingQuery["pwd"] = parsed.passcode }
        let landingUrl = try buildUrl(base: baiduBaseUrl, path: "/s/\(parsed.shareCode)", query: landingQuery)
        var landingReq = URLRequest(url: landingUrl, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        landingReq.httpMethod = "GET"
        landingReq.setValue(Self.baiduShareUA, forHTTPHeaderField: "User-Agent")
        landingReq.setValue("https://pan.baidu.com/", forHTTPHeaderField: "Referer")
        landingReq.setValue("application/json", forHTTPHeaderField: "Accept")
        let (_, landingHttp, _) = try await httpClient.send(landingReq, followRedirects: false)
        Self.absorbBaiduVisitorCookies(from: landingHttp, into: &cookieJar.map)

        // Step 2: Verify passcode if present -> randsk / BDCLND
        if !parsed.passcode.isEmpty {
            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            let verifyUrl = try buildUrl(
                base: baiduBaseUrl,
                path: "/share/verify",
                query: [
                    "t": "\(nowMs)",
                    "surl": parsed.shortId,
                    "channel": "chunlei",
                    "web": "1",
                    "bdstoken": "",
                    "logid": "",
                    "clienttype": "0",
                ]
            )
            let referer = "https://pan.baidu.com/share/init?surl=\(parsed.shareCode)&pwd=\(parsed.passcode)"
            let verifyObj = try await baiduJsonWithRetry(
                url: verifyUrl,
                form: ["pwd": parsed.passcode, "vcode": "", "vcode_str": ""],
                referer: referer,
                cookieJar: cookieJar,
                cookieProvider: cookieProvider
            )
            try checkBaiduPayload(verifyObj)
            sekey = Self.str(verifyObj["randsk"])
            guard !sekey.isEmpty else {
                throw MarcoError.invalidFormat("百度分享提取码验证未完成")
            }
            cookieJar.map["BDCLND"] = sekey
        } else {
            sekey = cookieJar.map["BDCLND"] ?? ""
        }

        // Step 3: Recursive BFS /share/list (root vs subdir parameter contract)
        var files: [CloudShareFileEntry] = []
        var subtitles: [CloudShareFileEntry] = []
        var dirs: [(id: String, path: String)] = [("0", "")]
        var seenDirs = Set<String>()
        var seenFiles = Set<String>()
        var uk = ""
        var shareId = ""

        var cursor = 0
        while cursor < dirs.count {
            try Task.checkCancellation()
            if cursor >= Self.maxDirectories {
                throw MarcoError.networkFailure("百度分享目录过多，请打开更具体的分享目录")
            }
            let dir = dirs[cursor]
            let isRoot = (cursor == 0)
            cursor += 1
            guard seenDirs.insert(dir.id).inserted else { continue }
            if !isRoot && (uk.isEmpty || shareId.isEmpty) {
                throw MarcoError.networkFailure("百度分享未返回目录所属信息，请重新打开分享")
            }

            let perPage = isRoot ? 20 : Self.pageSize
            var pageFingerprints = Set<String>()

            for page in 1...200 {
                try Task.checkCancellation()
                var query: [String: String] = ["page": "\(page)", "num": "\(perPage)"]
                if isRoot {
                    query["desc"] = "1"
                    query["showempty"] = "0"
                    query["order"] = "time"
                    query["view_mode"] = "1"
                    query["channel"] = "chunlei"
                    query["web"] = "1"
                    query["bdstoken"] = ""
                    query["clienttype"] = "0"
                    query["shorturl"] = parsed.shortId
                    query["root"] = "1"
                } else {
                    query["sekey"] = sekey
                    query["uk"] = uk
                    query["shareid"] = shareId
                    query["dir"] = dir.path
                }

                let listUrl = try buildUrl(base: baiduBaseUrl, path: "/share/list", query: query)
                let listObj = try await baiduJsonWithRetry(
                    url: listUrl,
                    form: nil,
                    referer: "https://pan.baidu.com/",
                    cookieJar: cookieJar,
                    cookieProvider: cookieProvider
                )
                try checkBaiduPayload(listObj)

                let respUk = Self.str(listObj["uk"])
                if !respUk.isEmpty { uk = respUk }
                let respShareId = Self.str(listObj["share_id"])
                if !respShareId.isEmpty { shareId = respShareId }

                guard let rows = listObj["list"] as? [[String: Any]] else {
                    throw MarcoError.invalidFormat("百度分享目录响应无效")
                }
                if !rows.isEmpty {
                    let fingerprint = rows.map { Self.str($0["fs_id"]) }.joined(separator: "|")
                    if !pageFingerprints.insert(fingerprint).inserted {
                        throw MarcoError.networkFailure("百度分享分页重复，无法完整读取目录")
                    }
                }

                for row in rows {
                    let fsId = Self.str(row["fs_id"])
                    let name = Self.str(row["server_filename"])
                    let path = Self.str(row["path"])
                    guard !fsId.isEmpty, !name.isEmpty else { continue }
                    let isDir = Self.intVal(row["isdir"]) == 1
                    let size = Self.int64Val(row["size"])
                    let ext = (name as NSString).pathExtension.lowercased()

                    if isDir {
                        if !seenDirs.contains(fsId) && !dirs.contains(where: { $0.id == fsId }) {
                            guard !path.isEmpty else {
                                throw MarcoError.networkFailure("百度分享未返回子目录路径，无法继续读取")
                            }
                            dirs.append((fsId, path))
                        }
                    } else if Self.isVideoRow(row, fileName: name, size: size) && seenFiles.insert(fsId).inserted {
                        let playUri = Self.buildMmCloudUri(
                            provider: "baidu",
                            shareUrl: parsed.normalizedShareUrl,
                            fid: fsId,
                            parent: dir.id,
                            name: name,
                            size: size,
                            path: path
                        )
                        files.append(CloudShareFileEntry(
                            provider: "baidu",
                            fid: fsId,
                            fileName: name,
                            parentDirId: dir.id,
                            directoryPath: Self.parentDirectoryPath(from: path, fallback: dir.path),
                            size: size,
                            passcode: parsed.passcode,
                            shareUrl: parsed.normalizedShareUrl,
                            playUrl: playUri
                        ))
                    } else if QuarkDriveClient.subtitleExtensions.contains(ext) && seenFiles.insert("sub:\(fsId)").inserted {
                        let subUri = Self.buildMmCloudUri(
                            provider: "baidu",
                            shareUrl: parsed.normalizedShareUrl,
                            fid: fsId,
                            parent: dir.id,
                            name: name,
                            size: size,
                            path: path
                        )
                        subtitles.append(CloudShareFileEntry(
                            provider: "baidu",
                            fid: fsId,
                            fileName: name,
                            parentDirId: dir.id,
                            directoryPath: Self.parentDirectoryPath(from: path, fallback: dir.path),
                            size: size,
                            passcode: parsed.passcode,
                            shareUrl: parsed.normalizedShareUrl,
                            playUrl: subUri
                        ))
                    }
                }

                if files.count > Self.maxFiles {
                    throw MarcoError.networkFailure("百度分享视频过多，请打开更具体的分享目录")
                }
                if rows.count < perPage { break }
                if page == 200 {
                    throw MarcoError.networkFailure("百度分享分页没有继续返回内容")
                }
            }
        }

        let result = CloudShareListResult(
            provider: "baidu",
            normalizedShareUrl: parsed.normalizedShareUrl,
            files: files,
            subtitles: subtitles
        )
        return BaiduShareContext(shareId: shareId, uk: uk, sekey: sekey, result: result)
    }

    private func resolveBaiduPlayback(rawUrl: String, storage: IOSStorageManager?) async throws -> ResolvedPlayback {
        let rawCred = storage?.netdiskCredential(for: "baidu") ?? ""
        let accountCookies = Self.parseBaiduAccountCookies(rawCred)
        guard let bduss = accountCookies["BDUSS"], !bduss.isEmpty else {
            throw MarcoError.unsupportedSite("请先在「设置 -> 4K 网盘账号」登录我的嘟嘟（百度网盘）")
        }

        let parsed = try parseBaiduDescriptor(rawUrl)
        let ctx = try await listBaiduShareInternal(
            shareUrl: parsed.normalizedShareUrl,
            cookieProvider: { _ in rawCred }
        )

        let selected = (!parsed.fid.isEmpty
            ? ctx.result.files.first(where: { $0.fid == parsed.fid })
            : ctx.result.files.max(by: { $0.size < $1.size })) ?? ctx.result.files.first
        guard let file = selected else {
            throw MarcoError.networkFailure("原百度分享中已找不到此视频")
        }
        guard !ctx.shareId.isEmpty, !ctx.uk.isEmpty else {
            throw MarcoError.networkFailure("百度分享缺少原始文件归属信息")
        }

        // Step 1: Fetch uid from mbd.baidu.com/userx/v1/info/get
        let infoUrl = try buildUrl(
            base: baiduMbdBaseUrl,
            path: "/userx/v1/info/get",
            query: [
                "appname": "baiduboxapp",
                "fields": "[\"bg_image\",\"member\",\"uid\",\"avatar\",\"avatar_member\"]",
                "client": "",
                "clientfrom": "",
                "lang": "zh-cn",
                "tpl": "",
                "ttt": "",
            ]
        )
        let (infoObj, _) = try await sendJsonRequest(
            url: infoUrl,
            method: "GET",
            headers: [
                "User-Agent": Self.baiduInfoUA,
                "Accept": "application/json",
                "Cookie": Self.formatCookieMap(accountCookies),
            ]
        )
        try checkBaiduPayload(infoObj)
        let fields = ((infoObj["data"] as? [String: Any])?["fields"] as? [String: Any]) ?? [:]
        let uid = Self.str(fields["uid"])
        guard !uid.isEmpty else {
            throw MarcoError.unsupportedSite("百度登录会话已失效，请重新登录")
        }

        // Step 2: Compute SHA1 rand signature and call /share/list?origin=dlna
        let timeStr = "\(Int64(Date().timeIntervalSince1970 * 1000))"
        let bdussSha1 = Self.sha1Hex(bduss)
        let randInput = "\(bdussSha1)\(uid)ebrcUYiuxaZv2XGu7KIYKxUrqfnOfpDF\(timeStr)\(Self.baiduDlnaDevice)11.30.2ae5821440fab5e1a61a025f014bd8972"
        let rand = Self.sha1Hex(randInput)
        let decodedSekey = ctx.sekey.removingPercentEncoding ?? ctx.sekey

        var dlnaCookies = accountCookies
        if !ctx.sekey.isEmpty { dlnaCookies["BDCLND"] = ctx.sekey }

        let dlnaUrl = try buildUrl(
            base: baiduBaseUrl,
            path: "/share/list",
            query: [
                "shareid": ctx.shareId,
                "uk": ctx.uk,
                "fid": file.fid,
                "sekey": decodedSekey,
                "origin": "dlna",
                "devuid": Self.baiduDlnaDevice,
                "clienttype": "1",
                "channel": "android_12_zhao_bd-netdisk_1024266h",
                "version": "11.30.2",
                "time": timeStr,
                "rand": rand,
            ]
        )
        let (dlnaObj, _) = try await sendJsonRequest(
            url: dlnaUrl,
            method: "GET",
            headers: [
                "User-Agent": Self.baiduMediaUA,
                "Referer": "https://pan.baidu.com/",
                "Accept": "application/json",
                "Cookie": Self.formatCookieMap(dlnaCookies),
            ]
        )
        try checkBaiduPayload(dlnaObj)
        guard let list = dlnaObj["list"] as? [[String: Any]], !list.isEmpty else {
            throw MarcoError.networkFailure("百度未返回该原始文件的播放地址")
        }
        let row = list.first(where: { Self.str($0["fs_id"]) == file.fid }) ?? list.first!
        guard let mediaUrl = Self.validMediaUrl(Self.str(row["dlink"])) else {
            throw MarcoError.networkFailure("百度未返回该原始文件的播放地址")
        }

        let badge = NetdiskShareResolver.inferResolutionBadge(from: file.fileName, fallbackQuality: "auto")
        return ResolvedPlayback(
            originalUrl: mediaUrl.absoluteString,
            playableUrl: mediaUrl,
            headers: [
                "Cookie": Self.formatCookieMap(accountCookies),
                "User-Agent": Self.baiduMediaUA,
                "Referer": "https://pan.baidu.com/",
            ],
            isProxied: false,
            kernelLabel: "百度 DLNA 原画",
            resolutionBadge: badge.isEmpty ? "蓝光" : badge
        )
    }

    // MARK: - 115 Anonymous Share Listing & Resolution

    private func list115ShareInternal(
        shareUrl: String,
        cookieProvider: ((String) -> String?)?
    ) async throws -> CloudShareListResult {
        let parsed = try parse115Descriptor(shareUrl)
        var reqHeaders: [String: String] = [
            "User-Agent": NetdiskService.desktopChromeUA,
            "Referer": "https://115.com/",
            "Origin": "https://115.com",
            "Accept": "application/json, text/plain, */*",
        ]
        if let rawCookie = cookieProvider?("115") {
            let clean = NetdiskSessionValidator.extractCookieHeader(driveKey: "115", credential: rawCookie)
            if !clean.isEmpty { reqHeaders["Cookie"] = clean }
        }

        var files: [CloudShareFileEntry] = []
        var subtitles: [CloudShareFileEntry] = []
        var shareTitle = ""
        var pending: [(cid: String, path: String)] = [("0", "")]
        var visitedCids = Set<String>()
        var seenIds = Set<String>()

        var cursor = 0
        while cursor < pending.count {
            try Task.checkCancellation()
            if cursor >= Self.maxDirectories {
                throw MarcoError.networkFailure("115 分享目录过多，请打开较小的分享目录")
            }
            let dir = pending[cursor]
            cursor += 1
            guard visitedCids.insert(dir.cid).inserted else { continue }

            var offset = 0
            for _ in 0..<100 {
                try Task.checkCancellation()
                let snapUrl = try buildUrl(
                    base: drive115ApiBaseUrl,
                    path: "/share/snap",
                    query: [
                        "share_code": parsed.shareCode,
                        "receive_code": parsed.passcode,
                        "offset": "\(offset)",
                        "limit": "\(Self.pageSize)",
                        "cid": dir.cid,
                    ]
                )
                let (snapObj, _) = try await sendJsonRequest(url: snapUrl, method: "GET", headers: reqHeaders)
                if let state = snapObj["state"] as? Bool, !state {
                    let errMsg = Self.str(snapObj["error"])
                    throw MarcoError.networkFailure(errMsg.isEmpty ? "115 分享链接已失效或提取码错误" : errMsg)
                }
                let dataObj = (snapObj["data"] as? [String: Any]) ?? [:]
                if shareTitle.isEmpty, let info = dataObj["shareinfo"] as? [String: Any] {
                    shareTitle = Self.str(info["share_title"])
                }
                let rows = (dataObj["list"] as? [[String: Any]]) ?? []
                if rows.isEmpty { break }

                for row in rows {
                    let fid = Self.str(row["fid"])
                    let childCid = Self.str(row["cid"])
                    let pickCode = Self.str(row["pc"])
                    let name = Self.str(row["n"])
                    let sha1 = Self.str(row["sha"])
                    let size = Self.int64Val(row["s"])
                    guard !name.isEmpty else { continue }
                    let isDir = fid.isEmpty
                    let ext = (name as NSString).pathExtension.lowercased()

                    if isDir {
                        if !childCid.isEmpty && !visitedCids.contains(childCid) && !pending.contains(where: { $0.cid == childCid }) {
                            let nextPath = dir.path.isEmpty ? name : "\(dir.path)/\(name)"
                            pending.append((childCid, nextPath))
                        }
                    } else {
                        let effectiveId = !pickCode.isEmpty ? pickCode : fid
                        guard !effectiveId.isEmpty else { continue }
                        if QuarkDriveClient.videoExtensions.contains(ext)
                            || (ext == "mp3" && size >= Self.mp3MinBytes)
                        {
                            if seenIds.insert(effectiveId).inserted {
                                let playUri = Self.buildMmCloudUri(
                                    provider: "115",
                                    shareUrl: parsed.normalizedShareUrl,
                                    fid: effectiveId,
                                    parent: dir.cid,
                                    name: name,
                                    size: size,
                                    path: dir.path.isEmpty ? name : "\(dir.path)/\(name)",
                                    extra: ["file_id": fid]
                                )
                                files.append(CloudShareFileEntry(
                                    provider: "115",
                                    fid: effectiveId,
                                    fileName: name,
                                    parentDirId: dir.cid,
                                    directoryPath: dir.path,
                                    size: size,
                                    shareFidToken: fid,
                                    passcode: parsed.passcode,
                                    shareUrl: parsed.normalizedShareUrl,
                                    sha1: sha1,
                                    playUrl: playUri
                                ))
                            }
                        } else if QuarkDriveClient.subtitleExtensions.contains(ext), seenIds.insert("sub:\(effectiveId)").inserted {
                            let subUri = Self.buildMmCloudUri(
                                provider: "115",
                                shareUrl: parsed.normalizedShareUrl,
                                fid: effectiveId,
                                parent: dir.cid,
                                name: name,
                                size: size,
                                path: dir.path.isEmpty ? name : "\(dir.path)/\(name)",
                                extra: ["file_id": fid]
                            )
                            subtitles.append(CloudShareFileEntry(
                                provider: "115",
                                fid: effectiveId,
                                fileName: name,
                                parentDirId: dir.cid,
                                directoryPath: dir.path,
                                size: size,
                                shareFidToken: fid,
                                passcode: parsed.passcode,
                                shareUrl: parsed.normalizedShareUrl,
                                sha1: sha1,
                                playUrl: subUri
                            ))
                        }
                    }
                }

                offset += rows.count
                let total = Self.intVal(dataObj["count"])
                if rows.count < Self.pageSize || (total > 0 && offset >= total) {
                    break
                }
            }
        }

        return CloudShareListResult(
            provider: "115",
            normalizedShareUrl: parsed.normalizedShareUrl,
            shareTitle: shareTitle,
            files: files,
            subtitles: subtitles
        )
    }

    private func resolve115Playback(rawUrl: String, storage: IOSStorageManager?) async throws -> ResolvedPlayback {
        let rawCred = storage?.netdiskCredential(for: "115") ?? ""
        let cookie = NetdiskSessionValidator.extractCookieHeader(driveKey: "115", credential: rawCred)
        guard NetdiskSessionValidator.isUsable(driveKey: "115", credential: cookie) else {
            throw MarcoError.unsupportedSite("请先在「设置 -> 4K 网盘账号」登录我的 115（115 网盘）")
        }

        let parsed = try parse115Descriptor(rawUrl)
        let headers: [String: String] = [
            "User-Agent": NetdiskService.desktopChromeUA,
            "Origin": "https://115.com",
            "Referer": "https://115.com/",
            "Accept": "application/json, text/plain, */*",
            "Cookie": cookie,
        ]

        let listing = try await list115ShareInternal(
            shareUrl: parsed.normalizedShareUrl,
            cookieProvider: { _ in cookie }
        )
        let selected = (!parsed.fid.isEmpty
            ? listing.files.first(where: { $0.fid == parsed.fid || $0.shareFidToken == parsed.fid })
            : listing.files.max(by: { $0.size < $1.size })) ?? listing.files.first
        guard let file = selected else {
            throw MarcoError.networkFailure("115 分享目录中未找到可播放视频")
        }

        // 1. Try direct files/download with pickcode first
        if let directUrl = await try115DownloadOrVideo(pickCode: file.fid, headers: headers) {
            return make115Playback(url: directUrl, fileName: file.fileName, cookie: cookie)
        }

        // 2. Receive share file into `MarcoMovie分享播放`, then resolve owned pickcode
        let targetCid = try await ensure115PlaybackFolder(headers: headers)
        let receiveFileId = !file.shareFidToken.isEmpty ? file.shareFidToken : file.fid
        let receiveUrl = try buildUrl(base: drive115ApiBaseUrl, path: "/share/receive", query: [:])
        let formBody = Self.formEncode([
            "share_code": parsed.shareCode,
            "receive_code": parsed.passcode,
            "file_id": receiveFileId,
            "cid": targetCid,
        ])
        let (_, _) = try await sendJsonRequest(
            url: receiveUrl,
            method: "POST",
            headers: headers.merging(["Content-Type": "application/x-www-form-urlencoded; charset=UTF-8"]) { _, new in new },
            rawBody: Data(formBody.utf8)
        )

        let listOwnedUrl = try buildUrl(
            base: drive115ApiBaseUrl,
            path: "/files",
            query: [
                "aid": "1",
                "cid": targetCid,
                "o": "user_ptime",
                "asc": "0",
                "offset": "0",
                "limit": "100",
                "show_dir": "0",
                "format": "json",
            ]
        )
        let (ownedObj, _) = try await sendJsonRequest(url: listOwnedUrl, method: "GET", headers: headers)
        let ownedRows = (ownedObj["data"] as? [[String: Any]]) ?? []
        let matchedRow = ownedRows.first(where: {
            (!file.sha1.isEmpty && Self.str($0["sha"]).lowercased() == file.sha1.lowercased())
                || Self.str($0["n"]) == file.fileName
        }) ?? ownedRows.first

        if let ownedPickCode = matchedRow.map({ Self.str($0["pc"]) }),
           !ownedPickCode.isEmpty,
           let resolvedUrl = await try115DownloadOrVideo(pickCode: ownedPickCode, headers: headers)
        {
            return make115Playback(url: resolvedUrl, fileName: file.fileName, cookie: cookie)
        }

        throw MarcoError.networkFailure("115 未返回有效直链，请检查会话或 VIP 权限")
    }

    private func ensure115PlaybackFolder(headers: [String: String]) async throws -> String {
        let listUrl = try buildUrl(
            base: drive115ApiBaseUrl,
            path: "/files",
            query: ["aid": "1", "cid": "0", "offset": "0", "limit": "200", "show_dir": "1", "format": "json"]
        )
        let (rootObj, _) = try await sendJsonRequest(url: listUrl, method: "GET", headers: headers)
        let rows = (rootObj["data"] as? [[String: Any]]) ?? []
        for row in rows {
            if Self.str(row["fid"]).isEmpty && Self.str(row["n"]) == Self.playbackFolder115 {
                let cid = Self.str(row["cid"])
                if !cid.isEmpty { return cid }
            }
        }
        let addUrl = try buildUrl(base: drive115ApiBaseUrl, path: "/files/add", query: [:])
        let formBody = Self.formEncode(["pid": "0", "cname": Self.playbackFolder115])
        let (addObj, _) = try await sendJsonRequest(
            url: addUrl,
            method: "POST",
            headers: headers.merging(["Content-Type": "application/x-www-form-urlencoded; charset=UTF-8"]) { _, new in new },
            rawBody: Data(formBody.utf8)
        )
        let newCid = Self.str(addObj["cid"]).isEmpty ? Self.str(addObj["file_id"]) : Self.str(addObj["cid"])
        return newCid.isEmpty ? "0" : newCid
    }

    private func try115DownloadOrVideo(pickCode: String, headers: [String: String]) async -> URL? {
        if let dlUrl = try? buildUrl(base: drive115ApiBaseUrl, path: "/files/download", query: ["pickcode": pickCode]),
           let (dlObj, _) = try? await sendJsonRequest(url: dlUrl, method: "GET", headers: headers),
           let direct = Self.validMediaUrl(Self.str(dlObj["file_url"]))
        {
            return direct
        }
        if let vidUrl = try? buildUrl(base: drive115ApiBaseUrl, path: "/files/video", query: ["pickcode": pickCode]),
           let (vidObj, _) = try? await sendJsonRequest(url: vidUrl, method: "GET", headers: headers),
           let videoStream = Self.validMediaUrl(Self.str(vidObj["video_url"]))
        {
            return videoStream
        }
        return nil
    }

    private func make115Playback(url: URL, fileName: String, cookie: String) -> ResolvedPlayback {
        let badge = NetdiskShareResolver.inferResolutionBadge(from: fileName, fallbackQuality: "auto")
        return ResolvedPlayback(
            originalUrl: url.absoluteString,
            playableUrl: url,
            headers: [
                "Cookie": cookie,
                "Origin": "https://115.com",
                "Referer": "https://115.com/",
                "User-Agent": NetdiskService.desktopChromeUA,
            ],
            isProxied: false,
            kernelLabel: "115 原画",
            resolutionBadge: badge.isEmpty ? "115 原画" : badge
        )
    }

    // MARK: - Post-Processing: Sibling Subtitles, Ad Filtering, Spec Badges & Natural Sort

    public static func postProcessListResult(_ result: CloudShareListResult) -> CloudShareListResult {
        guard !result.files.isEmpty else { return result }

        // 1. Sibling subtitle matching + spec tags + special detection
        var enriched = result.files.map { entry -> CloudShareFileEntry in
            var copy = entry
            if copy.specTags.isEmpty {
                copy.specTags = extractSpecTags(fileName: copy.fileName, directoryPath: copy.directoryPath)
            }
            if !copy.isSpecial {
                copy.isSpecial = isSpecialOrExtraFile(fileName: copy.fileName, directoryPath: copy.directoryPath)
            }
            return copy
        }

        // Attach sibling subtitles
        if !result.subtitles.isEmpty {
            let videoCountByDir = Dictionary(grouping: enriched, by: { "\($0.parentDirId)|\($0.directoryPath)" })
                .mapValues(\.count)
            for idx in enriched.indices {
                let video = enriched[idx]
                let dirKey = "\(video.parentDirId)|\(video.directoryPath)"
                let dirVideoCount = videoCountByDir[dirKey] ?? 1
                let videoStem = normalizedFileStem(video.fileName)

                let matchedSubs = result.subtitles.filter { sub in
                    guard sub.parentDirId == video.parentDirId && sub.directoryPath == video.directoryPath else {
                        return false
                    }
                    if dirVideoCount == 1 { return true }
                    let subStem = normalizedFileStem(sub.fileName)
                    if subStem == videoStem || subStem.hasPrefix(videoStem) || videoStem.hasPrefix(subStem) {
                        return true
                    }
                    if let vEp = extractEpisodeOrderKey(from: video.fileName),
                       let sEp = extractEpisodeOrderKey(from: sub.fileName),
                       vEp.season == sEp.season && vEp.episode == sEp.episode
                    {
                        return true
                    }
                    return false
                }

                if !matchedSubs.isEmpty {
                    var urls = enriched[idx].subtitleUrls
                    var seen = Set(urls)
                    for sub in matchedSubs {
                        let ref = sub.playUrl.isEmpty ? sub.fileName : sub.playUrl
                        if !ref.isEmpty && seen.insert(ref).inserted {
                            urls.append(ref)
                        }
                    }
                    enriched[idx].subtitleUrls = urls
                }
            }
        }

        // 2. Filter ad / trash / promo videos (safe fallback: keep all if filtering would empty the list)
        let nonPromo = enriched.filter { !isAdOrPromoFile($0) }
        var filtered = nonPromo.isEmpty ? enriched : nonPromo

        // 3. Natural episode sorting (main features before specials, S01E01 / EP01 / 第01集 / natural numeric order)
        filtered.sort { lhs, rhs in
            if lhs.isSpecial != rhs.isSpecial {
                return !lhs.isSpecial
            }
            let lEp = extractEpisodeOrderKey(from: lhs.fileName)
            let rEp = extractEpisodeOrderKey(from: rhs.fileName)
            if let l = lEp, let r = rEp {
                if l.season != r.season { return l.season < r.season }
                if l.episode != r.episode { return l.episode < r.episode }
            } else if (lEp != nil) != (rEp != nil) {
                return lEp != nil
            }
            if lhs.directoryPath != rhs.directoryPath {
                return lhs.directoryPath.localizedStandardCompare(rhs.directoryPath) == .orderedAscending
            }
            return lhs.fileName.localizedStandardCompare(rhs.fileName) == .orderedAscending
        }

        return CloudShareListResult(
            provider: result.provider,
            normalizedShareUrl: result.normalizedShareUrl,
            shareTitle: result.shareTitle,
            files: filtered,
            subtitles: result.subtitles,
            warnings: result.warnings
        )
    }

    public static func isAdOrPromoFile(_ entry: CloudShareFileEntry) -> Bool {
        let lower = entry.fileName.lowercased()
        let promoKeywords = [
            "广告", "推广", "防失联", "防走失", "备用群", "加群", "进群", "公众号",
            "微信群", "qq群", "资源群", "福利群", "扫码", "免费领", "免责声明",
            "失效补链", "网站导航", "最新地址", "永久域名", "片头广告", "关注公众号",
            "更多资源", "每日更新", "资源合集", "联系客服",
        ]
        if promoKeywords.contains(where: { lower.contains($0) }) {
            return true
        }
        // Small (< 15 MB) sample/promo/readme videos
        if entry.size > 0 && entry.size < 15 * 1024 * 1024 {
            let smallJunk = ["sample", "宣传片", "必看", "教程", "说明", "notice", "readme", "intro"]
            if smallJunk.contains(where: { lower.contains($0) }) {
                return true
            }
        }
        return false
    }

    public static func isSpecialOrExtraFile(fileName: String, directoryPath: String = "") -> Bool {
        let combined = "\(directoryPath)/\(fileName)".lowercased()
        let specialKeywords = [
            "花絮", "特辑", "预告", "番外", "彩蛋", "访谈", "幕后", "先导",
            "making of", "behind the scenes", "trailer", "teaser", "featurette", "bonus",
            "ncop", "nced", "pv", "cm", "menu",
        ]
        for kw in specialKeywords {
            if kw.count <= 2 {
                if let re = try? NSRegularExpression(pattern: "(?:^|[\\s._\\-\\[\\(【（])\(NSRegularExpression.escapedPattern(for: kw))(?=$|[\\s._\\-\\]\\)】）\\d])", options: [.caseInsensitive]),
                   re.firstMatch(in: combined, range: NSRange(combined.startIndex..., in: combined)) != nil
                {
                    return true
                }
            } else if combined.contains(kw) {
                return true
            }
        }
        return false
    }

    public static func extractSpecTags(fileName: String, directoryPath: String = "") -> [String] {
        let blob = "\(directoryPath) \(fileName)"
        let lower = blob.lowercased()
        var tags: [String] = []
        func add(_ tag: String) {
            if !tags.contains(tag) { tags.append(tag) }
        }

        if lower.contains("2160p") || lower.contains("4k") || lower.contains("uhd") {
            add("4K")
        } else if lower.contains("1440p") || lower.contains("2k") {
            add("2K")
        } else if lower.contains("1080p") || lower.contains("fhd") {
            add("1080P")
        }

        if blob.contains("杜比视界")
            || lower.contains("dolby vision")
            || lower.contains("dovi")
            || lower.contains("dvhe")
            || lower.contains("dvh1")
            || matchesRegex(blob, pattern: #"(?:^|[\s._\-\[\(【（])DV(?=$|[\s._\-\]\)】）])"#)
        {
            add("DV")
        }
        if lower.contains("hdr10+") || lower.contains("hdr10plus") {
            add("HDR10+")
        } else if lower.contains("hdr") || lower.contains("hlg") {
            add("HDR")
        }
        if lower.contains("remux") || blob.contains("原盘") || lower.hasSuffix(".iso") {
            add("原盘")
        }
        if blob.contains("高码") || lower.contains("60fps") || lower.contains("120fps") || lower.contains("hfr") {
            add("高码")
        }
        if lower.contains("atmos") || blob.contains("杜比全景声") {
            add("Atmos")
        }
        return tags
    }

    public static func extractEpisodeOrderKey(from fileName: String) -> (season: Int, episode: Int)? {
        let stem = (fileName as NSString).deletingPathExtension
        let patterns: [(String, Bool)] = [
            (#"(?i)\bS(\d{1,2})[\s._-]*E(\d{1,4})\b"#, true),
            (#"(?i)第\s*(\d{1,2})\s*季[^\d]{0,6}第\s*(\d{1,4})\s*[集话期]"#, true),
            (#"(?i)(?:^|[\s._\-\[\(【（])(?:EP|E)[\s._-]*(\d{1,4})(?=$|[\s._\-\]\)】）vV])"#, false),
            (#"第\s*(\d{1,4})\s*[集话期]"#, false),
            (#"(?:^|[\s\-_])\[(\d{1,4})\](?:[\s\-_\.]|$)"#, false),
            (#"(?:^|\s)-\s*(\d{1,4})(?:\s|\[|$)"#, false),
        ]
        for (pat, hasSeason) in patterns {
            guard let re = try? NSRegularExpression(pattern: pat, options: []) else { continue }
            guard let m = re.firstMatch(in: stem, range: NSRange(stem.startIndex..., in: stem)) else { continue }
            if hasSeason,
               let rS = Range(m.range(at: 1), in: stem),
               let rE = Range(m.range(at: 2), in: stem),
               let s = Int(stem[rS]),
               let e = Int(stem[rE])
            {
                return (s, e)
            }
            if !hasSeason,
               let rE = Range(m.range(at: 1), in: stem),
               let e = Int(stem[rE])
            {
                // Avoid misinterpreting standalone resolution/year numbers like 1080/2160/2024
                if e == 2160 || e == 1080 || e == 720 || (e >= 1950 && e <= 2035) { continue }
                return (1, e)
            }
        }
        return nil
    }

    private static func cleanDisplayEpisodeName(
        _ fileName: String,
        specTags: [String],
        isSpecial: Bool
    ) -> String {
        let stem = (fileName as NSString).deletingPathExtension.trimmingCharacters(in: .whitespacesAndNewlines)
        if !isSpecial, let ep = extractEpisodeOrderKey(from: fileName) {
            let epStr = String(format: "%02d", ep.episode)
            if ep.season > 1 {
                return "S\(String(format: "%02d", ep.season))E\(epStr)"
            }
            return "第\(epStr)集"
        }
        var clean = stem
            .replacingOccurrences(of: ".", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { clean = fileName }
        if !specTags.isEmpty {
            let tagLabel = specTags.prefix(3).joined(separator: "·")
            if !clean.lowercased().contains(tagLabel.lowercased()) && clean.count <= 40 {
                return "\(clean) [\(tagLabel)]"
            }
        }
        return clean
    }

    private static func normalizedFileStem(_ name: String) -> String {
        var stem = (name as NSString).deletingPathExtension.lowercased()
        let langSuffixes = [".zh", ".chs", ".cht", ".sc", ".tc", ".chi", ".eng", ".en", ".zh-cn", ".zh-tw", ".zh-hans", ".zh-hant", ".简体", ".繁体", ".简中", ".繁中", ".中字", ".双语"]
        for suffix in langSuffixes where stem.hasSuffix(suffix) {
            stem = String(stem.dropLast(suffix.count))
        }
        return stem.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Descriptor Parsers

    private struct UcDescriptor {
        let pwdId: String
        let passcode: String
        let initialPdirFid: String
        let fid: String
        let normalizedShareUrl: String
    }

    private func parseUcDescriptor(_ rawUrl: String) throws -> UcDescriptor {
        if let comps = URLComponents(string: rawUrl),
           comps.scheme?.lowercased() == "mmcloud" || comps.scheme?.lowercased() == "mmwogg",
           comps.host?.lowercased() == "uc"
        {
            let q = comps.queryItems ?? []
            let innerShare = q.first(where: { $0.name == "share" })?.value ?? ""
            let fid = q.first(where: { $0.name == "fid" })?.value ?? ""
            let parent = q.first(where: { $0.name == "parent" || $0.name == "pdir_fid" })?.value ?? "0"
            if !innerShare.isEmpty {
                let inner = try parseUcDescriptor(innerShare)
                return UcDescriptor(
                    pwdId: inner.pwdId,
                    passcode: inner.passcode,
                    initialPdirFid: parent.isEmpty ? inner.initialPdirFid : parent,
                    fid: fid,
                    normalizedShareUrl: inner.normalizedShareUrl
                )
            }
            let pwdId = q.first(where: { $0.name == "pwd_id" })?.value ?? ""
            let passcode = q.first(where: { $0.name == "pwd" || $0.name == "passcode" })?.value ?? ""
            guard !pwdId.isEmpty else { throw MarcoError.invalidFormat("UC 网盘分享链接缺少 pwd_id") }
            var norm = "https://drive.uc.cn/s/\(pwdId)"
            if !passcode.isEmpty { norm += "?pwd=\(passcode)" }
            return UcDescriptor(pwdId: pwdId, passcode: passcode, initialPdirFid: parent.isEmpty ? "0" : parent, fid: fid, normalizedShareUrl: norm)
        }

        let cleaned = (try? CloudShareUrlNormalizer.normalizeCloudShareUrl(rawUrl)) ?? rawUrl
        guard let comps = URLComponents(string: cleaned),
              let host = comps.host?.lowercased(),
              (host == "drive.uc.cn" || host == "fast.uc.cn")
        else {
            throw MarcoError.invalidFormat("UC 网盘分享地址格式无效")
        }
        let parts = comps.path.split(separator: "/").map(String.init)
        guard parts.count >= 2, parts[0].lowercased() == "s", !parts[1].isEmpty else {
            throw MarcoError.invalidFormat("UC 网盘分享链接缺少 pwd_id")
        }
        var initialDir = "0"
        if parts.count >= 4, parts[2].lowercased() == "folder", !parts[3].isEmpty {
            initialDir = parts[3]
        } else if let frag = comps.fragment, !frag.isEmpty,
                  let re = try? NSRegularExpression(pattern: #"/list/share/([A-Za-z0-9_-]{1,128}?)(?:-[^/?&#]*)?(?:[/?&#]|$)"#, options: [.caseInsensitive]),
                  let m = re.firstMatch(in: frag, range: NSRange(frag.startIndex..., in: frag)),
                  let r = Range(m.range(at: 1), in: frag)
        {
            initialDir = String(frag[r])
        }
        let q = comps.queryItems ?? []
        let passcode = q.first(where: { ["pwd", "passcode", "password"].contains($0.name.lowercased()) })?.value ?? ""
        return UcDescriptor(pwdId: parts[1], passcode: passcode, initialPdirFid: initialDir, fid: "", normalizedShareUrl: cleaned)
    }

    private struct BaiduDescriptor {
        let shareCode: String
        let passcode: String
        let fid: String
        let normalizedShareUrl: String

        var shortId: String {
            shareCode.hasPrefix("1") ? String(shareCode.dropFirst()) : shareCode
        }
    }

    private func parseBaiduDescriptor(_ rawUrl: String) throws -> BaiduDescriptor {
        if let comps = URLComponents(string: rawUrl),
           comps.scheme?.lowercased() == "mmcloud" || comps.scheme?.lowercased() == "mmwogg",
           comps.host?.lowercased() == "baidu"
        {
            let q = comps.queryItems ?? []
            let innerShare = q.first(where: { $0.name == "share" })?.value ?? ""
            let fid = q.first(where: { $0.name == "fid" || $0.name == "fs_id" })?.value ?? ""
            if !innerShare.isEmpty {
                let inner = try parseBaiduDescriptor(innerShare)
                return BaiduDescriptor(
                    shareCode: inner.shareCode,
                    passcode: inner.passcode,
                    fid: fid,
                    normalizedShareUrl: inner.normalizedShareUrl
                )
            }
        }

        let cleaned = (try? CloudShareUrlNormalizer.normalizeCloudShareUrl(rawUrl)) ?? rawUrl
        guard let comps = URLComponents(string: cleaned),
              comps.host?.lowercased() == "pan.baidu.com"
        else {
            throw MarcoError.invalidFormat("百度网盘分享地址格式无效")
        }
        let parts = comps.path.split(separator: "/").map(String.init)
        guard parts.count >= 2, parts[0].lowercased() == "s", !parts[1].isEmpty else {
            throw MarcoError.invalidFormat("百度网盘分享链接格式无效")
        }
        let q = comps.queryItems ?? []
        let passcode = q.first(where: { ["pwd", "passcode", "password"].contains($0.name.lowercased()) })?.value ?? ""
        return BaiduDescriptor(shareCode: parts[1], passcode: passcode, fid: "", normalizedShareUrl: cleaned)
    }

    private struct Drive115Descriptor {
        let shareCode: String
        let passcode: String
        let fid: String
        let normalizedShareUrl: String
    }

    private func parse115Descriptor(_ rawUrl: String) throws -> Drive115Descriptor {
        if let comps = URLComponents(string: rawUrl),
           let scheme = comps.scheme?.lowercased(),
           (scheme == "mmcloud" || scheme == "mmwogg" || scheme == "mm115")
        {
            let q = comps.queryItems ?? []
            let innerShare = q.first(where: { $0.name == "share" })?.value ?? ""
            let fid = q.first(where: { ["fid", "pc", "pick_code", "file_id"].contains($0.name.lowercased()) })?.value ?? ""
            if !innerShare.isEmpty {
                let inner = try parse115Descriptor(innerShare)
                return Drive115Descriptor(
                    shareCode: inner.shareCode,
                    passcode: inner.passcode,
                    fid: fid,
                    normalizedShareUrl: inner.normalizedShareUrl
                )
            }
            // Support mm115://share/<shareCode>?pwd=<pwd>&fid=<fid>
            let pathParts = comps.path.split(separator: "/").map(String.init)
            let code = pathParts.last ?? q.first(where: { $0.name == "share_code" })?.value ?? ""
            let pwd = q.first(where: { ["pwd", "password", "passcode", "receive_code"].contains($0.name.lowercased()) })?.value ?? ""
            guard !code.isEmpty else { throw MarcoError.invalidFormat("115 分享链接缺少 share_code") }
            var norm = "https://115.com/s/\(code)"
            if !pwd.isEmpty { norm += "?password=\(pwd)" }
            return Drive115Descriptor(shareCode: code, passcode: pwd, fid: fid, normalizedShareUrl: norm)
        }

        let cleaned = (try? CloudShareUrlNormalizer.normalizeCloudShareUrl(rawUrl)) ?? rawUrl
        guard let comps = URLComponents(string: cleaned),
              let host = comps.host?.lowercased(),
              Self.drive115Hosts.contains(host)
        else {
            throw MarcoError.invalidFormat("115 分享地址格式无效")
        }
        let parts = comps.path.split(separator: "/").map(String.init)
        guard parts.count >= 2, parts[0].lowercased() == "s", !parts[1].isEmpty else {
            throw MarcoError.invalidFormat("115 分享链接缺少 share_code")
        }
        let q = comps.queryItems ?? []
        let pwd = q.first(where: { ["password", "pwd", "passcode", "receive_code"].contains($0.name.lowercased()) })?.value ?? ""
        return Drive115Descriptor(shareCode: parts[1], passcode: pwd, fid: "", normalizedShareUrl: cleaned)
    }

    // MARK: - HTTP & Protocol Helpers

    private func ucCommonQuery() -> [String: String] {
        [
            "pr": "UCBrowser",
            "fr": "pc",
            "uc_param_str": "",
            "__dt": "",
            "__t": "",
        ]
    }

    private func sendBaiduJson(
        url: URL,
        form: [String: String]?,
        referer: String,
        activeCookies: [String: String]
    ) async throws -> ([String: Any], HTTPURLResponse) {
        var headers: [String: String] = [
            "User-Agent": Self.baiduShareUA,
            "Referer": referer,
            "Accept": "application/json",
        ]
        if !activeCookies.isEmpty {
            headers["Cookie"] = Self.formatCookieMap(activeCookies)
        }
        if let form = form {
            headers["Content-Type"] = "application/x-www-form-urlencoded; charset=UTF-8"
            let encoded = Self.formEncode(form)
            return try await sendJsonRequest(url: url, method: "POST", headers: headers, rawBody: Data(encoded.utf8))
        }
        return try await sendJsonRequest(url: url, method: "GET", headers: headers)
    }

    private func baiduJsonWithRetry(
        url: URL,
        form: [String: String]?,
        referer: String,
        cookieJar: CookieJarBox,
        cookieProvider: ((String) -> String?)?
    ) async throws -> [String: Any] {
        let (firstObj, firstHttp) = try await sendBaiduJson(
            url: url,
            form: form,
            referer: referer,
            activeCookies: cookieJar.map
        )
        Self.absorbBaiduVisitorCookies(from: firstHttp, into: &cookieJar.map)
        if Self.optInt(firstObj["errno"]) == 0 {
            return firstObj
        }

        // Optional BDUSS retry if user is logged in to Baidu
        if let rawCred = cookieProvider?("baidu") {
            let account = Self.parseBaiduAccountCookies(rawCred)
            if let bduss = account["BDUSS"], !bduss.isEmpty {
                for (k, v) in account { cookieJar.map[k] = v }
                let (retryObj, retryHttp) = try await sendBaiduJson(
                    url: url,
                    form: form,
                    referer: referer,
                    activeCookies: cookieJar.map
                )
                Self.absorbBaiduVisitorCookies(from: retryHttp, into: &cookieJar.map)
                return retryObj
            }
        }
        return firstObj
    }

    private func sendJsonRequest(
        url: URL,
        method: String,
        headers: [String: String],
        jsonBody: [String: Any]? = nil,
        rawBody: Data? = nil
    ) async throws -> ([String: Any], HTTPURLResponse) {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = method
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        if let jsonBody = jsonBody {
            req.httpBody = try JSONSerialization.data(withJSONObject: jsonBody)
        } else if let rawBody = rawBody {
            req.httpBody = rawBody
        }

        let (data, http, _) = try await httpClient.send(req, followRedirects: false)
        guard data.count <= Self.maxResponseBytes else {
            throw MarcoError.networkFailure("网盘响应内容过大")
        }
        if http.statusCode == 404 {
            throw MarcoError.networkFailure("原网盘分享链接已取消或已失效（HTTP 404）")
        }
        guard (200...299).contains(http.statusCode) else {
            throw MarcoError.networkFailure("网盘请求失败（HTTP \(http.statusCode)）")
        }
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw MarcoError.invalidFormat("网盘服务没有返回有效 JSON 数据")
        }
        return (obj, http)
    }

    private func buildUrl(base: String, path: String, query: [String: String]) throws -> URL {
        guard var comps = URLComponents(string: "\(base)\(path)") else {
            throw MarcoError.invalidFormat("无效的网盘接口路径")
        }
        if !query.isEmpty {
            comps.queryItems = query.keys.sorted().map { URLQueryItem(name: $0, value: query[$0]) }
        }
        guard let url = comps.url else {
            throw MarcoError.invalidFormat("无法构造网盘接口地址")
        }
        return url
    }

    private func checkUcPayload(_ obj: [String: Any]) throws {
        let code = Self.optInt(obj["code"])
        let status = Self.optInt(obj["status"])
        if (code != nil && code != 0) || (status != nil && status != 200) {
            if (code.map { [41006, 41010, 41011, 41012].contains($0) } == true) || status == 404 {
                throw MarcoError.networkFailure("原 UC 分享链接已取消或已失效")
            }
            if let c = code, [41008, 41009].contains(c) {
                throw MarcoError.invalidFormat("原 UC 分享需要提取码或提取码错误")
            }
            throw MarcoError.networkFailure("UC 分享访问失败或已失效，请检查提取码和分享状态")
        }
    }

    private func checkBaiduPayload(_ obj: [String: Any]) throws {
        guard let errno = Self.optInt(obj["errno"]) else { return }
        if errno != 0 {
            if [-7, -9, -21, -144, -145].contains(errno) {
                throw MarcoError.networkFailure("原百度分享链接已取消或已失效")
            }
            throw MarcoError.networkFailure("百度分享访问失败或登录已失效（errno=\(errno)），请检查提取码与登录状态")
        }
    }

    private static func isUcDecoyDownloadRow(_ row: [String: Any], expectedFid: String, expectedSize: Int64) -> Bool {
        let rowFid = str(row["fid"])
        if !rowFid.isEmpty && rowFid != expectedFid { return true }
        let rowSize = int64Val(row["size"])
        if rowSize > 0 && expectedSize > 0 && rowSize != expectedSize { return true }
        if str(row["md5"]).lowercased() == ucDecoyMd5 { return true }
        return false
    }

    private static func isVideoRow(_ row: [String: Any], fileName: String, size: Int64) -> Bool {
        if optInt(row["category"]) == 1 { return true }
        let ext = (fileName as NSString).pathExtension.lowercased()
        if QuarkDriveClient.videoExtensions.contains(ext) { return true }
        if ext == "mp3" && size >= mp3MinBytes { return true }
        return false
    }

    private static func buildMmCloudUri(
        provider: String,
        shareUrl: String,
        fid: String,
        parent: String,
        name: String,
        size: Int64,
        path: String,
        extra: [String: String] = [:]
    ) -> String {
        var comps = URLComponents()
        comps.scheme = "mmcloud"
        comps.host = provider
        var items: [URLQueryItem] = [
            URLQueryItem(name: "share", value: shareUrl),
            URLQueryItem(name: "fid", value: fid),
            URLQueryItem(name: "parent", value: parent),
            URLQueryItem(name: "name", value: name),
            URLQueryItem(name: "size", value: "\(size)"),
        ]
        if !path.isEmpty {
            items.append(URLQueryItem(name: "path", value: path))
        }
        for (k, v) in extra where !v.isEmpty {
            items.append(URLQueryItem(name: k, value: v))
        }
        comps.queryItems = items
        return comps.string ?? "mmcloud://\(provider)?fid=\(fid)"
    }

    private static func absorbBaiduVisitorCookies(from response: HTTPURLResponse, into jar: inout [String: String]) {
        let parsed = extractSetCookies(from: response)
        if let bdclnd = parsed["BDCLND"], !bdclnd.isEmpty {
            jar["BDCLND"] = bdclnd
        }
        for key in ["BAIDUID", "BAIDUID_BFESS"] {
            if jar[key] == nil, let val = parsed[key], !val.isEmpty {
                jar[key] = val
            }
        }
    }

    private static func parseBaiduAccountCookies(_ raw: String) -> [String: String] {
        let clean = NetdiskSessionValidator.extractCookieHeader(driveKey: "baidu", credential: raw)
        let allowed: Set<String> = ["BDUSS", "STOKEN", "PTOKEN", "BAIDUID"]
        var out: [String: String] = [:]
        for (k, v) in NetdiskSessionValidator.parseCookiePairs(clean) {
            let upper = k.uppercased()
            if allowed.contains(upper) && !v.isEmpty {
                out[upper] = v
            }
        }
        return out
    }

    private static func extractSetCookies(from response: HTTPURLResponse) -> [String: String] {
        var out: [String: String] = [:]
        var stringHeaders: [String: String] = [:]
        for (k, v) in response.allHeaderFields {
            stringHeaders[String(describing: k)] = String(describing: v)
        }
        if let url = response.url {
            for cookie in HTTPCookie.cookies(withResponseHeaderFields: stringHeaders, for: url) {
                if !cookie.name.isEmpty && !cookie.value.isEmpty { out[cookie.name] = cookie.value }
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
                    if out[cleanName] == nil { out[cleanName] = val }
                }
            }
        }
        return out
    }

    private static func formatCookieMap(_ cookies: [String: String]) -> String {
        cookies.keys.sorted().compactMap { k in
            guard let v = cookies[k], !v.isEmpty else { return nil }
            return "\(k)=\(v)"
        }.joined(separator: "; ")
    }

    private static func formEncode(_ params: [String: String]) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#/")
        return params.keys.sorted().map { k in
            let ek = k.addingPercentEncoding(withAllowedCharacters: allowed) ?? k
            let ev = (params[k] ?? "").addingPercentEncoding(withAllowedCharacters: allowed) ?? (params[k] ?? "")
            return "\(ek)=\(ev)"
        }.joined(separator: "&")
    }

    private static func sha1Hex(_ input: String) -> String {
        Insecure.SHA1.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func parentDirectoryPath(from fullPath: String, fallback: String) -> String {
        guard !fullPath.isEmpty else { return fallback }
        let dir = (fullPath as NSString).deletingLastPathComponent
        return (dir == "/" || dir == ".") ? "" : dir.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private static func validMediaUrl(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              (scheme == "https" || scheme == "http"),
              let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil
        else {
            return nil
        }
        let lowerPath = url.path.lowercased()
        let blocked = [".jpg", ".jpeg", ".png", ".webp", ".gif"]
        if blocked.contains(where: { lowerPath.hasSuffix($0) }) { return nil }
        return url
    }

    private static func matchesRegex(_ text: String, pattern: String) -> Bool {
        guard let re = try? NSRegularExpression(pattern: pattern, options: []) else { return false }
        return re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func str(_ any: Any?) -> String {
        guard let any = any, !(any is NSNull) else { return "" }
        if let s = any as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let n = any as? NSNumber { return n.stringValue }
        return ""
    }

    private static func optInt(_ any: Any?) -> Int? {
        if let i = any as? Int { return i }
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String { return Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    private static func intVal(_ any: Any?) -> Int {
        optInt(any) ?? 0
    }

    private static func int64Val(_ any: Any?) -> Int64 {
        if let i = any as? Int64 { return i }
        if let n = any as? NSNumber { return n.int64Value }
        if let s = any as? String, let v = Int64(s.trimmingCharacters(in: .whitespacesAndNewlines)) { return v }
        return 0
    }
}

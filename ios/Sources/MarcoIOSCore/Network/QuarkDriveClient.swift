// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// Shared file entry model returned by anonymous/authenticated cloud share listing
/// across Quark, UC, Baidu, AliyunDrive, and 115.
public struct CloudShareFileEntry: Hashable, Sendable {
    public var provider: String
    public var fid: String
    public var fileName: String
    public var parentDirId: String
    public var directoryPath: String
    public var size: Int64
    public var shareFidToken: String
    public var passcode: String
    public var shareUrl: String
    public var sha1: String
    public var playUrl: String
    public var subtitleUrls: [String]
    public var specTags: [String]
    public var isSpecial: Bool

    public init(
        provider: String,
        fid: String,
        fileName: String,
        parentDirId: String = "0",
        directoryPath: String = "",
        size: Int64 = 0,
        shareFidToken: String = "",
        passcode: String = "",
        shareUrl: String = "",
        sha1: String = "",
        playUrl: String = "",
        subtitleUrls: [String] = [],
        specTags: [String] = [],
        isSpecial: Bool = false
    ) {
        self.provider = provider
        self.fid = fid
        self.fileName = fileName
        self.parentDirId = parentDirId
        self.directoryPath = directoryPath
        self.size = size
        self.shareFidToken = shareFidToken
        self.passcode = passcode
        self.shareUrl = shareUrl
        self.sha1 = sha1
        self.playUrl = playUrl
        self.subtitleUrls = subtitleUrls
        self.specTags = specTags
        self.isSpecial = isSpecial
    }
}

/// Shared listing result returned by cloud share clients.
public struct CloudShareListResult: Sendable {
    public var provider: String
    public var normalizedShareUrl: String
    public var shareTitle: String
    public var files: [CloudShareFileEntry]
    public var subtitles: [CloudShareFileEntry]
    public var warnings: [String]

    public init(
        provider: String,
        normalizedShareUrl: String,
        shareTitle: String = "",
        files: [CloudShareFileEntry] = [],
        subtitles: [CloudShareFileEntry] = [],
        warnings: [String] = []
    ) {
        self.provider = provider
        self.normalizedShareUrl = normalizedShareUrl
        self.shareTitle = shareTitle
        self.files = files
        self.subtitles = subtitles
        self.warnings = warnings
    }
}

/// Native Quark Cloud Drive client supporting anonymous public share tree listing
/// (without requiring login) and authenticated single-file playback resolution with
/// `0000temp` non-destructive save and `__puus` cookie rotation.
public final class QuarkDriveClient: @unchecked Sendable {
    public static let shared = QuarkDriveClient()

    public static let electronUserAgent =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) quark-cloud-drive/2.5.20 Chrome/100.0.4896.160 Electron/18.3.5.4-b478491100 Safari/537.36 Channel/pckk_other_ch"
    public static let referer = "https://pan.quark.cn/"
    public static let origin = "https://pan.quark.cn"
    public static let incompleteListingWarning = "目录返回不完整或总数不一致，已保留原网盘实际返回的视频，请稍后重试"

    private static let maxResponseBytes = 4 * 1024 * 1024
    private static let pageSize = 200
    private static let maxDirectories = 128
    private static let maxRequests = 256
    private static let maxFiles = 5000
    private static let mp3MinAudioBookBytes: Int64 = 15 * 1024 * 1024

    internal static let videoExtensions: Set<String> = [
        "mp4", "mkv", "ts", "m3u8", "mov", "avi", "flv", "wmv",
        "webm", "m4v", "m2ts", "mts", "rmvb", "mpg", "mpeg", "iso",
    ]
    internal static let subtitleExtensions: Set<String> = [
        "srt", "ass", "ssa", "vtt", "sub", "sup",
    ]
    internal static let archiveExtensions: Set<String> = [
        "zip", "rar", "7z", "tar", "gz", "001", "z01",
    ]

    private let httpClient: ResilientHttpClient
    private let apiBaseUrl: String

    public init(
        httpClient: ResilientHttpClient = .shared,
        apiBaseUrl: String = "https://drive-pc.quark.cn"
    ) {
        self.httpClient = httpClient
        self.apiBaseUrl = apiBaseUrl.hasSuffix("/") ? String(apiBaseUrl.dropLast()) : apiBaseUrl
    }

    public convenience init(
        session: URLSession,
        apiBaseUrl: String = "https://drive-pc.quark.cn"
    ) {
        self.init(httpClient: ResilientHttpClient(session: session), apiBaseUrl: apiBaseUrl)
    }

    // MARK: - Share URL Parsing

    public struct ParsedQuarkShare: Hashable, Sendable {
        public let pwdId: String
        public let passcode: String
        public let initialPdirFid: String
        public let fid: String
        public let normalizedShareUrl: String
    }

    public static func parseShareUrl(_ rawUrl: String) -> ParsedQuarkShare? {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Handle mmwogg://quark?v=1&pwd_id=...&fid=...&pdir_fid=...&passcode=...
        if let comps = URLComponents(string: trimmed),
           comps.scheme?.lowercased() == "mmwogg",
           comps.host?.lowercased() == "quark"
        {
            let q = comps.queryItems ?? []
            func qVal(_ name: String) -> String {
                q.first(where: { $0.name.lowercased() == name })?.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            }
            let pwdId = qVal("pwd_id")
            guard isValidIdentifier(pwdId) else { return nil }
            let fid = qVal("fid")
            let pdir = qVal("pdir_fid")
            let passcode = qVal("passcode").isEmpty ? qVal("pwd") : qVal("passcode")
            var canonical = "https://pan.quark.cn/s/\(pwdId)"
            if !passcode.isEmpty { canonical += "?pwd=\(passcode)" }
            return ParsedQuarkShare(
                pwdId: pwdId,
                passcode: passcode,
                initialPdirFid: isValidIdentifier(pdir) ? pdir : "0",
                fid: isValidIdentifier(fid) ? fid : "",
                normalizedShareUrl: canonical
            )
        }

        let cleaned = (try? CloudShareUrlNormalizer.normalizeCloudShareUrl(trimmed)) ?? trimmed
        let quarkHosts: Set<String> = ["pan.quark.cn", "drive.quark.cn", "pan.quark.com", "quark.cn"]
        guard let comps = URLComponents(string: cleaned),
              let host = comps.host?.lowercased(),
              quarkHosts.contains(host)
        else {
            return nil
        }

        let parts = comps.path.split(separator: "/").map(String.init)
        guard parts.count >= 2, parts[0].lowercased() == "s", isValidIdentifier(parts[1]) else {
            return nil
        }
        let pwdId = parts[1]

        var initialRoot = "0"
        if parts.count >= 4, parts[2].lowercased() == "folder", isValidIdentifier(parts[3]) {
            initialRoot = parts[3]
        } else if let fragment = comps.fragment, !fragment.isEmpty {
            if let re = try? NSRegularExpression(
                pattern: #"/list/share/([A-Za-z0-9_-]{1,128}?)(?:-[^/?&#]*)?(?:[/?&#]|$)"#,
                options: [.caseInsensitive]
            ),
               let m = re.firstMatch(in: fragment, range: NSRange(fragment.startIndex..., in: fragment)),
               let r = Range(m.range(at: 1), in: fragment)
            {
                let candidate = String(fragment[r])
                if isValidIdentifier(candidate) {
                    initialRoot = candidate
                }
            }
        }

        let q = comps.queryItems ?? []
        var passcode = q.first(where: { ["pwd", "passcode", "password", "code"].contains($0.name.lowercased()) })?.value ?? ""
        if passcode.isEmpty {
            if let re = try? NSRegularExpression(
                pattern: #"(?:pwd|passcode|password|code|提取码)[=:：\s]*([A-Za-z0-9]{4})"#,
                options: [.caseInsensitive]
            ),
               let m = re.firstMatch(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned)),
               let r = Range(m.range(at: 1), in: cleaned)
            {
                passcode = String(cleaned[r])
            }
        }

        return ParsedQuarkShare(
            pwdId: pwdId,
            passcode: passcode,
            initialPdirFid: initialRoot,
            fid: "",
            normalizedShareUrl: cleaned
        )
    }

    public static func buildStablePlayUri(
        pwdId: String,
        fid: String,
        pdirFid: String,
        passcode: String
    ) -> String {
        var comps = URLComponents()
        comps.scheme = "mmwogg"
        comps.host = "quark"
        var items: [URLQueryItem] = [
            URLQueryItem(name: "v", value: "1"),
            URLQueryItem(name: "pwd_id", value: pwdId),
            URLQueryItem(name: "fid", value: fid),
            URLQueryItem(name: "pdir_fid", value: pdirFid),
        ]
        if !passcode.isEmpty {
            items.append(URLQueryItem(name: "passcode", value: passcode))
        }
        comps.queryItems = items
        return comps.string ?? "mmwogg://quark?v=1&pwd_id=\(pwdId)&fid=\(fid)&pdir_fid=\(pdirFid)"
    }

    // MARK: - 1. Anonymous Public Share Listing

    public func listShare(shareUrl: String, maxDepth: Int = 12) async throws -> CloudShareListResult {
        guard let parsed = Self.parseShareUrl(shareUrl) else {
            throw MarcoError.invalidFormat("夸克分享地址格式无效")
        }
        let stoken = try await fetchShareToken(pwdId: parsed.pwdId, passcode: parsed.passcode)

        var walkOut = try await walkShare(
            pwdId: parsed.pwdId,
            stoken: stoken,
            passcode: parsed.passcode,
            normalizedShareUrl: parsed.normalizedShareUrl,
            rootPdirFid: parsed.initialPdirFid,
            targetFid: nil,
            maxDepth: max(1, maxDepth)
        )

        // If a sub-folder URL yielded zero videos, retry from share root "0"
        if walkOut.files.isEmpty && parsed.initialPdirFid != "0" {
            walkOut = try await walkShare(
                pwdId: parsed.pwdId,
                stoken: stoken,
                passcode: parsed.passcode,
                normalizedShareUrl: parsed.normalizedShareUrl,
                rootPdirFid: "0",
                targetFid: nil,
                maxDepth: max(1, maxDepth)
            )
        }

        if walkOut.files.isEmpty && walkOut.archiveSeen {
            throw MarcoError.unsupported("原夸克分享内仅含压缩包（防和谐打包），暂无可直播视频")
        }
        if walkOut.files.isEmpty, let st = walkOut.shareStatus, st != 1 {
            throw MarcoError.networkFailure("原夸克分享链接已取消或已失效")
        }
        if walkOut.files.isEmpty && walkOut.incomplete {
            throw MarcoError.networkFailure("夸克分享目录尚未返回完整文件，请稍后重试")
        }

        var warnings: [String] = []
        if walkOut.incomplete {
            warnings.append(Self.incompleteListingWarning)
        }
        return CloudShareListResult(
            provider: "quark",
            normalizedShareUrl: parsed.normalizedShareUrl,
            shareTitle: walkOut.shareTitle,
            files: walkOut.files,
            subtitles: walkOut.subtitles,
            warnings: warnings
        )
    }

    // MARK: - 2. Session Validation & Cookie Rotation

    public func validateSession(cookie: String) async throws -> (cookie: String, memberType: String) {
        let cleanCookie = NetdiskSessionValidator.extractCookieHeader(driveKey: "quark", credential: cookie)
        guard !cleanCookie.isEmpty else {
            throw MarcoError.unsupportedSite("请先登录夸克网盘账号")
        }
        let urlStr = "\(apiBaseUrl)/1/clouddrive/member?pr=ucpro&fr=pc&uc_param_str=&fetch_subscribe=true&_ch=home&fetch_identity=true"
        guard let url = URL(string: urlStr) else {
            throw MarcoError.invalidFormat("夸克会员验证地址无效")
        }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        req.httpMethod = "GET"
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        req.setValue(Self.referer, forHTTPHeaderField: "Referer")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(cleanCookie, forHTTPHeaderField: "Cookie")

        let (data, http, _) = try await httpClient.send(req, followRedirects: false)
        if http.statusCode == 401 {
            throw MarcoError.unsupportedSite("夸克登录已失效，请重新扫码登录")
        }
        guard http.statusCode == 200 else {
            throw MarcoError.networkFailure("夸克账号验证失败（HTTP \(http.statusCode)）")
        }
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              Self.intVal(root["status"]) == 200,
              Self.intVal(root["code"]) == 0,
              let dataObj = root["data"] as? [String: Any],
              (dataObj["member_type"] is String || dataObj["total_capacity"] is NSNumber)
        else {
            throw MarcoError.unsupportedSite("夸克账号授权已失效或响应无效，请重新登录")
        }
        let rotatedCookie = Self.refreshCookieHeader(cleanCookie, from: http)
        let memberType = Self.str(dataObj["member_type"])
        return (rotatedCookie, memberType)
    }

    public static func refreshCookieHeader(_ current: String, from response: HTTPURLResponse) -> String {
        var pairs = NetdiskSessionValidator.parseCookiePairs(current)
        let originalPus = pairs["__pus"]
        let updated = extractSetCookies(from: response)
        guard !updated.isEmpty else { return current }
        for (name, value) in updated {
            // Never allow a response to replace the account identity cookie `__pus` with another account
            if name == "__pus", let orig = originalPus, !orig.isEmpty, orig != value {
                continue
            }
            if !value.isEmpty {
                pairs[name] = value
            }
        }
        let orderedKeys = ["__pus", "__puus"] + pairs.keys.filter { $0 != "__pus" && $0 != "__puus" }.sorted()
        return orderedKeys.compactMap { k in
            guard let v = pairs[k], !v.isEmpty else { return nil }
            return "\(k)=\(v)"
        }.joined(separator: "; ")
    }

    // MARK: - 3. Authenticated Playback Resolution

    private final class CookieBox {
        var value: String
        init(_ value: String) { self.value = value }
    }

    private final class WalkState {
        var files: [CloudShareFileEntry] = []
        var subtitles: [CloudShareFileEntry] = []
        var shareTitle = ""
        var shareStatus: Int?
        var incomplete = false
        var archiveSeen = false
        var visitedDirs = Set<String>()
        var seenFileIds = Set<String>()
        var requestCount = 0
    }

    public func resolvePlayback(
        shareUrl: String,
        fid: String,
        pdirFid: String = "0",
        passcode: String = "",
        cookie: String,
        preferredQuality: String = "auto",
        onCookieRotated: ((String) -> Void)? = nil
    ) async throws -> ResolvedPlayback {
        let initialCookie = NetdiskSessionValidator.extractCookieHeader(driveKey: "quark", credential: cookie)
        guard NetdiskSessionValidator.isUsable(driveKey: "quark", credential: initialCookie) else {
            throw MarcoError.unsupportedSite("请先登录夸克网盘账号")
        }

        // Step 1: Validate session & absorb rotated __puus
        let validated = try await validateSession(cookie: initialCookie)
        let cookieBox = CookieBox(validated.cookie)
        if cookieBox.value != initialCookie {
            onCookieRotated?(cookieBox.value)
        }

        // Step 2: Parse share descriptor & fetch fresh stoken + share_fid_token
        guard let parsed = Self.parseShareUrl(shareUrl) else {
            throw MarcoError.invalidFormat("夸克分享播放标识无效")
        }
        let effectivePasscode = passcode.isEmpty ? parsed.passcode : passcode
        let effectiveFid = fid.isEmpty ? parsed.fid : fid
        let effectivePdir = (pdirFid.isEmpty || pdirFid == "0") ? parsed.initialPdirFid : pdirFid

        let stoken = try await fetchShareToken(pwdId: parsed.pwdId, passcode: effectivePasscode)
        var walk = try await walkShare(
            pwdId: parsed.pwdId,
            stoken: stoken,
            passcode: effectivePasscode,
            normalizedShareUrl: parsed.normalizedShareUrl,
            rootPdirFid: effectivePdir,
            targetFid: effectiveFid.isEmpty ? nil : effectiveFid,
            maxDepth: 12
        )
        if walk.files.isEmpty && effectivePdir != "0" {
            walk = try await walkShare(
                pwdId: parsed.pwdId,
                stoken: stoken,
                passcode: effectivePasscode,
                normalizedShareUrl: parsed.normalizedShareUrl,
                rootPdirFid: "0",
                targetFid: effectiveFid.isEmpty ? nil : effectiveFid,
                maxDepth: 12
            )
        }

        let syntheticListing = CloudShareListResult(
            provider: "quark",
            normalizedShareUrl: parsed.normalizedShareUrl,
            shareTitle: walk.shareTitle,
            files: walk.files,
            subtitles: walk.subtitles,
            warnings: []
        )
        guard let selected = CloudShareClient.selectPlaybackFile(
            from: syntheticListing,
            preferredFid: effectiveFid,
            rawUrl: shareUrl
        ) else {
            throw MarcoError.networkFailure("原夸克分享中已找不到此视频")
        }
        guard !selected.shareFidToken.isEmpty else {
            throw MarcoError.invalidFormat("夸克未返回此分享文件的有效凭据")
        }

        // Step 3: Ensure `0000temp` folder (NEVER delete any existing user files)
        let tempDirFid = try await ensureTempDirectory(cookieBox: cookieBox, onCookieRotated: onCookieRotated)

        // Step 4: Save single file to `0000temp` and poll task until `ownedFid` is ready
        let ownedFid = try await saveSingleFileToTemp(
            shareFid: selected.fid,
            shareFidToken: selected.shareFidToken,
            toPdirFid: tempDirFid,
            pwdId: parsed.pwdId,
            stoken: stoken,
            pdirFid: selected.parentDirId,
            cookieBox: cookieBox,
            onCookieRotated: onCookieRotated
        )

        // Step 5: Fetch original download URL AND transcode variants (`available != false`)
        var originalUrl: URL?
        if let dlPayload = try? await authedRequest(
            path: "/1/clouddrive/file/download",
            body: ["fids": [ownedFid]],
            cookieBox: cookieBox,
            onCookieRotated: onCookieRotated
        ),
           let files = dlPayload["data"] as? [[String: Any]]
        {
            for item in files {
                let itemFid = Self.str(item["fid"])
                if !itemFid.isEmpty && itemFid != ownedFid { continue }
                if let candidate = Self.validMediaUrl(Self.str(item["download_url"])) {
                    originalUrl = candidate
                    break
                }
            }
        }

        var transcodeVariants: [(rank: Int, tier: String, badge: String, url: URL)] = []
        if let playPayload = try? await authedRequest(
            path: "/1/clouddrive/file/v2/play",
            body: [
                "fid": ownedFid,
                "resolutions": "normal,low,high,super,2k,4k",
                "supports": "fmp4,m3u8",
            ],
            cookieBox: cookieBox,
            onCookieRotated: onCookieRotated
        ),
           let dataObj = playPayload["data"] as? [String: Any],
           let list = dataObj["video_list"] as? [[String: Any]]
        {
            let rankMap: [String: Int] = ["4k": 6, "2k": 5, "super": 4, "high": 3, "low": 2, "normal": 1]
            let badgeMap: [String: String] = ["4k": "4K HDR", "2k": "2K", "super": "1080P", "high": "720P", "low": "标清", "normal": "流畅"]
            for choice in list {
                if (choice["available"] as? Bool) == false { continue }
                guard let vInfo = choice["video_info"] as? [String: Any] else { continue }
                if (vInfo["available"] as? Bool) == false { continue }
                guard let url = Self.validMediaUrl(Self.str(vInfo["url"])) else { continue }
                let res = Self.str(choice["resolution"]).lowercased()
                let height = Self.intVal(vInfo["height"])
                let rank = rankMap[res] ?? (height / 360)
                let badge = badgeMap[res] ?? (height > 0 ? "\(height)P" : "转码")
                transcodeVariants.append((rank, res, badge, url))
            }
            transcodeVariants.sort { $0.rank > $1.rank }
        }

        let chosenUrl: URL
        let chosenBadge: String
        let prefLower = preferredQuality.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if prefLower == "1080p",
           let match1080 = transcodeVariants.first(where: { $0.tier == "super" })
               ?? transcodeVariants.first(where: { $0.tier == "high" })
               ?? transcodeVariants.first(where: { $0.tier == "2k" })
        {
            chosenUrl = match1080.url
            chosenBadge = match1080.badge
        } else if let orig = originalUrl {
            chosenUrl = orig
            let inferred = NetdiskShareResolver.inferResolutionBadge(from: selected.fileName, fallbackQuality: "4k_hdr")
            chosenBadge = inferred.isEmpty ? "原画" : inferred
        } else if let bestTranscode = transcodeVariants.first {
            chosenUrl = bestTranscode.url
            chosenBadge = bestTranscode.badge
        } else {
            throw MarcoError.networkFailure("夸克未返回可用的原画或转码地址")
        }

        let mediaHeaders: [String: String] = [
            "Cookie": cookieBox.value,
            "User-Agent": Self.electronUserAgent,
            "Referer": Self.referer,
            "Origin": Self.origin,
        ]
        return ResolvedPlayback(
            originalUrl: chosenUrl.absoluteString,
            playableUrl: chosenUrl,
            headers: mediaHeaders,
            isProxied: false,
            kernelLabel: "夸克原画",
            resolutionBadge: chosenBadge
        )
    }

    // MARK: - Internal API Operations

    private func fetchShareToken(pwdId: String, passcode: String) async throws -> String {
        let payload = try await publicRequest(
            path: "/1/clouddrive/share/sharepage/token",
            body: ["pwd_id": pwdId, "passcode": passcode]
        )
        let dataObj = (payload["data"] as? [String: Any]) ?? [:]
        let stoken = Self.str(dataObj["stoken"])
        guard !stoken.isEmpty, stoken.count <= 16_384 else {
            throw MarcoError.networkFailure("夸克分享暂未返回访问令牌或需要提取码")
        }
        return stoken
    }

    private struct WalkOutcome {
        var files: [CloudShareFileEntry]
        var subtitles: [CloudShareFileEntry]
        var shareTitle: String
        var shareStatus: Int?
        var incomplete: Bool
        var archiveSeen: Bool
    }

    private func walkShare(
        pwdId: String,
        stoken: String,
        passcode: String,
        normalizedShareUrl: String,
        rootPdirFid: String,
        targetFid: String?,
        maxDepth: Int
    ) async throws -> WalkOutcome {
        let state = WalkState()
        _ = try await walkShareDirectory(
            pwdId: pwdId,
            stoken: stoken,
            passcode: passcode,
            normalizedShareUrl: normalizedShareUrl,
            rootPdirFid: rootPdirFid,
            parent: rootPdirFid,
            folderPath: "",
            depth: 0,
            targetFid: targetFid,
            maxDepth: maxDepth,
            state: state
        )
        return WalkOutcome(
            files: state.files,
            subtitles: state.subtitles,
            shareTitle: state.shareTitle,
            shareStatus: state.shareStatus,
            incomplete: state.incomplete,
            archiveSeen: state.archiveSeen
        )
    }

    private func walkShareDirectory(
        pwdId: String,
        stoken: String,
        passcode: String,
        normalizedShareUrl: String,
        rootPdirFid: String,
        parent: String,
        folderPath: String,
        depth: Int,
        targetFid: String?,
        maxDepth: Int,
        state: WalkState
    ) async throws -> Bool {
        try Task.checkCancellation()
        if state.visitedDirs.contains(parent) { return false }
        if depth > maxDepth || state.visitedDirs.count >= Self.maxDirectories {
            throw MarcoError.networkFailure("夸克分享目录过大，请打开较小的分享目录")
        }
        state.visitedDirs.insert(parent)

        var childDirs: [(fid: String, name: String)] = []
        var fetched = 0
        var previousPageCount = 0
        var advertisedTotal: Int?
        var pageFingerprints = Set<String>()

        var page = 1
        while true {
            try Task.checkCancellation()
            state.requestCount += 1
            if page > 100 || state.requestCount > Self.maxRequests {
                throw MarcoError.networkFailure("夸克分享目录超过读取限制，请打开较小的分享目录")
            }

            let payload = try await publicRequest(
                path: "/1/clouddrive/share/sharepage/detail",
                query: [
                    "pwd_id": pwdId,
                    "stoken": stoken,
                    "pdir_fid": parent,
                    "force": "0",
                    "_page": "\(page)",
                    "_size": "\(Self.pageSize)",
                    "_fetch_banner": "0",
                    "_fetch_share": (parent == rootPdirFid && page == 1) ? "1" : "0",
                    "_fetch_total": "1",
                    "_sort": "file_type:asc,file_name:asc",
                ]
            )
            guard let dataObj = payload["data"] as? [String: Any],
                  let rows = dataObj["list"] as? [[String: Any]]
            else {
                throw MarcoError.invalidFormat("夸克未返回有效分享目录")
            }

            if let shareMeta = dataObj["share"] as? [String: Any] {
                if state.shareTitle.isEmpty {
                    state.shareTitle = Self.str(shareMeta["title"])
                }
                if state.shareStatus == nil, let st = Self.optInt(shareMeta["status"]) {
                    state.shareStatus = st
                }
            }

            let metadata = payload["metadata"] as? [String: Any]
            if let total = Self.optInt(metadata?["_total"] ?? dataObj["total"]), total >= 0 {
                if let prev = advertisedTotal, prev != total {
                    state.incomplete = true
                }
                if advertisedTotal == nil || total > advertisedTotal! {
                    advertisedTotal = total
                }
            }

            if !rows.isEmpty {
                let fingerprint = rows.map { Self.str($0["fid"]) }.joined(separator: "|")
                if !pageFingerprints.insert(fingerprint).inserted {
                    throw MarcoError.networkFailure("夸克分享分页返回重复内容，请稍后重试")
                }
            }

            fetched += rows.count
            for row in rows {
                let fid = Self.str(row["fid"])
                let fileName = Self.str(row["file_name"])
                guard Self.isValidIdentifier(fid), !fileName.isEmpty else {
                    throw MarcoError.invalidFormat("夸克分享目录数据无效")
                }
                let isDir = ((row["dir"] as? Bool) == true) || (Self.optInt(row["file_type"]) == 0)
                let size = Self.int64Val(row["size"])
                let shareFidToken = Self.str(row["share_fid_token"])
                let sha1 = Self.str(row["sha1"])
                let ext = (fileName as NSString).pathExtension.lowercased()

                if isDir {
                    childDirs.append((fid, fileName))
                } else if Self.optInt(row["category"]) == 1
                    || Self.videoExtensions.contains(ext)
                    || (ext == "mp3" && size >= Self.mp3MinAudioBookBytes)
                {
                    if let target = targetFid, fid != target { continue }
                    if state.seenFileIds.insert(fid).inserted {
                        if state.files.count >= Self.maxFiles {
                            throw MarcoError.networkFailure("夸克分享视频超过读取限制，请打开较小的分享目录")
                        }
                        let playUri = Self.buildStablePlayUri(
                            pwdId: pwdId,
                            fid: fid,
                            pdirFid: parent,
                            passcode: passcode
                        )
                        state.files.append(CloudShareFileEntry(
                            provider: "quark",
                            fid: fid,
                            fileName: fileName,
                            parentDirId: parent,
                            directoryPath: folderPath,
                            size: size,
                            shareFidToken: shareFidToken,
                            passcode: passcode,
                            shareUrl: normalizedShareUrl,
                            sha1: sha1,
                            playUrl: playUri
                        ))
                    }
                    if targetFid != nil {
                        return true
                    }
                } else if Self.subtitleExtensions.contains(ext) {
                    if state.seenFileIds.insert("sub:\(fid)").inserted {
                        let subUri = Self.buildStablePlayUri(
                            pwdId: pwdId,
                            fid: fid,
                            pdirFid: parent,
                            passcode: passcode
                        )
                        state.subtitles.append(CloudShareFileEntry(
                            provider: "quark",
                            fid: fid,
                            fileName: fileName,
                            parentDirId: parent,
                            directoryPath: folderPath,
                            size: size,
                            shareFidToken: shareFidToken,
                            passcode: passcode,
                            shareUrl: normalizedShareUrl,
                            sha1: sha1,
                            playUrl: subUri
                        ))
                    }
                } else if Self.archiveExtensions.contains(ext) {
                    state.archiveSeen = true
                }
            }

            if let total = advertisedTotal, fetched > total {
                state.incomplete = true
            }
            if rows.isEmpty {
                if let total = advertisedTotal, fetched < total, (fetched == 0 || previousPageCount >= 100) {
                    state.incomplete = true
                }
                break
            }
            previousPageCount = rows.count
            if rows.count < Self.pageSize && (advertisedTotal == nil || fetched >= advertisedTotal!) {
                break
            }
            page += 1
        }

        for child in childDirs {
            let nextPath = folderPath.isEmpty ? child.name : "\(folderPath)/\(child.name)"
            if try await walkShareDirectory(
                pwdId: pwdId,
                stoken: stoken,
                passcode: passcode,
                normalizedShareUrl: normalizedShareUrl,
                rootPdirFid: rootPdirFid,
                parent: child.fid,
                folderPath: nextPath,
                depth: depth + 1,
                targetFid: targetFid,
                maxDepth: maxDepth,
                state: state
            ) {
                return true
            }
        }
        return false
    }

    private func ensureTempDirectory(
        cookieBox: CookieBox,
        onCookieRotated: ((String) -> Void)?
    ) async throws -> String {
        for page in 1...100 {
            let rootList = try await authedRequest(
                path: "/1/clouddrive/file/sort",
                query: [
                    "pdir_fid": "0",
                    "_page": "\(page)",
                    "_size": "100",
                    "_fetch_total": "1",
                    "_fetch_sub_dirs": "0",
                    "_sort": "file_type:asc,updated_at:desc",
                ],
                cookieBox: cookieBox,
                onCookieRotated: onCookieRotated
            )
            guard let dataObj = rootList["data"] as? [String: Any],
                  let rows = dataObj["list"] as? [[String: Any]]
            else {
                throw MarcoError.invalidFormat("夸克未返回有效账户目录")
            }
            for row in rows {
                let isDir = ((row["dir"] as? Bool) == true) || (Self.optInt(row["file_type"]) == 0)
                if isDir && Self.str(row["file_name"]) == "0000temp" {
                    let fid = Self.str(row["fid"])
                    if Self.isValidIdentifier(fid) {
                        return fid
                    }
                }
            }
            if rows.count < 100 { break }
            if page == 100 {
                throw MarcoError.networkFailure("夸克根目录过大，无法确认转存目录")
            }
        }

        let created = try await authedRequest(
            path: "/1/clouddrive/file",
            body: [
                "pdir_fid": "0",
                "file_name": "0000temp",
                "dir_path": "",
                "dir_init_lock": false,
            ],
            cookieBox: cookieBox,
            onCookieRotated: onCookieRotated
        )
        let dataObj = (created["data"] as? [String: Any]) ?? [:]
        let newFid = Self.str(dataObj["fid"])
        guard Self.isValidIdentifier(newFid) else {
            throw MarcoError.networkFailure("创建夸克临时转存目录 0000temp 失败")
        }
        return newFid
    }

    private func saveSingleFileToTemp(
        shareFid: String,
        shareFidToken: String,
        toPdirFid: String,
        pwdId: String,
        stoken: String,
        pdirFid: String,
        cookieBox: CookieBox,
        onCookieRotated: ((String) -> Void)?
    ) async throws -> String {
        let saved = try await authedRequest(
            path: "/1/clouddrive/share/sharepage/save",
            body: [
                "fid_list": [shareFid],
                "fid_token_list": [shareFidToken],
                "to_pdir_fid": toPdirFid,
                "pwd_id": pwdId,
                "stoken": stoken,
                "pdir_fid": pdirFid,
                "scene": "link",
            ],
            cookieBox: cookieBox,
            onCookieRotated: onCookieRotated
        )

        var owned = Self.extractSavedFid(saved["data"])
        let dataObj = (saved["data"] as? [String: Any]) ?? [:]
        let taskId = Self.str(dataObj["task_id"])

        if owned.isEmpty && !taskId.isEmpty {
            for retryIdx in 0..<10 {
                try Task.checkCancellation()
                let task = try await authedRequest(
                    path: "/1/clouddrive/task",
                    query: ["task_id": taskId, "retry_index": "\(retryIdx)"],
                    cookieBox: cookieBox,
                    onCookieRotated: onCookieRotated
                )
                owned = Self.extractSavedFid(task["data"])
                if !owned.isEmpty { break }
                let tData = (task["data"] as? [String: Any]) ?? [:]
                let status = Self.optInt(tData["status"])
                if status != 0 && status != 1 { break }
                if retryIdx < 9 {
                    try await Task.sleep(nanoseconds: 400_000_000)
                }
            }
        }

        guard !owned.isEmpty else {
            throw MarcoError.networkFailure("夸克分享转存尚未完成，请稍后到网盘查看")
        }
        return owned
    }

    private static func extractSavedFid(_ data: Any?) -> String {
        guard let dict = data as? [String: Any] else { return "" }
        if let saveAs = dict["save_as"] as? [String: Any],
           let fids = saveAs["save_as_top_fids"] as? [Any],
           let first = fids.first
        {
            let fidStr = str(first)
            if isValidIdentifier(fidStr) { return fidStr }
        }
        if let taskResp = dict["task_resp"] as? [String: Any] {
            return extractSavedFid(taskResp["data"])
        }
        return ""
    }

    private func publicRequest(
        path: String,
        query: [String: String] = [:],
        body: [String: Any]? = nil
    ) async throws -> [String: Any] {
        let url = try buildApiUrl(path: path, query: query)
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = body == nil ? "GET" : "POST"
        req.setValue(Self.electronUserAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(Self.referer, forHTTPHeaderField: "Referer")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body = body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let (data, http, _) = try await httpClient.send(req, followRedirects: false)
        guard data.count <= Self.maxResponseBytes else {
            throw MarcoError.networkFailure("夸克响应超过大小限制")
        }
        let decoded = data.isEmpty ? nil : (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if let map = decoded {
            let code = Self.optInt(map["code"])
            let status = Self.optInt(map["status"])
            let msg = Self.str(map["message"])
            if (code != nil && [41006, 41010, 41011, 41012].contains(code!))
                || status == 404
                || msg.contains("已失效") || msg.contains("已取消") || msg.contains("不存在") || msg.contains("已删除")
            {
                throw MarcoError.networkFailure("原夸克分享链接已取消或已失效")
            }
            if (code != nil && [41008, 41009].contains(code!)) || msg.contains("提取码") {
                throw MarcoError.invalidFormat("原夸克分享需要提取码或提取码错误")
            }
        }
        if http.statusCode == 404 {
            throw MarcoError.networkFailure("原夸克分享链接已取消或已失效")
        }
        guard (200...299).contains(http.statusCode),
              let map = decoded,
              Self.optInt(map["code"]) == 0,
              (Self.optInt(map["status"]) == nil || Self.optInt(map["status"]) == 200)
        else {
            throw MarcoError.networkFailure("夸克分享已失效或需要提取码")
        }
        return map
    }

    private func authedRequest(
        path: String,
        query: [String: String] = [:],
        body: [String: Any]? = nil,
        cookieBox: CookieBox,
        onCookieRotated: ((String) -> Void)?
    ) async throws -> [String: Any] {
        let url = try buildApiUrl(path: path, query: query)
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = body == nil ? "GET" : "POST"
        req.setValue(cookieBox.value, forHTTPHeaderField: "Cookie")
        req.setValue(Self.electronUserAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(Self.referer, forHTTPHeaderField: "Referer")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body = body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let (data, http, _) = try await httpClient.send(req, followRedirects: false)
        if (300...399).contains(http.statusCode) {
            throw MarcoError.unsupportedSite("夸克接口发生重定向，请重新验证账号")
        }
        if http.statusCode == 401 {
            throw MarcoError.unsupportedSite("夸克登录已失效，请重新登录")
        }
        guard (200...299).contains(http.statusCode), data.count <= Self.maxResponseBytes else {
            throw MarcoError.networkFailure("夸克暂时无法提供此文件（HTTP \(http.statusCode)）")
        }
        guard let map = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw MarcoError.invalidFormat("夸克接口返回格式无效")
        }
        let status = Self.optInt(map["status"])
        let code = Self.optInt(map["code"])
        if status == 401 {
            throw MarcoError.unsupportedSite("夸克登录已失效，请重新登录")
        }
        if code != 0 || (status != nil && status != 200) {
            let msg = (Self.str(map["message"]).isEmpty ? Self.str(map["msg"]) : Self.str(map["message"])).lowercased()
            if code == 31003 || code == 41016
                || msg.contains("capacity") || msg.contains("space")
                || msg.contains("空间不足") || msg.contains("容量不足")
            {
                throw MarcoError.networkFailure("夸克网盘剩余空间不足，请清理网盘空间（如 0000temp 目录）后重试")
            }
            throw MarcoError.networkFailure("夸克暂时无法提供此文件")
        }
        let rotated = Self.refreshCookieHeader(cookieBox.value, from: http)
        if rotated != cookieBox.value {
            cookieBox.value = rotated
            onCookieRotated?(rotated)
        }
        return map
    }

    private func buildApiUrl(path: String, query: [String: String]) throws -> URL {
        guard var comps = URLComponents(string: "\(apiBaseUrl)\(path)") else {
            throw MarcoError.invalidFormat("无效的夸克接口路径")
        }
        var merged = query
        merged["pr"] = "ucpro"
        merged["fr"] = "pc"
        merged["uc_param_str"] = ""
        comps.queryItems = merged.keys.sorted().map { URLQueryItem(name: $0, value: merged[$0]) }
        guard let url = comps.url else {
            throw MarcoError.invalidFormat("无法构造夸克接口地址")
        }
        return url
    }

    // MARK: - Helpers

    private static func isValidIdentifier(_ value: String) -> Bool {
        guard !value.isEmpty, value.count <= 128 else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 48 && scalar.value <= 57) // 0-9
                || (scalar.value >= 65 && scalar.value <= 90) // A-Z
                || (scalar.value >= 97 && scalar.value <= 122) // a-z
                || scalar.value == 95 // _
                || scalar.value == 45 // -
        }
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
        let blocked = [".webp", ".png", ".jpg", ".jpeg", ".gif", ".svg", ".html", ".htm"]
        if blocked.contains(where: { lowerPath.hasSuffix($0) }) { return nil }
        return url
    }

    private static func extractSetCookies(from response: HTTPURLResponse) -> [String: String] {
        var out: [String: String] = [:]
        var stringHeaders: [String: String] = [:]
        for (k, v) in response.allHeaderFields {
            stringHeaders[String(describing: k)] = String(describing: v)
        }
        if let url = response.url {
            for cookie in HTTPCookie.cookies(withResponseHeaderFields: stringHeaders, for: url) {
                if !cookie.name.isEmpty && !cookie.value.isEmpty {
                    out[cookie.name] = cookie.value
                }
            }
        }
        let attrNames: Set<String> = [
            "path", "domain", "expires", "max-age", "samesite", "secure", "httponly", "version", "priority", "partitioned",
        ]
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
                if !cleanName.isEmpty && !val.isEmpty && !attrNames.contains(cleanName.lowercased()) {
                    if out[cleanName] == nil { out[cleanName] = val }
                }
            }
        }
        return out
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

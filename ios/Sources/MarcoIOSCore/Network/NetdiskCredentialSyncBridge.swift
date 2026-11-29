// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation

public struct VirtualLocalConfigPayload: Equatable, Sendable {
    public let data: Data
    public let contentType: String
    public let virtualPath: String

    public init(data: Data, contentType: String, virtualPath: String) {
        self.data = data
        self.contentType = contentType
        self.virtualPath = virtualPath
    }
}

public struct NetdiskSyncAuditReport: Equatable, Sendable {
    public let loggedInDriveCount: Int
    public let loggedInDriveKeys: [String]
    public let matchedSiteCount: Int
    public let syncedFileCount: Int
    public let timestamp: Int64

    public init(
        loggedInDriveCount: Int,
        loggedInDriveKeys: [String],
        matchedSiteCount: Int,
        syncedFileCount: Int,
        timestamp: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.loggedInDriveCount = loggedInDriveCount
        self.loggedInDriveKeys = loggedInDriveKeys
        self.matchedSiteCount = matchedSiteCount
        self.syncedFileCount = syncedFileCount
        self.timestamp = timestamp
    }
}

/// Bridges logged-in Keychain credentials across all 11 mainstream netdisk providers into:
/// 1) Virtual TVBox local config URLs (`http(s)://127.0.0.1:9978/file/...`, `http(s)://localhost:9978/file/...`, `clan://localhost/...`),
/// 2) Combined multi-drive config JSON payloads (`token.json`, `tokentemplate.json`, `wexfnwconfig.json`, `config_center.json`, etc.), and
/// 3) Lossless non-private `CmsSite.ext` credential injection (JSON objects, `base64://` / raw Base64 JSON, `{{...}}` placeholders, and pipe-delimited `token|domain` refs).
public enum NetdiskCredentialSyncBridge {
    private static let combinedJsonFileNames: Set<String> = [
        "token.json",
        "tokentemplate.json",
        "tokenm.json",
        "config.json",
        "wexfnwconfig.json",
        "config_center.json",
        "pan_config.json",
        "netdisk.json",
        "pan.json",
        "cloud.json",
    ]

    private static let orderTextFileNames: Set<String> = [
        "pan_order.txt",
        "panorder.txt",
        "drive_order.txt",
    ]

    private static let singleDriveFileMap: [String: String] = [
        // AliyunDrive
        "ali_token.txt": "ali",
        "alitoken.txt": "ali",
        "token.txt": "ali",
        "aliyundrive_token.txt": "ali",
        "alipan_token.txt": "ali",
        "ali.txt": "ali",
        // Quark
        "quark_cookie.txt": "quark",
        "quarkcookie.txt": "quark",
        "quark.txt": "quark",
        "qk_cookie.txt": "quark",
        "cookie.txt": "quark",
        // UC
        "uc_cookie.txt": "uc",
        "uccookie.txt": "uc",
        "uc.txt": "uc",
        "uc_token.txt": "uc",
        // Baidu
        "baidu_cookie.txt": "baidu",
        "baiducookie.txt": "baidu",
        "baidu.txt": "baidu",
        "bd_cookie.txt": "baidu",
        // 115
        "115_cookie.txt": "115",
        "cookie115.txt": "115",
        "115.txt": "115",
        "pan115_cookie.txt": "115",
        "drive115_cookie.txt": "115",
        // Xunlei
        "xunlei_cookie.txt": "xunlei",
        "xl_cookie.txt": "xunlei",
        "xunlei_token.txt": "xunlei",
        "xl_token.txt": "xunlei",
        "thunder_cookie.txt": "xunlei",
        "xunlei.txt": "xunlei",
        // Guangya
        "guangya_cookie.txt": "guangya",
        "gy_cookie.txt": "guangya",
        "guangya_token.txt": "guangya",
        "gy_token.txt": "guangya",
        "guangya.txt": "guangya",
        // Tianyi (189)
        "189_cookie.txt": "tianyi",
        "tianyi_cookie.txt": "tianyi",
        "ty_cookie.txt": "tianyi",
        "cloud189_cookie.txt": "tianyi",
        "189_token.txt": "tianyi",
        "tianyi_token.txt": "tianyi",
        "tianyi.txt": "tianyi",
        "189.txt": "tianyi",
        // Yidong (139)
        "139_cookie.txt": "yidong",
        "yidong_cookie.txt": "yidong",
        "yd_cookie.txt": "yidong",
        "caiyun_cookie.txt": "yidong",
        "139_token.txt": "yidong",
        "yidong_token.txt": "yidong",
        "yidong.txt": "yidong",
        "139.txt": "yidong",
        // 123Pan
        "123_cookie.txt": "pan123",
        "pan123_cookie.txt": "pan123",
        "123pan_cookie.txt": "pan123",
        "pan123_token.txt": "pan123",
        "123_token.txt": "pan123",
        "123pan_token.txt": "pan123",
        "pan123.txt": "pan123",
        "123.txt": "pan123",
        // PikPak
        "pikpak_token.txt": "pikpak",
        "pikpak_cookie.txt": "pikpak",
        "mypikpak_token.txt": "pikpak",
        "pikpak.txt": "pikpak",
    ]

    /// Explicit drive-specific JSON credential keys (always eligible for lossless sync when that drive is logged in).
    private static let explicitJsonKeyToDrive: [String: String] = [
        "ali_token": "ali",
        "alitoken": "ali",
        "aliyundrive_token": "ali",
        "alipan_token": "ali",
        "quark_cookie": "quark",
        "quarkcookie": "quark",
        "qk_cookie": "quark",
        "uc_cookie": "uc",
        "uccookie": "uc",
        "uc_token": "uc",
        "baidu_cookie": "baidu",
        "baiducookie": "baidu",
        "bd_cookie": "baidu",
        "115_cookie": "115",
        "cookie115": "115",
        "pan115_cookie": "115",
        "drive115_cookie": "115",
        "xunlei_cookie": "xunlei",
        "xl_cookie": "xunlei",
        "xunlei_token": "xunlei",
        "xl_token": "xunlei",
        "guangya_cookie": "guangya",
        "gy_cookie": "guangya",
        "guangya_token": "guangya",
        "gy_token": "guangya",
        "ty_cookie": "tianyi",
        "tianyi_cookie": "tianyi",
        "cloud189_cookie": "tianyi",
        "189_cookie": "tianyi",
        "tianyi_token": "tianyi",
        "189_token": "tianyi",
        "yd_cookie": "yidong",
        "yidong_cookie": "yidong",
        "139_cookie": "yidong",
        "caiyun_cookie": "yidong",
        "yidong_token": "yidong",
        "139_token": "yidong",
        "pan123_cookie": "pan123",
        "123_cookie": "pan123",
        "123pan_cookie": "pan123",
        "pan123_token": "pan123",
        "123_token": "pan123",
        "pikpak_token": "pikpak",
        "pikpak_cookie": "pikpak",
        "mypikpak_token": "pikpak",
    ]

    /// Generic JSON credential keys that should only be replaced when empty, placeholder, virtual URL, or already a drive token/cookie.
    private static let genericJsonKeyToDrive: [String: String] = [
        "token": "ali",
        "cookie": "quark",
        "ali": "ali",
        "quark": "quark",
        "uc": "uc",
        "baidu": "baidu",
        "115": "115",
        "xunlei": "xunlei",
        "guangya": "guangya",
        "tianyi": "tianyi",
        "189": "tianyi",
        "yidong": "yidong",
        "139": "yidong",
        "pan123": "pan123",
        "123": "pan123",
        "pikpak": "pikpak",
    ]

    private static let placeholderTokenToDrive: [String: String] = [
        "ali_token": "ali",
        "alitoken": "ali",
        "ali": "ali",
        "token": "ali",
        "quark_cookie": "quark",
        "quarkcookie": "quark",
        "quark": "quark",
        "cookie": "quark",
        "uc_cookie": "uc",
        "uccookie": "uc",
        "uc": "uc",
        "baidu_cookie": "baidu",
        "baiducookie": "baidu",
        "baidu": "baidu",
        "115_cookie": "115",
        "cookie115": "115",
        "115": "115",
        "xunlei_cookie": "xunlei",
        "xl_cookie": "xunlei",
        "xunlei_token": "xunlei",
        "xunlei": "xunlei",
        "guangya_cookie": "guangya",
        "gy_cookie": "guangya",
        "guangya_token": "guangya",
        "guangya": "guangya",
        "tianyi_cookie": "tianyi",
        "ty_cookie": "tianyi",
        "189_cookie": "tianyi",
        "cloud189_cookie": "tianyi",
        "tianyi": "tianyi",
        "189": "tianyi",
        "yidong_cookie": "yidong",
        "yd_cookie": "yidong",
        "139_cookie": "yidong",
        "caiyun_cookie": "yidong",
        "yidong": "yidong",
        "139": "yidong",
        "pan123_cookie": "pan123",
        "123_cookie": "pan123",
        "123pan_cookie": "pan123",
        "pan123_token": "pan123",
        "123_token": "pan123",
        "pan123": "pan123",
        "123": "pan123",
        "pikpak_token": "pikpak",
        "pikpak_cookie": "pikpak",
        "pikpak": "pikpak",
    ]

    private static let templatePlaceholderRegex = try! NSRegularExpression(
        pattern: #"\{\{\s*([A-Za-z0-9_]+)\s*\}\}"#,
        options: []
    )

    private static let shortTokenBoundaryRegex = try! NSRegularExpression(
        pattern: #"(?:^|[^a-z])(?:uc|ali)(?:[^a-z]|$)"#,
        options: [.caseInsensitive]
    )

    // MARK: - 1. Virtual Local Config URL Detection & Serving

    public static func isVirtualLocalConfigUrl(_ urlString: String) -> Bool {
        let lower = urlString.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return false }
        return lower.hasPrefix("http://127.0.0.1:9978/file/")
            || lower.hasPrefix("https://127.0.0.1:9978/file/")
            || lower.hasPrefix("http://localhost:9978/file/")
            || lower.hasPrefix("https://localhost:9978/file/")
            || lower.hasPrefix("clan://localhost/")
    }

    public static func activeCredentialMap(storage: IOSStorageManager = .shared) -> [String: String] {
        var out: [String: String] = [:]
        for provider in NetdiskProvider.defaultOrder {
            let raw = storage.netdiskCredential(for: provider.rawValue)
            guard !raw.isEmpty else { continue }
            let clean = NetdiskSessionValidator.extractCleanCredential(driveKey: provider.rawValue, credential: raw)
            if !clean.isEmpty {
                out[provider.rawValue] = clean
            }
        }
        return out
    }

    public static func buildCombinedConfigObject(storage: IOSStorageManager = .shared) -> [String: Any] {
        let creds = activeCredentialMap(storage: storage)
        let ali = creds["ali"] ?? ""
        let quark = creds["quark"] ?? ""
        let uc = creds["uc"] ?? ""
        let baidu = creds["baidu"] ?? ""
        let d115 = creds["115"] ?? ""
        let xunlei = creds["xunlei"] ?? ""
        let guangya = creds["guangya"] ?? ""
        let tianyi = creds["tianyi"] ?? ""
        let yidong = creds["yidong"] ?? ""
        let pan123 = creds["pan123"] ?? ""
        let pikpak = creds["pikpak"] ?? ""

        let order = normalizedDriveOrder(storage: storage)

        var panDict: [String: [String: String]] = [:]
        for provider in NetdiskProvider.defaultOrder {
            let val = creds[provider.rawValue] ?? ""
            panDict[provider.rawValue] = [
                "cookie": val,
                "token": val,
            ]
        }

        return [
            "token": ali,
            "ali_token": ali,
            "aliToken": ali,
            "cookie": quark,
            "quark_cookie": quark,
            "quarkCookie": quark,
            "uc_cookie": uc,
            "ucCookie": uc,
            "baidu_cookie": baidu,
            "baiduCookie": baidu,
            "115_cookie": d115,
            "cookie115": d115,
            "xunlei_cookie": xunlei,
            "xl_cookie": xunlei,
            "xunlei_token": xunlei,
            "guangya_cookie": guangya,
            "gy_cookie": guangya,
            "guangya_token": guangya,
            "ty_cookie": tianyi,
            "tianyi_cookie": tianyi,
            "cloud189_cookie": tianyi,
            "189_cookie": tianyi,
            "yd_cookie": yidong,
            "yidong_cookie": yidong,
            "139_cookie": yidong,
            "pan123_cookie": pan123,
            "123_cookie": pan123,
            "pan123_token": pan123,
            "pikpak_token": pikpak,
            "pikpak_cookie": pikpak,
            "order": order,
            "panOrder": order.joined(separator: ","),
            "pan": panDict,
        ]
    }

    public static func virtualLocalConfigResponse(
        for urlString: String,
        storage: IOSStorageManager = .shared
    ) -> VirtualLocalConfigPayload? {
        guard isVirtualLocalConfigUrl(urlString),
              let virtualPath = extractVirtualPath(from: urlString)
        else {
            return nil
        }

        let fileName = (virtualPath as NSString).lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !fileName.isEmpty else { return nil }

        if combinedJsonFileNames.contains(fileName) {
            let obj = buildCombinedConfigObject(storage: storage)
            guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]) else {
                return nil
            }
            return VirtualLocalConfigPayload(
                data: data,
                contentType: "application/json; charset=utf-8",
                virtualPath: virtualPath
            )
        }

        if orderTextFileNames.contains(fileName) {
            let orderStr = normalizedDriveOrder(storage: storage).joined(separator: ",")
            return VirtualLocalConfigPayload(
                data: Data(orderStr.utf8),
                contentType: "text/plain; charset=utf-8",
                virtualPath: virtualPath
            )
        }

        if let driveKey = singleDriveFileMap[fileName] {
            let creds = activeCredentialMap(storage: storage)
            let value = creds[driveKey] ?? ""
            return VirtualLocalConfigPayload(
                data: Data(value.utf8),
                contentType: "text/plain; charset=utf-8",
                virtualPath: virtualPath
            )
        }

        return nil
    }

    // MARK: - 2. Lossless Credential Injection (Strict Privacy Isolation)

    public static func injectNetdiskCredentials(
        into site: CmsSite,
        storage: IOSStorageManager = .shared
    ) -> CmsSite {
        guard !site.isEffectivelyPrivate else { return site }
        let injectedExt = injectNetdiskCredentials(intoRawExt: site.ext, isPrivate: false, storage: storage)
        let injectedRawExt = site.rawExtension.map {
            injectNetdiskCredentials(intoRawExt: $0, isPrivate: false, storage: storage)
        }
        if injectedExt == site.ext && injectedRawExt == site.rawExtension {
            return site
        }
        var copy = site
        copy.ext = injectedExt
        copy.rawExtension = injectedRawExt
        copy.extTooLarge = copy.ext.utf16.count > CmsSite.maxExtSize
        return copy
    }

    public static func injectNetdiskCredentials(
        intoRawExt rawExt: String,
        isPrivate: Bool = false,
        storage: IOSStorageManager = .shared
    ) -> String {
        guard !isPrivate else { return rawExt }
        let creds = activeCredentialMap(storage: storage)
        guard !creds.isEmpty else { return rawExt }

        let trimmed = rawExt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return rawExt }

        // 1. JSON object string (`{...}`)
        if trimmed.hasPrefix("{") && trimmed.hasSuffix("}"),
           let data = ConfigDecoder.stripJsonComments(trimmed).data(using: .utf8),
           let jsonObj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        {
            let (updated, changed) = injectIntoJsonObject(jsonObj, creds: creds, storage: storage)
            guard changed,
                  let serialized = try? JSONSerialization.data(withJSONObject: updated, options: [.sortedKeys]),
                  let output = String(data: serialized, encoding: .utf8)
            else {
                return rawExt
            }
            return output
        }

        // 2. `base64://...` or raw Base64-encoded JSON object
        if let base64Injected = tryInjectBase64Json(trimmed, creds: creds, storage: storage) {
            return base64Injected
        }

        // 3. Template placeholders (`{{...}}`) and pipe-delimited / virtual local config URLs (`token|domain`)
        var working = replaceTemplatePlaceholders(in: rawExt, creds: creds)

        if working.contains("|") {
            let parts = working.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            var mutated = false
            let nextParts = parts.map { segment -> String in
                if let replaced = resolveSingleSegmentVirtualUrl(segment, creds: creds, storage: storage) {
                    mutated = true
                    return replaced
                }
                return segment
            }
            if mutated {
                working = nextParts.joined(separator: "|")
            }
        } else if let replaced = resolveSingleSegmentVirtualUrl(working, creds: creds, storage: storage) {
            working = replaced
        }

        return working
    }

    // MARK: - 3. Matching Site Counter & Audit Report

    public static func countMatchingSites(
        in sites: [CmsSite],
        storage: IOSStorageManager = .shared
    ) -> Int {
        _ = storage
        var count = 0
        for site in sites where !site.isEffectivelyPrivate {
            if isNetdiskRelevantSite(site) {
                count += 1
            }
        }
        return count
    }

    public static func buildAuditReport(
        for sites: [CmsSite],
        syncedFileCount: Int = 0,
        storage: IOSStorageManager = .shared
    ) -> NetdiskSyncAuditReport {
        let loggedInKeys = storage.loggedInNetdiskDrives()
        return NetdiskSyncAuditReport(
            loggedInDriveCount: loggedInKeys.count,
            loggedInDriveKeys: loggedInKeys,
            matchedSiteCount: countMatchingSites(in: sites, storage: storage),
            syncedFileCount: syncedFileCount
        )
    }

    // MARK: - Internal Helpers

    private static func normalizedDriveOrder(storage: IOSStorageManager) -> [String] {
        let saved = storage.preferences().netdiskDriveOrder
        var ordered: [String] = []
        var seen = Set<String>()
        for raw in saved {
            if let provider = NetdiskProvider.fromKey(raw), seen.insert(provider.rawValue).inserted {
                ordered.append(provider.rawValue)
            }
        }
        for provider in NetdiskProvider.defaultOrder where seen.insert(provider.rawValue).inserted {
            ordered.append(provider.rawValue)
        }
        return ordered
    }

    private static func extractVirtualPath(from urlString: String) -> String? {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let prefixLen: Int
        if lower.hasPrefix("http://127.0.0.1:9978") {
            prefixLen = "http://127.0.0.1:9978".count
        } else if lower.hasPrefix("https://127.0.0.1:9978") {
            prefixLen = "https://127.0.0.1:9978".count
        } else if lower.hasPrefix("http://localhost:9978") {
            prefixLen = "http://localhost:9978".count
        } else if lower.hasPrefix("https://localhost:9978") {
            prefixLen = "https://localhost:9978".count
        } else if lower.hasPrefix("clan://localhost") {
            prefixLen = "clan://localhost".count
        } else {
            return nil
        }

        let startIdx = trimmed.index(trimmed.startIndex, offsetBy: prefixLen)
        var remainder = String(trimmed[startIdx...])
        if let qIdx = remainder.firstIndex(of: "?") {
            remainder = String(remainder[..<qIdx])
        }
        if let fIdx = remainder.firstIndex(of: "#") {
            remainder = String(remainder[..<fIdx])
        }
        let decoded = remainder.removingPercentEncoding ?? remainder
        let clean = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        return clean.hasPrefix("/") ? clean : "/\(clean)"
    }

    private static func singleDriveTarget(forVirtualUrl urlString: String) -> String? {
        guard isVirtualLocalConfigUrl(urlString),
              let virtualPath = extractVirtualPath(from: urlString)
        else {
            return nil
        }
        let fileName = (virtualPath as NSString).lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return singleDriveFileMap[fileName]
    }

    private static func isOrderVirtualUrl(_ urlString: String) -> Bool {
        guard isVirtualLocalConfigUrl(urlString),
              let virtualPath = extractVirtualPath(from: urlString)
        else {
            return false
        }
        let fileName = (virtualPath as NSString).lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return orderTextFileNames.contains(fileName)
    }

    private static func resolveSingleSegmentVirtualUrl(
        _ segment: String,
        creds: [String: String],
        storage: IOSStorageManager
    ) -> String? {
        let trimmed = segment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isVirtualLocalConfigUrl(trimmed) else { return nil }
        if let driveKey = singleDriveTarget(forVirtualUrl: trimmed),
           let value = creds[driveKey], !value.isEmpty
        {
            return value
        }
        if isOrderVirtualUrl(trimmed) {
            return normalizedDriveOrder(storage: storage).joined(separator: ",")
        }
        return nil
    }

    private static func replaceTemplatePlaceholders(in text: String, creds: [String: String]) -> String {
        guard text.contains("{{") else { return text }
        let nsText = text as NSString
        let matches = templatePlaceholderRegex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        guard !matches.isEmpty else { return text }

        var result = text
        for match in matches.reversed() {
            guard let fullRange = Range(match.range, in: result),
                  let keyRange = Range(match.range(at: 1), in: result)
            else { continue }
            let tokenName = String(result[keyRange]).lowercased()
            if let driveKey = placeholderTokenToDrive[tokenName],
               let value = creds[driveKey], !value.isEmpty
            {
                result.replaceSubrange(fullRange, with: value)
            }
        }
        return result
    }

    private static func tryInjectBase64Json(
        _ trimmed: String,
        creds: [String: String],
        storage: IOSStorageManager
    ) -> String? {
        let lower = trimmed.lowercased()
        let hasPrefix = lower.hasPrefix("base64://")
        let prefix = hasPrefix ? String(trimmed.prefix("base64://".count)) : ""
        let payload = hasPrefix ? String(trimmed.dropFirst("base64://".count)) : trimmed

        guard payload.count >= 8,
              !payload.contains(" "),
              !payload.contains("|"),
              !payload.contains("\n"),
              !payload.contains("\r"),
              !lower.hasPrefix("http://"),
              !lower.hasPrefix("https://"),
              !lower.hasPrefix("clan://")
        else {
            return nil
        }

        var normalizedB64 = payload
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while normalizedB64.count % 4 != 0 {
            normalizedB64.append("=")
        }
        guard let decodedData = Data(base64Encoded: normalizedB64),
              let decodedText = String(data: decodedData, encoding: .utf8)
        else {
            return nil
        }

        let decodedTrimmed = decodedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard decodedTrimmed.hasPrefix("{") && decodedTrimmed.hasSuffix("}"),
              let jsonData = ConfigDecoder.stripJsonComments(decodedTrimmed).data(using: .utf8),
              let jsonObj = (try? JSONSerialization.jsonObject(with: jsonData)) as? [String: Any]
        else {
            return nil
        }

        let (updated, changed) = injectIntoJsonObject(jsonObj, creds: creds, storage: storage)
        guard changed,
              let serialized = try? JSONSerialization.data(withJSONObject: updated, options: [.sortedKeys])
        else {
            return nil
        }
        return prefix + serialized.base64EncodedString()
    }

    private static func isPlaceholderOrVirtualString(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        if isVirtualLocalConfigUrl(trimmed) { return true }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("{{") && lower.hasSuffix("}}") { return true }
        let markers = [
            "placeholder", "your_", "dummy_", "fake_", "example_", "todo_",
            "changeme", "xxxx", "请填入", "请输入", "替换为你", "你的cookie", "你的token",
        ]
        if markers.contains(where: { lower.contains($0) }) { return true }
        if ["token", "cookie", "null", "none", "empty"].contains(lower) { return true }
        return false
    }

    private static func injectIntoJsonObject(
        _ dict: [String: Any],
        creds: [String: String],
        storage: IOSStorageManager
    ) -> ([String: Any], Bool) {
        var result = dict
        var changed = false

        for (rawKey, rawVal) in dict {
            let lk = rawKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

            // Handle nested `pan` dictionary cleanly for all 11 drives
            if lk == "pan", var panDict = rawVal as? [String: Any] {
                var panChanged = false
                for (panKey, panVal) in panDict {
                    guard let provider = NetdiskProvider.fromKey(panKey),
                          let activeCred = creds[provider.rawValue], !activeCred.isEmpty
                    else { continue }
                    if var subDict = panVal as? [String: Any] {
                        if (subDict["cookie"] as? String) != activeCred {
                            subDict["cookie"] = activeCred
                            panChanged = true
                        }
                        if (subDict["token"] as? String) != activeCred {
                            subDict["token"] = activeCred
                            panChanged = true
                        }
                        panDict[panKey] = subDict
                    } else if let strVal = panVal as? String, strVal != activeCred {
                        panDict[panKey] = activeCred
                        panChanged = true
                    }
                }
                for provider in NetdiskProvider.defaultOrder {
                    guard let activeCred = creds[provider.rawValue], !activeCred.isEmpty else { continue }
                    if panDict[provider.rawValue] == nil {
                        panDict[provider.rawValue] = [
                            "cookie": activeCred,
                            "token": activeCred,
                        ]
                        panChanged = true
                    }
                }
                if panChanged {
                    result[rawKey] = panDict
                    changed = true
                }
                continue
            }

            // Recurse into nested configuration containers without clobbering unrelated fields
            if let nestedDict = rawVal as? [String: Any] {
                let (updatedNested, nestedChanged) = injectIntoJsonObject(nestedDict, creds: creds, storage: storage)
                if nestedChanged {
                    result[rawKey] = updatedNested
                    changed = true
                }
                continue
            }

            if rawVal is NSNull {
                if let driveKey = explicitJsonKeyToDrive[lk] ?? genericJsonKeyToDrive[lk],
                   let activeCred = creds[driveKey], !activeCred.isEmpty
                {
                    result[rawKey] = activeCred
                    changed = true
                }
                continue
            }

            guard let strVal = rawVal as? String else { continue }
            let trimmedVal = strVal.trimmingCharacters(in: .whitespacesAndNewlines)

            // 1) Explicit single-drive virtual URL takes precedence regardless of field name
            if let targetDrive = singleDriveTarget(forVirtualUrl: trimmedVal),
               let activeCred = creds[targetDrive], !activeCred.isEmpty
            {
                if strVal != activeCred {
                    result[rawKey] = activeCred
                    changed = true
                }
                continue
            }

            // 2) `pan_order.txt` virtual URL
            if isOrderVirtualUrl(trimmedVal) {
                let orderStr = normalizedDriveOrder(storage: storage).joined(separator: ",")
                if strVal != orderStr {
                    result[rawKey] = orderStr
                    changed = true
                }
                continue
            }

            // 3) Template placeholders inside string value (`{{quark_cookie}}`, etc.)
            let templateResolved = replaceTemplatePlaceholders(in: strVal, creds: creds)
            if templateResolved != strVal {
                result[rawKey] = templateResolved
                changed = true
                continue
            }

            // 4) Explicit drive-specific credential key (always update when logged in)
            if let driveKey = explicitJsonKeyToDrive[lk],
               let activeCred = creds[driveKey], !activeCred.isEmpty
            {
                if strVal != activeCred {
                    result[rawKey] = activeCred
                    changed = true
                }
                continue
            }

            // 5) Generic credential key (`token`, `cookie`, or drive short name) — update if empty/placeholder/virtual-url
            //    or already holding a recognizable credential for that drive (without clobbering unrelated non-credential values).
            if let driveKey = genericJsonKeyToDrive[lk],
               let activeCred = creds[driveKey], !activeCred.isEmpty
            {
                let shouldReplace = isPlaceholderOrVirtualString(trimmedVal)
                    || NetdiskSessionValidator.isUsable(driveKey: driveKey, credential: trimmedVal)
                if shouldReplace && strVal != activeCred {
                    result[rawKey] = activeCred
                    changed = true
                }
                continue
            }

            // 6) Order keys
            if lk == "panorder", trimmedVal.isEmpty {
                result[rawKey] = normalizedDriveOrder(storage: storage).joined(separator: ",")
                changed = true
            }
        }

        return (result, changed)
    }

    private static func isNetdiskRelevantSite(_ site: CmsSite) -> Bool {
        if site.isNetdiskSite || site.isWoggNetdiskSource || site.isNetdiskSearchSource {
            return true
        }
        let lowerApi = site.api.lowercased()
        let lowerName = site.name.lowercased()
        let lowerExt = site.ext.lowercased()
        let combined = "\(lowerApi) \(lowerName) \(lowerExt)"

        let directTokens = [
            "wogg", "wobg", "wex", "fty", "pan", "quark", "alipan", "aliyundrive",
            "baidu", "115", "xunlei", "guangya", "tianyi", "189", "yidong", "139",
            "123", "pikpak", "9978", "clan://", "token", "cookie",
            "网盘", "云盘", "夸克", "夸父", "优汐", "阿里", "阿狸", "百度", "嘟嘟",
            "迅雷", "光鸭", "天翼", "移动", "彩云", "玩偶", "盘搜",
        ]
        if directTokens.contains(where: { combined.contains($0) }) {
            return true
        }

        let range = NSRange(combined.startIndex..., in: combined)
        return shortTokenBoundaryRegex.firstMatch(in: combined, range: range) != nil
    }
}

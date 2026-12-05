// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(Vision)
import Vision
#endif

/// Hard filter eliminating same-name novel / physical book / publication covers from Baidu Baike,
/// Douban, Bing, and Vision OCR poster verification across all drama/movie artwork pipelines.
public enum BookCoverArtworkFilter {
    /// Core mandatory publishing & book-cover markers (case-insensitive substring match).
    public static let hardBlockedKeywords: [String] = [
        "文库",
        "青少版",
        "出版社",
        "小说",
        "原著",
        "名著",
        "isbn",
        "丛书",
        "书局",
        "书店",
        "实体书",
        "精装版",
        "平装版",
        "单行本",
        "典藏版",
        "珍藏版",
        "口袋书",
        "连环画",
        "电子书",
        "长篇小说",
        "中篇小说",
        "短篇小说",
        "畅销书",
        "人民文学",
        "中信出版",
        "译林出版",
        "南海出版",
        "作家出版",
        "中华书局",
        "商务印书馆",
        "上海译文",
        "广西师大",
        "北京联合出版",
        "磨铁图书",
        "新经典文化",
        "果麦文化",
        "读客图书",
        "豆瓣阅读",
        "微信读书",
        "起点中文网",
        "晋江文学",
        "番茄小说",
        "当当网",
    ]

    /// Strict book-cover OCR markers detected directly on poster cover art via Apple Vision.
    public static let strictOcrBookMarkers: [String] = [
        "文库",
        "青少版",
        "出版社",
        "小说",
        "原著",
        "名著",
        "isbn",
        "丛书",
        "书局",
        "书店",
        "实体书",
        "典藏版",
        "珍藏版",
        "精装",
        "平装",
        "微信读书",
        "豆瓣阅读",
        "起点中文网",
        "晋江文学",
        "人民文学",
        "译林",
        "商务印书馆",
        "中华书局",
        "作家出版",
        "南海出版",
        "中信出版",
    ]

    /// Bookstore / novel-platform URL tokens and Douban book cover path markers.
    public static let bookUrlTokens: [String] = [
        "book.douban.com",
        "/view/subject/",
        "dangdang.com",
        "weread.qq.com",
        "read.douban.com",
        "qidian.com",
        "jjwxc.net",
        "zongheng.com",
        "17k.com",
        "hongxiu.com",
        "xs8.cn",
        "fanqienovel.com",
        "kongfz.com",
        "bookschina.com",
    ]

    /// Strong Baidu Baike infobox indicators for a printed book / literature entry.
    private static let baikeStrongBookCues: [String] = [
        "出版社",
        "isbn",
        "出版时间",
        "出版年",
        "出版机构",
        "装帧",
        "开本",
        "文库",
        "青少版",
        "丛书",
        "长篇小说",
        "原著小说",
        "文学名著",
        "名著",
        "书号",
        "页数",
        "译者",
        "定价",
    ]

    /// Strong Baidu Baike film/TV/anime indicators.
    private static let baikeStrongFilmTvCues: [String] = [
        "电视剧",
        "网络剧",
        "网剧",
        "电视连续剧",
        "院线电影",
        "电影",
        "影片",
        "动画片",
        "动画电影",
        "网络动画",
        "动漫",
        "番剧",
        "导演",
        "领衔主演",
        "主演",
        "制片人",
        "首播时间",
        "上映时间",
        "在线播放平台",
        "集数",
        "单集片长",
        "出品公司",
    ]

    /// Bing search negative terms appended to portrait & widescreen queries to suppress book covers.
    public static let bingNegativeQuerySuffix =
        " -出版社 -小说 -原著 -名著 -文库 -青少版 -ISBN -实体书 -当当"

    private static let htmlTagRegex = try! NSRegularExpression(pattern: #"<[^>]+>"#, options: [])
    private static let metaDescriptionRegex = try! NSRegularExpression(
        pattern: #"<meta[^>]+(?:name|property)\s*=\s*["'](?:description|og:description)["'][^>]+content\s*=\s*["']([^"']+)["']"#,
        options: [.caseInsensitive]
    )
    private static let metaDescriptionContentFirstRegex = try! NSRegularExpression(
        pattern: #"<meta[^>]+content\s*=\s*["']([^"']+)["'][^>]+(?:name|property)\s*=\s*["'](?:description|og:description)["']"#,
        options: [.caseInsensitive]
    )

    private static let visionOcrQueue = DispatchQueue(
        label: "com.pilipala.marcoMovie.book-cover-ocr",
        qos: .utility
    )

    /// Returns `true` if `text` contains any hard-blocked book / novel / publisher marker.
    public static func containsBookCoverMarker(in text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let lower = trimmed.lowercased()
        return hardBlockedKeywords.contains { lower.contains($0) }
    }

    /// Returns `true` if recognized Vision OCR text on a candidate poster contains book/publisher markers.
    public static func containsBookCoverOcrMarker(in recognizedText: String) -> Bool {
        let trimmed = recognizedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let lower = trimmed.lowercased()
        let compact = lower.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: ":", with: "")
        if compact.contains("isbn") {
            return true
        }
        return strictOcrBookMarkers.contains { marker in
            lower.contains(marker) || compact.contains(marker)
        }
    }

    /// Returns `true` if `urlString` points to a bookstore, novel site, or Douban book cover path.
    public static func isBookCoverUrl(_ urlString: String) -> Bool {
        let lower = urlString.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return false }
        if bookUrlTokens.contains(where: { lower.contains($0) }) {
            return true
        }
        return containsBookCoverMarker(in: lower)
    }

    /// Evaluates whether a Baidu Baike HTML entry is a novel / book / literature page
    /// rather than a TV drama, movie, or anime entry.
    public static func isLikelyBaiduBaikeBookPage(
        pageTitle: String,
        htmlPrefix: String
    ) -> Bool {
        let trimmedTitle = pageTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if containsBookCoverMarker(in: trimmedTitle) {
            return true
        }

        let inspected = String(htmlPrefix.prefix(12_000))
        let nsRange = NSRange(inspected.startIndex..., in: inspected)
        var metaDescriptions: [String] = []
        for regex in [metaDescriptionRegex, metaDescriptionContentFirstRegex] {
            for match in regex.matches(in: inspected, range: nsRange) {
                if let r = Range(match.range(at: 1), in: inspected) {
                    metaDescriptions.append(String(inspected[r]))
                }
            }
        }
        let metaText = metaDescriptions.joined(separator: " ")
        let metaLower = metaText.lowercased()

        // If the page's own meta description identifies it as a book/novel/literature edition
        // (without explicitly declaring it is a TV drama / film / anime adaptation), reject immediately.
        if !metaLower.isEmpty {
            let metaHasBookCue = containsBookCoverMarker(in: metaLower)
                || metaLower.contains("著作")
                || metaLower.contains("出版")
                || metaLower.contains("连载于")
            let metaDeclaresFilmTv = metaLower.contains("是电视剧")
                || metaLower.contains("电视剧")
                || metaLower.contains("网络剧")
                || metaLower.contains("电影")
                || metaLower.contains("动画")
                || metaLower.contains("动漫")
                || metaLower.contains("执导")
                || metaLower.contains("领衔主演")
            // Check if the opening sentence calls it a novel ("是...创作的...小说") even if later
            // mentioning a drama adaptation ("改编为电视剧").
            let leadSentence = String(metaLower.prefix(120))
            let leadIsBook = (leadSentence.contains("小说")
                || leadSentence.contains("原著")
                || leadSentence.contains("名著")
                || leadSentence.contains("出版社")
                || leadSentence.contains("文库")
                || leadSentence.contains("青少版")
                || leadSentence.contains("图书")
                || leadSentence.contains("著作"))
                && !leadSentence.contains("执导")
                && !leadSentence.contains("主演")
                && !leadSentence.contains("拍摄")
            if leadIsBook {
                return true
            }
            if metaHasBookCue && !metaDeclaresFilmTv {
                return true
            }
        }

        let plainText = htmlTagRegex.stringByReplacingMatches(
            in: inspected,
            range: nsRange,
            withTemplate: " "
        ).lowercased()

        let bookScore = baikeStrongBookCues.reduce(into: 0) { count, cue in
            if plainText.contains(cue) { count += 1 }
        }
        let filmScore = baikeStrongFilmTvCues.reduce(into: 0) { count, cue in
            if plainText.contains(cue) { count += 1 }
        }

        if plainText.contains("isbn") || plainText.contains("青少版") || plainText.contains("文库") {
            return filmScore < 3
        }
        if bookScore >= 2 && bookScore >= filmScore {
            return true
        }
        if bookScore >= 1 && filmScore == 0 {
            return true
        }
        return false
    }

    /// Strict Douban item filter eliminating books (`target_type == "book"`), `/view/subject/` book covers,
    /// `book.douban.com` URLs, and publisher/novel/ISBN subtitles.
    public static func isBlockedDoubanItem(
        targetType: String,
        itemUrl: String,
        coverUrl: String,
        title: String,
        subtitle: String
    ) -> Bool {
        let lowerType = targetType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !lowerType.isEmpty && lowerType != "movie" && lowerType != "tv" {
            return true
        }
        if isBookCoverUrl(itemUrl) || isBookCoverUrl(coverUrl) {
            return true
        }
        if containsBookCoverMarker(in: title) || containsBookCoverMarker(in: subtitle) {
            return true
        }
        return false
    }

    #if canImport(CoreGraphics) && canImport(Vision)
    /// Synchronous Vision OCR book-cover detector. Returns `true` when recognized text on the
    /// candidate cover matches book/publication markers (`文库`/`青少版`/`出版社`/`小说`/`原著`/`名著`/`ISBN`...).
    public static func isBookCoverByVisionOcr(cgImage: CGImage) -> Bool {
        let maxDim: CGFloat = 640
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)
        guard width >= 40, height >= 40 else { return false }

        let targetImage: CGImage
        let longest = max(width, height)
        if longest > maxDim {
            let scale = maxDim / longest
            let dstW = max(1, Int((width * scale).rounded()))
            let dstH = max(1, Int((height * scale).rounded()))
            if let ctx = CGContext(
                data: nil,
                width: dstW,
                height: dstH,
                bitsPerComponent: 8,
                bytesPerRow: dstW * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) {
                ctx.interpolationQuality = .medium
                ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: dstW, height: dstH))
                targetImage = ctx.makeImage() ?? cgImage
            } else {
                targetImage = cgImage
            }
        } else {
            targetImage = cgImage
        }

        let request = VNRecognizeTextRequest()
        #if targetEnvironment(simulator) || os(macOS)
        request.usesCPUOnly = true
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        #else
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        #endif
        request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]

        let handler = VNImageRequestHandler(cgImage: targetImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return false
        }

        let observations: [VNRecognizedTextObservation] = request.results ?? []
        let recognized = observations
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: " ")
        return containsBookCoverOcrMarker(in: recognized)
    }

    /// Async off-main-thread Vision OCR book-cover check.
    public static func isBookCoverByVisionOcrAsync(cgImage: CGImage) async -> Bool {
        await withCheckedContinuation { continuation in
            visionOcrQueue.async {
                let isBook = Self.isBookCoverByVisionOcr(cgImage: cgImage)
                continuation.resume(returning: isBook)
            }
        }
    }
    #endif
}

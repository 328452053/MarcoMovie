// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Actor Profile Library Service (Official HD Portraits, Chinese Pinyin/Role Sanitizer & Rich Bio)

import Foundation

public enum ActorWorksSortOrder: String, CaseIterable, Sendable {
    case releaseDate = "date"
    case popularity = "hot"
    case rating = "rating"

    public var title: String {
        switch self {
        case .releaseDate: return "时间"
        case .popularity: return "热度"
        case .rating: return "评分"
        }
    }
}

public struct ActorHeroPhoto: Equatable, Hashable, Identifiable, Sendable {
    public var id: String { url }
    public let url: String
    public let width: Int
    public let height: Int
    public let source: String
    public let qualityRankBonus: Double

    public init(
        url: String,
        width: Int = 0,
        height: Int = 0,
        source: String = "portrait",
        qualityRankBonus: Double = 0
    ) {
        self.url = url
        self.width = max(0, width)
        self.height = max(0, height)
        self.source = source
        self.qualityRankBonus = qualityRankBonus
    }

    public var isOfficialStudio: Bool {
        source == "tmdb-profile"
            || source == "douban-official"
            || source == "douban-avatar"
            || source == "baike-official"
            || source == "baike"
    }

    public var aspectRatio: Double {
        guard width > 0, height > 0 else {
            return source.contains("tagged") || source.contains("still") ? 1.778 : 0.667
        }
        return Double(width) / Double(height)
    }

    public var pixelCount: Int {
        width * height
    }

    public var isLandscape: Bool {
        aspectRatio >= 1.08
    }
}

public struct ActorFilmographyItem: Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let subtitleRole: String
    public let posterUrl: String
    public let year: String
    public let releaseDate: String
    public let popularity: Double
    public let rating: Double
    public let mediaType: String
    public let matchedLocalVideo: CmsVideo?

    public init(
        id: String,
        title: String,
        subtitleRole: String = "",
        posterUrl: String = "",
        year: String = "",
        releaseDate: String = "",
        popularity: Double = 0,
        rating: Double = 0,
        mediaType: String = "movie",
        matchedLocalVideo: CmsVideo? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitleRole = subtitleRole
        self.posterUrl = posterUrl
        self.year = year
        self.releaseDate = releaseDate
        self.popularity = popularity
        self.rating = rating
        self.mediaType = mediaType
        self.matchedLocalVideo = matchedLocalVideo
    }
}

public struct ActorProfileDetail: Equatable, Sendable {
    public let actorName: String
    public let foreignName: String
    public let profession: String
    public let birthday: String
    public let birthplace: String
    public let constellation: String
    public let height: String
    public let weight: String
    public let measurements: String
    public let bloodType: String
    public let mbti: String
    public let almaMater: String
    public let biography: String
    public let avatarUrl: String
    public let heroPhotos: [ActorHeroPhoto]
    public let works: [ActorFilmographyItem]

    public init(
        actorName: String,
        foreignName: String = "",
        profession: String = "",
        birthday: String = "",
        birthplace: String = "",
        constellation: String = "",
        height: String = "",
        weight: String = "",
        measurements: String = "",
        bloodType: String = "",
        mbti: String = "",
        almaMater: String = "",
        biography: String = "",
        avatarUrl: String = "",
        heroPhotos: [ActorHeroPhoto] = [],
        works: [ActorFilmographyItem] = []
    ) {
        self.actorName = actorName
        self.foreignName = foreignName
        self.profession = profession
        self.birthday = birthday
        self.birthplace = birthplace
        self.constellation = constellation.isEmpty
            ? ActorProfileService.inferConstellation(fromBirthday: birthday)
            : constellation
        self.height = height
        self.weight = weight
        self.measurements = measurements
        self.bloodType = bloodType
        self.mbti = mbti
        self.almaMater = almaMater
        self.biography = biography
        self.avatarUrl = avatarUrl
        self.heroPhotos = heroPhotos
        self.works = works
    }
}

/// Aggregates official HD actor studio portraits, widescreen character stills, rich personal attributes
/// (height, weight, measurements, blood type, constellation, MBTI, alma mater), full Chinese biography,
/// and Chinese-character-role filmography across Douban Rexxar + Elessar, TMDB (`find/{imdb}` + `person`),
/// Baidu Baike OpenAPI, 360 Baike, and local active catalogs — with a strict Privacy Space fuse.
public actor ActorProfileService {
    public static let shared = ActorProfileService()

    private static let mobileUa =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
    private static let desktopUa =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
    private static let maxProfileCache = 80
    private static let maxHeroImageBytes = 14 * 1024 * 1024

    private static let compoundChineseSurnames: [String: String] = [
        "欧阳": "Ouyang", "太史": "Taishi", "端木": "Duanmu", "上官": "Shangguan",
        "司马": "Sima", "东方": "Dongfang", "独孤": "Dugu", "南宫": "Nangong",
        "万俟": "Moqi", "闻人": "Wenren", "夏侯": "Xiahou", "诸葛": "Zhuge",
        "尉迟": "Yuchi", "公羊": "Gongyang", "赫连": "Helian", "澹台": "Tantai",
        "皇甫": "Huangfu", "宗政": "Zongzheng", "濮阳": "Puyang", "公冶": "Gongye",
        "太叔": "Taishu", "申屠": "Shentu", "公孙": "Gongsun", "慕容": "Murong",
        "仲孙": "Zhongsun", "钟离": "Zhongli", "长孙": "Zhangsun", "宇文": "Yuwen",
        "司徒": "Situ", "鲜于": "Xianyu", "司空": "Sikong", "闾丘": "Lvqiu",
        "轩辕": "Xuanyuan", "令狐": "Linghu", "百里": "Baili", "呼延": "Huyan",
        "东郭": "Dongguo", "西门": "Ximen", "拓跋": "Tuoba", "南荣": "Nanrong",
    ]

    private static let polyphonicChineseSurnames: [Character: String] = [
        "单": "Shan", "仇": "Qiu", "区": "Ou", "查": "Zha", "解": "Xie",
        "朴": "Piao", "曾": "Zeng", "任": "Ren", "沈": "Shen", "华": "Hua",
        "乐": "Yue", "盖": "Ge", "纪": "Ji", "折": "She", "佘": "She",
        "阚": "Kan", "翟": "Zhai", "覃": "Qin", "员": "Yun", "种": "Chong",
        "繁": "Po", "秘": "Bi", "燕": "Yan", "尉": "Yu", "柏": "Bai",
        "宿": "Su", "缪": "Miao", "那": "Na", "隗": "Kui", "晁": "Chao",
    ]

    private static let mainlandLocationKeywords: [String] = [
        "中国大陆", "中国内地", "内地", "大陆", "汉族",
        "北京", "上海", "天津", "重庆", "河北", "山西", "辽宁", "吉林", "黑龙江",
        "江苏", "浙江", "安徽", "福建", "江西", "山东", "河南", "湖北", "湖南",
        "广东", "海南", "四川", "贵州", "云南", "陕西", "甘肃", "青海",
        "内蒙古", "广西", "西藏", "宁夏", "新疆",
        "沈阳", "大连", "长春", "哈尔滨", "南京", "苏州", "无锡", "杭州", "宁波",
        "温州", "合肥", "福州", "厦门", "南昌", "济南", "青岛", "烟台", "郑州",
        "武汉", "长沙", "广州", "深圳", "珠海", "成都", "绵阳", "贵阳", "昆明",
        "西安", "兰州", "西宁", "银川", "乌鲁木齐",
    ]

    private static let nonMainlandLocationKeywords: [String] = [
        "香港", "澳门", "台湾", "台北", "高雄", "新北", "台中", "台南", "基隆", "新竹",
        "韩国", "首尔", "汉城", "釜山", "仁川", "大邱", "京畿道", "忠清",
        "日本", "东京", "大阪", "京都", "北海道", "冲绳", "神奈川", "福冈",
        "美国", "英国", "法国", "德国", "加拿大", "澳大利亚", "俄罗斯", "意大利",
        "西班牙", "泰国", "曼谷", "新加坡", "马来西亚", "印度", "越南", "菲律宾",
        "瑞典", "挪威", "丹麦", "荷兰", "比利时", "瑞士", "奥地利", "爱尔兰",
        "新西兰", "巴西", "墨西哥", "阿根廷", "以色列", "土耳其", "伊朗",
    ]

    private let session: URLSession
    private var profileCacheOrder: [String] = []
    private var profileCacheValues: [String: ActorProfileDetail] = [:]
    private var lastShownHeroByActor: [String: String] = [:]
    private var shownHeroHistoryByActor: [String: [String]] = [:]
    private var heroBytesCacheOrder: [String] = []
    private var heroBytesCacheValues: [String: Data] = [:]

    public init(session: URLSession? = nil) {
        if let custom = session {
            self.session = custom
        } else {
            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = 6
            cfg.timeoutIntervalForResource = 14
            cfg.httpShouldSetCookies = false
            cfg.httpMaximumConnectionsPerHost = 10
            self.session = URLSession(configuration: cfg)
        }
    }

    // MARK: - 1. Mainland Chinese Name Pinyin & Subtitle Formatter

    /// Converts a Chinese personal name into standard Chinese-order Hanyu Pinyin (`Surname Givenname`,
    /// e.g. `"杨昆"` -> `"Yang Kun"`, `"张云龙"` -> `"Zhang Yunlong"`, `"欧阳娜娜"` -> `"Ouyang Nana"`),
    /// never Western inverted English order (`"Kun Yang"`).
    public nonisolated static func chineseNameToStandardPinyin(
        _ chineseName: String,
        hintForeignName: String = ""
    ) -> String {
        let clean = chineseName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isPureChinesePersonalName(clean) else { return clean }

        let chars = Array(clean)
        guard chars.count >= 2 else {
            return transliterateSingleCharacter(chars.first ?? " ")
        }

        let surnameCharCount: Int
        let computedSurname: String
        let prefix2 = String(chars.prefix(2))
        if chars.count >= 3, let comp = compoundChineseSurnames[prefix2] {
            surnameCharCount = 2
            computedSurname = comp
        } else {
            surnameCharCount = 1
            if let poly = polyphonicChineseSurnames[chars[0]] {
                computedSurname = poly
            } else {
                computedSurname = capitalizeAsciiWord(transliterateSingleCharacter(chars[0]))
            }
        }

        let givenChars = Array(chars.dropFirst(surnameCharCount))
        let computedGivenSyllables = givenChars.map { transliterateSingleCharacter($0).lowercased() }.filter { !$0.isEmpty }
        let computedGiven = capitalizeAsciiWord(computedGivenSyllables.joined())
        guard !computedSurname.isEmpty, !computedGiven.isEmpty else {
            return clean
        }

        // If `hintForeignName` is a pure inverted pinyin of the exact same syllables (e.g. `"Kun Yang"`,
        // `"Shu Pu"`, `"Yunlong Zhang"`, `"Yun Long Zhang"`), flip to `Surname Given` so any special
        // polyphonic syllable spelling is preserved while enforcing Chinese character order!
        let defaultIcuSurname = surnameCharCount == 1
            ? capitalizeAsciiWord(transliterateSingleCharacter(chars[0]))
            : computedSurname
        let hintTokens = extractPureAsciiWords(from: firstPrimaryAliasSegment(hintForeignName))
        if hintTokens.count >= 2 {
            let lastTok = capitalizeAsciiWord(hintTokens.last!)
            let firstTok = capitalizeAsciiWord(hintTokens.first!)
            let matchesSurnameAtEnd = lastTok.caseInsensitiveCompare(computedSurname) == .orderedSame
                || lastTok.caseInsensitiveCompare(defaultIcuSurname) == .orderedSame
            let matchesSurnameAtStart = firstTok.caseInsensitiveCompare(computedSurname) == .orderedSame
                || firstTok.caseInsensitiveCompare(defaultIcuSurname) == .orderedSame

            if matchesSurnameAtEnd && !matchesSurnameAtStart {
                let rawGivenJoined = hintTokens.dropLast().map { $0.lowercased() }.joined()
                if isPlausiblePinyinWord(rawGivenJoined, expectedCharacterCount: givenChars.count) {
                    return "\(lastTok) \(capitalizeAsciiWord(rawGivenJoined))"
                }
            } else if matchesSurnameAtStart {
                let rawGivenJoined = hintTokens.dropFirst().map { $0.lowercased() }.joined()
                if rawGivenJoined.caseInsensitiveCompare(computedGiven) == .orderedSame {
                    return "\(computedSurname) \(computedGiven)"
                }
            }
        }

        return "\(computedSurname) \(computedGiven)"
    }

    /// Determines whether an actor is from Mainland China so their Latin subtitle uses Chinese-order
    /// Hanyu Pinyin (`Yang Kun` / `Zhang Yunlong`) rather than Western inverted order (`Kun Yang`).
    public nonisolated static func isMainlandChineseActor(
        actorName: String,
        rawForeignName: String = "",
        nationality: String = "",
        birthplace: String = "",
        biography: String = ""
    ) -> Bool {
        let cleanName = actorName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isPureChinesePersonalName(cleanName), cleanName.count >= 2, cleanName.count <= 5 else {
            return false
        }

        let originMeta = "\(nationality) \(birthplace)"
        for marker in nonMainlandLocationKeywords {
            if originMeta.contains(marker) {
                return false
            }
        }

        let bioIntro = String(biography.prefix(64))
        for marker in nonMainlandLocationKeywords {
            if bioIntro.contains("\(marker)女")
                || bioIntro.contains("\(marker)男")
                || bioIntro.contains("\(marker)演员")
                || bioIntro.contains("\(marker)歌手")
                || bioIntro.contains("出生于\(marker)")
                || bioIntro.contains("生于\(marker)")
                || bioIntro.contains("中国\(marker)")
            {
                return false
            }
        }

        for marker in mainlandLocationKeywords {
            if originMeta.contains(marker) || bioIntro.contains(marker) {
                return true
            }
        }
        if originMeta.contains("中国") {
            return true
        }

        // If origin metadata is absent, check whether rawForeignName has Hangul/Kana (non-Mainland)
        // or is an inverted Chinese pinyin permutation (Mainland default).
        if containsHangulOrKana(rawForeignName) {
            return false
        }
        if originMeta.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let tokens = extractPureAsciiWords(from: firstPrimaryAliasSegment(rawForeignName))
            if tokens.isEmpty {
                return true
            }
            let expectedPinyin = chineseNameToStandardPinyin(cleanName)
            let expectedParts = expectedPinyin.lowercased().split(separator: " ").map(String.init)
            let joinedTokens = Set(tokens.map { $0.lowercased() })
            if expectedParts.count == 2 && joinedTokens == Set(expectedParts) {
                return true
            }
        }
        return false
    }

    /// Formats the subtitle line shown directly beneath the actor's large Chinese name in the Hero header:
    /// - Mainland Chinese actors: always Chinese-order Hanyu Pinyin (`"Yang Kun"`, `"Zhang Yunlong"`).
    /// - Non-Mainland / international actors: cleans Douban `(本名)` / `(昵称)` noise into concise primary aliases.
    public nonisolated static func formatActorSubtitleName(
        actorName: String,
        rawForeignName: String,
        nationality: String = "",
        birthplace: String = "",
        biography: String = ""
    ) -> String {
        if isMainlandChineseActor(
            actorName: actorName,
            rawForeignName: rawForeignName,
            nationality: nationality,
            birthplace: birthplace,
            biography: biography
        ) {
            return chineseNameToStandardPinyin(actorName, hintForeignName: rawForeignName)
        }

        let cleaned = cleanNonMainlandAliasList(rawForeignName, actorName: actorName)
        if !cleaned.isEmpty {
            return cleaned
        }
        if isPureChinesePersonalName(actorName), rawForeignName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           nationality.isEmpty, birthplace.isEmpty
        {
            return chineseNameToStandardPinyin(actorName)
        }
        return rawForeignName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public nonisolated static func displaySubtitle(for detail: ActorProfileDetail) -> String {
        formatActorSubtitleName(
            actorName: detail.actorName,
            rawForeignName: detail.foreignName,
            birthplace: detail.birthplace,
            biography: detail.biography
        )
    }

    // MARK: - 2. Pure-Chinese Filmography Character Role Sanitizer

    /// Sanitizes any work credit role/character string so `饰 xxx` ONLY displays Chinese character names
    /// (e.g. `"演员 (饰 汪可)"` -> `"饰 汪可"`, `"饰 孙悟空 / Monkey King"` -> `"饰 孙悟空"`),
    /// and NEVER displays Romanized Pinyin (`"饰 Wang Xudong"`), English, Korean Hangul, or Japanese Kana.
    public nonisolated static func sanitizeChineseWorkRole(
        _ rawRole: String,
        isCrew: Bool = false
    ) -> String {
        let trimmed = rawRole.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return isCrew ? "主创" : "主演"
        }

        let lower = trimmed.lowercased()
        if isCrew {
            if lower == "director" || trimmed.contains("导演") { return "导演" }
            if lower == "writer" || lower == "screenplay" || trimmed.contains("编剧") { return "编剧" }
            if lower == "producer" || trimmed.contains("制片") { return "制片人" }
        }

        // Self / reality-show guest appearances
        if trimmed.contains("- 自己")
            || trimmed == "自己"
            || trimmed == "本人"
            || lower == "self"
            || lower.hasPrefix("self ")
            || lower.hasPrefix("self-")
            || lower.contains("himself")
            || lower.contains("herself")
        {
            return "本人"
        }

        // Extract inner role from Douban's `"演员 (饰 汪可)"` / `"配音 (配 哪吒)"`
        var working = trimmed
        var isVoice = trimmed.contains("配音") || lower.contains("(voice)") || lower.contains("（voice）")

        if let parenMatch = working.range(of: #"[\(（]\s*(?:饰演|饰|配音|配)\s*([^\)）]+)[\)）]"#, options: .regularExpression) {
            let innerSlice = String(working[parenMatch])
            if innerSlice.contains("配") && !innerSlice.contains("饰") {
                isVoice = true
            }
            working = innerSlice
                .replacingOccurrences(of: #"^[\(（]\s*(?:饰演|饰|配音|配)\s*"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"[\)）]$"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            if working == "演员" || working == "主演" || working == "参演作品" {
                return "主演"
            }
            if working == "导演" { return "导演" }
            if working == "编剧" { return "编剧" }
            if working == "制片人" || working == "制片" { return "制片人" }
            if working == "配音" { return "配音" }

            working = working
                .replacingOccurrences(of: #"^(?:演员|主演)?\s*(?:饰演|饰|扮演)\s*"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"^配音\s*"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // Strip parenthetical annotations that lack Chinese Han characters (e.g. `(voice)`, `(Cheng Dieyi)`, `(uncredited)`)
        working = stripNonChineseParentheticals(working)

        // Split multi-role strings (`/` or `,`) and retain ONLY valid Chinese character names
        let rawSegments = working
            .components(separatedBy: CharacterSet(charactersIn: "/,，、;；"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var validChineseNames: [String] = []
        var seenNames = Set<String>()
        for seg in rawSegments {
            // Reject any segment containing Korean Hangul or Japanese Kana
            guard !containsHangulOrKana(seg) else { continue }
            // Strip multi-letter Latin words (Pinyin / English) and leftover empty brackets
            var cleanedSeg = seg
                .replacingOccurrences(of: #"[A-Za-z]{2,}(?:['\-][A-Za-z]+)*"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"[\(（\[【]\s*[\)）\]】]"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-·:：\"'“”")))

            guard containsCjk(cleanedSeg), !containsForeignNonCjkAlphabet(cleanedSeg) else {
                continue
            }
            if cleanedSeg == "自己" || cleanedSeg == "本人" {
                return "本人"
            }
            if cleanedSeg == "演员" || cleanedSeg == "主演" || cleanedSeg == "配角" || cleanedSeg == "客串" {
                continue
            }
            if cleanedSeg.hasSuffix("一角") && cleanedSeg.count > 2 {
                cleanedSeg = String(cleanedSeg.dropLast(2))
            }
            if !cleanedSeg.isEmpty, cleanedSeg.count <= 16, seenNames.insert(cleanedSeg).inserted {
                validChineseNames.append(cleanedSeg)
            }
            if validChineseNames.count >= 2 { break }
        }

        guard !validChineseNames.isEmpty else {
            return isVoice ? "配音" : "主演"
        }
        let joined = validChineseNames.joined(separator: " / ")
        return isVoice ? "配音 \(joined)" : "饰 \(joined)"
    }

    // MARK: - 3. Pure Static HD Upgrade, Adaptive Viewport Selector & 3-Way Sort

    /// Upgrades known TMDB / Douban (`photo`, `celebrity`, `personage`) / Baidu Baike portrait URLs to
    /// high-definition studio variants while rejecting generic silhouette placeholders.
    public nonisolated static func upgradeToHdPhotoUrl(_ raw: String, forHero: Bool = true) -> String {
        let base = CastAvatarService.normalizePortraitUrl(raw)
        guard !base.isEmpty else { return "" }
        var u = base
        let lower = u.lowercased()

        if lower.contains("image.tmdb.org/t/p/") || lower.contains("/t/p/w") || lower.contains("/t/p/h") {
            let targetTier = forHero ? "/t/p/original/" : "/t/p/w500/"
            for token in ["/t/p/w92/", "/t/p/w154/", "/t/p/w185/", "/t/p/w300/", "/t/p/w342/", "/t/p/w500/", "/t/p/w780/", "/t/p/h632/"] {
                if u.contains(token) {
                    u = u.replacingOccurrences(of: token, with: targetTier)
                    break
                }
            }
            return u
        }

        if lower.contains("doubanio.com") && forHero {
            for (smallSeg, hdSeg) in [
                ("/view/personage/s/public/", "/view/personage/raw/public/"),
                ("/view/personage/m/public/", "/view/personage/raw/public/"),
                ("/view/personage/l/public/", "/view/personage/raw/public/"),
                ("/view/personage/small/public/", "/view/personage/raw/public/"),
                ("/view/personage/medium/public/", "/view/personage/raw/public/"),
                ("/view/personage/s_ratio_celebrity/public/", "/view/personage/raw/public/"),
                ("/view/photo/s/public/", "/view/photo/l/public/"),
                ("/view/photo/m/public/", "/view/photo/l/public/"),
                ("/view/photo/photo/public/", "/view/photo/l/public/"),
                ("/view/photo/sqxs/public/", "/view/photo/l/public/"),
                ("/view/photo/thumb/public/", "/view/photo/l/public/"),
                ("/view/celebrity/s/public/", "/view/celebrity/l/public/"),
                ("/view/celebrity/m/public/", "/view/celebrity/l/public/"),
                ("/view/celebrity/small/public/", "/view/celebrity/l/public/"),
                ("/view/celebrity/s_ratio_celebrity/public/", "/view/celebrity/l/public/"),
                ("/view/celebrity/medium/public/", "/view/celebrity/l/public/"),
            ] {
                if u.contains(smallSeg) {
                    u = u.replacingOccurrences(of: smallSeg, with: hdSeg)
                    break
                }
            }
            return u
        }

        // Baidu Baike (`bkimg.cdn.bcebos.com/pic/<hash>?x-bce-process=...`): strip resize query to get 2MB+ master
        if lower.contains("bcebos.com/pic/") && forHero {
            if let qIdx = u.firstIndex(of: "?") {
                u = String(u[..<qIdx])
            }
            return u
        }

        return u
    }

    /// Selects an HD hero photo tailored to the current device's hero display viewport aspect ratio
    /// (`viewportWidth / viewportHeight`), prioritizing official high-res studio portraits while rotating
    /// through a broad non-repeating deck across visits and manual shuffles.
    public nonisolated static func selectAdaptiveHeroPhoto(
        from photos: [ActorHeroPhoto],
        viewportAspectRatio: Double,
        previousUrl: String? = nil,
        excludedUrls: Set<String> = [],
        randomIndexSelector: ((Int) -> Int)? = nil
    ) -> ActorHeroPhoto? {
        var deduped: [ActorHeroPhoto] = []
        var seen = Set<String>()
        for p in photos {
            let clean = p.url.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, seen.insert(clean).inserted else { continue }
            deduped.append(p)
        }
        guard !deduped.isEmpty else { return nil }
        if deduped.count == 1 { return deduped[0] }

        // Strictly filter out low-res thumbnails (< 640px max edge, fallback >= 360px) when true HD candidates exist.
        let strictHd = deduped.filter { photo in
            if photo.width == 0 || photo.height == 0 { return photo.isOfficialStudio }
            return max(photo.width, photo.height) >= 640
        }
        let mediumHd = deduped.filter { photo in
            if photo.width == 0 || photo.height == 0 { return true }
            return max(photo.width, photo.height) >= 360
        }
        let workingPool = !strictHd.isEmpty ? strictHd : (!mediumHd.isEmpty ? mediumHd : deduped)

        let clampedViewport = max(0.45, min(3.2, viewportAspectRatio))
        let wantsLandscape = clampedViewport >= 1.08

        let orientationMatched = workingPool.filter { photo in
            wantsLandscape ? (photo.aspectRatio >= 1.05) : (photo.aspectRatio <= 1.08)
        }
        let candidatePool = orientationMatched.isEmpty ? workingPool : orientationMatched

        let scored: [(photo: ActorHeroPhoto, score: Double)] = candidatePool.map { photo in
            let ratioDist = abs(log(max(0.30, photo.aspectRatio) / clampedViewport))
            let aspectScore = 1.0 / (1.0 + ratioDist * 1.35)
            let maxEdge = max(photo.width, photo.height)
            let resScore: Double = maxEdge > 0 ? min(1.0, Double(maxEdge) / 1400.0) : (photo.isOfficialStudio ? 0.90 : 0.70)
            let officialBonus: Double = photo.isOfficialStudio ? 0.22 : min(0.10, max(0.0, photo.qualityRankBonus))
            return (photo, aspectScore * 0.54 + resScore * 0.28 + officialBonus)
        }.sorted { $0.score > $1.score }

        let topScore = scored[0].score
        var rotationDeck = scored
            .filter { $0.score >= topScore * 0.62 }
            .prefix(28)
            .map(\.photo)
        if rotationDeck.count < 2 && scored.count >= 2 {
            rotationDeck = Array(scored.prefix(min(12, scored.count)).map(\.photo))
        }

        var blocked = excludedUrls
        if let prev = previousUrl, !prev.isEmpty {
            blocked.insert(prev)
        }

        if !blocked.isEmpty && rotationDeck.count > 1 {
            let unseen = rotationDeck.filter { !blocked.contains($0.url) }
            if !unseen.isEmpty {
                rotationDeck = unseen
            } else if let prev = previousUrl, !prev.isEmpty {
                let withoutImmediatePrev = rotationDeck.filter { $0.url != prev }
                if !withoutImmediatePrev.isEmpty {
                    rotationDeck = withoutImmediatePrev
                }
            }
        } else if let prev = previousUrl, !prev.isEmpty, candidatePool.count > 1,
                  rotationDeck.count == 1, rotationDeck[0].url == prev
        {
            if let firstAlt = scored.map(\.photo).first(where: { $0.url != prev }) {
                rotationDeck = [firstAlt]
            }
        }

        let pickIdx: Int
        if let customSelector = randomIndexSelector {
            pickIdx = max(0, min(rotationDeck.count - 1, customSelector(rotationDeck.count)))
        } else {
            // Bias slightly toward higher-ranked official studio portraits while keeping full variety across the unseen deck
            let window = min(rotationDeck.count, max(3, min(10, rotationDeck.count)))
            pickIdx = Int.random(in: 0..<window)
        }
        return rotationDeck[pickIdx]
    }

    /// Deterministically sorts an actor's works by release time (`时间`), popularity (`热度`), or rating (`评分`).
    public nonisolated static func sortWorks(
        _ works: [ActorFilmographyItem],
        by order: ActorWorksSortOrder
    ) -> [ActorFilmographyItem] {
        switch order {
        case .releaseDate:
            return works.sorted { a, b in
                let ya = parseYearInt(a.year, fallbackDate: a.releaseDate)
                let yb = parseYearInt(b.year, fallbackDate: b.releaseDate)
                if ya != yb { return ya > yb }
                if a.releaseDate != b.releaseDate { return a.releaseDate > b.releaseDate }
                if a.popularity != b.popularity { return a.popularity > b.popularity }
                return a.title < b.title
            }
        case .popularity:
            return works.sorted { a, b in
                if abs(a.popularity - b.popularity) > 0.0001 { return a.popularity > b.popularity }
                if abs(a.rating - b.rating) > 0.0001 { return a.rating > b.rating }
                let ya = parseYearInt(a.year, fallbackDate: a.releaseDate)
                let yb = parseYearInt(b.year, fallbackDate: b.releaseDate)
                if ya != yb { return ya > yb }
                return a.title < b.title
            }
        case .rating:
            return works.sorted { a, b in
                let ra = a.rating > 0 ? a.rating : -1.0
                let rb = b.rating > 0 ? b.rating : -1.0
                if abs(ra - rb) > 0.0001 { return ra > rb }
                if abs(a.popularity - b.popularity) > 0.0001 { return a.popularity > b.popularity }
                let ya = parseYearInt(a.year, fallbackDate: a.releaseDate)
                let yb = parseYearInt(b.year, fallbackDate: b.releaseDate)
                if ya != yb { return ya > yb }
                return a.title < b.title
            }
        }
    }

    /// Infers Western zodiac constellation in Chinese (e.g. `"双鱼座"`) from `"1988-03-02"` or `"1988年3月2日"`.
    public nonisolated static func inferConstellation(fromBirthday birthday: String) -> String {
        let trimmed = birthday.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let nums = trimmed
            .components(separatedBy: CharacterSet.decimalDigits.inverted)
            .compactMap { Int($0) }
        let month: Int
        let day: Int
        if nums.count >= 3, nums[0] >= 1850 {
            month = nums[1]
            day = nums[2]
        } else if nums.count == 2, (1...12).contains(nums[0]), (1...31).contains(nums[1]) {
            month = nums[0]
            day = nums[1]
        } else {
            return ""
        }
        guard (1...12).contains(month), (1...31).contains(day) else { return "" }
        let md = month * 100 + day
        switch md {
        case 120...218: return "水瓶座"
        case 219...320: return "双鱼座"
        case 321...419: return "白羊座"
        case 420...520: return "金牛座"
        case 521...621: return "双子座"
        case 622...722: return "巨蟹座"
        case 723...822: return "狮子座"
        case 823...922: return "处女座"
        case 923...1023: return "天秤座"
        case 1024...1122: return "天蝎座"
        case 1123...1221: return "射手座"
        default: return "摩羯座"
        }
    }

    private nonisolated static func parseYearInt(_ year: String, fallbackDate: String) -> Int {
        let trimmed = year.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count >= 4, let y = Int(trimmed.prefix(4)), y >= 1880 && y <= 2100 {
            return y
        }
        let fTrim = fallbackDate.trimmingCharacters(in: .whitespacesAndNewlines)
        if fTrim.count >= 4, let y = Int(fTrim.prefix(4)), y >= 1880 && y <= 2100 {
            return y
        }
        return 0
    }

    // MARK: - 4. Stateful Non-Repeating Hero Deck Rotation & HD Image Bytes Loader

    public func pickNextAdaptiveHeroPhoto(
        forActorKey actorKey: String,
        from photos: [ActorHeroPhoto],
        viewportAspectRatio: Double
    ) -> ActorHeroPhoto? {
        let prev = lastShownHeroByActor[actorKey]
        var history = shownHeroHistoryByActor[actorKey] ?? []
        let allUrls = Set(photos.map(\.url))
        history = history.filter { allUrls.contains($0) }

        // Reset cycle once all eligible URLs in the pool have been visited, keeping `prev` excluded
        // so wrap-around never displays the exact same photo twice in a row.
        if history.count >= max(1, allUrls.count - 1) && allUrls.count > 1 {
            if history.count >= allUrls.count {
                history = prev.map { [$0] } ?? []
            }
        }

        guard let picked = Self.selectAdaptiveHeroPhoto(
            from: photos,
            viewportAspectRatio: viewportAspectRatio,
            previousUrl: prev,
            excludedUrls: Set(history)
        ) else {
            return nil
        }
        lastShownHeroByActor[actorKey] = picked.url
        if !history.contains(picked.url) {
            history.append(picked.url)
        }
        shownHeroHistoryByActor[actorKey] = history
        return picked
    }

    public func lastShownHeroUrl(forActorKey actorKey: String) -> String? {
        lastShownHeroByActor[actorKey]
    }

    /// Downloads HD hero portrait/still bytes with automatic TMDB mirror/DoH routing and Douban `/raw/` -> `/l/` -> `/m/` fallback.
    public func fetchHdHeroImageBytes(
        url rawUrl: String,
        storage: IOSStorageManager = .shared
    ) async -> Data? {
        let clean = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        if let cached = heroBytesCacheValues[clean] {
            return cached
        }

        let lower = clean.lowercased()
        if lower.contains("image.tmdb.org") || lower.contains("themoviedb.org") {
            if let (data, resp) = await TmdbNetworkCoordinator.shared.fetchImageData(
                rawUrl: clean,
                preferredSize: .heroOriginal,
                session: session,
                storage: storage
            ),
               (resp as? HTTPURLResponse).map({ (200...299).contains($0.statusCode) }) ?? true,
               data.count <= Self.maxHeroImageBytes,
               CastAvatarService.looksLikeImage(data)
            {
                cacheHeroBytes(url: clean, data: data)
                return data
            }
            if let (fallbackData, resp) = await TmdbNetworkCoordinator.shared.fetchImageData(
                rawUrl: clean,
                preferredSize: .hero,
                session: session,
                storage: storage
            ),
               (resp as? HTTPURLResponse).map({ (200...299).contains($0.statusCode) }) ?? true,
               fallbackData.count <= Self.maxHeroImageBytes,
               CastAvatarService.looksLikeImage(fallbackData)
            {
                cacheHeroBytes(url: clean, data: fallbackData)
                return fallbackData
            }
            return nil
        }

        var candidateUrls: [String] = []
        if lower.contains("doubanio.com") {
            // Try uncompressed `/raw/public/` master first, then `/l/public/`, then `/m/public/`
            if clean.contains("/l/public/") {
                candidateUrls.append(clean.replacingOccurrences(of: "/l/public/", with: "/raw/public/"))
                candidateUrls.append(clean)
                candidateUrls.append(clean.replacingOccurrences(of: "/l/public/", with: "/m/public/"))
            } else if clean.contains("/raw/public/") {
                candidateUrls.append(clean)
                candidateUrls.append(clean.replacingOccurrences(of: "/raw/public/", with: "/l/public/"))
                candidateUrls.append(clean.replacingOccurrences(of: "/raw/public/", with: "/m/public/"))
            } else {
                candidateUrls.append(clean)
            }
        } else {
            candidateUrls.append(clean)
        }

        for candidate in candidateUrls {
            if let data = await downloadDirectImageBytes(urlString: candidate) {
                cacheHeroBytes(url: clean, data: data)
                return data
            }
        }
        return nil
    }

    private func cacheHeroBytes(url: String, data: Data) {
        guard data.count <= Self.maxHeroImageBytes else { return }
        if let idx = heroBytesCacheOrder.firstIndex(of: url) {
            heroBytesCacheOrder.remove(at: idx)
        } else if heroBytesCacheOrder.count >= 56, let oldest = heroBytesCacheOrder.first {
            heroBytesCacheOrder.removeFirst()
            heroBytesCacheValues.removeValue(forKey: oldest)
        }
        heroBytesCacheOrder.append(url)
        heroBytesCacheValues[url] = data
    }

    private nonisolated func downloadDirectImageBytes(urlString: String) async -> Data? {
        guard var comps = URLComponents(string: urlString),
              let scheme = comps.scheme?.lowercased(), (scheme == "http" || scheme == "https"),
              let host = comps.host?.lowercased(), !host.isEmpty
        else { return nil }

        var attempts: [(URL, [String: String])] = []
        if host.hasSuffix("doubanio.com") {
            comps.scheme = "https"
            if host == "img9.doubanio.com" { comps.host = "img3.doubanio.com" }
            if let u1 = comps.url {
                attempts.append((u1, [
                    "User-Agent": Self.desktopUa,
                    "Referer": "https://movie.douban.com/",
                    "Accept": "image/webp,image/jpeg,image/png,image/*,*/*;q=0.8",
                ]))
            }
            var alt = comps
            alt.host = "img1.doubanio.com"
            if let u2 = alt.url {
                attempts.append((u2, [
                    "User-Agent": Self.mobileUa,
                    "Referer": "https://m.douban.com/",
                    "Accept": "image/*,*/*;q=0.8",
                ]))
            }
        } else if host.hasSuffix("bcebos.com") {
            comps.scheme = "https"
            if let u1 = comps.url {
                attempts.append((u1, [
                    "User-Agent": Self.desktopUa,
                    "Referer": "https://baike.baidu.com/",
                    "Accept": "image/*,*/*;q=0.8",
                ]))
            }
        } else if let direct = comps.url {
            attempts.append((direct, [
                "User-Agent": Self.mobileUa,
                "Accept": "image/*,*/*;q=0.8",
            ]))
        }

        for (targetUrl, headers) in attempts {
            var req = URLRequest(url: targetUrl, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
            req.httpMethod = "GET"
            for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
            if let (data, resp) = try? await session.marcoData(for: req),
               let http = resp as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               data.count <= Self.maxHeroImageBytes,
               CastAvatarService.looksLikeImage(data)
            {
                return data
            }
        }
        return nil
    }

    // MARK: - 5. Main Multi-Channel Profile Aggregation Entry Point

    /// Loads rich actor profile details, official multi-aspect HD hero portraits, and Chinese-role filmography works.
    /// HARD Privacy Space fuse: when `isPrivate == true`, performs ZERO network calls and builds
    /// purely from `member` and `localCatalogVideos`.
    public func fetchActorProfile(
        member: CastMember,
        tmdbApiKey: String = "",
        storage: IOSStorageManager = .shared,
        localCatalogVideos: [CmsVideo] = [],
        isPrivate: Bool = false
    ) async -> ActorProfileDetail {
        let cleanName = member.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else {
            return ActorProfileDetail(actorName: "演职员")
        }

        let localMatchedWorks = Self.extractLocalCatalogWorks(forActorName: cleanName, from: localCatalogVideos)
        if isPrivate {
            return ActorProfileDetail(
                actorName: cleanName,
                profession: member.role.isEmpty ? "演职员" : Self.sanitizeChineseWorkRole(member.role),
                biography: "隐私空间已锁定外部元数据网络请求，仅展示当前片库内关联作品。",
                heroPhotos: [],
                works: localMatchedWorks
            )
        }

        let trimmedKey = tmdbApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let cacheKey = "v2|\(cleanName)|\(member.doubanCelebrityId)|\(trimmedKey.isEmpty ? "nokey" : "tmdb")"
        if let cached = profileCacheValues[cacheKey] {
            return Self.relinkLocalCatalog(into: cached, localCatalogVideos: localCatalogVideos)
        }

        let sessionRef = self.session
        // Always fetch Douban (Rexxar + Elessar + 2-page HD gallery + 2-page Chinese-role works),
        // Baidu Baike (official 2MB+ studio portrait + structured card metrics), and 360 Baike in parallel!
        async let doubanPartialTask = Self.fetchDoubanActorBundle(
            actorName: cleanName,
            knownCelebrityId: member.doubanCelebrityId,
            session: sessionRef
        )
        async let baikePartialTask = Self.fetchBaiduBaikeActorBundle(
            actorName: cleanName,
            session: sessionRef
        )
        async let soBaikePartialTask = Self.fetchSoBaikeActorBundle(
            actorName: cleanName,
            session: sessionRef
        )

        let doubanPartial = await doubanPartialTask
        async let tmdbPartialTask = Self.fetchTmdbActorBundle(
            actorName: cleanName,
            knownImdbId: doubanPartial?.imdbId ?? "",
            knownBirthday: doubanPartial?.birthday ?? "",
            apiKey: trimmedKey,
            storage: storage,
            session: sessionRef
        )

        let (baikePartial, soBaikePartial, tmdbPartial) = await (baikePartialTask, soBaikePartialTask, tmdbPartialTask)

        let merged = Self.mergeActorBundles(
            member: member,
            tmdb: tmdbPartial,
            douban: doubanPartial,
            baike: baikePartial,
            soBaike: soBaikePartial,
            localCatalogVideos: localCatalogVideos,
            localMatchedWorks: localMatchedWorks
        )

        if !merged.heroPhotos.isEmpty || !merged.works.isEmpty || !merged.biography.isEmpty {
            if let idx = profileCacheOrder.firstIndex(of: cacheKey) {
                profileCacheOrder.remove(at: idx)
            } else if profileCacheOrder.count >= Self.maxProfileCache, let oldest = profileCacheOrder.first {
                profileCacheOrder.removeFirst()
                profileCacheValues.removeValue(forKey: oldest)
            }
            profileCacheOrder.append(cacheKey)
            profileCacheValues[cacheKey] = merged
        }
        return merged
    }

    // MARK: - 6. Partial Bundle Fetchers (Douban Rexxar + Elessar, TMDB Exact Match, Baidu Baike, 360 Baike)

    internal struct PartialActorBundle: Sendable {
        var foreignName: String = ""
        var nationality: String = ""
        var profession: String = ""
        var birthday: String = ""
        var birthplace: String = ""
        var constellation: String = ""
        var height: String = ""
        var weight: String = ""
        var measurements: String = ""
        var bloodType: String = ""
        var mbti: String = ""
        var almaMater: String = ""
        var imdbId: String = ""
        var biography: String = ""
        var avatarUrl: String = ""
        var heroPhotos: [ActorHeroPhoto] = []
        var works: [ActorFilmographyItem] = []
        var workRoleOverrides: [String: String] = [:]
    }

    private nonisolated static func fetchTmdbActorBundle(
        actorName: String,
        knownImdbId: String = "",
        knownBirthday: String = "",
        apiKey: String,
        storage: IOSStorageManager,
        session: URLSession
    ) async -> PartialActorBundle? {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { return nil }
        let isBearer = trimmedKey.contains(".") && trimmedKey.count > 48
        let bearer: String? = isBearer ? trimmedKey : nil
        let keyQuery = isBearer ? "" : "&api_key=\(encodeQuery(trimmedKey))"

        var resolvedPersonId = ""

        // 1. Exact IMDb ID resolution (`/3/find/{imdb_id}?external_source=imdb_id`) prevents homonym/fuzzy mismatch
        //    (e.g. searching `"柳真"` on TMDB fuzzy-returning `"柳海真"`!).
        let cleanImdb = knownImdbId.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanImdb.hasPrefix("nm") {
            let findUrl = "https://api.themoviedb.org/3/find/\(encodeQuery(cleanImdb))?external_source=imdb_id&language=zh-CN\(keyQuery)"
            if let findData = await TmdbNetworkCoordinator.shared.fetchApiData(
                urlString: findUrl,
                bearerToken: bearer,
                session: session,
                storage: storage
            ),
               let findObj = (try? JSONSerialization.jsonObject(with: findData)) as? [String: Any],
               let personResults = findObj["person_results"] as? [[String: Any]],
               let exactPerson = personResults.first
            {
                resolvedPersonId = stringVal(exactPerson["id"])
            }
        }

        // 2. Validated `/3/search/person` fallback — strictly verify name/alias matches `actorName`!
        if resolvedPersonId.isEmpty {
            let encName = encodeQuery(actorName)
            let searchUrl = "https://api.themoviedb.org/3/search/person?query=\(encName)&language=zh-CN&include_adult=false\(keyQuery)"
            if let searchData = await TmdbNetworkCoordinator.shared.fetchApiData(
                urlString: searchUrl,
                bearerToken: bearer,
                session: session,
                storage: storage
            ),
               let searchObj = (try? JSONSerialization.jsonObject(with: searchData)) as? [String: Any],
               let results = searchObj["results"] as? [[String: Any]]
            {
                resolvedPersonId = selectMatchingTmdbPersonId(from: results, targetActorName: actorName) ?? ""
            }
        }
        guard !resolvedPersonId.isEmpty else { return nil }

        let detailUrl = "https://api.themoviedb.org/3/person/\(resolvedPersonId)?append_to_response=images,tagged_images,combined_credits&language=zh-CN&include_image_language=zh,en,null\(keyQuery)"
        guard let detailData = await TmdbNetworkCoordinator.shared.fetchApiData(
            urlString: detailUrl,
            bearerToken: bearer,
            session: session,
            storage: storage
        ) else {
            return nil
        }
        var parsed = parseTmdbPersonDetailPayload(detailData, expectedActorName: actorName, knownBirthday: knownBirthday, storage: storage)

        // Fallback to English biography only if zh-CN biography on TMDB is blank
        if parsed?.biography.isEmpty == true {
            let enUrl = "https://api.themoviedb.org/3/person/\(resolvedPersonId)?language=en-US\(keyQuery)"
            if let enData = await TmdbNetworkCoordinator.shared.fetchApiData(
                urlString: enUrl,
                bearerToken: bearer,
                session: session,
                storage: storage
            ),
               let enObj = (try? JSONSerialization.jsonObject(with: enData)) as? [String: Any]
            {
                let enBio = stringVal(enObj["biography"])
                if !enBio.isEmpty {
                    parsed?.biography = enBio
                }
            }
        }
        return parsed
    }

    internal nonisolated static func selectMatchingTmdbPersonId(
        from results: [[String: Any]],
        targetActorName: String
    ) -> String? {
        let target = targetActorName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty, !results.isEmpty else { return nil }
        let targetPinyin = isPureChinesePersonalName(target)
            ? chineseNameToStandardPinyin(target).lowercased()
            : ""
        let targetPinyinTokens = Set(targetPinyin.split(separator: " ").map(String.init))

        var bestId: String?
        var bestScore = -1
        for candidate in results {
            let pid = stringVal(candidate["id"])
            guard !pid.isEmpty else { continue }
            let name = stringVal(candidate["name"])
            let origName = stringVal(candidate["original_name"])

            var score = 0
            if name == target || origName == target {
                score = 100
            } else if !targetPinyinTokens.isEmpty {
                let candTokens = Set(extractPureAsciiWords(from: "\(name) \(origName)").map { $0.lowercased() })
                if candTokens == targetPinyinTokens {
                    score = 85
                }
            }

            // Reject another CJK person whose Chinese name is clearly a different name (e.g. `"柳海真"` vs `"柳真"`!)
            if score == 0 {
                if isPureChinesePersonalName(name), name != target {
                    continue
                }
                if isPureChinesePersonalName(origName), origName != target {
                    continue
                }
                if name.caseInsensitiveCompare(target) == .orderedSame
                    || origName.caseInsensitiveCompare(target) == .orderedSame
                {
                    score = 95
                }
            }

            if score > bestScore {
                bestScore = score
                bestId = pid
            }
        }
        return bestScore >= 80 ? bestId : nil
    }

    internal nonisolated static func parseTmdbPersonDetailPayload(
        _ data: Data,
        expectedActorName: String = "",
        knownBirthday: String = "",
        storage: IOSStorageManager = .shared
    ) -> PartialActorBundle? {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }

        // Cross-check birth year if Douban already confirmed birthday so a homonym actor never pollutes profile
        let tmdbBday = stringVal(obj["birthday"])
        if knownBirthday.count >= 4, tmdbBday.count >= 4,
           let ky = Int(knownBirthday.prefix(4)), let ty = Int(tmdbBday.prefix(4)),
           abs(ky - ty) >= 3
        {
            return nil
        }

        var out = PartialActorBundle()
        let primaryName = stringVal(obj["name"])
        if !expectedActorName.isEmpty, let akaList = obj["also_known_as"] as? [Any] {
            let akaStrings = akaList.map { stringVal($0) }.filter { !$0.isEmpty }
            if isPureChinesePersonalName(primaryName),
               isPureChinesePersonalName(expectedActorName),
               primaryName != expectedActorName,
               !akaStrings.contains(expectedActorName)
            {
                return nil
            }
            for alias in akaStrings where alias != primaryName && alias != expectedActorName {
                let hasLatin = alias.unicodeScalars.contains { ($0.value >= 65 && $0.value <= 90) || ($0.value >= 97 && $0.value <= 122) }
                if hasLatin {
                    out.foreignName = alias
                    break
                }
            }
        } else if let akaList = obj["also_known_as"] as? [Any] {
            for raw in akaList {
                let alias = stringVal(raw)
                guard !alias.isEmpty, alias != primaryName else { continue }
                let hasLatin = alias.unicodeScalars.contains { ($0.value >= 65 && $0.value <= 90) || ($0.value >= 97 && $0.value <= 122) }
                if hasLatin {
                    out.foreignName = alias
                    break
                }
            }
        }
        if out.foreignName.isEmpty {
            let hasLatinPrimary = primaryName.unicodeScalars.contains { ($0.value >= 65 && $0.value <= 90) || ($0.value >= 97 && $0.value <= 122) }
            if hasLatinPrimary {
                out.foreignName = primaryName
            }
        }

        let dept = stringVal(obj["known_for_department"]).lowercased()
        switch dept {
        case "acting": out.profession = "演员"
        case "directing": out.profession = "导演"
        case "writing": out.profession = "编剧"
        case "production": out.profession = "制片人"
        default: out.profession = stringVal(obj["known_for_department"])
        }
        out.birthday = tmdbBday
        out.birthplace = stringVal(obj["place_of_birth"])
        out.biography = stringVal(obj["biography"])
        out.imdbId = stringVal(obj["imdb_id"])

        let imgBase = TmdbNetworkCoordinator.shared.effectiveImageBaseUrl(storage: storage)
        let primaryProfilePath = stringVal(obj["profile_path"])
        if !primaryProfilePath.isEmpty {
            out.avatarUrl = "\(imgBase)/t/p/w500\(primaryProfilePath)"
        }

        // 1. Official Studio Portrait Profiles (`images.profiles`, sorted by quality & resolution, up to 36!)
        if let images = obj["images"] as? [String: Any],
           let profiles = images["profiles"] as? [[String: Any]]
        {
            let sortedProfiles = profiles.sorted { a, b in
                let va = doubleVal(a["vote_average"])
                let vb = doubleVal(b["vote_average"])
                if abs(va - vb) > 0.15 { return va > vb }
                return (intVal(a["width"]) * intVal(a["height"])) > (intVal(b["width"]) * intVal(b["height"]))
            }
            for p in sortedProfiles.prefix(36) {
                let path = stringVal(p["file_path"])
                guard !path.isEmpty else { continue }
                let w = intVal(p["width"])
                let h = intVal(p["height"])
                out.heroPhotos.append(
                    ActorHeroPhoto(
                        url: "\(imgBase)/t/p/original\(path)",
                        width: w,
                        height: h,
                        source: "tmdb-profile",
                        qualityRankBonus: min(0.10, doubleVal(p["vote_average"]) * 0.01)
                    )
                )
            }
        }
        if out.heroPhotos.isEmpty && !primaryProfilePath.isEmpty {
            out.heroPhotos.append(
                ActorHeroPhoto(
                    url: "\(imgBase)/t/p/original\(primaryProfilePath)",
                    width: 1000,
                    height: 1500,
                    source: "tmdb-profile"
                )
            )
        }

        // 2. Widescreen HD character stills (`tagged_images.results`) for landscape / iPad viewports
        if let tagged = obj["tagged_images"] as? [String: Any],
           let results = tagged["results"] as? [[String: Any]]
        {
            for t in results.prefix(24) {
                let path = stringVal(t["file_path"])
                guard !path.isEmpty else { continue }
                let w = intVal(t["width"])
                let h = intVal(t["height"])
                guard w == 0 || max(w, h) >= 900 else { continue }
                out.heroPhotos.append(
                    ActorHeroPhoto(
                        url: "\(imgBase)/t/p/original\(path)",
                        width: w,
                        height: h,
                        source: "tmdb-tagged"
                    )
                )
            }
        }

        // 3. Filmography (`combined_credits.cast` + key directing/writing `crew`) — strictly Chinese character roles!
        var seenWorks = Set<String>()
        if let credits = obj["combined_credits"] as? [String: Any] {
            let castList = (credits["cast"] as? [[String: Any]]) ?? []
            let crewList = (credits["crew"] as? [[String: Any]]) ?? []

            func appendTmdbWork(_ raw: [String: Any], isCrew: Bool) {
                let wid = stringVal(raw["id"])
                let mediaType = stringVal(raw["media_type"]).isEmpty ? "movie" : stringVal(raw["media_type"])
                let title = !stringVal(raw["title"]).isEmpty ? stringVal(raw["title"]) : stringVal(raw["name"])
                guard !wid.isEmpty, !title.isEmpty else { return }
                let dedupKey = "\(mediaType):\(wid)"
                guard seenWorks.insert(dedupKey).inserted else { return }

                let releaseDate = !stringVal(raw["release_date"]).isEmpty
                    ? stringVal(raw["release_date"])
                    : stringVal(raw["first_air_date"])
                let year = releaseDate.count >= 4 ? String(releaseDate.prefix(4)) : ""
                let posterPath = stringVal(raw["poster_path"])
                let posterUrl = posterPath.isEmpty ? "" : "\(imgBase)/t/p/w500\(posterPath)"
                let character = stringVal(raw["character"])
                let job = stringVal(raw["job"])
                let roleText: String
                if isCrew {
                    let jl = job.lowercased()
                    guard jl == "director" || jl == "writer" || jl == "screenplay" else { return }
                    roleText = sanitizeChineseWorkRole(job, isCrew: true)
                } else {
                    roleText = sanitizeChineseWorkRole(character, isCrew: false)
                }
                let pop = doubleVal(raw["popularity"])
                let voteCount = doubleVal(raw["vote_count"])
                let voteAvg = doubleVal(raw["vote_average"])
                if mediaType == "tv", roleText == "本人", posterUrl.isEmpty {
                    return
                }
                out.works.append(
                    ActorFilmographyItem(
                        id: "tmdb-\(dedupKey)",
                        title: title,
                        subtitleRole: roleText,
                        posterUrl: posterUrl,
                        year: year,
                        releaseDate: releaseDate,
                        popularity: pop + min(80.0, voteCount * 0.02),
                        rating: voteAvg,
                        mediaType: mediaType
                    )
                )
            }

            for item in castList { appendTmdbWork(item, isCrew: false) }
            for item in crewList { appendTmdbWork(item, isCrew: true) }
        }

        return out
    }

    private nonisolated static func fetchDoubanActorBundle(
        actorName: String,
        knownCelebrityId: String,
        session: URLSession
    ) async -> PartialActorBundle? {
        var celebId = knownCelebrityId.trimmingCharacters(in: .whitespacesAndNewlines)
        if celebId.isEmpty {
            celebId = await lookupDoubanCelebrityId(actorName: actorName, session: session) ?? ""
        }
        guard !celebId.isEmpty else { return nil }

        let referer = "https://m.douban.com/movie/celebrity/\(celebId)/"
        let infoUrl = URL(string: "https://m.douban.com/rexxar/api/v2/celebrity/\(celebId)")
        let photosPage1Url = URL(string: "https://m.douban.com/rexxar/api/v2/celebrity/\(celebId)/photos?start=0&count=50&sortby=size")
        let photosPage2Url = URL(string: "https://m.douban.com/rexxar/api/v2/celebrity/\(celebId)/photos?start=50&count=45&sortby=size")
        let worksPage1Url = URL(string: "https://m.douban.com/rexxar/api/v2/celebrity/\(celebId)/works?start=0&count=50&sortby=hot")
        let worksPage2Url = URL(string: "https://m.douban.com/rexxar/api/v2/celebrity/\(celebId)/works?start=50&count=50&sortby=hot")

        async let infoDataTask: Data? = infoUrl != nil ? getDoubanJson(url: infoUrl!, referer: referer, session: session) : nil
        async let photos1Task: Data? = photosPage1Url != nil ? getDoubanJson(url: photosPage1Url!, referer: referer, session: session) : nil
        async let photos2Task: Data? = photosPage2Url != nil ? getDoubanJson(url: photosPage2Url!, referer: referer, session: session) : nil
        async let works1Task: Data? = worksPage1Url != nil ? getDoubanJson(url: worksPage1Url!, referer: referer, session: session) : nil
        async let works2Task: Data? = worksPage2Url != nil ? getDoubanJson(url: worksPage2Url!, referer: referer, session: session) : nil

        let infoData = await infoDataTask
        var elessarData: Data? = nil
        if let infoData = infoData,
           let infoObj = (try? JSONSerialization.jsonObject(with: infoData)) as? [String: Any]
        {
            let personageId = stringVal(infoObj["id"])
            if !personageId.isEmpty,
               let elessarUrl = URL(string: "https://m.douban.com/rexxar/api/v2/elessar/subject/\(personageId)")
            {
                elessarData = await getDoubanJson(url: elessarUrl, referer: referer, session: session)
            }
        }

        let (photos1, photos2, works1, works2) = await (photos1Task, photos2Task, works1Task, works2Task)
        if infoData == nil && elessarData == nil && photos1 == nil && works1 == nil {
            return nil
        }
        return parseDoubanCelebrityBundlePayloads(
            infoData: infoData,
            elessarData: elessarData,
            photosDataPages: [photos1, photos2].compactMap { $0 },
            worksDataPages: [works1, works2].compactMap { $0 }
        )
    }

    internal nonisolated static func parseDoubanCelebrityBundlePayloads(
        infoData: Data?,
        elessarData: Data? = nil,
        photosData: Data? = nil,
        worksData: Data? = nil,
        photosDataPages: [Data] = [],
        worksDataPages: [Data] = []
    ) -> PartialActorBundle {
        var out = PartialActorBundle()

        func ingestInfoObject(_ info: [String: Any]) {
            let latin = firstNonEmpty(
                stringVal(info["latin_title"]),
                stringVal(info["latin_name"]),
                stringVal(info["en_name"])
            )
            if out.foreignName.isEmpty && !latin.isEmpty {
                out.foreignName = latin
            }
            if let profs = info["professions"] as? [Any] {
                let joined = profs.map { stringVal($0) }.filter { !$0.isEmpty }.joined(separator: " / ")
                if !joined.isEmpty && out.profession.isEmpty { out.profession = joined }
            }
            if out.birthday.isEmpty { out.birthday = stringVal(info["birthday"]) }
            if out.birthplace.isEmpty {
                out.birthplace = firstNonEmpty(stringVal(info["born_place"]), stringVal(info["birthplace"]))
            }
            if out.constellation.isEmpty { out.constellation = stringVal(info["constellation"]) }

            for bioKey in ["intro", "desc", "summary", "abstract"] {
                let rawBio = cleanBaikeHtmlText(stringVal(info[bioKey]))
                if rawBio.count > out.biography.count {
                    out.biography = rawBio
                }
            }

            if let extra = info["extra"] as? [String: Any] {
                if out.profession.isEmpty {
                    let shortInfo = stringVal(extra["short_info"])
                    if let slashPiece = shortInfo.components(separatedBy: "/").first {
                        let cleanProf = slashPiece.trimmingCharacters(in: .whitespacesAndNewlines)
                            .replacingOccurrences(of: " ", with: " / ")
                        if !cleanProf.isEmpty { out.profession = cleanProf }
                    }
                }
                if let pairs = extra["info"] as? [[Any]] {
                    for pair in pairs where pair.count >= 2 {
                        let k = stringVal(pair[0])
                        let v = cleanBaikeHtmlText(stringVal(pair[1]))
                        guard !v.isEmpty else { continue }
                        ingestMetadataKeyValue(key: k, value: v, into: &out)
                    }
                }
            }

            // Official primary HD cover / avatar (`/view/personage/raw/public/` or `/view/celebrity/l/public/`)
            var avatarRaw = ""
            if let coverMap = info["cover"] as? [String: Any],
               let largeMap = coverMap["large"] as? [String: Any]
            {
                avatarRaw = stringVal(largeMap["url"])
            }
            if avatarRaw.isEmpty, let coverImg = info["cover_img"] as? [String: Any] {
                avatarRaw = stringVal(coverImg["url"])
            }
            if avatarRaw.isEmpty, let avatarMap = info["avatar"] as? [String: Any] {
                avatarRaw = firstNonEmpty(stringVal(avatarMap["large"]), stringVal(avatarMap["normal"]))
            }
            if avatarRaw.isEmpty {
                avatarRaw = stringVal(info["cover_url"])
            }
            let normalizedSmallAvatar = CastAvatarService.normalizePortraitUrl(avatarRaw)
            if out.avatarUrl.isEmpty && !normalizedSmallAvatar.isEmpty {
                out.avatarUrl = normalizedSmallAvatar
            }
            let hdAvatar = upgradeToHdPhotoUrl(avatarRaw, forHero: true)
            if !hdAvatar.isEmpty && !out.heroPhotos.contains(where: { $0.url == hdAvatar }) {
                out.heroPhotos.append(
                    ActorHeroPhoto(
                        url: hdAvatar,
                        width: 1400,
                        height: 2000,
                        source: "douban-official",
                        qualityRankBonus: 0.20
                    )
                )
            }
        }

        if let infoData = infoData,
           let info = (try? JSONSerialization.jsonObject(with: infoData)) as? [String: Any]
        {
            ingestInfoObject(info)
        }
        if let elessarData = elessarData,
           let elessar = (try? JSONSerialization.jsonObject(with: elessarData)) as? [String: Any]
        {
            ingestInfoObject(elessar)
            // Extract Chinese roles from Elessar `work_collections` modules as well
            if let modules = elessar["modules"] as? [[String: Any]] {
                for mod in modules where stringVal(mod["type"]) == "work_collections" {
                    if let payload = mod["payload"] as? [String: Any],
                       let colls = payload["collections"] as? [[String: Any]]
                    {
                        for coll in colls {
                            for entry in (coll["works"] as? [[String: Any]]) ?? [] {
                                let subj = (entry["work"] as? [String: Any]) ?? (entry["subject"] as? [String: Any]) ?? entry
                                let title = stringVal(subj["title"])
                                guard !title.isEmpty, let roles = entry["roles"] as? [Any] else { continue }
                                let rawRole = roles.map { stringVal($0) }.filter { !$0.isEmpty }.joined(separator: " / ")
                                let cleanRole = sanitizeChineseWorkRole(rawRole)
                                if cleanRole.hasPrefix("饰 ") || cleanRole.hasPrefix("配音 ") {
                                    let norm = SeriesScraperService.normalizeWorkCoreTitle(title)
                                    if !norm.isEmpty { out.workRoleOverrides[norm] = cleanRole }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Parse multi-page high-res gallery (`celebrity/{id}/photos`), filtering out low-res / meme ratios
        // and ranking clean high-res solo studio portraits ahead of comment-heavy fan snapshots!
        let allPhotoPayloads = photosDataPages + (photosData.map { [$0] } ?? [])
        var scoredDoubanPhotos: [(photo: ActorHeroPhoto, quality: Double)] = []
        var seenPhotoUrls = Set(out.heroPhotos.map(\.url))

        for pData in allPhotoPayloads {
            guard let pObj = (try? JSONSerialization.jsonObject(with: pData)) as? [String: Any] else { continue }
            let list = (pObj["photos"] as? [[String: Any]]) ?? (pObj["items"] as? [[String: Any]]) ?? []
            for p in list {
                var rawUrl = ""
                var w = 0
                var h = 0
                if let imgMap = p["image"] as? [String: Any] {
                    if let rawImg = imgMap["raw"] as? [String: Any], !stringVal(rawImg["url"]).isEmpty {
                        rawUrl = stringVal(rawImg["url"])
                        w = intVal(rawImg["width"])
                        h = intVal(rawImg["height"])
                    } else if let large = imgMap["large"] as? [String: Any] {
                        rawUrl = stringVal(large["url"])
                        w = intVal(large["width"])
                        h = intVal(large["height"])
                    } else if let normal = imgMap["normal"] as? [String: Any] {
                        rawUrl = stringVal(normal["url"])
                        w = intVal(normal["width"])
                        h = intVal(normal["height"])
                    }
                }
                if rawUrl.isEmpty {
                    rawUrl = firstNonEmpty(stringVal(p["large"]), stringVal(p["image"]))
                }
                // Filter out low-resolution (< 720px) and extreme banner/comic strip aspect ratios
                if w > 0 && h > 0 {
                    let maxEdge = max(w, h)
                    let ratio = Double(w) / Double(h)
                    if maxEdge < 720 || ratio < 0.48 || ratio > 2.40 {
                        continue
                    }
                }
                let hdUrl = upgradeToHdPhotoUrl(rawUrl, forHero: true)
                guard !hdUrl.isEmpty, seenPhotoUrls.insert(hdUrl).inserted else { continue }

                let collections = doubleVal(p["collections_count"])
                let likers = doubleVal(p["likers_count"])
                let comments = doubleVal(p["comments_count"])
                let isEditorialPortraitAspect = (w > 0 && h > 0)
                    ? ((0.60...0.80).contains(Double(w) / Double(h)))
                    : false
                // Studio shoots get bookmarked (`collections_count` + `likers_count`) whereas gossip selfies get `comments`
                let curationRatio = (collections * 2.5 + likers) / max(1.0, comments + 10.0)
                let bonus = min(0.09, curationRatio * 0.015) + (isEditorialPortraitAspect ? 0.04 : 0.0)
                let quality = Double(max(w, h)) + curationRatio * 140.0 + (isEditorialPortraitAspect ? 240.0 : 0.0)

                scoredDoubanPhotos.append((
                    ActorHeroPhoto(
                        url: hdUrl,
                        width: w,
                        height: h,
                        source: (w > h && h > 0) ? "douban-still" : "douban-photo",
                        qualityRankBonus: bonus
                    ),
                    quality
                ))
            }
        }
        scoredDoubanPhotos.sort { $0.quality > $1.quality }
        out.heroPhotos.append(contentsOf: scoredDoubanPhotos.prefix(36).map(\.photo))

        // Parse multi-page filmography works (`celebrity/{id}/works`) — supporting `entry["work"]`!
        let allWorkPayloads = worksDataPages + (worksData.map { [$0] } ?? [])
        var seenIds = Set<String>()
        var globalRank = 0

        for wData in allWorkPayloads {
            guard let wObj = (try? JSONSerialization.jsonObject(with: wData)) as? [String: Any] else { continue }
            let rawWorks = (wObj["works"] as? [[String: Any]]) ?? (wObj["items"] as? [[String: Any]]) ?? []
            for entry in rawWorks {
                defer { globalRank += 1 }
                let subj = (entry["work"] as? [String: Any])
                    ?? (entry["subject"] as? [String: Any])
                    ?? (entry["target"] as? [String: Any])
                    ?? entry
                let sid = stringVal(subj["id"])
                let title = stringVal(subj["title"])
                guard !title.isEmpty else { continue }
                let dedupId = sid.isEmpty ? title : sid
                guard seenIds.insert(dedupId).inserted else { continue }

                var poster = ""
                if let pic = subj["pic"] as? [String: Any] {
                    poster = firstNonEmpty(stringVal(pic["large"]), stringVal(pic["normal"]))
                }
                if poster.isEmpty, let coverMap = subj["cover"] as? [String: Any],
                   let largeCover = coverMap["large"] as? [String: Any]
                {
                    poster = stringVal(largeCover["url"])
                }
                if poster.isEmpty {
                    poster = firstNonEmpty(
                        stringVal(subj["cover_url"]),
                        stringVal((subj["images"] as? [String: Any])?["large"])
                    )
                }
                poster = CastAvatarService.normalizePortraitUrl(poster)

                var year = stringVal(subj["year"])
                var releaseDate = stringVal(subj["release_date"])
                if releaseDate.isEmpty, let pubdates = subj["pubdates"] as? [Any], let firstPub = pubdates.first {
                    let pubStr = stringVal(firstPub)
                    if let parenIdx = pubStr.firstIndex(of: "(") {
                        releaseDate = String(pubStr[..<parenIdx])
                    } else {
                        releaseDate = pubStr
                    }
                }
                if releaseDate.isEmpty, let pubdates = subj["pubdate"] as? [Any], let firstPub = pubdates.first {
                    let pubStr = stringVal(firstPub)
                    if let parenIdx = pubStr.firstIndex(of: "(") {
                        releaseDate = String(pubStr[..<parenIdx])
                    } else {
                        releaseDate = pubStr
                    }
                }
                if year.isEmpty && releaseDate.count >= 4 {
                    year = String(releaseDate.prefix(4))
                }
                if year.isEmpty {
                    let subText = stringVal(subj["card_subtitle"])
                    if subText.count >= 4, let y = Int(subText.prefix(4)), y >= 1900 && y <= 2100 {
                        year = "\(y)"
                    }
                }
                if releaseDate.isEmpty { releaseDate = year }

                var ratingVal: Double = 0
                var ratingCount: Double = 0
                if let ratingMap = subj["rating"] as? [String: Any] {
                    ratingVal = doubleVal(ratingMap["value"])
                    ratingCount = doubleVal(ratingMap["count"])
                }

                var rawRoleLabel = ""
                if let roles = entry["roles"] as? [Any] {
                    rawRoleLabel = roles.map { stringVal($0) }.filter { !$0.isEmpty }.joined(separator: " / ")
                } else if let roles = subj["roles"] as? [Any] {
                    rawRoleLabel = roles.map { stringVal($0) }.filter { !$0.isEmpty }.joined(separator: " / ")
                }
                let sanitizedRole = sanitizeChineseWorkRole(rawRoleLabel)
                let subtype = stringVal(subj["subtype"]).lowercased()
                let mediaType = (subtype == "tv" || stringVal(subj["type"]).lowercased() == "tv") ? "tv" : "movie"
                let popularityScore = max(1.0, Double(max(0, 100 - globalRank))) + log10(max(1.0, ratingCount + 1.0)) * 22.0

                out.works.append(
                    ActorFilmographyItem(
                        id: "douban-\(dedupId)",
                        title: title,
                        subtitleRole: sanitizedRole,
                        posterUrl: poster,
                        year: year,
                        releaseDate: releaseDate,
                        popularity: popularityScore,
                        rating: ratingVal,
                        mediaType: mediaType
                    )
                )
            }
        }

        for (k, v) in extractWorkRoleMapFromChineseText(out.biography) where out.workRoleOverrides[k] == nil {
            out.workRoleOverrides[k] = v
        }
        return out
    }

    private nonisolated static func lookupDoubanCelebrityId(
        actorName: String,
        session: URLSession
    ) async -> String? {
        let enc = encodeQuery(actorName)
        if let suggestUrl = URL(string: "https://movie.douban.com/j/subject_suggest?q=\(enc)"),
           let data = await getDoubanJson(url: suggestUrl, referer: "https://movie.douban.com/", session: session),
           let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]]
        {
            // First pass: exact name match
            for item in list {
                let type = stringVal(item["type"]).lowercased()
                let title = stringVal(item["title"])
                let cid = stringVal(item["id"])
                if type == "celebrity", !cid.isEmpty, title == actorName {
                    return cid
                }
            }
            // Second pass: prefix/alias match (only when lengths are compatible so 2-char names don't match 3-char strangers)
            for item in list {
                let type = stringVal(item["type"]).lowercased()
                let title = stringVal(item["title"])
                let cid = stringVal(item["id"])
                if type == "celebrity", !cid.isEmpty,
                   (title.hasPrefix("\(actorName)·") || title.hasPrefix("\(actorName) "))
                {
                    return cid
                }
            }
        }

        if let wxUrl = URL(string: "https://m.douban.com/rexxar/api/v2/search/weixin?q=\(enc)&count=8"),
           let data = await getDoubanJson(url: wxUrl, referer: "https://m.douban.com/", session: session),
           let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        {
            let items = (obj["items"] as? [[String: Any]]) ?? []
            for entry in items {
                let tType = stringVal(entry["target_type"]).lowercased()
                let target = (entry["target"] as? [String: Any]) ?? entry
                let name = firstNonEmpty(stringVal(target["name"]), stringVal(target["title"]))
                let cid = stringVal(target["id"])
                if (tType == "celebrity" || stringVal(entry["layout"]).lowercased().contains("celebrity")),
                   !cid.isEmpty,
                   name == actorName
                {
                    return cid
                }
            }
        }
        return nil
    }

    private nonisolated static func fetchBaiduBaikeActorBundle(
        actorName: String,
        session: URLSession
    ) async -> PartialActorBundle? {
        let enc = encodeQuery(actorName)
        guard let url = URL(string: "https://baike.baidu.com/api/openapi/BaikeLemmaCardApi?scope=103&format=json&appid=379020&bk_key=\(enc)"),
              let data = await getDoubanJson(url: url, referer: "https://baike.baidu.com/", session: session),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return nil }

        let title = stringVal(obj["title"])
        if !title.isEmpty && title != actorName {
            return nil
        }

        var out = PartialActorBundle()
        let rawAbstract = cleanBaikeHtmlText(stringVal(obj["abstract"]))
        if !rawAbstract.isEmpty {
            out.biography = rawAbstract
            out.workRoleOverrides = extractWorkRoleMapFromChineseText(rawAbstract)
        }

        let rawImgUrl = stringVal(obj["image"])
        let smallAvatar = CastAvatarService.normalizePortraitUrl(rawImgUrl)
        if !smallAvatar.isEmpty {
            out.avatarUrl = smallAvatar
        }
        let img = upgradeToHdPhotoUrl(rawImgUrl, forHero: true)
        if !img.isEmpty {
            let w = max(900, intVal(obj["imageWidth"]))
            let h = max(1200, intVal(obj["imageHeight"]))
            out.heroPhotos.append(
                ActorHeroPhoto(
                    url: img,
                    width: w,
                    height: h,
                    source: "baike-official",
                    qualityRankBonus: 0.22
                )
            )
        }

        if let cards = obj["card"] as? [[String: Any]] {
            for c in cards {
                let k = cleanBaikeHtmlText(stringVal(c["name"]))
                let rawVals = (c["value"] as? [Any]) ?? []
                let val = rawVals
                    .map { cleanBaikeHtmlText(stringVal($0)) }
                    .filter { !$0.isEmpty }
                    .joined(separator: " / ")
                guard !val.isEmpty else { continue }
                ingestMetadataKeyValue(key: k, value: val, into: &out)
            }
        }

        // Reject non-actor homonym lemmas (e.g. historical dynasty official or non-human concept)
        let descCheck = "\(stringVal(obj["desc"])) \(out.profession) \(out.biography)"
        let actorCues = ["演员", "歌手", "导演", "编剧", "主持", "艺人", "影视", "出演", "饰演", "主演", "电影", "电视剧", "戏剧"]
        if !actorCues.contains(where: { descCheck.contains($0) }) {
            return nil
        }

        return out
    }

    /// Parses 360 Baike (`baike.so.com`) actor infobox attributes (`身高`, `体重`, `三围`, `血型`, `星座`,
    /// `MBTI`, `毕业院校`) and Chinese role references — especially valuable for Korean/Japanese/HK/TW
    /// actors whose 2-character Chinese names disambiguate cleanly on 360 Baike (e.g. `柳真(韩国女歌手、演员)`).
    private nonisolated static func fetchSoBaikeActorBundle(
        actorName: String,
        session: URLSession
    ) async -> PartialActorBundle? {
        let enc = encodeQuery(actorName)
        guard let url = URL(string: "https://baike.so.com/doc/search?word=\(enc)") else { return nil }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        req.httpMethod = "GET"
        req.setValue(desktopUa, forHTTPHeaderField: "User-Agent")
        req.setValue("https://baike.so.com/", forHTTPHeaderField: "Referer")
        guard let (data, resp) = try? await session.marcoData(for: req),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              data.count <= 900_000,
              let html = String(data: data, encoding: .utf8)
        else { return nil }

        // Verify page `<title>` belongs to the requested actor
        if let titleRange = html.range(of: #"<title>([^<]+)</title>"#, options: .regularExpression) {
            let pageTitle = cleanBaikeHtmlText(String(html[titleRange]))
            guard pageTitle.hasPrefix(actorName) else { return nil }
            let actorCues = ["演员", "歌手", "导演", "编剧", "艺人", "主持", "模特", "配音"]
            if pageTitle.contains("(") && !actorCues.contains(where: { pageTitle.contains($0) }) {
                if !html.contains("影视作品") && !html.contains("代表作品") && !html.contains("参演电视") {
                    return nil
                }
            }
        } else {
            return nil
        }

        var out = PartialActorBundle()
        if let pairRegex = try? NSRegularExpression(
            pattern: #"class="[^"]*cardlist-name[^"]*"[^>]*>([\s\S]{1,40}?)</p>\s*<p[^>]*class="[^"]*cardlist-value[^"]*"[^>]*>([\s\S]{1,260}?)</p>"#,
            options: []
        ) {
            let ns = html as NSString
            let matches = pairRegex.matches(in: html, range: NSRange(location: 0, length: ns.length))
            for m in matches.prefix(28) where m.numberOfRanges >= 3 {
                let k = cleanBaikeHtmlText(ns.substring(with: m.range(at: 1)))
                let v = cleanBaikeHtmlText(ns.substring(with: m.range(at: 2)))
                guard !k.isEmpty, !v.isEmpty else { continue }
                ingestMetadataKeyValue(key: k, value: v, into: &out)
            }
        }

        out.workRoleOverrides = extractWorkRoleMapFromChineseText(cleanBaikeHtmlText(String(html.prefix(65_000))))
        return out
    }

    internal nonisolated static func ingestMetadataKeyValue(
        key rawKey: String,
        value rawVal: String,
        into out: inout PartialActorBundle
    ) {
        let k = rawKey
            .replacingOccurrences(of: "　", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "：", with: "")
            .replacingOccurrences(of: ":", with: "")
        let v = rawVal.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty, !v.isEmpty else { return }

        let kUpper = k.uppercased()
        if (k.contains("外文") || k.contains("英文")) && out.foreignName.isEmpty {
            out.foreignName = v
        } else if k.contains("国籍") && out.nationality.isEmpty {
            out.nationality = v
        } else if k.contains("职业") && out.profession.isEmpty {
            out.profession = v
        } else if (k.contains("出生日期") || k == "出生" || k == "生日") && out.birthday.isEmpty {
            out.birthday = v
        } else if (k.contains("出生地") || k.contains("籍贯")) && out.birthplace.isEmpty {
            out.birthplace = v
        } else if k.contains("星座") && out.constellation.isEmpty {
            out.constellation = v
        } else if k.contains("身高") && out.height.isEmpty {
            out.height = normalizeMetricUnit(v, defaultUnit: "cm")
        } else if k.contains("体重") && out.weight.isEmpty {
            out.weight = normalizeMetricUnit(v, defaultUnit: "kg")
        } else if (k.contains("三围") || k.contains("胸围")) && out.measurements.isEmpty {
            out.measurements = v
        } else if k.contains("血型") && out.bloodType.isEmpty {
            out.bloodType = v.hasSuffix("型") ? v : (v.count <= 3 ? "\(v.uppercased())型" : v)
        } else if (kUpper.contains("MBTI") || kUpper.contains("IMBT") || k.contains("人格类型") || k.contains("性格类型")) && out.mbti.isEmpty {
            out.mbti = extractValidMbtiCode(from: v) ?? v.uppercased()
        } else if (k.contains("毕业院校") || k.contains("毕业学校") || k == "院校" || k == "母校") && out.almaMater.isEmpty {
            out.almaMater = v
        } else if kUpper.contains("IMDB") && out.imdbId.isEmpty {
            out.imdbId = v
        }
    }

    // MARK: - 7. Bundle Merging & Local Catalog Cross-Linking

    private nonisolated static func mergeActorBundles(
        member: CastMember,
        tmdb: PartialActorBundle?,
        douban: PartialActorBundle?,
        baike: PartialActorBundle?,
        soBaike: PartialActorBundle? = nil,
        localCatalogVideos: [CmsVideo],
        localMatchedWorks: [ActorFilmographyItem]
    ) -> ActorProfileDetail {
        let cleanActorName = member.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawForeignName = firstNonEmpty(douban?.foreignName, soBaike?.foreignName, baike?.foreignName, tmdb?.foreignName)
        let nationality = firstNonEmpty(baike?.nationality, soBaike?.nationality, douban?.nationality)
        let profession = firstNonEmpty(
            baike?.profession,
            douban?.profession,
            soBaike?.profession,
            tmdb?.profession,
            member.role.isEmpty ? "演员" : sanitizeChineseWorkRole(member.role)
        )
        let birthday = firstNonEmpty(douban?.birthday, baike?.birthday, soBaike?.birthday, tmdb?.birthday)
        let birthplace = firstNonEmpty(douban?.birthplace, baike?.birthplace, soBaike?.birthplace, tmdb?.birthplace)
        let constellation = firstNonEmpty(
            baike?.constellation,
            soBaike?.constellation,
            douban?.constellation,
            inferConstellation(fromBirthday: birthday)
        )
        let height = firstNonEmpty(baike?.height, soBaike?.height, douban?.height)
        let weight = firstNonEmpty(baike?.weight, soBaike?.weight, douban?.weight)
        let measurements = firstNonEmpty(baike?.measurements, soBaike?.measurements, douban?.measurements)
        let bloodType = firstNonEmpty(baike?.bloodType, soBaike?.bloodType, douban?.bloodType)

        // Choose the most complete untruncated Chinese biography first
        let biography: String = {
            let candidates = [
                douban?.biography ?? "",
                tmdb?.biography ?? "",
                baike?.biography ?? "",
                soBaike?.biography ?? "",
            ]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

            let chineseBios = candidates.filter { containsCjk($0) && $0.count >= 24 }
            if !chineseBios.isEmpty {
                // Prefer full untruncated biography (not ending with `...` truncation) with richest detail
                let nonTruncated = chineseBios.filter { !$0.hasSuffix("...") && !$0.hasSuffix("…") }
                if let bestFull = nonTruncated.max(by: { $0.count < $1.count }), bestFull.count >= 60 {
                    return bestFull
                }
                return chineseBios.max(by: { $0.count < $1.count }) ?? chineseBios[0]
            }
            return candidates.first ?? ""
        }()

        let almaMater = firstNonEmpty(
            baike?.almaMater,
            soBaike?.almaMater,
            douban?.almaMater,
            extractAlmaMater(fromBiography: biography)
        )
        let mbti = firstNonEmpty(
            baike?.mbti,
            soBaike?.mbti,
            douban?.mbti,
            extractValidMbtiCode(from: biography)
        )

        let formattedSubtitleName = formatActorSubtitleName(
            actorName: cleanActorName,
            rawForeignName: rawForeignName,
            nationality: nationality,
            birthplace: birthplace,
            biography: biography
        )

        // Merge official studio portraits FIRST (`tmdb-profile`, `baike-official`, `douban-official`),
        // followed by curated high-res gallery portraits & widescreen character stills!
        var mergedPhotos: [ActorHeroPhoto] = []
        var seenPhotoUrls = Set<String>()
        func appendPhoto(_ p: ActorHeroPhoto) {
            let clean = p.url.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, seenPhotoUrls.insert(clean).inserted else { return }
            mergedPhotos.append(p)
        }

        for p in (tmdb?.heroPhotos ?? []) where p.isOfficialStudio { appendPhoto(p) }
        for p in (baike?.heroPhotos ?? []) where p.isOfficialStudio { appendPhoto(p) }
        for p in (douban?.heroPhotos ?? []) where p.isOfficialStudio { appendPhoto(p) }
        for p in (tmdb?.heroPhotos ?? []) where !p.isOfficialStudio { appendPhoto(p) }
        for p in (douban?.heroPhotos ?? []) where !p.isOfficialStudio { appendPhoto(p) }
        for p in (baike?.heroPhotos ?? []) where !p.isOfficialStudio { appendPhoto(p) }

        let upgradedSeed = upgradeToHdPhotoUrl(member.avatarUrl, forHero: true)
        if !upgradedSeed.isEmpty {
            appendPhoto(ActorHeroPhoto(url: upgradedSeed, width: 720, height: 1020, source: "seed-avatar"))
        }

        let resolvedAvatarUrl = firstNonEmpty(
            CastAvatarService.normalizePortraitUrl(member.avatarUrl),
            douban?.avatarUrl,
            tmdb?.avatarUrl,
            baike?.avatarUrl,
            mergedPhotos.first(where: { !$0.isLandscape })?.url,
            mergedPhotos.first?.url
        )

        // Combine Chinese character role overrides extracted from Elessar & Baike biographies
        var roleOverrides: [String: String] = [:]
        for src in [soBaike?.workRoleOverrides, baike?.workRoleOverrides, douban?.workRoleOverrides] {
            guard let src else { continue }
            for (k, v) in src { roleOverrides[k] = v }
        }
        for (k, v) in extractWorkRoleMapFromChineseText(biography) where roleOverrides[k] == nil {
            roleOverrides[k] = v
        }

        var localByNormTitle: [String: CmsVideo] = [:]
        for v in localCatalogVideos {
            let norm = SeriesScraperService.normalizeWorkCoreTitle(v.title)
            if !norm.isEmpty && localByNormTitle[norm] == nil {
                localByNormTitle[norm] = v
            }
        }

        // Merge works across Douban + TMDB + Local Catalog, strictly preferring specific Chinese `饰 xxx` roles!
        var mergedWorks: [ActorFilmographyItem] = []
        var indexByNormTitle: [String: Int] = [:]

        func isGenericRole(_ role: String) -> Bool {
            role.isEmpty || role == "主演" || role == "演员" || role == "参演作品"
        }

        func upsertWork(_ item: ActorFilmographyItem) {
            let norm = SeriesScraperService.normalizeWorkCoreTitle(item.title)
            let key = norm.isEmpty ? item.title.lowercased() : norm
            let matchedLocal = item.matchedLocalVideo ?? localByNormTitle[norm]
            var incomingRole = sanitizeChineseWorkRole(item.subtitleRole)
            if isGenericRole(incomingRole), let overrideRole = roleOverrides[norm] {
                incomingRole = overrideRole
            }

            if let idx = indexByNormTitle[key] {
                let prev = mergedWorks[idx]
                let mergedPoster = !prev.posterUrl.isEmpty ? prev.posterUrl : (!item.posterUrl.isEmpty ? item.posterUrl : (matchedLocal?.poster ?? ""))
                let mergedYear = !prev.year.isEmpty ? prev.year : (!item.year.isEmpty ? item.year : (matchedLocal?.year ?? ""))
                let mergedDate = prev.releaseDate.count >= item.releaseDate.count ? prev.releaseDate : item.releaseDate
                let mergedPop = max(prev.popularity, item.popularity)
                let mergedRating = max(prev.rating, item.rating)
                let mergedRole = isGenericRole(prev.subtitleRole) && !isGenericRole(incomingRole)
                    ? incomingRole
                    : prev.subtitleRole
                mergedWorks[idx] = ActorFilmographyItem(
                    id: prev.id,
                    title: prev.title,
                    subtitleRole: mergedRole,
                    posterUrl: mergedPoster,
                    year: mergedYear,
                    releaseDate: mergedDate,
                    popularity: mergedPop,
                    rating: mergedRating,
                    mediaType: prev.mediaType,
                    matchedLocalVideo: prev.matchedLocalVideo ?? matchedLocal
                )
            } else {
                indexByNormTitle[key] = mergedWorks.count
                mergedWorks.append(
                    ActorFilmographyItem(
                        id: item.id,
                        title: item.title,
                        subtitleRole: incomingRole,
                        posterUrl: !item.posterUrl.isEmpty ? item.posterUrl : (matchedLocal?.poster ?? ""),
                        year: !item.year.isEmpty ? item.year : (matchedLocal?.year ?? ""),
                        releaseDate: item.releaseDate,
                        popularity: item.popularity,
                        rating: item.rating,
                        mediaType: item.mediaType,
                        matchedLocalVideo: matchedLocal
                    )
                )
            }
        }

        for w in douban?.works ?? [] { upsertWork(w) }
        for w in tmdb?.works ?? [] { upsertWork(w) }
        for w in localMatchedWorks { upsertWork(w) }

        return ActorProfileDetail(
            actorName: cleanActorName,
            foreignName: formattedSubtitleName,
            profession: profession,
            birthday: birthday,
            birthplace: birthplace,
            constellation: constellation,
            height: height,
            weight: weight,
            measurements: measurements,
            bloodType: bloodType,
            mbti: mbti,
            almaMater: almaMater,
            biography: biography,
            avatarUrl: resolvedAvatarUrl,
            heroPhotos: mergedPhotos,
            works: mergedWorks
        )
    }

    private nonisolated static func relinkLocalCatalog(
        into detail: ActorProfileDetail,
        localCatalogVideos: [CmsVideo]
    ) -> ActorProfileDetail {
        guard !localCatalogVideos.isEmpty else { return detail }
        var localByNormTitle: [String: CmsVideo] = [:]
        for v in localCatalogVideos {
            let norm = SeriesScraperService.normalizeWorkCoreTitle(v.title)
            if !norm.isEmpty && localByNormTitle[norm] == nil {
                localByNormTitle[norm] = v
            }
        }
        let relinked = detail.works.map { item -> ActorFilmographyItem in
            if item.matchedLocalVideo != nil { return item }
            let norm = SeriesScraperService.normalizeWorkCoreTitle(item.title)
            guard let local = localByNormTitle[norm] else { return item }
            return ActorFilmographyItem(
                id: item.id,
                title: item.title,
                subtitleRole: item.subtitleRole,
                posterUrl: item.posterUrl.isEmpty ? local.poster : item.posterUrl,
                year: item.year.isEmpty ? local.year : item.year,
                releaseDate: item.releaseDate,
                popularity: item.popularity,
                rating: item.rating,
                mediaType: item.mediaType,
                matchedLocalVideo: local
            )
        }
        return ActorProfileDetail(
            actorName: detail.actorName,
            foreignName: detail.foreignName,
            profession: detail.profession,
            birthday: detail.birthday,
            birthplace: detail.birthplace,
            constellation: detail.constellation,
            height: detail.height,
            weight: detail.weight,
            measurements: detail.measurements,
            bloodType: detail.bloodType,
            mbti: detail.mbti,
            almaMater: detail.almaMater,
            biography: detail.biography,
            avatarUrl: detail.avatarUrl,
            heroPhotos: detail.heroPhotos,
            works: relinked
        )
    }

    public nonisolated static func extractLocalCatalogWorks(
        forActorName actorName: String,
        from videos: [CmsVideo]
    ) -> [ActorFilmographyItem] {
        let target = actorName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty, !videos.isEmpty else { return [] }
        var out: [ActorFilmographyItem] = []
        var seen = Set<String>()
        for (idx, v) in videos.enumerated() {
            let inActor = v.actor.contains(target)
            let inDirector = v.director.contains(target)
            guard inActor || inDirector else { continue }
            let norm = SeriesScraperService.normalizeWorkCoreTitle(v.title)
            let key = norm.isEmpty ? v.id : norm
            guard seen.insert(key).inserted else { continue }
            let parsedRating = Double(v.remarks.filter { $0.isNumber || $0 == "." }) ?? 0
            out.append(
                ActorFilmographyItem(
                    id: "local-\(v.id)",
                    title: v.title,
                    subtitleRole: inDirector ? "导演" : "主演",
                    posterUrl: v.poster,
                    year: v.year,
                    releaseDate: v.year,
                    popularity: Double(max(1, 50 - idx)),
                    rating: (parsedRating > 0 && parsedRating <= 10.0) ? parsedRating : 0,
                    mediaType: "movie",
                    matchedLocalVideo: v
                )
            )
        }
        return out
    }

    // MARK: - 8. Pure String, HTML, Pinyin & Attribute Extraction Helpers

    internal nonisolated static func cleanBaikeHtmlText(_ raw: String) -> String {
        guard !raw.isEmpty else { return "" }
        var s = raw
        // Strip `<style>`, `<script>`, and footnote `<sup>...</sup>` / `<a name="ref_...">` BEFORE stripping tags!
        s = s.replacingOccurrences(of: #"<style[\s\S]*?</style>"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"<script[\s\S]*?</script>"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"<sup[^>]*>[\s\S]*?</sup>"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"<a\s+name="ref_[^"]*"[^>]*>[\s\S]*?</a>"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\[\d+(?:[-,，]\d+)*\]"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"</p>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
        let lines = s
            .components(separatedBy: .newlines)
            .map { $0.replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.joined(separator: "\n")
    }

    internal nonisolated static func extractWorkRoleMapFromChineseText(_ text: String) -> [String: String] {
        guard !text.isEmpty,
              let regex = try? NSRegularExpression(
                  pattern: #"《([^》]{1,26})》[^《》。；\n]{0,16}?(?:饰演|扮演|出演|中饰)\s*([\u4e00-\u9fff·]{1,10}?)(?:一角|[，。；、\s]|$)"#,
                  options: []
              )
        else { return [:] }

        var out: [String: String] = [:]
        let ns = text as NSString
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) where m.numberOfRanges >= 3 {
            let workTitle = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            var roleName = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
            if roleName.hasSuffix("一角") && roleName.count > 2 {
                roleName = String(roleName.dropLast(2))
            }
            // Reject generic nouns like `"男主角"` / `"女主角"` / `"主角"`
            if ["男主角", "女主角", "主角", "男一号", "女一号", "重要角色", "主要角色"].contains(roleName) {
                continue
            }
            let norm = SeriesScraperService.normalizeWorkCoreTitle(workTitle)
            if !norm.isEmpty && !roleName.isEmpty {
                out[norm] = "饰 \(roleName)"
            }
        }
        return out
    }

    private nonisolated static func extractAlmaMater(fromBiography bio: String) -> String {
        guard !bio.isEmpty,
              let regex = try? NSRegularExpression(
                  pattern: #"毕业于([^，。；\n（(]{2,22}?(?:大学|学院|艺术学校|戏剧系|表演系|电影系|音乐系))"#,
                  options: []
              )
        else { return "" }
        let ns = bio as NSString
        guard let m = regex.firstMatch(in: bio, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges >= 2
        else { return "" }
        return ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    internal nonisolated static func extractValidMbtiCode(from text: String) -> String? {
        guard !text.isEmpty,
              let regex = try? NSRegularExpression(
                  pattern: #"\b([EIei][NSns][FTft][JPjp](?:-[ATat])?)\b"#,
                  options: []
              )
        else { return nil }
        let ns = text as NSString
        guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges >= 2
        else { return nil }
        return ns.substring(with: m.range(at: 1)).uppercased()
    }

    private nonisolated static func normalizeMetricUnit(_ raw: String, defaultUnit: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let lower = trimmed.lowercased()
        if lower.contains("cm") || lower.contains("kg") || trimmed.contains("厘米") || trimmed.contains("公斤") || trimmed.contains("米") {
            return trimmed
        }
        if Double(trimmed) != nil {
            return "\(trimmed) \(defaultUnit)"
        }
        return trimmed
    }

    private nonisolated static func isPureChinesePersonalName(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return trimmed.unicodeScalars.allSatisfy {
            ($0.value >= 0x4E00 && $0.value <= 0x9FFF) || ($0.value >= 0x3400 && $0.value <= 0x4DBF)
        }
    }

    private nonisolated static func transliterateSingleCharacter(_ ch: Character) -> String {
        let s = String(ch)
        guard var latin = s.applyingTransform(.toLatin, reverse: false) else { return "" }
        for (umlaut, rep) in [("ǖ", "v"), ("ǘ", "v"), ("ǚ", "v"), ("ǜ", "v"), ("ü", "v")] {
            latin = latin.replacingOccurrences(of: umlaut, with: rep)
        }
        let stripped = latin.applyingTransform(.stripCombiningMarks, reverse: false) ?? latin
        let lettersOnly = stripped.unicodeScalars.filter {
            ($0.value >= 65 && $0.value <= 90) || ($0.value >= 97 && $0.value <= 122)
        }
        return String(String.UnicodeScalarView(lettersOnly)).lowercased()
    }

    private nonisolated static func capitalizeAsciiWord(_ word: String) -> String {
        guard let first = word.first else { return "" }
        return String(first).uppercased() + word.dropFirst().lowercased()
    }

    private nonisolated static func firstPrimaryAliasSegment(_ raw: String) -> String {
        let firstSeg = raw.components(separatedBy: CharacterSet(charactersIn: "/、;；|")).first ?? raw
        return firstSeg
            .replacingOccurrences(of: #"[\(（][^\)）]*[\)）]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let asciiLettersSet = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")

    private nonisolated static func extractPureAsciiWords(from raw: String) -> [String] {
        raw.components(separatedBy: asciiLettersSet.inverted).filter { !$0.isEmpty }
    }

    private nonisolated static func isPlausiblePinyinWord(_ word: String, expectedCharacterCount: Int) -> Bool {
        let w = word.lowercased()
        guard !w.isEmpty, w.count >= expectedCharacterCount, w.count <= expectedCharacterCount * 6 else {
            return false
        }
        guard let last = w.last else { return false }
        let validEndings: Set<Character> = ["a", "e", "i", "o", "u", "v", "n", "g", "r"]
        return validEndings.contains(last)
    }

    private nonisolated static func cleanNonMainlandAliasList(_ raw: String, actorName: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let parts = trimmed
            .components(separatedBy: CharacterSet(charactersIn: "/、;；|"))
            .map {
                $0.replacingOccurrences(of: #"\s*[\(（][^\)）]*[\)）]"#, with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty && $0 != actorName }

        var chosen: [String] = []
        var seen = Set<String>()
        for p in parts {
            let key = p.lowercased()
            if seen.insert(key).inserted {
                chosen.append(p)
            }
            if chosen.count >= 2 { break }
        }
        return chosen.joined(separator: " · ")
    }

    private nonisolated static func stripNonChineseParentheticals(_ raw: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"[\(（]([^\)）]*)[\)）]"#, options: []) else {
            return raw
        }
        let ns = raw as NSString
        var result = raw
        let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length)).reversed()
        for m in matches where m.numberOfRanges >= 2 {
            let inner = ns.substring(with: m.range(at: 1))
            if !containsCjk(inner) || containsHangulOrKana(inner) {
                if let swiftRange = Range(m.range, in: result) {
                    result.replaceSubrange(swiftRange, with: "")
                }
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private nonisolated static func containsHangulOrKana(_ text: String) -> Bool {
        text.unicodeScalars.contains { s in
            (s.value >= 0xAC00 && s.value <= 0xD7AF)
                || (s.value >= 0x1100 && s.value <= 0x11FF)
                || (s.value >= 0x3130 && s.value <= 0x318F)
                || (s.value >= 0x3040 && s.value <= 0x30FF)
        }
    }

    private nonisolated static func containsForeignNonCjkAlphabet(_ text: String) -> Bool {
        text.unicodeScalars.contains { s in
            (s.value >= 0x0400 && s.value <= 0x04FF) // Cyrillic
                || (s.value >= 0x0E00 && s.value <= 0x0E7F) // Thai
                || (s.value >= 0x0600 && s.value <= 0x06FF) // Arabic
                || (s.value >= 0x0370 && s.value <= 0x03FF) // Greek
        }
    }

    private nonisolated static func getDoubanJson(
        url: URL,
        referer: String,
        session: URLSession
    ) async -> Data? {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 6)
        req.httpMethod = "GET"
        req.setValue(mobileUa, forHTTPHeaderField: "User-Agent")
        req.setValue(referer, forHTTPHeaderField: "Referer")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let host = url.host?.lowercased(), host.hasSuffix("douban.com") {
            req.setValue("bid=\(randomBid())", forHTTPHeaderField: "Cookie")
        }
        guard let (data, resp) = try? await session.marcoData(for: req),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode)
        else { return nil }
        return data
    }

    private nonisolated static func randomBid() -> String {
        let chars = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        var rng = SystemRandomNumberGenerator()
        var out = ""
        out.reserveCapacity(11)
        for _ in 0..<11 {
            out.append(chars[Int.random(in: 0..<chars.count, using: &rng)])
        }
        return out
    }

    private nonisolated static func encodeQuery(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#/")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private nonisolated static func firstNonEmpty(_ values: String?...) -> String {
        for raw in values {
            if let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                return trimmed
            }
        }
        return ""
    }

    private nonisolated static func containsCjk(_ text: String) -> Bool {
        text.unicodeScalars.contains { ($0.value >= 0x4E00 && $0.value <= 0x9FFF) || ($0.value >= 0x3400 && $0.value <= 0x4DBF) }
    }

    private nonisolated static func stringVal(_ any: Any?) -> String {
        guard let any, !(any is NSNull) else { return "" }
        if let s = any as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let n = any as? NSNumber { return n.stringValue }
        return ""
    }

    private nonisolated static func intVal(_ any: Any?) -> Int {
        guard let any, !(any is NSNull) else { return 0 }
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String, let parsed = Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) { return parsed }
        return 0
    }

    private nonisolated static func doubleVal(_ any: Any?) -> Double {
        guard let any, !(any is NSNull) else { return 0 }
        if let n = any as? NSNumber { return n.doubleValue }
        if let s = any as? String, let parsed = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) { return parsed }
        return 0
    }
}

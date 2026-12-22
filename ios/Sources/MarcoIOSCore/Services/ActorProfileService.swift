// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Actor Profile Library Service (HD Multi-Photo Adaptive Hero, Bio & Sortable Works)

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

    public init(url: String, width: Int = 0, height: Int = 0, source: String = "portrait") {
        self.url = url
        self.width = max(0, width)
        self.height = max(0, height)
        self.source = source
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
    public let biography: String
    public let heroPhotos: [ActorHeroPhoto]
    public let works: [ActorFilmographyItem]

    public init(
        actorName: String,
        foreignName: String = "",
        profession: String = "",
        birthday: String = "",
        birthplace: String = "",
        constellation: String = "",
        biography: String = "",
        heroPhotos: [ActorHeroPhoto] = [],
        works: [ActorFilmographyItem] = []
    ) {
        self.actorName = actorName
        self.foreignName = foreignName
        self.profession = profession
        self.birthday = birthday
        self.birthplace = birthplace
        self.constellation = constellation
        self.biography = biography
        self.heroPhotos = heroPhotos
        self.works = works
    }
}

/// Aggregates HD actor studio portraits, widescreen character stills, biography metadata, and sortable
/// filmography across TMDB (`images` + `tagged_images` + `combined_credits`), Douban Rexxar (`celebrity`,
/// `/photos`, `/works`), Baidu Baike OpenAPI, and local active catalogs — with a strict Privacy Space fuse.
public actor ActorProfileService {
    public static let shared = ActorProfileService()

    private static let mobileUa =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
    private static let desktopUa =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
    private static let maxProfileCache = 80
    private static let maxHeroImageBytes = 10 * 1024 * 1024

    private let session: URLSession
    private var profileCacheOrder: [String] = []
    private var profileCacheValues: [String: ActorProfileDetail] = [:]
    private var lastShownHeroByActor: [String: String] = [:]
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

    // MARK: - Pure Static HD Upgrade, Adaptive Viewport Selector & 3-Way Sort

    /// Upgrades known TMDB / Douban / Baike portrait URLs to high-definition variants while rejecting
    /// default generic silhouette placeholders.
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
                ("/view/photo/s/public/", "/view/photo/l/public/"),
                ("/view/photo/m/public/", "/view/photo/l/public/"),
                ("/view/photo/sqxs/public/", "/view/photo/l/public/"),
                ("/view/photo/thumb/public/", "/view/photo/l/public/"),
                ("/view/celebrity/small/public/", "/view/celebrity/l/public/"),
                ("/view/celebrity/s_ratio_celebrity/public/", "/view/celebrity/l/public/"),
                ("/view/celebrity/medium/public/", "/view/celebrity/l/public/"),
            ] {
                if u.contains(smallSeg) {
                    u = u.replacingOccurrences(of: smallSeg, with: hdSeg)
                    break
                }
            }
        }
        return u
    }

    /// Selects an HD hero photo tailored to the current device's hero display viewport aspect ratio
    /// (`viewportWidth / viewportHeight`), rotating away from `previousUrl` on every visit whenever
    /// multiple candidates exist.
    public nonisolated static func selectAdaptiveHeroPhoto(
        from photos: [ActorHeroPhoto],
        viewportAspectRatio: Double,
        previousUrl: String? = nil,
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

        // Filter out explicitly tiny thumbnails (< 340px max edge) when true HD candidates exist.
        let hdFiltered = deduped.filter { photo in
            if photo.width == 0 || photo.height == 0 { return true }
            return max(photo.width, photo.height) >= 360
        }
        let workingPool = hdFiltered.isEmpty ? deduped : hdFiltered

        let clampedViewport = max(0.45, min(3.2, viewportAspectRatio))
        let wantsLandscape = clampedViewport >= 1.08

        let orientationMatched = workingPool.filter { photo in
            wantsLandscape ? (photo.aspectRatio >= 1.05) : (photo.aspectRatio <= 1.08)
        }
        let candidatePool = orientationMatched.isEmpty ? workingPool : orientationMatched

        let scored: [(photo: ActorHeroPhoto, score: Double)] = candidatePool.map { photo in
            let ratioDist = abs(log(max(0.30, photo.aspectRatio) / clampedViewport))
            let aspectScore = 1.0 / (1.0 + ratioDist * 1.45)
            let maxEdge = max(photo.width, photo.height)
            let resScore: Double = maxEdge > 0 ? min(1.0, Double(maxEdge) / 1200.0) : 0.72
            return (photo, aspectScore * 0.68 + resScore * 0.32)
        }.sorted { $0.score > $1.score }

        let topScore = scored[0].score
        var topBucket = scored
            .filter { $0.score >= topScore * 0.74 }
            .prefix(8)
            .map(\.photo)
        if topBucket.count < 2 && scored.count >= 2 {
            topBucket = Array(scored.prefix(min(4, scored.count)).map(\.photo))
        }

        if let prev = previousUrl, !prev.isEmpty, topBucket.count > 1 {
            let withoutPrev = topBucket.filter { $0.url != prev }
            if !withoutPrev.isEmpty {
                topBucket = withoutPrev
            }
        } else if let prev = previousUrl, !prev.isEmpty, candidatePool.count > 1, topBucket.count == 1, topBucket[0].url == prev {
            let fallbackAlt = scored.map(\.photo).filter { $0.url != prev }
            if let firstAlt = fallbackAlt.first {
                topBucket = [firstAlt]
            }
        }

        let pickIdx: Int
        if let customSelector = randomIndexSelector {
            pickIdx = max(0, min(topBucket.count - 1, customSelector(topBucket.count)))
        } else {
            pickIdx = Int.random(in: 0..<topBucket.count)
        }
        return topBucket[pickIdx]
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

    // MARK: - Stateful Hero Rotation & HD Image Bytes Loader

    public func pickNextAdaptiveHeroPhoto(
        forActorKey actorKey: String,
        from photos: [ActorHeroPhoto],
        viewportAspectRatio: Double
    ) -> ActorHeroPhoto? {
        let prev = lastShownHeroByActor[actorKey]
        guard let picked = Self.selectAdaptiveHeroPhoto(
            from: photos,
            viewportAspectRatio: viewportAspectRatio,
            previousUrl: prev
        ) else {
            return nil
        }
        lastShownHeroByActor[actorKey] = picked.url
        return picked
    }

    public func lastShownHeroUrl(forActorKey actorKey: String) -> String? {
        lastShownHeroByActor[actorKey]
    }

    /// Downloads HD hero portrait/still bytes with automatic TMDB mirror/DoH routing and Douban `/l/` -> `/m/` fallback.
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

        var candidateUrls: [String] = [clean]
        if lower.contains("doubanio.com") && clean.contains("/l/public/") {
            candidateUrls.append(clean.replacingOccurrences(of: "/l/public/", with: "/m/public/"))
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
        } else if heroBytesCacheOrder.count >= 48, let oldest = heroBytesCacheOrder.first {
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
                    "User-Agent": Self.mobileUa,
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

    // MARK: - Main Profile Aggregation Entry Point

    /// Loads rich actor profile details, multi-aspect HD hero photos, and filmography works.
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
                profession: member.role.isEmpty ? "演职员" : member.role,
                biography: "隐私空间已锁定外部元数据网络请求，仅展示当前片库内关联作品。",
                heroPhotos: [],
                works: localMatchedWorks
            )
        }

        let trimmedKey = tmdbApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let cacheKey = "\(cleanName)|\(member.doubanCelebrityId)|\(trimmedKey.isEmpty ? "nokey" : "tmdb")"
        if let cached = profileCacheValues[cacheKey] {
            return Self.relinkLocalCatalog(into: cached, localCatalogVideos: localCatalogVideos)
        }

        let sessionRef = self.session
        async let tmdbPartialTask = Self.fetchTmdbActorBundle(
            actorName: cleanName,
            apiKey: trimmedKey,
            storage: storage,
            session: sessionRef
        )
        async let doubanPartialTask = Self.fetchDoubanActorBundle(
            actorName: cleanName,
            knownCelebrityId: member.doubanCelebrityId,
            session: sessionRef
        )
        let (tmdbPartial, doubanPartial) = await (tmdbPartialTask, doubanPartialTask)

        var baikePartial: PartialActorBundle? = nil
        let combinedBioEmpty = (tmdbPartial?.biography.isEmpty ?? true) && (doubanPartial?.biography.isEmpty ?? true)
        let combinedPhotosCount = (tmdbPartial?.heroPhotos.count ?? 0) + (doubanPartial?.heroPhotos.count ?? 0)
        if combinedBioEmpty || combinedPhotosCount < 2 {
            baikePartial = await Self.fetchBaiduBaikeActorBundle(actorName: cleanName, session: sessionRef)
        }

        let merged = Self.mergeActorBundles(
            member: member,
            tmdb: tmdbPartial,
            douban: doubanPartial,
            baike: baikePartial,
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

    // MARK: - Partial Bundle Fetchers (TMDB, Douban Rexxar, Baidu Baike)

    internal struct PartialActorBundle: Sendable {
        var foreignName: String = ""
        var profession: String = ""
        var birthday: String = ""
        var birthplace: String = ""
        var constellation: String = ""
        var biography: String = ""
        var heroPhotos: [ActorHeroPhoto] = []
        var works: [ActorFilmographyItem] = []
    }

    private nonisolated static func fetchTmdbActorBundle(
        actorName: String,
        apiKey: String,
        storage: IOSStorageManager,
        session: URLSession
    ) async -> PartialActorBundle? {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { return nil }
        let isBearer = trimmedKey.contains(".") && trimmedKey.count > 48
        let bearer: String? = isBearer ? trimmedKey : nil
        let keyQuery = isBearer ? "" : "&api_key=\(encodeQuery(trimmedKey))"

        let encName = encodeQuery(actorName)
        let searchUrl = "https://api.themoviedb.org/3/search/person?query=\(encName)&language=zh-CN&include_adult=false\(keyQuery)"
        guard let searchData = await TmdbNetworkCoordinator.shared.fetchApiData(
            urlString: searchUrl,
            bearerToken: bearer,
            session: session,
            storage: storage
        ),
              let searchObj = (try? JSONSerialization.jsonObject(with: searchData)) as? [String: Any],
              let results = searchObj["results"] as? [[String: Any]],
              let firstPerson = results.first
        else {
            return nil
        }

        let personId = stringVal(firstPerson["id"])
        guard !personId.isEmpty else { return nil }

        let detailUrl = "https://api.themoviedb.org/3/person/\(personId)?append_to_response=images,tagged_images,combined_credits&language=zh-CN&include_image_language=zh,en,null\(keyQuery)"
        guard let detailData = await TmdbNetworkCoordinator.shared.fetchApiData(
            urlString: detailUrl,
            bearerToken: bearer,
            session: session,
            storage: storage
        ) else {
            return nil
        }
        var parsed = parseTmdbPersonDetailPayload(detailData, storage: storage)

        // Fallback to English biography if zh-CN biography on TMDB is blank
        if parsed?.biography.isEmpty == true {
            let enUrl = "https://api.themoviedb.org/3/person/\(personId)?language=en-US\(keyQuery)"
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

    internal nonisolated static func parseTmdbPersonDetailPayload(
        _ data: Data,
        storage: IOSStorageManager = .shared
    ) -> PartialActorBundle? {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        var out = PartialActorBundle()

        let primaryName = stringVal(obj["name"])
        if let akaList = obj["also_known_as"] as? [Any] {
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

        let dept = stringVal(obj["known_for_department"]).lowercased()
        switch dept {
        case "acting": out.profession = "演员"
        case "directing": out.profession = "导演"
        case "writing": out.profession = "编剧"
        case "production": out.profession = "制片人"
        default: out.profession = stringVal(obj["known_for_department"])
        }
        out.birthday = stringVal(obj["birthday"])
        out.birthplace = stringVal(obj["place_of_birth"])
        out.biography = stringVal(obj["biography"])

        let imgBase = TmdbNetworkCoordinator.shared.effectiveImageBaseUrl(storage: storage)

        // 1. Studio portrait profiles (`images.profiles`)
        if let images = obj["images"] as? [String: Any],
           let profiles = images["profiles"] as? [[String: Any]]
        {
            for p in profiles.prefix(18) {
                let path = stringVal(p["file_path"])
                guard !path.isEmpty else { continue }
                let w = intVal(p["width"])
                let h = intVal(p["height"])
                out.heroPhotos.append(
                    ActorHeroPhoto(
                        url: "\(imgBase)/t/p/original\(path)",
                        width: w,
                        height: h,
                        source: "tmdb-profile"
                    )
                )
            }
        }
        if out.heroPhotos.isEmpty {
            let profilePath = stringVal(obj["profile_path"])
            if !profilePath.isEmpty {
                out.heroPhotos.append(
                    ActorHeroPhoto(
                        url: "\(imgBase)/t/p/original\(profilePath)",
                        width: 1000,
                        height: 1500,
                        source: "tmdb-profile"
                    )
                )
            }
        }

        // 2. Widescreen character stills (`tagged_images.results`) for landscape / iPad viewports
        if let tagged = obj["tagged_images"] as? [String: Any],
           let results = tagged["results"] as? [[String: Any]]
        {
            for t in results.prefix(18) {
                let path = stringVal(t["file_path"])
                guard !path.isEmpty else { continue }
                let w = intVal(t["width"])
                let h = intVal(t["height"])
                guard w == 0 || max(w, h) >= 720 else { continue }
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

        // 3. Filmography (`combined_credits.cast` + key directing/writing `crew`)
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
                    if job.lowercased() == "director" {
                        roleText = "导演"
                    } else if job.lowercased() == "writer" || job.lowercased() == "screenplay" {
                        roleText = "编剧"
                    } else {
                        return
                    }
                } else {
                    roleText = character.isEmpty ? "主演" : "饰 \(character)"
                }
                let pop = doubleVal(raw["popularity"])
                let voteCount = doubleVal(raw["vote_count"])
                let voteAvg = doubleVal(raw["vote_average"])
                // Filter talk-show self-appearances with missing posters when enough scripted works exist
                if mediaType == "tv", character.lowercased().contains("self"), posterUrl.isEmpty {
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
        let photosUrl = URL(string: "https://m.douban.com/rexxar/api/v2/celebrity/\(celebId)/photos?start=0&count=24")
        let worksUrl = URL(string: "https://m.douban.com/rexxar/api/v2/celebrity/\(celebId)/works?start=0&count=48&sortby=hot")

        async let infoDataTask: Data? = infoUrl != nil ? getDoubanJson(url: infoUrl!, referer: referer, session: session) : nil
        async let photosDataTask: Data? = photosUrl != nil ? getDoubanJson(url: photosUrl!, referer: referer, session: session) : nil
        async let worksDataTask: Data? = worksUrl != nil ? getDoubanJson(url: worksUrl!, referer: referer, session: session) : nil

        let (infoData, photosData, worksData) = await (infoDataTask, photosDataTask, worksDataTask)
        if infoData == nil && photosData == nil && worksData == nil {
            return nil
        }
        return parseDoubanCelebrityBundlePayloads(
            infoData: infoData,
            photosData: photosData,
            worksData: worksData
        )
    }

    internal nonisolated static func parseDoubanCelebrityBundlePayloads(
        infoData: Data?,
        photosData: Data?,
        worksData: Data?
    ) -> PartialActorBundle {
        var out = PartialActorBundle()

        if let infoData = infoData,
           let info = (try? JSONSerialization.jsonObject(with: infoData)) as? [String: Any]
        {
            out.foreignName = !stringVal(info["latin_name"]).isEmpty
                ? stringVal(info["latin_name"])
                : stringVal(info["en_name"])
            if let profs = info["professions"] as? [Any] {
                let joined = profs.map { stringVal($0) }.filter { !$0.isEmpty }.joined(separator: " / ")
                if !joined.isEmpty { out.profession = joined }
            }
            out.birthday = stringVal(info["birthday"])
            out.birthplace = !stringVal(info["born_place"]).isEmpty
                ? stringVal(info["born_place"])
                : stringVal(info["birthplace"])
            out.constellation = stringVal(info["constellation"])
            out.biography = [
                stringVal(info["intro"]),
                stringVal(info["desc"]),
                stringVal(info["summary"]),
                stringVal(info["abstract"]),
            ].first(where: { !$0.isEmpty }) ?? ""

            // Extract extra key-value fields if nested in `extra.info` (`[["出生日期", "..."], ["出生地", "..."]]`)
            if let extra = info["extra"] as? [String: Any],
               let pairs = extra["info"] as? [[Any]]
            {
                for pair in pairs where pair.count >= 2 {
                    let k = stringVal(pair[0])
                    let v = stringVal(pair[1])
                    guard !v.isEmpty else { continue }
                    if k.contains("出生") && out.birthday.isEmpty { out.birthday = v }
                    if (k.contains("出生地") || k.contains("籍贯")) && out.birthplace.isEmpty { out.birthplace = v }
                    if k.contains("职业") && out.profession.isEmpty { out.profession = v }
                    if k.contains("星座") && out.constellation.isEmpty { out.constellation = v }
                    if (k.contains("外文") || k.contains("英文")) && out.foreignName.isEmpty { out.foreignName = v }
                }
            }

            // Cover / primary HD avatar
            var avatarRaw = ""
            if let coverImg = info["cover_img"] as? [String: Any] {
                avatarRaw = stringVal(coverImg["url"])
            }
            if avatarRaw.isEmpty, let avatarMap = info["avatar"] as? [String: Any] {
                avatarRaw = !stringVal(avatarMap["large"]).isEmpty
                    ? stringVal(avatarMap["large"])
                    : stringVal(avatarMap["normal"])
            }
            if avatarRaw.isEmpty {
                avatarRaw = stringVal(info["cover_url"])
            }
            let hdAvatar = upgradeToHdPhotoUrl(avatarRaw, forHero: true)
            if !hdAvatar.isEmpty {
                out.heroPhotos.append(ActorHeroPhoto(url: hdAvatar, width: 800, height: 1140, source: "douban-avatar"))
            }
        }

        // Parse multi-photo album (`celebrity/{id}/photos`) with exact width/height for viewport aspect matching!
        if let photosData = photosData,
           let pObj = (try? JSONSerialization.jsonObject(with: photosData)) as? [String: Any]
        {
            let list = (pObj["photos"] as? [[String: Any]]) ?? (pObj["items"] as? [[String: Any]]) ?? []
            for p in list {
                var rawUrl = ""
                var w = 0
                var h = 0
                if let imgMap = p["image"] as? [String: Any] {
                    if let large = imgMap["large"] as? [String: Any] {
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
                    rawUrl = !stringVal(p["large"]).isEmpty ? stringVal(p["large"]) : stringVal(p["image"])
                }
                let hdUrl = upgradeToHdPhotoUrl(rawUrl, forHero: true)
                guard !hdUrl.isEmpty else { continue }
                out.heroPhotos.append(
                    ActorHeroPhoto(
                        url: hdUrl,
                        width: w,
                        height: h,
                        source: (w > h && h > 0) ? "douban-still" : "douban-photo"
                    )
                )
            }
        }

        // Parse filmography works (`celebrity/{id}/works`)
        if let worksData = worksData,
           let wObj = (try? JSONSerialization.jsonObject(with: worksData)) as? [String: Any]
        {
            let rawWorks = (wObj["works"] as? [[String: Any]]) ?? (wObj["items"] as? [[String: Any]]) ?? []
            var seenIds = Set<String>()
            for (rankIdx, entry) in rawWorks.enumerated() {
                let subj = (entry["subject"] as? [String: Any]) ?? (entry["target"] as? [String: Any]) ?? entry
                let sid = stringVal(subj["id"])
                let title = stringVal(subj["title"])
                guard !title.isEmpty else { continue }
                let dedupId = sid.isEmpty ? title : sid
                guard seenIds.insert(dedupId).inserted else { continue }

                var poster = ""
                if let pic = subj["pic"] as? [String: Any] {
                    poster = !stringVal(pic["large"]).isEmpty ? stringVal(pic["large"]) : stringVal(pic["normal"])
                }
                if poster.isEmpty {
                    poster = !stringVal(subj["cover_url"]).isEmpty
                        ? stringVal(subj["cover_url"])
                        : stringVal((subj["images"] as? [String: Any])?["large"])
                }
                poster = CastAvatarService.normalizePortraitUrl(poster)

                var year = stringVal(subj["year"])
                var releaseDate = ""
                if let pubdates = subj["pubdates"] as? [Any], let firstPub = pubdates.first {
                    let pubStr = stringVal(firstPub)
                    if let parenIdx = pubStr.firstIndex(of: "(") {
                        releaseDate = String(pubStr[..<parenIdx])
                    } else {
                        releaseDate = pubStr
                    }
                    if year.isEmpty && releaseDate.count >= 4 {
                        year = String(releaseDate.prefix(4))
                    }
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

                var roleLabel = ""
                if let roles = entry["roles"] as? [Any] {
                    roleLabel = roles.map { stringVal($0) }.filter { !$0.isEmpty }.joined(separator: " / ")
                } else if let roles = subj["roles"] as? [Any] {
                    roleLabel = roles.map { stringVal($0) }.filter { !$0.isEmpty }.joined(separator: " / ")
                }
                let subtype = stringVal(subj["subtype"]).lowercased()
                let mediaType = (subtype == "tv" || stringVal(subj["type"]).lowercased() == "tv") ? "tv" : "movie"
                let popularityScore = max(1.0, Double(max(0, 60 - rankIdx))) + log10(max(1.0, ratingCount + 1.0)) * 18.0

                out.works.append(
                    ActorFilmographyItem(
                        id: "douban-\(dedupId)",
                        title: title,
                        subtitleRole: roleLabel.isEmpty ? "参演作品" : roleLabel,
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
        return out
    }

    private nonisolated static func lookupDoubanCelebrityId(
        actorName: String,
        session: URLSession
    ) async -> String? {
        let enc = encodeQuery(actorName)
        // 1. Classic `subject_suggest` returns `type: "celebrity"` entries directly with `id`
        if let suggestUrl = URL(string: "https://movie.douban.com/j/subject_suggest?q=\(enc)"),
           let data = await getDoubanJson(url: suggestUrl, referer: "https://movie.douban.com/", session: session),
           let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]]
        {
            for item in list {
                let type = stringVal(item["type"]).lowercased()
                let title = stringVal(item["title"])
                let cid = stringVal(item["id"])
                if type == "celebrity", !cid.isEmpty, (title == actorName || title.contains(actorName) || actorName.contains(title)) {
                    return cid
                }
            }
        }

        // 2. Mobile Rexxar search fallback
        if let wxUrl = URL(string: "https://m.douban.com/rexxar/api/v2/search/weixin?q=\(enc)&count=8"),
           let data = await getDoubanJson(url: wxUrl, referer: "https://m.douban.com/", session: session),
           let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        {
            let items = (obj["items"] as? [[String: Any]]) ?? []
            for entry in items {
                let tType = stringVal(entry["target_type"]).lowercased()
                let target = (entry["target"] as? [String: Any]) ?? entry
                let name = !stringVal(target["name"]).isEmpty ? stringVal(target["name"]) : stringVal(target["title"])
                let cid = stringVal(target["id"])
                if (tType == "celebrity" || stringVal(entry["layout"]).lowercased().contains("celebrity")),
                   !cid.isEmpty,
                   (name == actorName || name.contains(actorName) || actorName.contains(name))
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
        if !title.isEmpty && title != actorName && !title.contains(actorName) && !actorName.contains(title) {
            return nil
        }

        var out = PartialActorBundle()
        let rawAbstract = stringVal(obj["abstract"])
        if !rawAbstract.isEmpty {
            out.biography = rawAbstract.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        }
        let img = upgradeToHdPhotoUrl(stringVal(obj["image"]), forHero: true)
        if !img.isEmpty {
            let w = intVal(obj["imageWidth"])
            let h = intVal(obj["imageHeight"])
            out.heroPhotos.append(ActorHeroPhoto(url: img, width: w, height: h, source: "baike"))
        }

        if let cards = obj["card"] as? [[String: Any]] {
            for c in cards {
                let k = stringVal(c["name"])
                let rawVals = (c["value"] as? [Any]) ?? []
                let val = rawVals
                    .map { stringVal($0).replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression) }
                    .filter { !$0.isEmpty }
                    .joined(separator: " / ")
                guard !val.isEmpty else { continue }
                if (k.contains("外文名") || k.contains("英文名")) && out.foreignName.isEmpty { out.foreignName = val }
                if k.contains("职业") && out.profession.isEmpty { out.profession = val }
                if k.contains("出生日期") && out.birthday.isEmpty { out.birthday = val }
                if k.contains("出生地") && out.birthplace.isEmpty { out.birthplace = val }
                if k.contains("星座") && out.constellation.isEmpty { out.constellation = val }
            }
        }
        return out
    }

    // MARK: - Bundle Merging & Local Catalog Cross-Linking

    private nonisolated static func mergeActorBundles(
        member: CastMember,
        tmdb: PartialActorBundle?,
        douban: PartialActorBundle?,
        baike: PartialActorBundle?,
        localCatalogVideos: [CmsVideo],
        localMatchedWorks: [ActorFilmographyItem]
    ) -> ActorProfileDetail {
        let foreignName = firstNonEmpty(douban?.foreignName, tmdb?.foreignName, baike?.foreignName)
        let profession = firstNonEmpty(douban?.profession, tmdb?.profession, baike?.profession, member.role.isEmpty ? "演员" : member.role)
        let birthday = firstNonEmpty(douban?.birthday, tmdb?.birthday, baike?.birthday)
        let birthplace = firstNonEmpty(douban?.birthplace, tmdb?.birthplace, baike?.birthplace)
        let constellation = firstNonEmpty(douban?.constellation, baike?.constellation)

        // Prefer Chinese biography when available; fall back to TMDB / Baike
        let biography: String = {
            let candidates = [douban?.biography ?? "", tmdb?.biography ?? "", baike?.biography ?? ""]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if let chineseBio = candidates.first(where: { containsCjk($0) && $0.count >= 24 }) {
                return chineseBio
            }
            return candidates.first ?? ""
        }()

        // Merge HD hero photos (TMDB original profiles & tagged stills + Douban HD photos + Baike + seed avatar)
        var mergedPhotos: [ActorHeroPhoto] = []
        var seenPhotoUrls = Set<String>()
        func appendPhoto(_ p: ActorHeroPhoto) {
            let clean = p.url.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, seenPhotoUrls.insert(clean).inserted else { return }
            mergedPhotos.append(p)
        }
        for p in tmdb?.heroPhotos ?? [] { appendPhoto(p) }
        for p in douban?.heroPhotos ?? [] { appendPhoto(p) }
        for p in baike?.heroPhotos ?? [] { appendPhoto(p) }
        let upgradedSeed = upgradeToHdPhotoUrl(member.avatarUrl, forHero: true)
        if !upgradedSeed.isEmpty {
            appendPhoto(ActorHeroPhoto(url: upgradedSeed, width: 720, height: 1020, source: "seed-avatar"))
        }

        // Build normalized local catalog lookup map so filmography cards link straight to playable detail!
        var localByNormTitle: [String: CmsVideo] = [:]
        for v in localCatalogVideos {
            let norm = SeriesScraperService.normalizeWorkCoreTitle(v.title)
            if !norm.isEmpty && localByNormTitle[norm] == nil {
                localByNormTitle[norm] = v
            }
        }

        // Merge works across Douban + TMDB + Local Catalog, deduplicating by normalized title
        var mergedWorks: [ActorFilmographyItem] = []
        var indexByNormTitle: [String: Int] = [:]

        func upsertWork(_ item: ActorFilmographyItem) {
            let norm = SeriesScraperService.normalizeWorkCoreTitle(item.title)
            let key = norm.isEmpty ? item.title.lowercased() : norm
            let matchedLocal = item.matchedLocalVideo ?? localByNormTitle[norm]

            if let idx = indexByNormTitle[key] {
                let prev = mergedWorks[idx]
                let mergedPoster = !prev.posterUrl.isEmpty ? prev.posterUrl : (!item.posterUrl.isEmpty ? item.posterUrl : (matchedLocal?.poster ?? ""))
                let mergedYear = !prev.year.isEmpty ? prev.year : (!item.year.isEmpty ? item.year : (matchedLocal?.year ?? ""))
                let mergedDate = prev.releaseDate.count >= item.releaseDate.count ? prev.releaseDate : item.releaseDate
                let mergedPop = max(prev.popularity, item.popularity)
                let mergedRating = max(prev.rating, item.rating)
                let mergedRole = (prev.subtitleRole == "参演作品" || prev.subtitleRole.isEmpty) ? item.subtitleRole : prev.subtitleRole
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
                        subtitleRole: item.subtitleRole,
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
            actorName: member.name.trimmingCharacters(in: .whitespacesAndNewlines),
            foreignName: foreignName,
            profession: profession,
            birthday: birthday,
            birthplace: birthplace,
            constellation: constellation,
            biography: biography,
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
            biography: detail.biography,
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

    // MARK: - Networking & Parsing Helpers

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

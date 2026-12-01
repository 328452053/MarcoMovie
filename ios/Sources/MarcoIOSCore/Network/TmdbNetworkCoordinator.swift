// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation
import Network

/// Preferred TMDB image width buckets to avoid fetching massive `/original/` assets on mobile.
public enum TmdbImageSize: String, Sendable {
    case card = "w500"
    case still = "w780"
    case hero = "w1280"
}

/// Official TMDB host kinds tracked with independent reachability circuit breakers.
public enum TmdbHostKind: String, Sendable {
    case api
    case image

    public var officialHost: String {
        switch self {
        case .api:
            return "api.themoviedb.org"
        case .image:
            return "image.tmdb.org"
        }
    }
}

/// Coordinates TMDB API and image requests with:
/// - Optional user-configured reverse-proxy mirrors (`tmdbApiMirror` / `tmdbImageMirror`)
/// - Fast 1.8s direct probe timeout + bounded DoH direct-IP fallback
/// - Independent 15-minute reachability circuit breakers for `api.themoviedb.org` and `image.tmdb.org`
/// - Automatic circuit-breaker reset on network interface/status transitions via `NWPathMonitor`
public final class TmdbNetworkCoordinator: @unchecked Sendable {
    public static let shared = TmdbNetworkCoordinator()

    public static let directProbeTimeoutSeconds: TimeInterval = 1.8
    public static let customMirrorTimeoutSeconds: TimeInterval = 3.0
    public static let circuitBreakerDurationSeconds: TimeInterval = 900.0

    private static let officialApiBaseUrl = "https://api.themoviedb.org"
    private static let officialImageBaseUrl = "https://image.tmdb.org"
    private static let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"

    private let lock = NSLock()
    private var apiCircuitOpenUntil: Date?
    private var imageCircuitOpenUntil: Date?
    private var _overrideApiMirror: String?
    private var _overrideImageMirror: String?

    private let dohResolver: DohResolver
    private let allowDohFallbackWithCustomProtocol: Bool
    private let enablePathMonitor: Bool
    private var pathMonitor: NWPathMonitor?
    private var pathMonitorStarted = false
    private var lastPathFingerprint: String?
    private let pathMonitorQueue = DispatchQueue(
        label: "com.pilipala.marcomovie.tmdb.pathmonitor",
        qos: .utility
    )

    public init(
        dohResolver: DohResolver = .shared,
        enablePathMonitor: Bool = true,
        allowDohFallbackWithCustomProtocol: Bool = false
    ) {
        self.dohResolver = dohResolver
        self.enablePathMonitor = enablePathMonitor
        self.allowDohFallbackWithCustomProtocol = allowDohFallbackWithCustomProtocol
    }

    deinit {
        lock.lock()
        let monitor = pathMonitor
        pathMonitor = nil
        lock.unlock()
        monitor?.cancel()
    }

    // MARK: - Runtime / Testing Mirror Overrides

    public var overrideApiMirror: String? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _overrideApiMirror
        }
        set {
            lock.lock()
            _overrideApiMirror = newValue
            lock.unlock()
        }
    }

    public var overrideImageMirror: String? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _overrideImageMirror
        }
        set {
            lock.lock()
            _overrideImageMirror = newValue
            lock.unlock()
        }
    }

    public func setMirrorOverrides(apiMirror: String? = nil, imageMirror: String? = nil) {
        lock.lock()
        _overrideApiMirror = apiMirror
        _overrideImageMirror = imageMirror
        lock.unlock()
    }

    public func clearMirrorOverrides() {
        lock.lock()
        _overrideApiMirror = nil
        _overrideImageMirror = nil
        lock.unlock()
    }

    // MARK: - Mirror & URL Resolution

    public func effectiveApiBaseUrl(storage: IOSStorageManager = .shared) -> String {
        let raw: String
        lock.lock()
        if let override = _overrideApiMirror {
            raw = override
            lock.unlock()
        } else {
            lock.unlock()
            raw = storage.tmdbApiMirror()
        }
        let normalized = Self.normalizeMirrorBaseUrl(raw, officialBase: Self.officialApiBaseUrl)
        return normalized.isEmpty ? Self.officialApiBaseUrl : normalized
    }

    public func effectiveImageBaseUrl(storage: IOSStorageManager = .shared) -> String {
        let raw: String
        lock.lock()
        if let override = _overrideImageMirror {
            raw = override
            lock.unlock()
        } else {
            lock.unlock()
            raw = storage.tmdbImageMirror()
        }
        let normalized = Self.normalizeMirrorBaseUrl(raw, officialBase: Self.officialImageBaseUrl)
        return normalized.isEmpty ? Self.officialImageBaseUrl : normalized
    }

    public func hasCustomApiMirror(storage: IOSStorageManager = .shared) -> Bool {
        effectiveApiBaseUrl(storage: storage).lowercased() != Self.officialApiBaseUrl
    }

    public func hasCustomImageMirror(storage: IOSStorageManager = .shared) -> Bool {
        effectiveImageBaseUrl(storage: storage).lowercased() != Self.officialImageBaseUrl
    }

    /// Rewrites any `image.tmdb.org/t/p/<size>/...` (including `/original/`) to
    /// `/t/p/<preferredSize>/...` and swaps the origin to the configured `tmdbImageMirror` if present.
    /// Non-TMDB URLs are returned unchanged.
    public func normalizeTmdbImageUrl(
        _ rawUrl: String,
        preferredSize: TmdbImageSize,
        storage: IOSStorageManager = .shared
    ) -> String {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        let candidate = trimmed.hasPrefix("//") ? "https:\(trimmed)" : trimmed
        guard let comps = URLComponents(string: candidate),
              let host = comps.host?.lowercased(),
              !host.isEmpty
        else {
            return trimmed
        }

        let imageBase = effectiveImageBaseUrl(storage: storage)
        let mirrorHost = URLComponents(string: imageBase)?.host?.lowercased() ?? ""
        let isOfficialTmdbImageHost = (host == TmdbHostKind.image.officialHost)
            || (host == "www.themoviedb.org" && comps.path.contains("/t/p/"))
        let isConfiguredMirrorHost = !mirrorHost.isEmpty
            && mirrorHost != TmdbHostKind.image.officialHost
            && host == mirrorHost
            && comps.path.contains("/t/p/")

        guard isOfficialTmdbImageHost || isConfiguredMirrorHost else {
            return trimmed
        }

        let path = comps.path
        let querySuffix: String
        if let encodedQuery = comps.percentEncodedQuery, !encodedQuery.isEmpty {
            querySuffix = "?\(encodedQuery)"
        } else {
            querySuffix = ""
        }

        if let tpRange = path.range(of: "/t/p/") {
            let afterTp = path[tpRange.upperBound...]
            if let slashIdx = afterTp.firstIndex(of: "/") {
                let filePart = afterTp[afterTp.index(after: slashIdx)...]
                if !filePart.isEmpty {
                    return "\(imageBase)/t/p/\(preferredSize.rawValue)/\(filePart)\(querySuffix)"
                }
            }
        }

        let normalizedPath = path.hasPrefix("/") ? path : "/\(path)"
        return "\(imageBase)\(normalizedPath)\(querySuffix)"
    }

    /// Rewrites an `api.themoviedb.org` URL onto the configured custom `tmdbApiMirror` when set.
    public func rewriteApiUrl(_ rawUrl: String, storage: IOSStorageManager = .shared) -> URL? {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let comps = URLComponents(string: trimmed),
              let host = comps.host?.lowercased()
        else {
            return URL(string: trimmed)
        }

        guard host == TmdbHostKind.api.officialHost, hasCustomApiMirror(storage: storage) else {
            return URL(string: trimmed)
        }

        let base = effectiveApiBaseUrl(storage: storage)
        let encodedPath = comps.percentEncodedPath
        let normalizedPath = encodedPath.isEmpty
            ? ""
            : (encodedPath.hasPrefix("/") ? encodedPath : "/\(encodedPath)")
        let querySuffix: String
        if let encodedQuery = comps.percentEncodedQuery, !encodedQuery.isEmpty {
            querySuffix = "?\(encodedQuery)"
        } else {
            querySuffix = ""
        }
        return URL(string: "\(base)\(normalizedPath)\(querySuffix)")
    }

    // MARK: - Circuit Breaker State

    public func isCircuitOpen(for host: TmdbHostKind, now: Date = Date()) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        switch host {
        case .api:
            guard let until = apiCircuitOpenUntil else { return false }
            if now < until { return true }
            apiCircuitOpenUntil = nil
            return false
        case .image:
            guard let until = imageCircuitOpenUntil else { return false }
            if now < until { return true }
            imageCircuitOpenUntil = nil
            return false
        }
    }

    public func canAttemptDirect(host: TmdbHostKind, now: Date = Date()) -> Bool {
        !isCircuitOpen(for: host, now: now)
    }

    public func canAttemptApi(storage: IOSStorageManager = .shared, now: Date = Date()) -> Bool {
        hasCustomApiMirror(storage: storage) || canAttemptDirect(host: .api, now: now)
    }

    public func isImageLikelyReachable(storage: IOSStorageManager = .shared, now: Date = Date()) -> Bool {
        hasCustomImageMirror(storage: storage) || canAttemptDirect(host: .image, now: now)
    }

    public func recordFailure(for host: TmdbHostKind, now: Date = Date()) {
        let openUntil = now.addingTimeInterval(Self.circuitBreakerDurationSeconds)
        lock.lock()
        switch host {
        case .api:
            apiCircuitOpenUntil = openUntil
        case .image:
            imageCircuitOpenUntil = openUntil
        }
        lock.unlock()
        ensurePathMonitorStarted()
    }

    public func recordSuccess(for host: TmdbHostKind) {
        lock.lock()
        switch host {
        case .api:
            apiCircuitOpenUntil = nil
        case .image:
            imageCircuitOpenUntil = nil
        }
        lock.unlock()
    }

    public func resetCircuitBreakers() {
        lock.lock()
        apiCircuitOpenUntil = nil
        imageCircuitOpenUntil = nil
        lock.unlock()
    }

    // MARK: - Coordinated API & Image Fetches

    /// Fetches TMDB API JSON payload with custom mirror routing, 1.8s fast direct probe,
    /// immediate 15-minute circuit breaker tripping, bounded DoH IP fallback, and 0ms short-circuit
    /// when the `.api` circuit is already open.
    public func fetchApiData(
        urlString: String,
        session: URLSession,
        storage: IOSStorageManager = .shared
    ) async -> Data? {
        if Task.isCancelled { return nil }

        let customMirror = hasCustomApiMirror(storage: storage)
        if customMirror {
            guard let mirrorUrl = rewriteApiUrl(urlString, storage: storage) else {
                return nil
            }
            var req = URLRequest(
                url: mirrorUrl,
                cachePolicy: .reloadIgnoringLocalCacheData,
                timeoutInterval: Self.customMirrorTimeoutSeconds
            )
            req.httpMethod = "GET"
            req.setValue(Self.desktopUserAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("application/json", forHTTPHeaderField: "Accept")

            do {
                let (data, resp) = try await Self.performTimedRequest(
                    req,
                    session: session,
                    timeoutSeconds: Self.customMirrorTimeoutSeconds
                )
                if let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    return data
                }
                return nil
            } catch {
                return nil
            }
        }

        guard canAttemptDirect(host: .api) else {
            return nil
        }
        ensurePathMonitorStarted()

        guard let directUrl = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return nil
        }
        var req = URLRequest(
            url: directUrl,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: Self.directProbeTimeoutSeconds
        )
        req.httpMethod = "GET"
        req.setValue(Self.desktopUserAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, resp) = try await Self.performTimedRequest(
                req,
                session: session,
                timeoutSeconds: Self.directProbeTimeoutSeconds
            )
            if let http = resp as? HTTPURLResponse {
                if (200...299).contains(http.statusCode) {
                    recordSuccess(for: .api)
                    return data
                }
                // Server responded (e.g. 401/404): network is reachable, do not trip breaker.
                return nil
            }
            return nil
        } catch is CancellationError {
            return nil
        } catch {
            if Task.isCancelled { return nil }
            recordFailure(for: .api)

            guard shouldAttemptDohFallback(for: session),
                  let host = directUrl.host,
                  !host.isEmpty
            else {
                return nil
            }

            if let (fallbackData, fallbackHttp) = await fetchViaDohFallback(
                request: req,
                host: host,
                timeoutSeconds: Self.directProbeTimeoutSeconds
            ) {
                if (200...299).contains(fallbackHttp.statusCode) {
                    return fallbackData
                }
            }
            return nil
        }
    }

    /// Fetches a TMDB image after normalizing it to `preferredSize` and swapping to any configured
    /// custom image mirror, applying the same 1.8s fast timeout, DoH fallback, and 15-minute `.image`
    /// circuit breaker.
    public func fetchImageData(
        rawUrl: String,
        preferredSize: TmdbImageSize,
        session: URLSession,
        storage: IOSStorageManager = .shared
    ) async -> (Data, URLResponse)? {
        if Task.isCancelled { return nil }

        let normalized = normalizeTmdbImageUrl(rawUrl, preferredSize: preferredSize, storage: storage)
        guard let url = URL(string: normalized),
              let host = url.host?.lowercased(),
              !host.isEmpty
        else {
            return nil
        }

        let customMirror = hasCustomImageMirror(storage: storage)
        let mirrorBase = effectiveImageBaseUrl(storage: storage).lowercased()
        let isUsingCustomMirror = customMirror && normalized.lowercased().hasPrefix(mirrorBase)
        let isOfficialImageHost = host == TmdbHostKind.image.officialHost

        if isUsingCustomMirror {
            var req = URLRequest(
                url: url,
                cachePolicy: .reloadIgnoringLocalCacheData,
                timeoutInterval: Self.customMirrorTimeoutSeconds
            )
            req.httpMethod = "GET"
            req.setValue(Self.desktopUserAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("image/png,image/webp,image/*;q=0.8", forHTTPHeaderField: "Accept")
            do {
                let (data, resp) = try await Self.performTimedRequest(
                    req,
                    session: session,
                    timeoutSeconds: Self.customMirrorTimeoutSeconds
                )
                if let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode), !data.isEmpty {
                    return (data, resp)
                }
            } catch {
                return nil
            }
            return nil
        }

        if isOfficialImageHost {
            guard canAttemptDirect(host: .image) else {
                return nil
            }
            ensurePathMonitorStarted()

            var req = URLRequest(
                url: url,
                cachePolicy: .reloadIgnoringLocalCacheData,
                timeoutInterval: Self.directProbeTimeoutSeconds
            )
            req.httpMethod = "GET"
            req.setValue(Self.desktopUserAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("image/png,image/webp,image/*;q=0.8", forHTTPHeaderField: "Accept")

            do {
                let (data, resp) = try await Self.performTimedRequest(
                    req,
                    session: session,
                    timeoutSeconds: Self.directProbeTimeoutSeconds
                )
                if let http = resp as? HTTPURLResponse {
                    if (200...299).contains(http.statusCode), !data.isEmpty {
                        recordSuccess(for: .image)
                        return (data, resp)
                    }
                    return nil
                }
                return nil
            } catch is CancellationError {
                return nil
            } catch {
                if Task.isCancelled { return nil }
                recordFailure(for: .image)

                guard shouldAttemptDohFallback(for: session) else {
                    return nil
                }
                if let (fallbackData, fallbackHttp) = await fetchViaDohFallback(
                    request: req,
                    host: TmdbHostKind.image.officialHost,
                    timeoutSeconds: Self.directProbeTimeoutSeconds
                ) {
                    if (200...299).contains(fallbackHttp.statusCode), !fallbackData.isEmpty {
                        return (fallbackData, fallbackHttp)
                    }
                }
                return nil
            }
        }

        // Non-TMDB image URL fallback
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 6.0)
        req.httpMethod = "GET"
        req.setValue(Self.desktopUserAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("image/png,image/webp,image/*;q=0.8", forHTTPHeaderField: "Accept")
        do {
            let (data, resp) = try await Self.performTimedRequest(req, session: session, timeoutSeconds: 6.0)
            if let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode), !data.isEmpty {
                return (data, resp)
            }
        } catch {
            return nil
        }
        return nil
    }

    // MARK: - Clean Textless Key-Art Selection & Fetch

    /// Pure, deterministic selector for clean textless TMDB key-art (`posters` & `backdrops`).
    /// Priority ALWAYS puts textless images (`iso_639_1` nil / `NSNull` / `""` / `"xx"` / `"null"`)
    /// ahead of any text-printed language-tagged poster or backdrop.
    public static func selectBestTextlessKeyArtPath(
        fromImagesJson root: [String: Any],
        preferPortrait: Bool
    ) -> String? {
        let rawPosters = (root["posters"] as? [[String: Any]]) ?? []
        let rawBackdrops = (root["backdrops"] as? [[String: Any]]) ?? []

        let posterCandidates = extractKeyArtCandidates(from: rawPosters, isBackdrop: false)
        let backdropCandidates = extractKeyArtCandidates(from: rawBackdrops, isBackdrop: true)

        let textlessPosters = posterCandidates.filter { $0.isTextless }
        let textlessBackdrops = backdropCandidates.filter { $0.isTextless }
        let taggedPosters = posterCandidates.filter { !$0.isTextless }
        let taggedBackdrops = backdropCandidates.filter { !$0.isTextless }

        if preferPortrait {
            if let best = pickHighestQualityCandidate(in: textlessPosters) {
                return best.filePath
            }
            if let best = pickHighestQualityCandidate(in: textlessBackdrops) {
                return best.filePath
            }
            if let best = pickBestTaggedCandidate(in: taggedPosters) {
                return best.filePath
            }
            if let best = pickBestTaggedCandidate(in: taggedBackdrops) {
                return best.filePath
            }
            return nil
        } else {
            if let best = pickHighestQualityCandidate(in: textlessBackdrops) {
                return best.filePath
            }
            if let best = pickHighestQualityCandidate(in: textlessPosters) {
                return best.filePath
            }
            if let best = pickBestTaggedCandidate(in: taggedBackdrops) {
                return best.filePath
            }
            if let best = pickBestTaggedCandidate(in: taggedPosters) {
                return best.filePath
            }
            return nil
        }
    }

    /// Queries TMDB `/3/search/multi` + `/3/{movie|tv}/{id}/images?include_image_language=null,zh,en`
    /// and returns a `/t/p/w1280` clean textless key-art URL (mirror-rewritten when configured).
    /// Immediately returns `nil` in 0ms when `apiKey` is empty or either `.api`/`.image` circuit is open.
    public func fetchTmdbCleanTextlessKeyArtUrl(
        title: String,
        year: String? = nil,
        preferPortrait: Bool = true,
        apiKey: String,
        session: URLSession,
        storage: IOSStorageManager = .shared
    ) async -> String? {
        if Task.isCancelled { return nil }
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty,
              canAttemptApi(storage: storage),
              isImageLikelyReachable(storage: storage)
        else {
            return nil
        }

        let cleaned = EpisodeScraperService.cleanSeriesTitle(title)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveTitle = cleaned.isEmpty ? title.trimmingCharacters(in: .whitespacesAndNewlines) : cleaned
        guard !effectiveTitle.isEmpty else { return nil }

        // Step 1: Search multi for best matching movie/tv id
        guard var searchComps = URLComponents(string: "\(Self.officialApiBaseUrl)/3/search/multi") else {
            return nil
        }
        searchComps.queryItems = [
            URLQueryItem(name: "api_key", value: trimmedKey),
            URLQueryItem(name: "query", value: effectiveTitle),
            URLQueryItem(name: "language", value: "zh-CN"),
            URLQueryItem(name: "include_adult", value: "false"),
        ]
        guard let searchUrlString = searchComps.url?.absoluteString else { return nil }

        guard let searchData = await fetchApiData(
            urlString: searchUrlString,
            session: session,
            storage: storage
        ) else {
            return nil
        }
        if Task.isCancelled { return nil }

        guard let match = Self.pickBestMultiSearchMatch(
            from: searchData,
            title: effectiveTitle,
            year: year
        ) else {
            return nil
        }

        // Step 2: Query `/3/{movie|tv}/{id}/images?include_image_language=null,zh,en`
        guard var imagesComps = URLComponents(
            string: "\(Self.officialApiBaseUrl)/3/\(match.mediaType)/\(match.id)/images"
        ) else {
            return nil
        }
        imagesComps.queryItems = [
            URLQueryItem(name: "api_key", value: trimmedKey),
            URLQueryItem(name: "include_image_language", value: "null,zh,en"),
        ]
        guard let imagesUrlString = imagesComps.url?.absoluteString else { return nil }

        guard let imagesData = await fetchApiData(
            urlString: imagesUrlString,
            session: session,
            storage: storage
        ) else {
            return nil
        }
        if Task.isCancelled { return nil }

        guard let imagesRoot = (try? JSONSerialization.jsonObject(with: imagesData)) as? [String: Any] else {
            return nil
        }

        // Step 3: Select cleanest textless key-art path
        guard let filePath = Self.selectBestTextlessKeyArtPath(
            fromImagesJson: imagesRoot,
            preferPortrait: preferPortrait
        ) else {
            return nil
        }

        // Step 4: Normalize strictly to `/t/p/w1280` (never `/original/`) + custom mirror rewrite
        let normalizedPath = filePath.hasPrefix("/") ? filePath : "/\(filePath)"
        let rawHeroUrl = "\(Self.officialImageBaseUrl)/t/p/\(TmdbImageSize.hero.rawValue)\(normalizedPath)"
        let normalizedUrl = normalizeTmdbImageUrl(rawHeroUrl, preferredSize: .hero, storage: storage)
        return normalizedUrl.isEmpty ? nil : normalizedUrl
    }

    private struct KeyArtCandidate {
        let filePath: String
        let language: String?
        let isTextless: Bool
        let qualityScore: Double
        let index: Int
    }

    private static func normalizedIso639Language(_ raw: Any?) -> String? {
        guard let raw = raw, !(raw is NSNull) else { return nil }
        guard let str = raw as? String else { return nil }
        let cleaned = str.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if cleaned.isEmpty || cleaned == "xx" || cleaned == "null" {
            return nil
        }
        return cleaned
    }

    private static func keyArtLanguageFallbackRank(_ language: String?) -> Int {
        guard let lang = language else { return 0 }
        if lang == "zh" || lang == "cn" || lang == "tw" || lang.hasPrefix("zh-") {
            return 3
        }
        if lang == "en" || lang.hasPrefix("en-") {
            return 2
        }
        return 1
    }

    private static func extractKeyArtCandidates(
        from entries: [[String: Any]],
        isBackdrop: Bool
    ) -> [KeyArtCandidate] {
        let targetAspect: Double = isBackdrop ? (16.0 / 9.0) : (2.0 / 3.0)
        let pixelCap: Double = 4_000_000.0
        var seen = Set<String>()
        var out: [KeyArtCandidate] = []

        for (idx, entry) in entries.enumerated() {
            guard let rawPath = entry["file_path"] as? String else { continue }
            let trimmedPath = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedPath.isEmpty else { continue }
            let lowerPath = trimmedPath.lowercased()
            guard !lowerPath.hasSuffix(".svg") else { continue }

            let normalizedPath = trimmedPath.hasPrefix("/") ? trimmedPath : "/\(trimmedPath)"
            guard seen.insert(normalizedPath).inserted else { continue }

            let lang = normalizedIso639Language(entry["iso_639_1"])
            let isTextless = (lang == nil)

            let width = max(0, (entry["width"] as? NSNumber)?.intValue ?? 0)
            let height = max(0, (entry["height"] as? NSNumber)?.intValue ?? 0)
            let pixels = Double(width) * Double(height)
            let cappedPixels = min(pixels, pixelCap)
            let resolutionScore: Double = (cappedPixels / pixelCap) * 40.0

            let explicitAspect = (entry["aspect_ratio"] as? NSNumber)?.doubleValue ?? 0.0
            let computedAspect: Double
            if explicitAspect > 0.0 {
                computedAspect = explicitAspect
            } else if width > 0 && height > 0 {
                computedAspect = Double(width) / Double(height)
            } else {
                computedAspect = 0.0
            }

            let aspectScore: Double
            if computedAspect > 0.0 {
                let aspectDiff = abs(computedAspect - targetAspect)
                aspectScore = max(0.0, 25.0 - aspectDiff * 35.0)
            } else {
                aspectScore = 0.0
            }

            let rawVoteAvg = (entry["vote_average"] as? NSNumber)?.doubleValue ?? 0.0
            let clampedVoteAvg = min(max(rawVoteAvg, 0.0), 10.0)
            let voteAvgScore: Double = clampedVoteAvg * 2.5

            let rawVoteCount = max(0, (entry["vote_count"] as? NSNumber)?.intValue ?? 0)
            let voteCountScore: Double = min(log10(Double(rawVoteCount) + 1.0) * 6.0, 12.0)

            let qualityScore = resolutionScore + aspectScore + voteAvgScore + voteCountScore
            out.append(
                KeyArtCandidate(
                    filePath: normalizedPath,
                    language: lang,
                    isTextless: isTextless,
                    qualityScore: qualityScore,
                    index: idx
                )
            )
        }
        return out
    }

    private static func pickHighestQualityCandidate(in candidates: [KeyArtCandidate]) -> KeyArtCandidate? {
        candidates.min { lhs, rhs in
            if lhs.qualityScore != rhs.qualityScore {
                return lhs.qualityScore > rhs.qualityScore
            }
            return lhs.index < rhs.index
        }
    }

    private static func pickBestTaggedCandidate(in candidates: [KeyArtCandidate]) -> KeyArtCandidate? {
        candidates.min { lhs, rhs in
            let lhsRank = keyArtLanguageFallbackRank(lhs.language)
            let rhsRank = keyArtLanguageFallbackRank(rhs.language)
            if lhsRank != rhsRank {
                return lhsRank > rhsRank
            }
            if lhs.qualityScore != rhs.qualityScore {
                return lhs.qualityScore > rhs.qualityScore
            }
            return lhs.index < rhs.index
        }
    }

    private static func pickBestMultiSearchMatch(
        from data: Data,
        title: String,
        year: String?
    ) -> (mediaType: String, id: Int)? {
        guard let decoded = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let results = decoded["results"] as? [[String: Any]]
        else {
            return nil
        }

        let targetYear = extractFourDigitYear(year)
        var best: (mediaType: String, id: Int, score: Double)?

        for (idx, item) in results.enumerated() {
            let mediaType = ((item["media_type"] as? String) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            guard mediaType == "movie" || mediaType == "tv",
                  let id = (item["id"] as? NSNumber)?.intValue,
                  id > 0
            else {
                continue
            }

            let candidateTitles = [
                item["title"] as? String,
                item["name"] as? String,
                item["original_title"] as? String,
                item["original_name"] as? String,
            ].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

            var titleScore = 0
            for candTitle in candidateTitles {
                let score = CuratedDiscoveryService.titleMatchScore(
                    targetTitle: title,
                    candidateTitle: candTitle
                )
                if score > titleScore {
                    titleScore = score
                }
            }

            let rawDate = (item["release_date"] as? String) ?? (item["first_air_date"] as? String)
            let candYear = extractFourDigitYear(rawDate)
            var yearBonus = 0.0
            if let ty = targetYear, let cy = candYear {
                let delta = abs(cy - ty)
                if delta == 0 {
                    yearBonus = 50.0
                } else if delta == 1 {
                    yearBonus = 15.0
                } else if delta > 2 {
                    if titleScore == 0 {
                        continue
                    }
                    yearBonus = -25.0
                }
            }

            let popularity = max(0.0, (item["popularity"] as? NSNumber)?.doubleValue ?? 0.0)
            let popularityBonus = min(popularity, 200.0) * 0.05
            let orderBonus = max(0.0, 4.0 - Double(idx) * 0.4)
            let totalScore = Double(titleScore) + yearBonus + popularityBonus + orderBonus

            if best == nil || totalScore > best!.score {
                best = (mediaType, id, totalScore)
            }
        }

        guard let winner = best else { return nil }
        return (winner.mediaType, winner.id)
    }

    private static func extractFourDigitYear(_ raw: String?) -> Int? {
        guard let raw = raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let chars = Array(trimmed)
        guard chars.count >= 4 else { return nil }
        var i = 0
        while i + 3 < chars.count {
            if chars[i].isASCII && chars[i].isNumber,
               chars[i + 1].isASCII && chars[i + 1].isNumber,
               chars[i + 2].isASCII && chars[i + 2].isNumber,
               chars[i + 3].isASCII && chars[i + 3].isNumber
            {
                let yearStr = String(chars[i...(i + 3)])
                if let parsed = Int(yearStr), (1900...2099).contains(parsed) {
                    return parsed
                }
            }
            i += 1
        }
        return nil
    }

    // MARK: - Private Network & Path Monitor Helpers

    private func ensurePathMonitorStarted() {
        guard enablePathMonitor else { return }
        lock.lock()
        if pathMonitorStarted {
            lock.unlock()
            return
        }
        pathMonitorStarted = true
        let monitor = NWPathMonitor()
        pathMonitor = monitor
        lock.unlock()

        monitor.pathUpdateHandler = { [weak self] path in
            self?.handleNetworkPathUpdate(path)
        }
        monitor.start(queue: pathMonitorQueue)
    }

    private func handleNetworkPathUpdate(_ path: NWPath) {
        let fingerprint = Self.pathFingerprint(for: path)
        lock.lock()
        guard let previous = lastPathFingerprint else {
            // Ignore first initial path callback.
            lastPathFingerprint = fingerprint
            lock.unlock()
            return
        }
        if previous != fingerprint {
            lastPathFingerprint = fingerprint
            apiCircuitOpenUntil = nil
            imageCircuitOpenUntil = nil
        }
        lock.unlock()
    }

    private static func pathFingerprint(for path: NWPath) -> String {
        let statusTag: String
        switch path.status {
        case .satisfied:
            statusTag = "satisfied"
        case .unsatisfied:
            statusTag = "unsatisfied"
        case .requiresConnection:
            statusTag = "requiresConnection"
        @unknown default:
            statusTag = "unknown"
        }
        let interfaces = path.availableInterfaces
            .map { "\($0.name):\($0.type)" }
            .sorted()
            .joined(separator: ",")
        return "\(statusTag)|\(interfaces)|exp:\(path.isExpensive)"
    }

    private func shouldAttemptDohFallback(for session: URLSession) -> Bool {
        if allowDohFallbackWithCustomProtocol {
            return true
        }
        return !Self.hasCustomProtocolClasses(session)
    }

    private static func hasCustomProtocolClasses(_ session: URLSession) -> Bool {
        guard let classes = session.configuration.protocolClasses, !classes.isEmpty else {
            return false
        }
        for cls in classes {
            let name = NSStringFromClass(cls)
            if !name.hasPrefix("NS")
                && !name.hasPrefix("_NS")
                && !name.hasPrefix("CF")
                && !name.hasPrefix("_CF")
            {
                return true
            }
        }
        return false
    }

    private func fetchViaDohFallback(
        request: URLRequest,
        host: String,
        timeoutSeconds: TimeInterval
    ) async -> (Data, HTTPURLResponse)? {
        let resolver = self.dohResolver
        let timeoutNs = UInt64(max(0.2, timeoutSeconds) * 1_000_000_000)

        return await withTaskGroup(of: (Data, HTTPURLResponse)?.self) { group in
            group.addTask {
                let ips = await resolver.resolveViaDohOnly(host: host)
                guard !ips.isEmpty, !Task.isCancelled else { return nil }
                return try? await resolver.fetchOverResolvedIp(
                    request: request,
                    ips: ips,
                    timeoutSeconds: timeoutSeconds
                )
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: timeoutNs)
                return nil
            }
            defer { group.cancelAll() }
            guard let first = await group.next() else { return nil }
            return first
        }
    }

    private static func performTimedRequest(
        _ request: URLRequest,
        session: URLSession,
        timeoutSeconds: TimeInterval
    ) async throws -> (Data, URLResponse) {
        try Task.checkCancellation()
        var timedRequest = request
        timedRequest.timeoutInterval = timeoutSeconds
        let timeoutNs = UInt64(max(0.1, timeoutSeconds) * 1_000_000_000)

        return try await withThrowingTaskGroup(of: (Data, URLResponse).self) { group in
            group.addTask {
                try await session.marcoData(for: timedRequest)
            }
            group.addTask {
                try await Task.sleep(nanoseconds: timeoutNs)
                throw URLError(.timedOut)
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else {
                throw CancellationError()
            }
            return first
        }
    }

    private static func normalizeMirrorBaseUrl(_ raw: String, officialBase: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        var candidate = trimmed
        if !candidate.contains("://") {
            candidate = "https://\(candidate)"
        }
        guard let comps = URLComponents(string: candidate),
              let scheme = comps.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = comps.host,
              !host.isEmpty
        else {
            return ""
        }
        while candidate.hasSuffix("/") {
            candidate.removeLast()
        }
        if candidate.lowercased() == officialBase.lowercased() {
            return ""
        }
        return candidate
    }
}

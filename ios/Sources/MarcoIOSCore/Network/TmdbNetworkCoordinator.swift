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

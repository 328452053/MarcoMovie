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
/// - 2.6s direct probe timeout + bounded DoH direct-IP & official `api.tmdb.org` fallback before tripping breaker
/// - Independent 2-minute reachability circuit breakers for `api.themoviedb.org` and `image.tmdb.org`
/// - Automatic circuit-breaker reset on network interface/status transitions via `NWPathMonitor`
public final class TmdbNetworkCoordinator: @unchecked Sendable {
    public static let shared = TmdbNetworkCoordinator()

    public static let coldStartProbeTimeoutSeconds: TimeInterval = 0.8
    public static let directProbeTimeoutSeconds: TimeInterval = 2.6
    public static let customMirrorTimeoutSeconds: TimeInterval = 3.0
    public static let circuitBreakerDurationSeconds: TimeInterval = 120.0

    private static let dohFallbackTimeoutSeconds: TimeInterval = 3.0
    private static let sharedImagesCacheLimit = 64
    private static let sharedImagesCacheTtlSeconds: TimeInterval = 900.0
    private static let sharedIncludeImageLanguage = "zh,cn,null,en,ja"
    private static let officialApiBaseUrl = "https://api.themoviedb.org"
    private static let officialApiBackupHost = "api.tmdb.org"
    private static let officialImageBaseUrl = "https://image.tmdb.org"
    private static let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"

    private static let seasonSuffixRegexes: [NSRegularExpression] = [
        try! NSRegularExpression(
            pattern: #"[\s·\-_:：\(\[\（【]*第\s*[一二三四五六七八九十百千万零两0-9]+\s*[季部][\s\)\]\）】]*$"#,
            options: []
        ),
        try! NSRegularExpression(
            pattern: #"[\s·\-_:：\(\[\（【]*Season\s*0?\d+[\s\)\]\）】]*$"#,
            options: [.caseInsensitive]
        ),
        try! NSRegularExpression(
            pattern: #"(?:[\s·\-_:：\(\[\（【]+|(?<=[\u4e00-\u9fff]))S0?\d+[\s\)\]\）】]*$"#,
            options: [.caseInsensitive]
        ),
    ]

    private struct CachedImagesJsonEntry: Sendable {
        let data: Data
        let storedAt: Date
    }

    private final class CoalescedTaskEntry<Value: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var completed = false
        private var abandoned = false
        private var result: Value?
        private var activeCallers = 1
        private var waiters: [(id: UUID, continuation: CheckedContinuation<Value?, Never>)] = []
        private var cancelledWaiterIds: Set<UUID> = []
        private var task: Task<Void, Never>?

        func tryJoin() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard !abandoned else { return false }
            activeCallers += 1
            return true
        }

        func start(_ work: @escaping @Sendable () async -> Value?) {
            let launched = Task<Void, Never> { [weak self] in
                let value = await work()
                self?.finish(with: value)
            }
            lock.lock()
            if completed || abandoned {
                lock.unlock()
                launched.cancel()
            } else {
                task = launched
                lock.unlock()
            }
        }

        func finish(with value: Value?) {
            lock.lock()
            guard !completed else {
                lock.unlock()
                return
            }
            completed = true
            result = value
            let pending = waiters
            waiters.removeAll()
            activeCallers = max(0, activeCallers - pending.count)
            task = nil
            lock.unlock()
            for waiter in pending {
                waiter.continuation.resume(returning: value)
            }
        }

        func cancelAll() {
            lock.lock()
            abandoned = true
            let activeTask = task
            task = nil
            let wasCompleted = completed
            completed = true
            let pending = waiters
            waiters.removeAll()
            activeCallers = 0
            lock.unlock()
            activeTask?.cancel()
            if !wasCompleted {
                for waiter in pending {
                    waiter.continuation.resume(returning: nil)
                }
            }
        }

        func wait() async -> Value? {
            let waiterId = UUID()
            return await withTaskCancellationHandler {
                await withCheckedContinuation { (cont: CheckedContinuation<Value?, Never>) in
                    lock.lock()
                    if completed {
                        let val = result
                        activeCallers = max(0, activeCallers - 1)
                        lock.unlock()
                        cont.resume(returning: val)
                        return
                    }
                    if cancelledWaiterIds.remove(waiterId) != nil || Task.isCancelled {
                        activeCallers = max(0, activeCallers - 1)
                        var taskToCancel: Task<Void, Never>?
                        if activeCallers == 0 {
                            abandoned = true
                            taskToCancel = task
                            task = nil
                        }
                        lock.unlock()
                        taskToCancel?.cancel()
                        cont.resume(returning: nil)
                        return
                    }
                    waiters.append((waiterId, cont))
                    lock.unlock()
                }
            } onCancel: {
                self.cancelWaiter(id: waiterId)
            }
        }

        private func cancelWaiter(id: UUID) {
            lock.lock()
            if let idx = waiters.firstIndex(where: { $0.id == id }) {
                let removed = waiters.remove(at: idx)
                activeCallers = max(0, activeCallers - 1)
                var taskToCancel: Task<Void, Never>?
                if activeCallers == 0 && !completed {
                    abandoned = true
                    taskToCancel = task
                    task = nil
                }
                lock.unlock()
                removed.continuation.resume(returning: nil)
                taskToCancel?.cancel()
                return
            }
            if !completed {
                cancelledWaiterIds.insert(id)
            }
            lock.unlock()
        }
    }

    private let lock = NSLock()
    private var apiCircuitOpenUntil: Date?
    private var imageCircuitOpenUntil: Date?
    private var _overrideApiMirror: String?
    private var _overrideImageMirror: String?
    private var imagesJsonCache: [String: CachedImagesJsonEntry] = [:]
    private var imagesJsonCacheOrder: [String] = []
    private var inFlightImagesTasks: [String: CoalescedTaskEntry<Data>] = [:]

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
        let imageEntries = Array(inFlightImagesTasks.values)
        inFlightImagesTasks.removeAll()
        lock.unlock()
        monitor?.cancel()
        for entry in imageEntries {
            entry.cancelAll()
        }
    }

    // MARK: - Runtime / Testing Mirror Overrides

    public var overrideApiMirror: String? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _overrideApiMirror
        }
        set {
            let entriesToCancel: [CoalescedTaskEntry<Data>]
            lock.lock()
            _overrideApiMirror = newValue
            imagesJsonCache.removeAll()
            imagesJsonCacheOrder.removeAll()
            entriesToCancel = Array(inFlightImagesTasks.values)
            inFlightImagesTasks.removeAll()
            lock.unlock()
            for entry in entriesToCancel {
                entry.cancelAll()
            }
        }
    }

    public var overrideImageMirror: String? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _overrideImageMirror
        }
        set {
            let entriesToCancel: [CoalescedTaskEntry<Data>]
            lock.lock()
            _overrideImageMirror = newValue
            imagesJsonCache.removeAll()
            imagesJsonCacheOrder.removeAll()
            entriesToCancel = Array(inFlightImagesTasks.values)
            inFlightImagesTasks.removeAll()
            lock.unlock()
            for entry in entriesToCancel {
                entry.cancelAll()
            }
        }
    }

    public func setMirrorOverrides(apiMirror: String? = nil, imageMirror: String? = nil) {
        let entriesToCancel: [CoalescedTaskEntry<Data>]
        lock.lock()
        _overrideApiMirror = apiMirror
        _overrideImageMirror = imageMirror
        imagesJsonCache.removeAll()
        imagesJsonCacheOrder.removeAll()
        entriesToCancel = Array(inFlightImagesTasks.values)
        inFlightImagesTasks.removeAll()
        lock.unlock()
        for entry in entriesToCancel {
            entry.cancelAll()
        }
    }

    public func clearMirrorOverrides() {
        let entriesToCancel: [CoalescedTaskEntry<Data>]
        lock.lock()
        _overrideApiMirror = nil
        _overrideImageMirror = nil
        imagesJsonCache.removeAll()
        imagesJsonCacheOrder.removeAll()
        entriesToCancel = Array(inFlightImagesTasks.values)
        inFlightImagesTasks.removeAll()
        lock.unlock()
        for entry in entriesToCancel {
            entry.cancelAll()
        }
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
        let imageEntriesToCancel: [CoalescedTaskEntry<Data>]
        lock.lock()
        apiCircuitOpenUntil = nil
        imageCircuitOpenUntil = nil
        imagesJsonCache.removeAll()
        imagesJsonCacheOrder.removeAll()
        imageEntriesToCancel = Array(inFlightImagesTasks.values)
        inFlightImagesTasks.removeAll()
        lock.unlock()
        for entry in imageEntriesToCancel {
            entry.cancelAll()
        }
    }

    // MARK: - Coordinated API & Image Fetches

    /// Fetches TMDB API JSON payload with custom mirror routing, 2.6s direct fetch, DoH direct-IP +
    /// official `api.tmdb.org` backup-domain fallback before tripping the 2-minute `.api` circuit breaker,
    /// and 0ms short-circuit when the `.api` circuit is already open.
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

            let canUseDoh = shouldAttemptDohFallback(for: session)
            let directHost = directUrl.host?.lowercased() ?? ""
            let backupUrl: URL? = (directHost == TmdbHostKind.api.officialHost)
                ? Self.makeBackupApiUrl(from: directUrl)
                : nil
            let eligible = Self.isFallbackEligibleError(error) || allowDohFallbackWithCustomProtocol

            if eligible && (canUseDoh || backupUrl != nil) {
                let directRequest = req
                let recoveredData: Data? = await withTaskGroup(of: Data?.self) { group in
                    if canUseDoh && !directHost.isEmpty {
                        group.addTask { [self] in
                            guard let (fallbackData, fallbackHttp) = await self.fetchViaDohFallback(
                                request: directRequest,
                                host: directHost,
                                connectTimeoutSeconds: Self.dohFallbackTimeoutSeconds
                            ), (200...299).contains(fallbackHttp.statusCode) else {
                                return nil
                            }
                            return fallbackData
                        }
                    }

                    if let backupUrl = backupUrl {
                        group.addTask { [self] in
                            var backupReq = URLRequest(
                                url: backupUrl,
                                cachePolicy: .reloadIgnoringLocalCacheData,
                                timeoutInterval: Self.directProbeTimeoutSeconds
                            )
                            backupReq.httpMethod = "GET"
                            backupReq.setValue(Self.desktopUserAgent, forHTTPHeaderField: "User-Agent")
                            backupReq.setValue("application/json", forHTTPHeaderField: "Accept")

                            do {
                                let (backupData, backupResp) = try await Self.performTimedRequest(
                                    backupReq,
                                    session: session,
                                    timeoutSeconds: Self.directProbeTimeoutSeconds
                                )
                                if let http = backupResp as? HTTPURLResponse,
                                   (200...299).contains(http.statusCode)
                                {
                                    return backupData
                                }
                                return nil
                            } catch is CancellationError {
                                return nil
                            } catch {
                                guard !Task.isCancelled, canUseDoh else { return nil }
                                guard let (dohBackupData, dohBackupHttp) = await self.fetchViaDohFallback(
                                    request: backupReq,
                                    host: Self.officialApiBackupHost,
                                    connectTimeoutSeconds: Self.dohFallbackTimeoutSeconds
                                ), (200...299).contains(dohBackupHttp.statusCode) else {
                                    return nil
                                }
                                return dohBackupData
                            }
                        }
                    }

                    while let outcome = await group.next() {
                        if let validData = outcome {
                            group.cancelAll()
                            return validData
                        }
                    }
                    return nil
                }

                if let recoveredData = recoveredData {
                    recordSuccess(for: .api)
                    return recoveredData
                }
            }

            if !Task.isCancelled {
                recordFailure(for: .api)
            }
            return nil
        }
    }

    /// Fetches a TMDB image after normalizing it to `preferredSize` and swapping to any configured
    /// custom image mirror, applying a 2.6s direct fetch, DoH direct-IP fallback before tripping the
    /// 2-minute `.image` circuit breaker, and 0ms short-circuit when the `.image` circuit is already open.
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

                let eligible = Self.isFallbackEligibleError(error) || allowDohFallbackWithCustomProtocol
                if eligible && shouldAttemptDohFallback(for: session) {
                    if let (fallbackData, fallbackHttp) = await fetchViaDohFallback(
                        request: req,
                        host: TmdbHostKind.image.officialHost,
                        connectTimeoutSeconds: Self.dohFallbackTimeoutSeconds
                    ) {
                        if (200...299).contains(fallbackHttp.statusCode), !fallbackData.isEmpty {
                            recordSuccess(for: .image)
                            return (fallbackData, fallbackHttp)
                        }
                    }
                }

                if !Task.isCancelled {
                    recordFailure(for: .image)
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

    // MARK: - Shared TMDB `/images` Cache & Clean Textless Key-Art Selection

    /// Strips trailing season / installment suffixes (`第二季`, `第2部`, `Season 2`, `S2`, etc.)
    /// to derive the parent series title for TMDB fallback lookup. Returns `nil` if no suffix matched.
    public static func stripSeasonSuffix(from title: String) -> String? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        var candidate = trimmed
        var strippedAny = false
        for regex in seasonSuffixRegexes {
            let range = NSRange(candidate.startIndex..., in: candidate)
            if let match = regex.firstMatch(in: candidate, options: [], range: range),
               let swiftRange = Range(match.range, in: candidate)
            {
                let updated = String(candidate[..<swiftRange.lowerBound])
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-–—_:：·")))
                if !updated.isEmpty && updated != candidate {
                    candidate = updated
                    strippedAny = true
                    break
                }
            }
        }
        guard strippedAny, !candidate.isEmpty, candidate != trimmed else {
            return nil
        }
        return candidate
    }

    /// Fetches and caches TMDB `/3/search/multi` + `/3/{movie|tv}/{id}/images` JSON once across
    /// both ClearLogo (`logos[]`) and Clean Textless Key-Art (`posters[]` / `backdrops[]`) callers,
    /// with 64-entry 15-minute bounded LRU memory caching, in-flight coalescing, origin metadata
    /// propagation (`_marco_original_language`, `_marco_origin_country`), and season-suffix fallback.
    public func fetchSharedImagesJson(
        title: String,
        year: String? = nil,
        apiKey: String,
        session: URLSession,
        storage: IOSStorageManager = .shared
    ) async -> [String: Any]? {
        await fetchSharedImagesJsonInternal(
            title: title,
            year: year,
            apiKey: apiKey,
            session: session,
            storage: storage,
            includeImageLanguage: Self.sharedIncludeImageLanguage
        )
    }

    private func fetchSharedImagesJsonInternal(
        title: String,
        year: String?,
        apiKey: String,
        session: URLSession,
        storage: IOSStorageManager,
        includeImageLanguage: String
    ) async -> [String: Any]? {
        if Task.isCancelled { return nil }
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty,
              canAttemptApi(storage: storage)
        else {
            return nil
        }

        let cleaned = EpisodeScraperService.cleanSeriesTitle(title)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveTitle = cleaned.isEmpty ? title.trimmingCharacters(in: .whitespacesAndNewlines) : cleaned
        guard !effectiveTitle.isEmpty else { return nil }

        let normTitleRaw = CuratedDiscoveryService.normalizeMatchKey(effectiveTitle)
        let normTitle = normTitleRaw.isEmpty ? effectiveTitle.lowercased() : normTitleRaw
        let yearKey = Self.extractFourDigitYear(year).map(String.init) ?? ""
        let apiBase = effectiveApiBaseUrl(storage: storage).lowercased()
        let cacheKey = "\(apiBase)|\(normTitle)|\(yearKey)"

        if let cachedData = readSharedImagesCache(forKey: cacheKey) {
            return (try? JSONSerialization.jsonObject(with: cachedData)) as? [String: Any]
        }

        let sharedEntry: CoalescedTaskEntry<Data>
        let shouldStart: Bool
        lock.lock()
        if let existing = inFlightImagesTasks[cacheKey], existing.tryJoin() {
            sharedEntry = existing
            shouldStart = false
        } else {
            let newEntry = CoalescedTaskEntry<Data>()
            inFlightImagesTasks[cacheKey] = newEntry
            sharedEntry = newEntry
            shouldStart = true
        }
        lock.unlock()

        if shouldStart {
            sharedEntry.start { [weak self] in
                guard let self = self else { return nil }
                defer { self.removeInFlightImagesTask(forKey: cacheKey, entry: sharedEntry) }

                let primaryData = await self.performSearchAndFetchImages(
                    queryTitle: effectiveTitle,
                    year: year,
                    apiKey: trimmedKey,
                    session: session,
                    storage: storage,
                    includeImageLanguage: includeImageLanguage
                )
                guard !Task.isCancelled else { return nil }

                let primaryRoot = primaryData.flatMap {
                    (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any]
                }
                let primaryLogosEmpty = ((primaryRoot?["logos"] as? [[String: Any]]) ?? []).isEmpty

                var finalData: Data? = primaryData

                if (primaryData == nil || primaryLogosEmpty),
                   let parentTitle = Self.stripSeasonSuffix(from: effectiveTitle),
                   !Task.isCancelled
                {
                    if let parentData = await self.performSearchAndFetchImages(
                        queryTitle: parentTitle,
                        year: nil,
                        apiKey: trimmedKey,
                        session: session,
                        storage: storage,
                        includeImageLanguage: includeImageLanguage
                    ) {
                        if var mergedRoot = primaryRoot,
                           let parentRoot = (try? JSONSerialization.jsonObject(with: parentData)) as? [String: Any]
                        {
                            let parentLogos = (parentRoot["logos"] as? [[String: Any]]) ?? []
                            if !parentLogos.isEmpty {
                                mergedRoot["logos"] = parentLogos
                            }
                            if ((mergedRoot["posters"] as? [[String: Any]]) ?? []).isEmpty,
                               let parentPosters = parentRoot["posters"] as? [[String: Any]],
                               !parentPosters.isEmpty
                            {
                                mergedRoot["posters"] = parentPosters
                            }
                            if ((mergedRoot["backdrops"] as? [[String: Any]]) ?? []).isEmpty,
                               let parentBackdrops = parentRoot["backdrops"] as? [[String: Any]],
                               !parentBackdrops.isEmpty
                            {
                                mergedRoot["backdrops"] = parentBackdrops
                            }
                            let curOrigLang = (mergedRoot["_marco_original_language"] as? String) ?? ""
                            if curOrigLang.isEmpty,
                               let parentOrigLang = parentRoot["_marco_original_language"] as? String,
                               !parentOrigLang.isEmpty
                            {
                                mergedRoot["_marco_original_language"] = parentOrigLang
                            }
                            let curCountries = (mergedRoot["_marco_origin_country"] as? [String]) ?? []
                            if curCountries.isEmpty,
                               let parentCountries = parentRoot["_marco_origin_country"] as? [String],
                               !parentCountries.isEmpty
                            {
                                mergedRoot["_marco_origin_country"] = parentCountries
                            }
                            if let mergedData = try? JSONSerialization.data(withJSONObject: mergedRoot) {
                                finalData = mergedData
                            }
                        } else {
                            finalData = parentData
                        }
                    }
                }

                guard let dataToStore = finalData else { return nil }
                self.writeSharedImagesCache(dataToStore, forKey: cacheKey)
                return dataToStore
            }
        }

        let resolvedData = await sharedEntry.wait()
        guard !Task.isCancelled, let data = resolvedData else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private func performSearchAndFetchImages(
        queryTitle: String,
        year: String?,
        apiKey: String,
        session: URLSession,
        storage: IOSStorageManager,
        includeImageLanguage: String
    ) async -> Data? {
        guard !Task.isCancelled,
              var searchComps = URLComponents(string: "\(Self.officialApiBaseUrl)/3/search/multi")
        else {
            return nil
        }
        searchComps.queryItems = [
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "query", value: queryTitle),
            URLQueryItem(name: "language", value: "zh-CN"),
            URLQueryItem(name: "include_adult", value: "false"),
        ]
        guard let searchUrlString = searchComps.url?.absoluteString else { return nil }

        guard let searchData = await self.fetchApiData(
            urlString: searchUrlString,
            session: session,
            storage: storage
        ), !Task.isCancelled else {
            return nil
        }

        guard let match = Self.pickBestMultiSearchMatch(
            from: searchData,
            title: queryTitle,
            year: year
        ) else {
            return nil
        }

        guard var imagesComps = URLComponents(
            string: "\(Self.officialApiBaseUrl)/3/\(match.mediaType)/\(match.id)/images"
        ) else {
            return nil
        }
        imagesComps.queryItems = [
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "include_image_language", value: includeImageLanguage),
        ]
        guard let imagesUrlString = imagesComps.url?.absoluteString else { return nil }

        guard let imagesData = await self.fetchApiData(
            urlString: imagesUrlString,
            session: session,
            storage: storage
        ), !Task.isCancelled else {
            return nil
        }

        guard var root = (try? JSONSerialization.jsonObject(with: imagesData)) as? [String: Any] else {
            return nil
        }
        root["_marco_original_language"] = match.originalLanguage
        root["_marco_origin_country"] = match.originCountries
        return (try? JSONSerialization.data(withJSONObject: root)) ?? imagesData
    }

    private func readSharedImagesCache(forKey key: String) -> Data? {
        let now = Date()
        lock.lock()
        defer { lock.unlock() }
        guard let entry = imagesJsonCache[key] else { return nil }
        if now.timeIntervalSince(entry.storedAt) >= Self.sharedImagesCacheTtlSeconds {
            imagesJsonCache.removeValue(forKey: key)
            imagesJsonCacheOrder.removeAll { $0 == key }
            return nil
        }
        imagesJsonCacheOrder.removeAll { $0 == key }
        imagesJsonCacheOrder.append(key)
        return entry.data
    }

    private func writeSharedImagesCache(_ data: Data, forKey key: String) {
        let now = Date()
        lock.lock()
        defer { lock.unlock() }
        imagesJsonCache[key] = CachedImagesJsonEntry(data: data, storedAt: now)
        imagesJsonCacheOrder.removeAll { $0 == key }
        imagesJsonCacheOrder.append(key)
        while imagesJsonCacheOrder.count > Self.sharedImagesCacheLimit {
            let oldest = imagesJsonCacheOrder.removeFirst()
            imagesJsonCache.removeValue(forKey: oldest)
        }
    }

    private func removeInFlightImagesTask(forKey key: String, entry: CoalescedTaskEntry<Data>) {
        lock.lock()
        if let existing = inFlightImagesTasks[key], existing === entry {
            inFlightImagesTasks.removeValue(forKey: key)
        }
        lock.unlock()
    }

    /// Pure, deterministic selector for clean textless TMDB key-art (`posters` & `backdrops`)
    /// with strict portrait orientation gating:
    /// - When `preferPortrait == true`: strictly selects portrait posters (`textlessPosters` ->
    ///   `taggedPosters` ordered by `zh`/`cn` -> `en` -> other), NEVER falling back to horizontal backdrops.
    /// - When `preferPortrait == false`: prefers landscape backdrops (`textlessBackdrops` ->
    ///   `taggedBackdrops`), falling back to `textlessPosters` only if no backdrops exist.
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
            if let best = pickBestTaggedCandidate(in: taggedPosters) {
                return best.filePath
            }
            return nil
        } else {
            if let best = pickHighestQualityCandidate(in: textlessBackdrops) {
                return best.filePath
            }
            if let best = pickBestTaggedCandidate(in: taggedBackdrops) {
                return best.filePath
            }
            if let best = pickHighestQualityCandidate(in: textlessPosters) {
                return best.filePath
            }
            return nil
        }
    }

    /// Queries TMDB `/3/search/multi` + `/3/{movie|tv}/{id}/images?include_image_language=zh,cn,null,en,ja`
    /// via the shared `/images` cache and returns a `/t/p/w1280` clean textless key-art URL
    /// (mirror-rewritten when configured). Immediately returns `nil` in 0ms when `apiKey` is empty
    /// or either `.api`/`.image` circuit is open.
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

        guard let imagesRoot = await fetchSharedImagesJson(
            title: title,
            year: year,
            apiKey: trimmedKey,
            session: session,
            storage: storage
        ), !Task.isCancelled else {
            return nil
        }

        guard let filePath = Self.selectBestTextlessKeyArtPath(
            fromImagesJson: imagesRoot,
            preferPortrait: preferPortrait
        ) else {
            return nil
        }

        // Normalize strictly to `/t/p/w1280` (never `/original/`) + custom mirror rewrite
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

    private struct MultiSearchMatch {
        let mediaType: String
        let id: Int
        let originalLanguage: String
        let originCountries: [String]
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
            let explicitAspect = (entry["aspect_ratio"] as? NSNumber)?.doubleValue ?? 0.0

            // Strict orientation filter whenever geometry metadata is provided
            if isBackdrop {
                if width > 0 && height > 0 {
                    guard width > height else { continue }
                } else if explicitAspect > 0.0 {
                    guard explicitAspect > 1.0 else { continue }
                }
            } else {
                if width > 0 && height > 0 {
                    guard height > width else { continue }
                } else if explicitAspect > 0.0 {
                    guard explicitAspect < 1.0 else { continue }
                }
            }

            let pixels = Double(width) * Double(height)
            let cappedPixels = min(pixels, pixelCap)
            let resolutionScore: Double = (cappedPixels / pixelCap) * 40.0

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
    ) -> MultiSearchMatch? {
        guard let decoded = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let results = decoded["results"] as? [[String: Any]]
        else {
            return nil
        }

        let targetYear = extractFourDigitYear(year)
        var best: (match: MultiSearchMatch, score: Double)?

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
                let origLang = ((item["original_language"] as? String) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                let originCountries = ((item["origin_country"] as? [String]) ?? [])
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
                    .filter { !$0.isEmpty }
                let match = MultiSearchMatch(
                    mediaType: mediaType,
                    id: id,
                    originalLanguage: origLang,
                    originCountries: originCountries
                )
                best = (match, totalScore)
            }
        }

        return best?.match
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

    private static func makeBackupApiUrl(from originalUrl: URL) -> URL? {
        guard var comps = URLComponents(url: originalUrl, resolvingAgainstBaseURL: false) else {
            return nil
        }
        comps.scheme = "https"
        comps.host = officialApiBackupHost
        return comps.url
    }

    private static func isFallbackEligibleError(_ error: Error) -> Bool {
        if error is CancellationError { return false }
        if ResilientHttpClient.isDnsResolutionError(error) {
            return true
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cancelled, .notConnectedToInternet:
                return false
            case .timedOut,
                 .cannotConnectToHost,
                 .networkConnectionLost,
                 .cannotFindHost,
                 .dnsLookupFailed,
                 .secureConnectionFailed,
                 .serverCertificateHasBadDate,
                 .serverCertificateUntrusted,
                 .serverCertificateHasUnknownRoot,
                 .serverCertificateNotYetValid,
                 .clientCertificateRejected,
                 .clientCertificateRequired,
                 .cannotLoadFromNetwork:
                return true
            default:
                return false
            }
        }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case NSURLErrorCancelled, NSURLErrorNotConnectedToInternet:
                return false
            case NSURLErrorTimedOut,
                 NSURLErrorCannotConnectToHost,
                 NSURLErrorNetworkConnectionLost,
                 NSURLErrorCannotFindHost,
                 NSURLErrorDNSLookupFailed,
                 NSURLErrorSecureConnectionFailed,
                 NSURLErrorServerCertificateHasBadDate,
                 NSURLErrorServerCertificateUntrusted,
                 NSURLErrorServerCertificateHasUnknownRoot,
                 NSURLErrorServerCertificateNotYetValid,
                 NSURLErrorClientCertificateRejected,
                 NSURLErrorClientCertificateRequired,
                 NSURLErrorCannotLoadFromNetwork:
                return true
            default:
                return false
            }
        }
        return false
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
        connectTimeoutSeconds: TimeInterval
    ) async -> (Data, HTTPURLResponse)? {
        guard !Task.isCancelled else { return nil }
        let resolver = self.dohResolver
        // Step 1: DoH resolution has its own independent bounded 1.5s cap (`DohResolver.dohOnlyTotalCapSeconds`).
        let ips = await resolver.resolveViaDohOnly(host: host)
        guard !ips.isEmpty, !Task.isCancelled else { return nil }

        // Step 2: Direct-IP TLS/HTTP fetch gets its full dedicated connect/read timeout budget.
        let timeoutNs = UInt64(max(0.2, connectTimeoutSeconds) * 1_000_000_000)
        return await withTaskGroup(of: (Data, HTTPURLResponse)?.self) { group in
            group.addTask {
                try? await resolver.fetchOverResolvedIp(
                    request: request,
                    ips: ips,
                    timeoutSeconds: connectTimeoutSeconds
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

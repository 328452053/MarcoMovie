// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// Pure-core thread-safe playback stream prewarmer and in-flight resolution deduplicator.
/// Pre-resolves `ResolvedPlayback` streams (and warms `LocalHeaderProxyServer` loopback RAM buffers)
/// with a bounded LRU cache (default 16 entries, 120s TTL) so detail mini-players and fullscreen
/// players share a single resolution and start playback with zero redundant network hops.
public final class PlaybackStreamPrewarmer: @unchecked Sendable {
    public static let shared = PlaybackStreamPrewarmer()

    public static let defaultTTLSeconds: TimeInterval = 120.0
    public static let defaultMaxEntries: Int = 16

    private struct CachedEntry {
        let playback: ResolvedPlayback
        let storedAt: Date
    }

    private struct InFlightEntry {
        let token: UUID
        let task: Task<ResolvedPlayback?, Never>
    }

    private let ttlSeconds: TimeInterval
    private let maxEntries: Int
    private let lock = NSLock()
    private var cache: [String: CachedEntry] = [:]
    private var lruOrder: [String] = []
    private var inFlight: [String: InFlightEntry] = [:]

    public init(
        ttlSeconds: TimeInterval = PlaybackStreamPrewarmer.defaultTTLSeconds,
        maxEntries: Int = PlaybackStreamPrewarmer.defaultMaxEntries
    ) {
        self.ttlSeconds = max(1.0, ttlSeconds)
        self.maxEntries = max(1, maxEntries)
    }

    deinit {
        invalidateAll()
    }

    public static func makeKey(siteKey: String, lineId: String, episodeUrl: String) -> String {
        let cleanSite = siteKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanLine = lineId.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanUrl = episodeUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(cleanSite)|\(cleanLine)|\(cleanUrl)"
    }

    public func makeKey(siteKey: String, lineId: String, episodeUrl: String) -> String {
        Self.makeKey(siteKey: siteKey, lineId: lineId, episodeUrl: episodeUrl)
    }

    /// Launches a deduplicated background task to pre-resolve `episode` via `cmsClient`, caches the
    /// resulting `ResolvedPlayback`, and warms `headerProxy` RAM when a proxy session is registered.
    public func prewarm(
        site: CmsSite,
        line: CmsLine,
        episode: CmsEpisode,
        cmsClient: CmsClient,
        parses: [CmsParse] = [],
        storage: IOSStorageManager? = nil,
        headerProxy: LocalHeaderProxyServer? = nil,
        rangeProxy: NetdiskRangeProxyServer? = nil
    ) {
        let trimmedUrl = episode.url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedUrl.isEmpty else { return }

        let key = Self.makeKey(siteKey: site.key, lineId: line.id, episodeUrl: episode.url)
        let now = Date()

        lock.lock()
        if let existing = cache[key] {
            if now.timeIntervalSince(existing.storedAt) <= ttlSeconds {
                touchLruLocked(key)
                lock.unlock()
                return
            }
            removeCacheLocked(key)
        }
        if inFlight[key] != nil {
            lock.unlock()
            return
        }

        let token = UUID()
        let task = Task<ResolvedPlayback?, Never> { [weak self] in
            guard !Task.isCancelled else {
                self?.clearInFlight(key: key, token: token)
                return nil
            }
            do {
                let resolved = try await cmsClient.resolvePlayableStream(
                    site: site,
                    lineName: line.name,
                    episode: episode,
                    parses: parses,
                    storage: storage,
                    headerProxy: headerProxy,
                    rangeProxy: rangeProxy
                )
                guard !Task.isCancelled else {
                    self?.clearInFlight(key: key, token: token)
                    return nil
                }
                self?.storeCached(key: key, playback: resolved)
                if let sessionId = resolved.headerProxySessionId,
                   !sessionId.isEmpty,
                   let proxy = headerProxy
                {
                    await proxy.prewarmSession(sessionId)
                }
                self?.clearInFlight(key: key, token: token)
                return resolved
            } catch {
                self?.clearInFlight(key: key, token: token)
                return nil
            }
        }
        inFlight[key] = InFlightEntry(token: token, task: task)
        lock.unlock()
    }

    /// Returns a fresh cached `ResolvedPlayback` immediately (`0ms`), or awaits a deduplicated
    /// in-flight prewarm task up to `timeoutSeconds` without cancelling shared background work.
    public func takeOrAwaitPrewarmed(
        siteKey: String,
        lineId: String,
        episodeUrl: String,
        timeoutSeconds: TimeInterval = 3.0
    ) async -> ResolvedPlayback? {
        let key = Self.makeKey(siteKey: siteKey, lineId: lineId, episodeUrl: episodeUrl)
        let now = Date()

        let activeTask: Task<ResolvedPlayback?, Never>?
        lock.lock()
        if let existing = cache[key] {
            if now.timeIntervalSince(existing.storedAt) <= ttlSeconds {
                touchLruLocked(key)
                lock.unlock()
                return existing.playback
            }
            removeCacheLocked(key)
        }
        activeTask = inFlight[key]?.task
        lock.unlock()

        guard let task = activeTask else {
            return nil
        }

        let clampedTimeout = max(0.05, timeoutSeconds)
        return await withTaskGroup(of: ResolvedPlayback?.self) { group in
            group.addTask {
                await task.value
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(clampedTimeout * 1_000_000_000))
                return nil
            }
            defer { group.cancelAll() }
            if let first = await group.next() {
                if let resolved = first {
                    return resolved
                }
                return self.cachedPlayback(siteKey: siteKey, lineId: lineId, episodeUrl: episodeUrl)
            }
            return nil
        }
    }

    /// Synchronously returns a fresh cached `ResolvedPlayback` if present and within TTL.
    public func cachedPlayback(siteKey: String, lineId: String, episodeUrl: String) -> ResolvedPlayback? {
        let key = Self.makeKey(siteKey: siteKey, lineId: lineId, episodeUrl: episodeUrl)
        let now = Date()
        lock.lock()
        defer { lock.unlock() }
        guard let existing = cache[key] else {
            return nil
        }
        if now.timeIntervalSince(existing.storedAt) > ttlSeconds {
            removeCacheLocked(key)
            return nil
        }
        touchLruLocked(key)
        return existing.playback
    }

    /// Cancels all in-flight prewarm tasks and clears all cached playback entries.
    public func invalidateAll() {
        lock.lock()
        let activeTasks = inFlight.values.map(\.task)
        inFlight.removeAll()
        cache.removeAll()
        lruOrder.removeAll()
        lock.unlock()

        for task in activeTasks {
            task.cancel()
        }
    }

    public func cachedEntryCount() -> Int {
        let now = Date()
        lock.lock()
        defer { lock.unlock() }
        purgeExpiredLocked(now: now)
        return cache.count
    }

    // MARK: - Private Cache & In-Flight State Helpers

    private func storeCached(key: String, playback: ResolvedPlayback) {
        let now = Date()
        lock.lock()
        defer { lock.unlock() }
        purgeExpiredLocked(now: now)
        cache[key] = CachedEntry(playback: playback, storedAt: now)
        touchLruLocked(key)
        while lruOrder.count > maxEntries {
            let evicted = lruOrder.removeFirst()
            cache.removeValue(forKey: evicted)
        }
    }

    private func clearInFlight(key: String, token: UUID) {
        lock.lock()
        if let current = inFlight[key], current.token == token {
            inFlight.removeValue(forKey: key)
        }
        lock.unlock()
    }

    private func touchLruLocked(_ key: String) {
        if let idx = lruOrder.firstIndex(of: key) {
            lruOrder.remove(at: idx)
        }
        lruOrder.append(key)
    }

    private func removeCacheLocked(_ key: String) {
        cache.removeValue(forKey: key)
        lruOrder.removeAll { $0 == key }
    }

    private func purgeExpiredLocked(now: Date) {
        var expiredKeys: [String] = []
        for (key, entry) in cache where now.timeIntervalSince(entry.storedAt) > ttlSeconds {
            expiredKeys.append(key)
        }
        for key in expiredKeys {
            removeCacheLocked(key)
        }
    }
}

// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Central App State Coordinator, 5-Tap Privacy Guard & Ed25519 AI Lab Verifier

import CryptoKit
import Foundation
import MarcoIOSCore
import UIKit

// MARK: - State Broadcast Notifications

public extension Notification.Name {
    static let marcoStateDidChange = Notification.Name("com.pilipala.marcoMovie.stateDidChange")
    static let marcoSiteDidChange = Notification.Name("com.pilipala.marcoMovie.siteDidChange")
    static let marcoPrivacyDidChange = Notification.Name("com.pilipala.marcoMovie.privacyDidChange")
    static let marcoThemeDidChange = Notification.Name("com.pilipala.marcoMovie.themeDidChange")
    static let marcoDownloadsDidChange = Notification.Name("com.pilipala.marcoMovie.downloadsDidChange")
    static let marcoDockVisibilityDidChange = Notification.Name("com.pilipala.marcoMovie.dockVisibilityDidChange")
}

// MARK: - Ed25519 AI Lab Passcode Verifier (MMAILAB1)

public struct AiLabPasscodeClaims: Equatable, Sendable {
    public let rawToken: String
    public let subject: String
    public let platform: String
    public let expiresAtUnix: Int64?
    public let experimentalOAuth: Bool

    public var isExpired: Bool {
        guard let exp = expiresAtUnix, exp > 0 else { return false }
        return Int64(Date().timeIntervalSince1970) > exp
    }
}

private enum AppAiLabPasscodeHelper {
    static let keychainAccount = "marco_ai_lab_token_v1"

    static func verify(_ rawInput: String) -> Result<AiLabPasscodeClaims, MarcoError> {
        let result = MarcoIOSCore.AiLabPasscodeVerifier.verify(rawInput, targetPlatform: "ios")
        guard result.isValid, let payload = result.payload else {
            return .failure(.invalidFormat(result.messageZh))
        }
        let exp: Int64? = payload.expiresAtEpochSec > 0 ? payload.expiresAtEpochSec : nil
        let claims = AiLabPasscodeClaims(
            rawToken: result.canonicalToken,
            subject: payload.tag.isEmpty ? "AI Lab Member" : payload.tag,
            platform: payload.platform.isEmpty ? "ios" : payload.platform,
            expiresAtUnix: exp,
            experimentalOAuth: payload.experimentalOAuth
        )
        return .success(claims)
    }
}

// MARK: - Central Application State Store

@MainActor
public final class AppStateStore {
    public static let shared = AppStateStore()

    public let storage: IOSStorageManager
    public let cmsClient: CmsClient
    public let webDavSync: WebDavSyncService
    public private(set) var lanServer: LanConfigServer
    public let danmuService: DanmuService
    public let downloadManager: DownloadManager
    public let castService: CastService
    public let aiService: AiService
    public let appUpdateService: AppUpdateService
    public let netdiskService: NetdiskService
    public let personalNetdiskLibrary: PersonalNetdiskLibrary
    public let headerProxy: LocalHeaderProxyServer
    public let rangeProxy: NetdiskRangeProxyServer

    public private(set) var lastMigrationReport: LegacyMigrationReport?
    public private(set) var config: CmsConfig = CmsConfig()
    public private(set) var activeSite: CmsSite?
    public private(set) var isPrivacySpaceUnlocked: Bool = false
    /// Cached home videos for the currently active site so Search zero-state (`本源热播`) renders immediately.
    public var activeSiteHomeVideos: [CmsVideo] = []
    #if DEBUG || targetEnvironment(simulator)
    public var isSimulatorDemoMode: Bool = false
    #else
    public var isSimulatorDemoMode: Bool {
        get { false }
        set {}
    }
    #endif
    public private(set) var cachedAiLabClaims: AiLabPasscodeClaims?
    public private(set) var latestDownloadProgress: [String: DownloadProgressEvent] = [:]

    /// Optional biometric unlock preference stored in `UserDefaults`.
    private static let biometricEnabledDefaultsKey = "marco_ios_privacy_biometric_enabled"
    public static let logoTapWindowSeconds: TimeInterval = 1.8
    public static let requiredLogoTaps = 5

    private var logoTapTimestamps: [TimeInterval] = []
    private var autoSyncTask: Task<Void, Never>?
    private var isAutoSyncRunning = false

    private init() {
        let storage = IOSStorageManager.shared
        self.storage = storage
        self.cmsClient = CmsClient()
        self.webDavSync = WebDavSyncService(storage: storage)
        self.lanServer = LanConfigServer(
            storage: storage,
            syncService: self.webDavSync,
            cmsClient: self.cmsClient
        )
        self.danmuService = DanmuService()
        self.castService = CastService()
        self.aiService = AiService(storage: storage)
        self.appUpdateService = AppUpdateService()
        self.netdiskService = NetdiskService()
        self.personalNetdiskLibrary = PersonalNetdiskLibrary(storage: storage)
        self.headerProxy = LocalHeaderProxyServer()
        self.rangeProxy = NetdiskRangeProxyServer()
        self.downloadManager = DownloadManager(storage: storage)

        bootstrap()
    }

    // MARK: - Bootstrapping & Lifecycle

    private func bootstrap() {
        // 1. Wire WKWebView headless media sniffer into CmsClient for web-sniff play URLs.
        cmsClient.setWebSniffer { url, headers, rules, ads, timeoutMs in
            let mappedRules: [WebSniffRule] = rules.map { rule in
                WebSniffRule(
                    hosts: rule.hosts,
                    regex: rule.regex,
                    exclude: rule.exclude,
                    clickScript: rule.combinedClickScript
                )
            }
            guard let sniffed = await HeadlessMediaWebSniffer.sniff(
                urlString: url,
                headers: headers,
                timeoutMs: timeoutMs,
                rules: mappedRules,
                ads: ads
            ) else {
                return nil
            }
            return (url: sniffed.url, headers: sniffed.headers)
        }

        // 2. Run idempotent zero-loss Flutter v0.8.7 migration on first native launch.
        lastMigrationReport = LegacyFlutterMigrator.migrateIfNeeded(into: storage)

        // 2b. Prewarm hot Keychain entries (and negative misses) in background to avoid main-thread Mach IPC storms.
        storage.prewarmKeychainCacheInBackground()

        // 3. Apply persisted theme mode across UIKit appearance system.
        applyStoredTheme(animated: false)

        // 4. Hydrate cached AI Lab passcode status from Keychain.
        reloadAiLabClaims()

        // 5. Wire download progress broadcast to NotificationCenter.
        Task {
            await downloadManager.setProgressHandler { event in
                Task { @MainActor in
                    AppStateStore.shared.handleDownloadProgress(event)
                }
            }
        }

        // 6. Wire LAN config server callbacks.
        configureLanServerCallbacks(lanServer)

        // 7. Load merged CMS config (with site overrides applied) & active site without redundant cold-start broadcast.
        reloadConfig(postNotification: false)

        // 7b. Refresh cached netdisk count on external state changes (skip when reloadConfig/sync already refreshed it).
        NotificationCenter.default.addObserver(
            forName: .marcoStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] note in
            if (note.userInfo?["netdiskCountRefreshed"] as? Bool) == true {
                return
            }
            Task { @MainActor [weak self] in
                self?.refreshCachedNetdiskCount()
            }
        }

        // 8. Trigger debounced startup WebDAV auto-sync when enabled.
        scheduleAutoSyncIfEnabled(delaySeconds: 1.5)
    }

    public func handleSceneDidBecomeActive() {
        let storageRef = storage
        Task.detached(priority: .utility) {
            await CatpawSourceHost.shared.onAppResumed()
            if MarcoBuildCapabilities.hasCatpaw {
                _ = await CatpawSourceHost.shared.syncNetdiskConfig(from: storageRef)
            }
        }
    }

    public func handleSceneDidEnterBackground() {
        // Keep privacy hygiene strict when moving to background while Privacy Space is locked.
        if !isPrivacySpaceUnlocked {
            PosterImageLoader.shared.purgePrivateMemoryCache()
            StylizedTitleLogoService.shared.purgePrivateMemoryCache()
        }
    }

    private var cachedLoggedInNetdiskCount: Int = 0

    // MARK: - Config, Sites & Subscriptions

    public func reloadConfig(postNotification: Bool = true) {
        SpiderPluginRegistry.shared.setGatewayConfig(storage.spiderGatewayConfig())
        config = storage.mergedConfig()
        refreshCachedNetdiskCount()
        let pool = visibleAvailableSites()
        let prefs = storage.preferences()

        if let current = activeSite,
           let resolvedCurrent = storage.resolveSite(matching: current.key, in: pool)
        {
            activeSite = resolvedCurrent
        } else if !prefs.selectedSiteKey.isEmpty,
                  let selected = storage.resolveSite(matching: prefs.selectedSiteKey, in: pool),
                  !selected.isBannerNoticeSite
        {
            activeSite = selected
        } else if !prefs.preferredSiteKey.isEmpty,
                  let preferred = storage.resolveSite(matching: prefs.preferredSiteKey, in: pool),
                  !preferred.isBannerNoticeSite
        {
            activeSite = preferred
        } else {
            activeSite = CspBridge.selectDefaultSite(
                from: pool,
                preferredKey: prefs.preferredSiteKey,
                selectedKey: prefs.selectedSiteKey
            )
        }

        if postNotification {
            NotificationCenter.default.post(
                name: .marcoStateDidChange,
                object: self,
                userInfo: ["netdiskCountRefreshed": true]
            )
        }
    }

    public func refreshCachedNetdiskCount() {
        cachedLoggedInNetdiskCount = storage.loggedInNetdiskDrives().count
    }

    /// Synchronizes all logged-in netdisk credentials into CatPaw & CPython sandbox config files off the main thread,
    /// clears stale unauthenticated CMS detail caches, refreshes cached netdisk counts,
    /// broadcasts `.marcoStateDidChange` once, and returns a structured audit report.
    @MainActor
    @discardableResult
    public func syncAllNetdiskCredentials() -> NetdiskSyncAuditReport {
        let storageRef = storage
        cmsClient.clearDetailCaches()
        Task.detached(priority: .utility) {
            _ = await CatpawSourceHost.shared.syncNetdiskConfig(from: storageRef)
            await PythonSourceHost.shared.syncNetdiskSandboxFiles(from: storageRef)
            await PythonSourceHost.shared.closeAll()
        }

        let loggedInKeys = storage.loggedInNetdiskDrives()
        cachedLoggedInNetdiskCount = loggedInKeys.count
        let matchedSites = NetdiskCredentialSyncBridge.countMatchingSites(
            in: visibleAvailableSites(),
            storage: storage
        )
        let syncedFileCount = loggedInKeys.isEmpty ? 0 : (4 + 1 + loggedInKeys.count)
        let report = NetdiskSyncAuditReport(
            loggedInDriveCount: loggedInKeys.count,
            loggedInDriveKeys: loggedInKeys,
            matchedSiteCount: matchedSites,
            syncedFileCount: syncedFileCount
        )
        NotificationCenter.default.post(
            name: .marcoStateDidChange,
            object: self,
            userInfo: ["netdiskCountRefreshed": true]
        )
        return report
    }

    public func headers(forSiteKey siteKey: String) -> [String: String] {
        let trimmed = siteKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return activeSite?.headers ?? [:] }
        let indexed = config.headers(forSiteKey: trimmed)
        if !indexed.isEmpty {
            return indexed
        }
        if let active = activeSite, active.key == trimmed || active.rawKey == trimmed {
            return active.headers
        }
        return [:]
    }

    public func visibleAvailableSites() -> [CmsSite] {
        #if DEBUG || targetEnvironment(simulator)
        if isSimulatorDemoMode {
            return SimulatorDemoFixtures.sites
        }
        #endif
        return isPrivacySpaceUnlocked ? config.availableSites : config.publicAvailableSites
    }

    public func visibleWatchHistory() -> [WatchHistoryItem] {
        #if DEBUG || targetEnvironment(simulator)
        if isSimulatorDemoMode {
            return SimulatorDemoFixtures.watchHistory
        }
        #endif
        if isPrivacySpaceUnlocked {
            return storage.watchHistory()
        }
        return storage.visiblePublicWatchHistory(for: config)
    }

    public func visibleLiveSources() -> [LiveSource] {
        #if DEBUG || targetEnvironment(simulator)
        if isSimulatorDemoMode {
            return SimulatorDemoFixtures.liveSources
        }
        #endif
        let mergedLives = isPrivacySpaceUnlocked ? config.allSupportedLives : config.publicSupportedLives
        let standalone = storage.standaloneLiveSources()
            .filter { $0.enabled }
            .map { $0.toLiveSource() }
        var seenKeys = Set<String>()
        var deduped: [LiveSource] = []
        for source in standalone + mergedLives {
            let normalizedUrl = source.url.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let key = !normalizedUrl.isEmpty ? "url:\(normalizedUrl)" : "id:\(source.id)"
            if seenKeys.insert(key).inserted {
                deduped.append(source)
            }
        }
        return deduped
    }

    public var loggedInNetdiskCount: Int {
        cachedLoggedInNetdiskCount
    }

    public func selectSite(_ site: CmsSite, postStateNotification: Bool = true) {
        activeSite = site
        if !site.isEffectivelyPrivate && !isSimulatorDemoMode {
            storage.updatePreferences { prefs in
                prefs.selectedSiteKey = site.key
            }
        }
        if postStateNotification {
            NotificationCenter.default.post(name: .marcoSiteDidChange, object: self)
            NotificationCenter.default.post(name: .marcoStateDidChange, object: self)
        }
    }

    /// Returns all currently enabled & visible subscriptions that contain a multi-depot warehouse directory.
    public func multiDepotSubscriptions() -> [SubscriptionEntry] {
        storage.subscriptions().filter { sub in
            sub.enabled
                && (isPrivacySpaceUnlocked || !sub.isEffectivelyPrivate)
                && !sub.depots.isEmpty
        }
    }

    /// Returns the multi-depot subscription owning the active site, or the first visible multi-depot subscription.
    public func activeMultiDepotSubscription() -> SubscriptionEntry? {
        let multi = multiDepotSubscriptions()
        if let activeSubId = activeSite?.subscriptionId,
           !activeSubId.isEmpty,
           let matched = multi.first(where: { $0.id == activeSubId })
        {
            return matched
        }
        return multi.first
    }

    /// Flattens all visible sub-depots paired with their owning multi-depot subscription.
    public func allVisibleDepots() -> [(subscription: SubscriptionEntry, depot: CmsDepot)] {
        var result: [(subscription: SubscriptionEntry, depot: CmsDepot)] = []
        for sub in multiDepotSubscriptions() {
            for depot in sub.depots where isPrivacySpaceUnlocked || !depot.isPrivate {
                result.append((sub, depot))
            }
        }
        return result
    }

    private func focusFirstAvailableSite(
        inSubscriptionId subId: String,
        postStateNotification: Bool = true
    ) {
        let pool = visibleAvailableSites()
        let subSites = pool.filter { $0.subscriptionId == subId }
        if let target = CspBridge.selectDefaultSite(from: subSites) {
            selectSite(target, postStateNotification: postStateNotification)
        }
    }

    private func scheduleBackgroundNetdiskExtractionIfNeeded(
        from parsedConfig: CmsConfig,
        isPrivate: Bool
    ) {
        guard !isPrivate else { return }
        let storageRef = storage
        Task.detached(priority: .utility) {
            let imported = NetdiskCredentialSyncBridge.extractAndImportMissingCredentials(
                fromNonPrivateConfig: parsedConfig,
                storage: storageRef
            )
            guard imported > 0 else { return }
            _ = await CatpawSourceHost.shared.syncNetdiskConfig(from: storageRef)
            await PythonSourceHost.shared.syncNetdiskSandboxFiles(from: storageRef)
            await MainActor.run {
                AppStateStore.shared.refreshCachedNetdiskCount()
            }
        }
    }

    private func finalizeSubscriptionMutation(
        savedEntry: SubscriptionEntry,
        savedConfig: CmsConfig,
        focusSubscriptionSites: Bool
    ) {
        cmsClient.clearDetailCaches()
        reloadConfig(postNotification: false)
        if focusSubscriptionSites {
            focusFirstAvailableSite(inSubscriptionId: savedEntry.id, postStateNotification: false)
        }
        NotificationCenter.default.post(
            name: .marcoStateDidChange,
            object: self,
            userInfo: ["netdiskCountRefreshed": true]
        )
        scheduleBackgroundNetdiskExtractionIfNeeded(
            from: savedConfig,
            isPrivate: savedEntry.isEffectivelyPrivate
        )
        if !savedEntry.isEffectivelyPrivate {
            scheduleAutoSyncIfEnabled(delaySeconds: 2.5)
        }
    }

    public func addSubscriptionFromUrl(
        _ rawUrl: String,
        name: String = "",
        group: String = "默认分组",
        isPrivate: Bool = false
    ) async throws -> SubscriptionEntry {
        let resolved = try await cmsClient.resolveSubscriptionInput(
            urlInput: rawUrl,
            defaultGroup: group,
            isPrivate: isPrivate,
            defaultName: name
        )
        let trimmedCustom = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName: String = {
            if !trimmedCustom.isEmpty { return trimmedCustom }
            if !resolved.depots.isEmpty {
                let host = URL(string: resolved.warehouseUrl.isEmpty ? resolved.origin : resolved.warehouseUrl)?.host ?? ""
                if !host.isEmpty { return "\(host) 多仓" }
                if !resolved.activeDepotName.isEmpty { return resolved.activeDepotName }
                return "多仓订阅"
            }
            if let host = URL(string: resolved.origin)?.host, !host.isEmpty { return host }
            if resolved.config.sites.count == 1 { return resolved.config.sites[0].name }
            return "订阅源"
        }()

        let storageRef = storage
        let saved = try await Task.detached(priority: .userInitiated) {
            let result = try storageRef.upsertSubscription(
                name: displayName,
                url: resolved.origin,
                rawContent: resolved.rawContent,
                group: group,
                isPrivate: isPrivate,
                warehouseUrl: resolved.warehouseUrl,
                activeDepotUrl: resolved.activeDepotUrl,
                activeDepotName: resolved.activeDepotName,
                depots: resolved.depots
            )
            _ = storageRef.mergedConfig()
            return result
        }.value

        finalizeSubscriptionMutation(
            savedEntry: saved.entry,
            savedConfig: saved.config,
            focusSubscriptionSites: true
        )
        return saved.entry
    }

    /// Async raw-text import supporting pasted multi-depot JSON (`urls`/`storeHouse`/`depots`),
    /// single-repo JSON/JSONC, Base64/Hex-AES, M3U/TXT, or pasted remote URLs.
    public func addSubscriptionFromRawInput(
        _ rawInput: String,
        name: String,
        group: String = "默认分组",
        isPrivate: Bool = false
    ) async throws -> SubscriptionEntry {
        let resolved = try await cmsClient.resolveSubscriptionInput(
            rawTextInput: rawInput,
            defaultGroup: group,
            isPrivate: isPrivate,
            defaultName: name
        )
        let trimmedCustom = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName: String = {
            if !trimmedCustom.isEmpty { return trimmedCustom }
            if !resolved.depots.isEmpty {
                if !resolved.activeDepotName.isEmpty { return "\(resolved.activeDepotName) 多仓" }
                return "本地多仓订阅"
            }
            return "本地 JSON 订阅"
        }()

        let storageRef = storage
        let saved = try await Task.detached(priority: .userInitiated) {
            let result = try storageRef.upsertSubscription(
                name: displayName,
                url: resolved.origin,
                rawContent: resolved.rawContent,
                group: group,
                isPrivate: isPrivate,
                warehouseUrl: resolved.warehouseUrl,
                activeDepotUrl: resolved.activeDepotUrl,
                activeDepotName: resolved.activeDepotName,
                depots: resolved.depots
            )
            _ = storageRef.mergedConfig()
            return result
        }.value

        finalizeSubscriptionMutation(
            savedEntry: saved.entry,
            savedConfig: saved.config,
            focusSubscriptionSites: true
        )
        return saved.entry
    }

    public func addSubscriptionFromRawJson(
        _ rawJson: String,
        name: String,
        group: String = "默认分组",
        isPrivate: Bool = false
    ) throws -> SubscriptionEntry {
        let parsed = try CmsParser.parseConfig(
            rawJson,
            origin: "",
            defaultGroup: group,
            isPrivate: isPrivate,
            defaultName: name
        )
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "本地 JSON 订阅" : name
        let saved = try storage.upsertSubscription(
            name: cleanName,
            url: "",
            rawContent: rawJson,
            group: group,
            isPrivate: isPrivate,
            depots: parsed.depots
        )
        finalizeSubscriptionMutation(
            savedEntry: saved.entry,
            savedConfig: saved.config,
            focusSubscriptionSites: false
        )
        return saved.entry
    }

    @discardableResult
    public func switchDepot(_ depot: CmsDepot, for subscription: SubscriptionEntry) async throws -> SubscriptionEntry {
        let effectiveWarehouse = subscription.warehouseUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? subscription.url
            : subscription.warehouseUrl
        let resolved = try await cmsClient.resolveDepotSwitch(
            depot,
            existingDepots: subscription.depots,
            warehouseUrl: effectiveWarehouse,
            defaultGroup: subscription.group,
            isPrivate: subscription.isEffectivelyPrivate,
            subscriptionId: subscription.id
        )
        let storageRef = storage
        let saved = try await Task.detached(priority: .userInitiated) {
            let result = try storageRef.upsertSubscription(
                id: subscription.id,
                name: subscription.name,
                url: resolved.origin,
                rawContent: resolved.rawContent,
                group: subscription.group,
                isPrivate: subscription.isPrivate,
                enabled: subscription.enabled,
                warehouseUrl: resolved.warehouseUrl,
                activeDepotUrl: resolved.activeDepotUrl,
                activeDepotName: resolved.activeDepotName,
                depots: resolved.depots
            )
            _ = storageRef.mergedConfig()
            return result
        }.value

        finalizeSubscriptionMutation(
            savedEntry: saved.entry,
            savedConfig: saved.config,
            focusSubscriptionSites: true
        )
        return saved.entry
    }

    /// Merges multiple selected sub-depots into a single auto-grouped subscription while keeping
    /// the original warehouse URL and full sub-depot directory intact for future switching.
    @discardableResult
    public func mergeDepots(
        _ selectedDepots: [CmsDepot],
        for subscription: SubscriptionEntry,
        onProgress: (@Sendable (Int, Int, String) -> Void)? = nil
    ) async throws -> SubscriptionEntry {
        let effectiveWarehouse = subscription.warehouseUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? subscription.url
            : subscription.warehouseUrl
        let resolved = try await cmsClient.mergeDepots(
            selectedDepots,
            allDepots: subscription.depots,
            warehouseUrl: effectiveWarehouse,
            defaultGroup: subscription.group,
            isPrivate: subscription.isEffectivelyPrivate,
            subscriptionId: subscription.id,
            perDepotTimeoutSeconds: 8.0,
            onProgress: onProgress
        )
        let storageRef = storage
        let saved = try await Task.detached(priority: .userInitiated) {
            let result = try storageRef.upsertSubscription(
                id: subscription.id,
                name: subscription.name,
                url: resolved.origin,
                rawContent: resolved.rawContent,
                group: subscription.group,
                isPrivate: subscription.isPrivate,
                enabled: subscription.enabled,
                warehouseUrl: resolved.warehouseUrl,
                activeDepotUrl: resolved.activeDepotUrl,
                activeDepotName: resolved.activeDepotName,
                depots: resolved.depots
            )
            _ = storageRef.mergedConfig()
            return result
        }.value

        finalizeSubscriptionMutation(
            savedEntry: saved.entry,
            savedConfig: saved.config,
            focusSubscriptionSites: true
        )
        return saved.entry
    }

    /// Re-fetches a remote URL or multi-depot warehouse subscription and updates local content/depots in place.
    @discardableResult
    public func refreshSubscription(_ subscription: SubscriptionEntry) async throws -> SubscriptionEntry {
        let cleanWarehouse = subscription.warehouseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanUrl = subscription.url.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanActiveDepot = subscription.activeDepotUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let storageRef = storage

        let saved: (entry: SubscriptionEntry, config: CmsConfig)
        if !cleanWarehouse.isEmpty {
            let whFetched = try await cmsClient.fetchConfig(
                from: cleanWarehouse,
                defaultGroup: subscription.group,
                isPrivate: subscription.isEffectivelyPrivate,
                subscriptionId: subscription.id,
                defaultName: subscription.name
            )
            let updatedDepots = whFetched.config.depots.isEmpty ? subscription.depots : whFetched.config.depots
            if whFetched.config.isMultiDepotOnly, !updatedDepots.isEmpty {
                let preferred = updatedDepots.first(where: { $0.url == cleanActiveDepot })
                    ?? updatedDepots.first(where: { $0.name == subscription.activeDepotName })
                let resolved: ResolvedSubscriptionInput
                if let chosen = preferred,
                   let directSwitch = try? await cmsClient.resolveDepotSwitch(
                       chosen,
                       existingDepots: updatedDepots,
                       warehouseUrl: cleanWarehouse,
                       defaultGroup: subscription.group,
                       isPrivate: subscription.isEffectivelyPrivate,
                       subscriptionId: subscription.id
                   )
                {
                    resolved = directSwitch
                } else {
                    resolved = try await cmsClient.resolveSubscriptionInput(
                        urlInput: cleanWarehouse,
                        defaultGroup: subscription.group,
                        isPrivate: subscription.isEffectivelyPrivate,
                        subscriptionId: subscription.id,
                        defaultName: subscription.name
                    )
                }
                let nextDepots = resolved.depots.isEmpty ? updatedDepots : resolved.depots
                saved = try await Task.detached(priority: .userInitiated) {
                    let result = try storageRef.upsertSubscription(
                        id: subscription.id,
                        name: subscription.name,
                        url: resolved.origin,
                        rawContent: resolved.rawContent,
                        group: subscription.group,
                        isPrivate: subscription.isPrivate,
                        enabled: subscription.enabled,
                        warehouseUrl: cleanWarehouse,
                        activeDepotUrl: resolved.activeDepotUrl,
                        activeDepotName: resolved.activeDepotName,
                        depots: nextDepots
                    )
                    _ = storageRef.mergedConfig()
                    return result
                }.value
            } else {
                let rawWhContent = whFetched.rawContent
                saved = try await Task.detached(priority: .userInitiated) {
                    let result = try storageRef.upsertSubscription(
                        id: subscription.id,
                        name: subscription.name,
                        url: cleanWarehouse,
                        rawContent: rawWhContent,
                        group: subscription.group,
                        isPrivate: subscription.isPrivate,
                        enabled: subscription.enabled,
                        warehouseUrl: cleanWarehouse,
                        depots: updatedDepots
                    )
                    _ = storageRef.mergedConfig()
                    return result
                }.value
            }
        } else {
            let targetUrl = !cleanActiveDepot.isEmpty ? cleanActiveDepot : cleanUrl
            guard !targetUrl.isEmpty else {
                throw MarcoError.invalidFormat("本地 JSON 订阅不含远程地址，无法在线刷新")
            }
            let resolved = try await cmsClient.resolveSubscriptionInput(
                urlInput: targetUrl,
                defaultGroup: subscription.group,
                isPrivate: subscription.isEffectivelyPrivate,
                subscriptionId: subscription.id,
                defaultName: subscription.name
            )
            let nextWarehouse = resolved.warehouseUrl.isEmpty ? subscription.warehouseUrl : resolved.warehouseUrl
            let nextActiveDepotUrl = resolved.activeDepotUrl.isEmpty ? subscription.activeDepotUrl : resolved.activeDepotUrl
            let nextActiveDepotName = resolved.activeDepotName.isEmpty ? subscription.activeDepotName : resolved.activeDepotName
            let nextDepots = resolved.depots.isEmpty ? subscription.depots : resolved.depots
            saved = try await Task.detached(priority: .userInitiated) {
                let result = try storageRef.upsertSubscription(
                    id: subscription.id,
                    name: subscription.name,
                    url: resolved.origin,
                    rawContent: resolved.rawContent,
                    group: subscription.group,
                    isPrivate: subscription.isPrivate,
                    enabled: subscription.enabled,
                    warehouseUrl: nextWarehouse,
                    activeDepotUrl: nextActiveDepotUrl,
                    activeDepotName: nextActiveDepotName,
                    depots: nextDepots
                )
                _ = storageRef.mergedConfig()
                return result
            }.value
        }

        finalizeSubscriptionMutation(
            savedEntry: saved.entry,
            savedConfig: saved.config,
            focusSubscriptionSites: false
        )
        return saved.entry
    }

    // MARK: - WebDAV Auto-Sync & Extra Native Preferences

    /// High-RAM (6 GB+) libmpv 256 MiB demuxer large-buffer preference backed by `PlaybackPreferences.iosMpvLargeBuffer`.
    public var isMpvLargeBufferEnabled: Bool {
        get {
            storage.preferences().iosMpvLargeBuffer
        }
        set {
            storage.updatePreferences { $0.iosMpvLargeBuffer = newValue }
            NotificationCenter.default.post(name: .marcoStateDidChange, object: self)
        }
    }

    /// Broadcasts public data mutation (history / favorites / subscriptions) and triggers debounced WebDAV auto-sync.
    public func notifyMutatedPublicData() {
        NotificationCenter.default.post(name: .marcoStateDidChange, object: self)
        scheduleAutoSyncIfEnabled(delaySeconds: 3.0)
    }

    /// Debounced background WebDAV bidirectional sync when `webDavConfig.autoSync == true` and configured.
    public func scheduleAutoSyncIfEnabled(delaySeconds: Double = 2.5) {
        #if DEBUG || targetEnvironment(simulator)
        if isSimulatorDemoMode { return }
        #endif
        let cfg = storage.loadWebDavConfig()
        guard cfg.isConfigured, cfg.autoSync else { return }

        autoSyncTask?.cancel()
        autoSyncTask = Task { [weak self] in
            if delaySeconds > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
            }
            guard !Task.isCancelled, let self = self else { return }
            guard !self.isAutoSyncRunning else { return }
            let liveCfg = self.storage.loadWebDavConfig()
            guard liveCfg.isConfigured, liveCfg.autoSync else { return }
            self.isAutoSyncRunning = true
            defer { self.isAutoSyncRunning = false }
            do {
                let summary = try await self.webDavSync.syncNow()
                if summary.changed || summary.subscriptionsChanged {
                    self.reloadConfig()
                } else {
                    NotificationCenter.default.post(name: .marcoStateDidChange, object: self)
                }
            } catch {
                // Keep background auto-sync non-intrusive; failure reason is stored in WebDavConfig.lastSyncStatus.
            }
        }
    }

    // MARK: - Web Media Sniffer Bridge

    /// Bridges `HeadlessMediaWebSniffer` with active subscription `rules` and `ads`.
    public func sniffPlayableMedia(
        urlString: String,
        headers: [String: String] = [:],
        timeoutMs: Int = 12_000,
        clickScript: String = ""
    ) async -> SniffedMediaResult? {
        let rules: [WebSniffRule] = config.rules.map { rule in
            WebSniffRule(
                hosts: rule.hosts,
                regex: rule.regex,
                exclude: rule.exclude,
                clickScript: rule.combinedClickScript
            )
        }
        return await HeadlessMediaWebSniffer.sniff(
            urlString: urlString,
            headers: headers,
            timeoutMs: timeoutMs,
            rules: rules,
            ads: config.ads,
            clickScript: clickScript
        )
    }

    // MARK: - Theme Synchronization

    public func applyThemeMode(_ mode: AppThemeMode, animated: Bool = true) {
        storage.updatePreferences { prefs in
            prefs.appThemeMode = mode
        }
        let uiMode: MarcoThemeMode
        switch mode {
        case .system: uiMode = .system
        case .light: uiMode = .light
        case .dark: uiMode = .dark
        }
        MarcoThemeManager.shared.apply(uiMode, animated: animated)
        NotificationCenter.default.post(name: .marcoThemeDidChange, object: self)
    }

    public func applyStoredTheme(animated: Bool = false) {
        let mode = storage.preferences().appThemeMode
        let uiMode: MarcoThemeMode
        switch mode {
        case .system: uiMode = .system
        case .light: uiMode = .light
        case .dark: uiMode = .dark
        }
        MarcoThemeManager.shared.apply(uiMode, animated: animated)
    }

    // MARK: - 5-Tap Logo Privacy Space Entry & Exit

    public var isBiometricUnlockEnabled: Bool {
        get {
            if storage.defaults.object(forKey: Self.biometricEnabledDefaultsKey) == nil {
                return BiometricPrivacyAuth.isBiometricAvailable()
            }
            return storage.defaults.bool(forKey: Self.biometricEnabledDefaultsKey)
        }
        set {
            storage.defaults.set(newValue, forKey: Self.biometricEnabledDefaultsKey)
        }
    }

    /// Detects 5 consecutive logo taps within 2500ms to toggle Privacy Space authentication.
    /// Returns `true` when the 5-tap threshold is reached.
    @discardableResult
    public func recordLogoTap(from presenter: UIViewController) -> Bool {
        let now = Date().timeIntervalSince1970
        logoTapTimestamps = logoTapTimestamps.filter { (now - $0) <= Self.logoTapWindowSeconds }
        logoTapTimestamps.append(now)

        guard logoTapTimestamps.count >= Self.requiredLogoTaps else {
            return false
        }
        logoTapTimestamps.removeAll()
        MarcoHaptics.medium()

        if isPrivacySpaceUnlocked {
            lockPrivacySpace()
        } else {
            promptUnlockPrivacySpace(from: presenter)
        }
        return true
    }

    public func promptUnlockPrivacySpace(
        from presenter: UIViewController,
        onFinished: ((Bool) -> Void)? = nil
    ) {
        if !storage.hasPrivacyPin() {
            PrivacyPinViewController.present(
                from: presenter,
                mode: .setup,
                pinLength: 4,
                allowsBiometrics: false,
                autoPromptBiometrics: false
            ) { [weak self] result in
                guard let self = self else { return }
                if case .created(let pin) = result {
                    try? self.storage.setPrivacyPin(pin)
                    self.unlockPrivacySpace()
                    onFinished?(true)
                } else {
                    onFinished?(false)
                }
            }
            return
        }

        let pinLen = storage.privacyPinExpectedLength()
        PrivacyPinViewController.present(
            from: presenter,
            mode: .verify,
            pinLength: min(max(pinLen, 4), 6),
            allowsBiometrics: isBiometricUnlockEnabled && BiometricPrivacyAuth.isBiometricAvailable(),
            autoPromptBiometrics: isBiometricUnlockEnabled,
            verifyHandler: { [weak self] candidate in
                self?.storage.verifyPrivacyPin(candidate) ?? false
            }
        ) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .verified, .biometricUnlocked:
                self.unlockPrivacySpace()
                onFinished?(true)
            default:
                onFinished?(false)
            }
        }
    }

    public func unlockPrivacySpace() {
        isPrivacySpaceUnlocked = true
        reloadConfig()
        NotificationCenter.default.post(name: .marcoPrivacyDidChange, object: self)
    }

    public func lockPrivacySpace() {
        guard isPrivacySpaceUnlocked else {
            PosterImageLoader.shared.purgePrivateMemoryCache()
            StylizedTitleLogoService.shared.purgePrivateMemoryCache()
            return
        }
        isPrivacySpaceUnlocked = false
        PosterImageLoader.shared.purgePrivateMemoryCache()
        StylizedTitleLogoService.shared.purgePrivateMemoryCache()
        activeSiteHomeVideos = []
        if activeSite?.isEffectivelyPrivate == true {
            activeSite = nil
        }
        reloadConfig()
        NotificationCenter.default.post(name: .marcoSiteDidChange, object: self)
        NotificationCenter.default.post(name: .marcoPrivacyDidChange, object: self)
    }

    // MARK: - AI Lab Passcode Management

    public var isAiLabUnlocked: Bool {
        guard let claims = cachedAiLabClaims else { return false }
        return !claims.isExpired
    }

    public func reloadAiLabClaims() {
        guard let data = try? storage.keychain.data(forAccount: AppAiLabPasscodeHelper.keychainAccount),
              let token = String(data: data, encoding: .utf8),
              !token.isEmpty
        else {
            cachedAiLabClaims = nil
            return
        }
        switch AppAiLabPasscodeHelper.verify(token) {
        case .success(let claims):
            cachedAiLabClaims = claims
        case .failure:
            cachedAiLabClaims = nil
        }
    }

    public func unlockAiLab(passcode: String) -> Result<AiLabPasscodeClaims, MarcoError> {
        let verified = AppAiLabPasscodeHelper.verify(passcode)
        if case .success(let claims) = verified {
            try? storage.keychain.setData(Data(claims.rawToken.utf8), forAccount: AppAiLabPasscodeHelper.keychainAccount)
            cachedAiLabClaims = claims
            NotificationCenter.default.post(name: .marcoStateDidChange, object: self)
        }
        return verified
    }

    public func clearAiLabPasscode() {
        try? storage.keychain.removeData(forAccount: AppAiLabPasscodeHelper.keychainAccount)
        cachedAiLabClaims = nil
        NotificationCenter.default.post(name: .marcoStateDidChange, object: self)
    }

    // MARK: - LAN Server Management & Deep Links

    public func freshLanServer() -> LanConfigServer {
        if lanServer.isExpired {
            lanServer.stop()
            lanServer = LanConfigServer(
                storage: storage,
                syncService: webDavSync,
                cmsClient: cmsClient
            )
            configureLanServerCallbacks(lanServer)
        }
        return lanServer
    }

    private func configureLanServerCallbacks(_ server: LanConfigServer) {
        server.onApplied = { _ in
            Task { @MainActor in
                AppStateStore.shared.reloadConfig()
            }
        }
        server.onWebDavBound = { _ in
            Task { @MainActor in
                NotificationCenter.default.post(name: .marcoStateDidChange, object: AppStateStore.shared)
            }
        }
    }

    /// Executes the full encrypted `marco-bind-box-v1` LAN / WebDAV QR bind protocol:
    /// 1. `GET parsed.bindUrl` and decrypt the peer's envelope via `WebdavBindCrypto.openJson`.
    /// 2. If peer returns `mode == "config"` with a valid HTTP(S) WebDAV URL, persist locally & run immediate `webDavSync.syncNow()`.
    /// 3. If peer returns `mode == "unconfigured"` and local WebDAV IS configured, seal local WebDAV config via `WebdavBindCrypto.sealJson` and `POST` to `parsed.bindUrl`.
    /// 4. Falls back to bidirectional LAN JSON sync against `parsed.syncUrl` when neither side has WebDAV configured or peer only exposes `/sync`.
    public func executeBindTarget(_ parsed: ParsedBindTarget) async throws -> String {
        let sessionCfg = URLSessionConfiguration.ephemeral
        sessionCfg.timeoutIntervalForRequest = 12
        sessionCfg.timeoutIntervalForResource = 20
        sessionCfg.httpShouldSetCookies = false
        let bindSession = URLSession(configuration: sessionCfg)

        guard let bindEndpoint = URL(string: parsed.bindUrl) else {
            throw MarcoError.invalidFormat("无效的加密绑定目标地址")
        }

        var getReq = URLRequest(url: bindEndpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        getReq.httpMethod = "GET"
        getReq.setValue("application/json", forHTTPHeaderField: "Accept")

        let (getData, getResp) = try await bindSession.marcoData(for: getReq)
        let status = (getResp as? HTTPURLResponse)?.statusCode ?? 0

        if status == 404 || status == 405 {
            return try await performLanPeerSync(syncUrlString: parsed.syncUrl, session: bindSession)
        }
        guard (200...299).contains(status) else {
            let errText = String(decoding: getData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw MarcoError.networkFailure(errText.isEmpty ? "对端绑定服务返回 HTTP \(status)" : errText)
        }

        let envelopeText = String(decoding: getData, as: UTF8.self)
        let decrypted: [String: Any]
        do {
            decrypted = try WebdavBindCrypto.openJson(key: parsed.key, envelopeJson: envelopeText)
        } catch {
            throw MarcoError.invalidFormat("加密绑定载荷验签或解密失败，请确认扫描了最新的二维码")
        }

        let mode = ((decrypted["mode"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if mode == "config" {
            let rawUrl = ((decrypted["url"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawUrl.isEmpty,
                  let validUrl = URL(string: rawUrl),
                  let scheme = validUrl.scheme?.lowercased(),
                  (scheme == "http" || scheme == "https"),
                  let host = validUrl.host,
                  !host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else {
                throw MarcoError.invalidFormat("对端返回的 WebDAV 地址无效")
            }

            var nextCfg = storage.loadWebDavConfig()
            nextCfg.url = rawUrl
            nextCfg.username = ((decrypted["username"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            nextCfg.password = (decrypted["password"] as? String) ?? ""
            if let auto = decrypted["auto"] as? Bool { nextCfg.autoSync = auto }
            if let syncSubs = decrypted["syncSubs"] as? Bool { nextCfg.syncSubscriptions = syncSubs }
            if let syncHist = decrypted["syncHistory"] as? Bool { nextCfg.syncHistory = syncHist }
            try storage.saveWebDavConfig(nextCfg)
            NotificationCenter.default.post(name: .marcoStateDidChange, object: self)

            do {
                let summary = try await webDavSync.syncNow()
                reloadConfig()
                return "已导入对端 WebDAV 配置并完成云同步（订阅 \(summary.subscriptionCount) · 收藏 \(summary.favoriteCount) · 历史 \(summary.historyCount)）"
            } catch {
                return "已导入对端 WebDAV 配置，但立即同步失败：\(error.localizedDescription)"
            }
        }

        if mode == "unconfigured" {
            let localCfg = storage.loadWebDavConfig()
            let localUrl = localCfg.url.trimmingCharacters(in: .whitespacesAndNewlines)
            if localCfg.isConfigured,
               let parsedLocal = URL(string: localUrl),
               let scheme = parsedLocal.scheme?.lowercased(),
               (scheme == "http" || scheme == "https"),
               !(parsedLocal.host ?? "").isEmpty
            {
                let outboundPayload: [String: Any] = [
                    "v": 1,
                    "type": "webdav_bind",
                    "mode": "config",
                    "url": localUrl,
                    "username": localCfg.username,
                    "password": localCfg.password,
                    "auto": localCfg.autoSync,
                    "syncSubs": localCfg.syncSubscriptions,
                    "syncHistory": localCfg.syncHistory,
                ]
                let sealedBody = try WebdavBindCrypto.sealJson(key: parsed.key, payload: outboundPayload)

                var postReq = URLRequest(url: bindEndpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
                postReq.httpMethod = "POST"
                postReq.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
                postReq.setValue("application/json", forHTTPHeaderField: "Accept")
                postReq.httpBody = Data(sealedBody.utf8)

                let (postData, postResp) = try await bindSession.marcoData(for: postReq)
                let postStatus = (postResp as? HTTPURLResponse)?.statusCode ?? 0
                guard (200...299).contains(postStatus) else {
                    let errText = String(decoding: postData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                    throw MarcoError.networkFailure(errText.isEmpty ? "推送 WebDAV 配置失败（HTTP \(postStatus)）" : errText)
                }

                let ackText = String(decoding: postData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                if ackText.contains(WebdavBindCrypto.alg) {
                    _ = try WebdavBindCrypto.openJson(key: parsed.key, envelopeJson: ackText)
                }
                scheduleAutoSyncIfEnabled(delaySeconds: 0.5)
                return "已将本机 WebDAV 配置加密推送至对端设备，对端已绑定完成"
            }

            // Neither side has WebDAV configured — fall back to direct LAN bidirectional JSON sync.
            return try await performLanPeerSync(syncUrlString: parsed.syncUrl, session: bindSession)
        }

        // Unknown bind mode — attempt LAN sync endpoint fallback.
        return try await performLanPeerSync(syncUrlString: parsed.syncUrl, session: bindSession)
    }

    private func performLanPeerSync(syncUrlString: String, session: URLSession) async throws -> String {
        guard let syncUrl = URL(string: syncUrlString) else {
            throw MarcoError.invalidFormat("无效的局域网同步接口地址")
        }
        let outboundJson = try webDavSync.exportSyncPayload()
        var postReq = URLRequest(url: syncUrl, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        postReq.httpMethod = "POST"
        postReq.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        postReq.setValue("application/json", forHTTPHeaderField: "Accept")
        postReq.httpBody = Data(outboundJson.utf8)

        let (data, resp) = try await session.marcoData(for: postReq)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0

        let responseJson: String
        if (200...299).contains(status) {
            responseJson = String(decoding: data, as: UTF8.self)
        } else if status == 405 {
            var getReq = URLRequest(url: syncUrl, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
            getReq.httpMethod = "GET"
            getReq.setValue("application/json", forHTTPHeaderField: "Accept")
            let (getData, getResp) = try await session.marcoData(for: getReq)
            let getStatus = (getResp as? HTTPURLResponse)?.statusCode ?? 0
            guard (200...299).contains(getStatus) else {
                throw MarcoError.networkFailure("局域网同步失败（HTTP \(getStatus)）")
            }
            responseJson = String(decoding: getData, as: UTF8.self)
        } else {
            let errText = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw MarcoError.networkFailure(errText.isEmpty ? "局域网同步失败（HTTP \(status)）" : errText)
        }

        let merged = try webDavSync.mergeSyncPayload(responseJson)
        reloadConfig()
        return "已完成局域网点对点双向同步（订阅 \(merged.subscriptionCount) · 收藏 \(merged.favoriteCount) · 历史 \(merged.historyCount)）"
    }

    public func handleDeepLink(_ url: URL) async throws -> String? {
        if let parsed = WebdavBindCrypto.parseBindQrInput(url.absoluteString) {
            return try await executeBindTarget(parsed)
        }

        guard let scheme = url.scheme?.lowercased(), scheme == "marcomovie" else { return nil }
        let host = (url.host ?? "").lowercased()

        if host == "bind" || url.absoluteString.contains(WebdavBindCrypto.bindSchemeFragment) {
            if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let items = comps.queryItems
            {
                let webdavUrl = (items.first(where: { $0.name == "url" })?.value ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let user = (items.first(where: { $0.name == "user" || $0.name == "username" })?.value ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let pass = items.first(where: { $0.name == "pass" || $0.name == "password" })?.value ?? ""
                if !webdavUrl.isEmpty {
                    var cfg = storage.loadWebDavConfig()
                    cfg.url = webdavUrl
                    if !user.isEmpty { cfg.username = user }
                    if !pass.isEmpty { cfg.password = pass }
                    try storage.saveWebDavConfig(cfg)
                    NotificationCenter.default.post(name: .marcoStateDidChange, object: self)
                    do {
                        let summary = try await webDavSync.syncNow()
                        reloadConfig()
                        return "已通过链接绑定 WebDAV 并完成同步（订阅 \(summary.subscriptionCount) · 收藏 \(summary.favoriteCount) · 历史 \(summary.historyCount)）"
                    } catch {
                        return "已通过链接绑定 WebDAV 配置，但立即同步失败：\(error.localizedDescription)"
                    }
                }
            }
        }
        return nil
    }

    // MARK: - Synthetic Playback Site & Locked CinemaPlayer Launch Contract

    public static func makeSyntheticPlaybackSite(
        key: String,
        name: String,
        api: String = "",
        isPrivate: Bool = false
    ) -> CmsSite {
        CmsSite(
            key: key,
            name: name,
            type: 1,
            api: api,
            isPrivate: isPrivate
        )
    }

    public func presentPlayer(
        from presenter: UIViewController,
        video: CmsVideo,
        site: CmsSite,
        lines: [CmsLine],
        initialLineIndex: Int = 0,
        initialEpisodeIndex: Int = 0,
        startPositionMs: Int = 0,
        isLive: Bool = false,
        liveChannelName: String? = nil,
        demoPreviewMode: Bool? = nil,
        sharedSession: MarcoSharedPlaybackSession? = nil,
        initialPresentationMode: CinemaPresentationMode = .landscapeCinema,
        onReturnToMiniDetail: ((MarcoSharedPlaybackSession) -> Void)? = nil
    ) {
        let effectiveDemo = demoPreviewMode ?? isSimulatorDemoMode
        let isPriv = site.isEffectivelyPrivate || isPrivacySpaceUnlocked && site.isPrivate
        let safeLines = lines.isEmpty ? video.lines : lines
        let safeLineIdx = min(max(0, initialLineIndex), max(0, safeLines.count - 1))
        let safeEpIdx: Int = {
            guard safeLineIdx < safeLines.count else { return 0 }
            return min(max(0, initialEpisodeIndex), max(0, safeLines[safeLineIdx].episodes.count - 1))
        }()

        let inheritedLiveChannels = isLive ? (sharedSession?.currentContext.liveFlatChannels ?? []) : []
        let inheritedLiveChannelIndex = isLive ? (sharedSession?.currentContext.liveChannelIndex ?? 0) : 0
        let inheritedLiveEpgUrls = isLive ? (sharedSession?.currentContext.liveEpgUrls ?? []) : []

        let context = CinemaPlayerLaunchContext(
            video: video,
            site: site,
            lines: safeLines,
            initialLineIndex: safeLineIdx,
            initialEpisodeIndex: safeEpIdx,
            startPositionMs: Int64(max(0, startPositionMs)),
            isLive: isLive,
            isPrivate: isPriv,
            liveChannelName: liveChannelName,
            directStreamURL: nil,
            directHeaders: [:],
            demoPreviewMode: effectiveDemo,
            liveFlatChannels: inheritedLiveChannels,
            liveChannelIndex: inheritedLiveChannelIndex,
            liveEpgUrls: inheritedLiveEpgUrls,
            initialPresentationMode: initialPresentationMode
        )

        let player = CinemaPlayerViewController(
            context: context,
            cmsClient: cmsClient,
            storage: storage,
            danmuService: danmuService,
            castService: castService,
            onPlaybackStateChanged: { [weak self] lineIdx, epIdx, posMs, durMs in
                guard let self = self, !isLive, !effectiveDemo else { return }
                let resolvedLine = (lineIdx >= 0 && lineIdx < safeLines.count) ? safeLines[lineIdx] : nil
                let resolvedEp = (resolvedLine != nil && epIdx >= 0 && epIdx < resolvedLine!.episodes.count)
                    ? resolvedLine!.episodes[epIdx]
                    : nil
                let item = WatchHistoryItem(
                    site: site.key,
                    id: video.id,
                    title: video.title,
                    poster: video.poster,
                    line: resolvedLine?.name ?? "",
                    lineId: resolvedLine?.id ?? "",
                    episode: resolvedEp?.name ?? "",
                    episodeMediaId: WatchHistoryItem.mediaIdentityForUrl(resolvedEp?.url ?? ""),
                    subscriptionId: site.subscriptionId,
                    sourceKey: site.sourceKey,
                    sourceApi: site.sourceApi,
                    sourceExt: site.ext,
                    index: max(0, epIdx),
                    position: max(0, Int(posMs)),
                    duration: max(0, Int(durMs)),
                    updated: Int64(Date().timeIntervalSince1970 * 1000)
                )
                Task { @MainActor in
                    self.storage.upsertWatchHistory(item)
                    if isPriv {
                        NotificationCenter.default.post(name: .marcoStateDidChange, object: self)
                    } else {
                        self.notifyMutatedPublicData()
                    }
                }
            },
            sharedSession: sharedSession,
            initialPresentationMode: initialPresentationMode,
            onReturnToMiniDetail: onReturnToMiniDetail
        )
        player.modalPresentationStyle = .fullScreen
        MarcoModalPresenter.topPresenter(from: presenter).present(player, animated: true)
    }

    // MARK: - Download Progress Bridge

    private func handleDownloadProgress(_ event: DownloadProgressEvent) {
        latestDownloadProgress[event.taskId] = event
        NotificationCenter.default.post(name: .marcoDownloadsDidChange, object: event)
    }
}

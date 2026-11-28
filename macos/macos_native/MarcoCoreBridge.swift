// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Combine
import CoreImage
import FlutterMacOS
import Foundation
import SwiftUI

// MARK: - Core RPC Error

enum MarcoCoreError: LocalizedError {
  case engineUnavailable
  case invalidEncoding
  case rpcFailed(String)

  var errorDescription: String? {
    switch self {
    case .engineUnavailable:
      return "后台核心引擎尚未就绪"
    case .invalidEncoding:
      return "核心通信数据解析失败"
    case .rpcFailed(let msg):
      return msg.isEmpty ? "操作失败" : msg
    }
  }
}

// MARK: - Single Bidirectional Channel Bridge (marco_movie/native_core)

@MainActor
final class MarcoCoreBridge {
  static let channelName = "marco_movie/native_core"

  private let channel: FlutterMethodChannel
  private var isCoreReady = false
  private var readyContinuations: [CheckedContinuation<Void, Never>] = []
  var onCoreEvent: ((String, [String: Any]) -> Void)?

  init(binaryMessenger: FlutterBinaryMessenger) {
    self.channel = FlutterMethodChannel(
      name: Self.channelName,
      binaryMessenger: binaryMessenger
    )
    self.channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      if call.method == "onCoreEvent", let jsonStr = call.arguments as? String {
        Task { @MainActor [weak self] in
          self?.handleIncomingEvent(jsonStr)
        }
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func handleIncomingEvent(_ jsonString: String) {
    guard let data = jsonString.data(using: .utf8),
          let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
          let eventName = root["event"] as? String else {
      return
    }
    let payload = (root["payload"] as? [String: Any]) ?? [:]
    if eventName == "coreReady" {
      markReady()
    }
    onCoreEvent?(eventName, payload)
  }

  private func markReady() {
    guard !isCoreReady else { return }
    isCoreReady = true
    let waiters = readyContinuations
    readyContinuations.removeAll()
    for cont in waiters {
      cont.resume()
    }
  }

  func invalidate() {
    onCoreEvent = nil
    channel.setMethodCallHandler(nil)
    markReady()
  }

  func waitUntilReady(timeoutSeconds: Double = 8.0) async {
    if isCoreReady { return }
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
      if isCoreReady {
        continuation.resume()
        return
      }
      readyContinuations.append(continuation)
      Task { @MainActor [weak self] in
        try? await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
        self?.markReady()
      }
    }
  }

  func invokeRaw(_ method: String, params: [String: Any] = [:]) async throws -> Data {
    await waitUntilReady()
    let argJson: String
    if params.isEmpty {
      argJson = "{}"
    } else if JSONSerialization.isValidJSONObject(params),
              let data = try? JSONSerialization.data(withJSONObject: params, options: []),
              let str = String(data: data, encoding: .utf8) {
      argJson = str
    } else {
      throw MarcoCoreError.invalidEncoding
    }

    return try await withCheckedThrowingContinuation { continuation in
      self.channel.invokeMethod(method, arguments: argJson) { rawResult in
        if let err = rawResult as? FlutterError {
          continuation.resume(throwing: MarcoCoreError.rpcFailed(err.message ?? err.code))
          return
        }
        if rawResult as? NSObject == FlutterMethodNotImplemented {
          continuation.resume(throwing: MarcoCoreError.rpcFailed("核心方法未实现: \(method)"))
          return
        }
        guard let respStr = rawResult as? String,
              let respData = respStr.data(using: .utf8) else {
          continuation.resume(throwing: MarcoCoreError.invalidEncoding)
          return
        }
        continuation.resume(returning: respData)
      }
    }
  }

  func call<T: Decodable>(_ method: String, params: [String: Any] = [:], as type: T.Type = T.self) async throws -> T {
    let data = try await invokeRaw(method, params: params)
    let decoder = JSONDecoder()
    let envelope = try decoder.decode(MarcoRpcEnvelope<T>.self, from: data)
    if envelope.ok, let value = envelope.data {
      return value
    }
    throw MarcoCoreError.rpcFailed(envelope.error ?? "核心请求失败 (\(method))")
  }

  func callVoid(_ method: String, params: [String: Any] = [:]) async throws {
    let data = try await invokeRaw(method, params: params)
    let decoder = JSONDecoder()
    let envelope = try decoder.decode(MarcoRpcEnvelope<MarcoEmptyPayload>.self, from: data)
    if !envelope.ok {
      throw MarcoCoreError.rpcFailed(envelope.error ?? "核心请求失败 (\(method))")
    }
  }

  func callDictionary(_ method: String, params: [String: Any] = [:]) async throws -> [String: Any] {
    let data = try await invokeRaw(method, params: params)
    guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
      throw MarcoCoreError.invalidEncoding
    }
    if (root["ok"] as? Bool) == true {
      return (root["data"] as? [String: Any]) ?? [:]
    }
    throw MarcoCoreError.rpcFailed((root["error"] as? String) ?? "核心请求失败 (\(method))")
  }
}

// MARK: - Cached Async Poster Image Loader

@MainActor
final class MarcoPosterImageCache {
  static let shared = MarcoPosterImageCache()
  private let cache = NSCache<NSString, NSImage>()
  private var inflight: [String: Task<NSImage?, Never>] = [:]

  private init() {
    cache.countLimit = 400
    cache.totalCostLimit = 128 * 1024 * 1024
  }

  func cachedImage(for urlString: String) -> NSImage? {
    cache.object(forKey: urlString as NSString)
  }

  func clear() {
    cache.removeAllObjects()
    for task in inflight.values {
      task.cancel()
    }
    inflight.removeAll()
  }

  func load(urlString: String, headers: [String: String] = [:]) async -> NSImage? {
    let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, let url = URL(string: trimmed) else { return nil }
    if let hit = cachedImage(for: trimmed) {
      return hit
    }
    if let existing = inflight[trimmed] {
      return await existing.value
    }
    let task = Task<NSImage?, Never> {
      var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 15)
      request.setValue(
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
        forHTTPHeaderField: "User-Agent"
      )
      for (k, v) in headers {
        request.setValue(v, forHTTPHeaderField: k)
      }
      do {
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
          return nil
        }
        guard let image = NSImage(data: data), image.isValid else { return nil }
        return image
      } catch {
        return nil
      }
    }
    inflight[trimmed] = task
    let result = await task.value
    inflight[trimmed] = nil
    if let img = result {
      let cost = Int(img.size.width * img.size.height * 4)
      cache.setObject(img, forKey: trimmed as NSString, cost: max(1, cost))
    }
    return result
  }
}

// MARK: - QR Code Renderer (CoreImage Native)

enum MarcoQRCodeGenerator {
  static func image(from string: String, dimension: CGFloat = 220) -> NSImage? {
    guard !string.isEmpty,
          let data = string.data(using: .utf8),
          let filter = CIFilter(name: "CIQRCodeGenerator") else {
      return nil
    }
    filter.setValue(data, forKey: "inputMessage")
    filter.setValue("M", forKey: "inputCorrectionLevel")
    guard let output = filter.outputImage else { return nil }
    let scale = dimension / max(1.0, output.extent.width)
    let transformed = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    let context = CIContext()
    guard let cgImage = context.createCGImage(transformed, from: transformed.extent) else {
      return nil
    }
    return NSImage(cgImage: cgImage, size: NSSize(width: dimension, height: dimension))
  }
}

// MARK: - Unified App Store

@MainActor
final class MarcoAppStore: ObservableObject {
  static weak var shared: MarcoAppStore?

  let bridge: MarcoCoreBridge
  weak var mainWindow: MainFlutterWindow?

  // Bootstrap & Meta
  @Published var isBootstrapped = false
  @Published var isLoadingBootstrap = false
  @Published var appVersion = "0.6.3"
  @Published var buildNumber = "75"
  @Published var officialNoticeAckVersion = ""
  @Published var showOfficialNoticeSheet = false

  // Navigation & Overlays
  @Published var selectedSection: MarcoSidebarSection = .discover
  @Published var presentedDetailTarget: DetailNavigationTarget?
  @Published var activePlaybackRequest: MarcoPlaybackRequest?
  @Published var showImportConfigSheet = false
  @Published var showEmbyConnectSheet = false
  @Published var showSubscriptionManagerSheet = false
  @Published var showNetdiskSheet = false
  @Published var showPrivacyPinSheet = false
  @Published var showUpdateSheet = false
  @Published var showAuthorContactSheet = false

  // Status Toast
  @Published var toastMessage: String?
  @Published var toastIsError = false
  private var toastDismissTask: Task<Void, Never>?

  // Core Snapshot Data
  @Published var settings = MarcoSettings()
  @Published var subscriptions: [MarcoSubscription] = []
  @Published var depots: [MarcoDepot] = []
  @Published var activeDepotName = ""
  @Published var sites: [MarcoSite] = []
  @Published var removedSiteKeys: [String] = []
  @Published var selectedSiteKey = ""
  @Published var lives: [MarcoLiveSource] = []
  @Published var favorites: [MarcoFavorite] = []
  @Published var history: [MarcoHistoryItem] = []
  @Published var downloads: [MarcoDownloadTask] = []
  @Published var searchHistory: [String] = []
  @Published var netdiskStatus: [MarcoNetdiskDriveStatus] = []
  @Published var driveOrder: [String] = ["quark", "uc", "baidu", "ali"]
  @Published var syncConfig = MarcoSyncConfig()
  @Published var danmuSettings = MarcoDanmuSettings()
  @Published var spiderStatus = MarcoSpiderStatus()
  @Published var privacyStatus = MarcoPrivacyStatus()
  @Published var cacheStats = MarcoCacheStats()
  @Published var displayRefreshInfo = MarcoDisplayRefreshInfo(
    refreshRateHz: 60,
    vsyncPaced: true,
    isVariableRefresh: false,
    source: "init",
    screenName: ""
  )

  // Discover & Categories
  @Published var homeCategories: [MarcoCategory] = []
  @Published var homeVideos: [MarcoVideo] = []
  @Published var isLoadingHome = false
  @Published var homeError: String?
  @Published var curatedModules: [MarcoCuratedModule] = []
  @Published var isLoadingCurated = false

  @Published var selectedCategoryId = ""
  @Published var categoryVideos: [MarcoVideo] = []
  @Published var categoryPage = 1
  @Published var categoryPageCount = 1
  @Published var isLoadingCategory = false
  @Published var categoryAreaFilter = ""
  @Published var categoryYearFilter = ""

  // Live TV
  @Published var selectedLiveSourceId = ""
  @Published var liveGroups: [MarcoLiveGroup] = []
  @Published var isLoadingLive = false
  @Published var liveError: String?
  @Published var isProbingLive = false
  @Published var liveProbeProgressText = ""
  private var activeLiveProbeId: String?

  // Global Search
  @Published var searchQuery = ""
  @Published var searchBatches: [MarcoSearchResultBatch] = []
  @Published var isSearching = false
  @Published var searchSelectedSiteKey = ""
  private var activeSearchId: String?

  // Detail
  @Published var detailPayload: MarcoDetailPayload?
  @Published var isLoadingDetail = false
  @Published var detailError: String?
  @Published var detailCast: [MarcoCastMember] = []

  // Quark Owned Drive
  @Published var quarkFolderStack: [(id: String, name: String)] = [("0", "夸克网盘")]
  @Published var quarkFiles: [MarcoQuarkFileItem] = []
  @Published var isLoadingQuarkFiles = false
  @Published var quarkError: String?

  // LAN Sync & Updates
  @Published var lanServerInfo = MarcoLanServerInfo()
  @Published var updateInfo: MarcoUpdateInfo?
  @Published var isCheckingUpdate = false
  @Published var updateDownloadProgress: Double?
  @Published var updateDownloadStatus: String = ""

  // Privacy 5-tap trigger
  private var logoTapTimestamps: [Date] = []

  struct DetailNavigationTarget: Identifiable, Hashable {
    let id: String
    let siteKey: String
    let videoId: String
    let title: String
    let poster: String
    let remarks: String
    let resolveCurated: Bool

    init(
      siteKey: String,
      videoId: String,
      title: String = "",
      poster: String = "",
      remarks: String = "",
      resolveCurated: Bool = false
    ) {
      self.id = "\(siteKey)|\(videoId)"
      self.siteKey = siteKey
      self.videoId = videoId
      self.title = title
      self.poster = poster
      self.remarks = remarks
      self.resolveCurated = resolveCurated
    }
  }

  private var displayObserver: NSObjectProtocol?
  private var homeLoadGen = 0
  private var categoryLoadGen = 0
  private var detailLoadGen = 0

  init(bridge: MarcoCoreBridge, mainWindow: MainFlutterWindow? = nil) {
    self.bridge = bridge
    self.mainWindow = mainWindow
    Self.shared = self
    self.bridge.onCoreEvent = { [weak self] event, payload in
      self?.handleCoreEvent(event: event, payload: payload)
    }
    self.displayObserver = NotificationCenter.default.addObserver(
      forName: Notification.Name("MarcoMovieDisplayChanged"),
      object: nil,
      queue: .main
    ) { [weak self] _ in
      Task { @MainActor [weak self] in
        self?.refreshDisplayInfoFromWindow()
      }
    }
  }

  var activeSite: MarcoSite? {
    sites.first(where: { $0.key == selectedSiteKey }) ?? sites.first(where: { $0.supported }) ?? sites.first
  }

  var activeDownloadCount: Int {
    downloads.filter { $0.isActive }.count
  }

  var loggedInNetdiskCount: Int {
    netdiskStatus.filter { $0.loggedIn }.count
  }

  // MARK: - Event Handling from Headless Dart Core

  private func handleCoreEvent(event: String, payload: [String: Any]) {
    switch event {
    case "coreReady":
      if !isBootstrapped && !isLoadingBootstrap {
        Task { await bootstrap() }
      }
    case "searchBatch":
      guard let sid = payload["searchId"] as? String, sid == activeSearchId else { return }
      let siteKey = (payload["siteKey"] as? String) ?? ""
      let siteName = (payload["siteName"] as? String) ?? siteKey
      if let rawVideos = payload["videos"],
         let data = try? JSONSerialization.data(withJSONObject: rawVideos),
         let videos = try? JSONDecoder().decode([MarcoVideo].self, from: data),
         !videos.isEmpty {
        let batch = MarcoSearchResultBatch(
          id: "\(sid)|\(siteKey)",
          siteKey: siteKey,
          siteName: siteName,
          videos: videos
        )
        if let idx = searchBatches.firstIndex(where: { $0.siteKey == siteKey }) {
          searchBatches[idx] = batch
        } else {
          searchBatches.append(batch)
        }
      }
    case "searchDone":
      if let sid = payload["searchId"] as? String, sid == activeSearchId {
        isSearching = false
      }
    case "downloadsUpdated":
      if let raw = payload["downloads"],
         let data = try? JSONSerialization.data(withJSONObject: raw),
         let decoded = try? JSONDecoder().decode([MarcoDownloadTask].self, from: data) {
        downloads = decoded
      }
    case "historyUpdated":
      if let raw = payload["history"],
         let data = try? JSONSerialization.data(withJSONObject: raw),
         let decoded = try? JSONDecoder().decode([MarcoHistoryItem].self, from: data) {
        history = decoded
      }
    case "liveProbeProgress":
      if let pid = payload["probeId"] as? String, pid == activeLiveProbeId {
        let done = (payload["completed"] as? Int) ?? 0
        let total = (payload["total"] as? Int) ?? 0
        liveProbeProgressText = "测速中 \(done)/\(total)"
      }
    case "liveProbeDone":
      if let pid = payload["probeId"] as? String, pid == activeLiveProbeId {
        isProbingLive = false
        liveProbeProgressText = ""
        if let raw = payload["groups"],
           let data = try? JSONSerialization.data(withJSONObject: raw),
           let decoded = try? JSONDecoder().decode([MarcoLiveGroup].self, from: data) {
          liveGroups = decoded
        }
        showToast("直播源测速完成")
      }
    case "refreshProgress":
      if let msg = payload["message"] as? String, !msg.isEmpty {
        showToast(msg)
      }
    case "updateDownloadProgress":
      let progress = (payload["progress"] as? Double) ?? 0
      updateDownloadProgress = progress
      let received = (payload["receivedBytes"] as? Int) ?? 0
      let total = (payload["totalBytes"] as? Int) ?? 0
      updateDownloadStatus = total > 0
        ? "正在下载 \(MarcoFormatters.byteSize(received)) / \(MarcoFormatters.byteSize(total))"
        : "正在下载 \(MarcoFormatters.byteSize(received))"
    default:
      break
    }
  }

  // MARK: - Toast

  func showToast(_ message: String, isError: Bool = false) {
    toastMessage = message
    toastIsError = isError
    toastDismissTask?.cancel()
    toastDismissTask = Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: 3_200_000_000)
      if !Task.isCancelled {
        self?.toastMessage = nil
      }
    }
  }

  // MARK: - Bootstrap & Appearance

  func refreshDisplayInfoFromWindow() {
    guard let win = mainWindow else { return }
    let info = win.marcoBuildDisplayRefreshInfo()
    displayRefreshInfo = MarcoDisplayRefreshInfo(
      refreshRateHz: (info["refreshRateHz"] as? Double) ?? 60.0,
      vsyncPaced: (info["vsyncPaced"] as? Bool) ?? true,
      isVariableRefresh: (info["isVariableRefresh"] as? Bool) ?? false,
      source: (info["source"] as? String) ?? "unknown",
      screenName: (info["screenName"] as? String) ?? ""
    )
  }

  func applyThemeModeToApp(_ mode: String) {
    switch mode.lowercased() {
    case "light":
      NSApp.appearance = NSAppearance(named: .aqua)
    case "dark":
      NSApp.appearance = NSAppearance(named: .darkAqua)
    default:
      NSApp.appearance = nil
    }
    mainWindow?.marcoApplyThemeMode(mode)
  }

  func applySnapshot(_ snapshot: MarcoAppSnapshot) {
    appVersion = snapshot.appVersion
    buildNumber = snapshot.buildNumber
    officialNoticeAckVersion = snapshot.officialNoticeAckVersion
    selectedSiteKey = snapshot.selectedSiteKey
    activeDepotName = snapshot.activeDepotName
    settings = snapshot.settings
    subscriptions = snapshot.subscriptions
    depots = snapshot.depots
    sites = snapshot.sites
    removedSiteKeys = snapshot.removedSiteKeys
    lives = snapshot.lives
    favorites = snapshot.favorites
    history = snapshot.history
    downloads = snapshot.downloads
    searchHistory = snapshot.searchHistory
    netdiskStatus = snapshot.netdiskStatus
    driveOrder = snapshot.driveOrder
    syncConfig = snapshot.syncConfig
    danmuSettings = snapshot.danmuSettings
    spiderStatus = snapshot.spiderStatus
    privacyStatus = snapshot.privacyStatus
    cacheStats = snapshot.cacheStats

    if selectedLiveSourceId.isEmpty, let firstLive = lives.first {
      selectedLiveSourceId = firstLive.id
    }
    applyThemeModeToApp(settings.appThemeMode)
  }

  func bootstrap() async {
    guard !isLoadingBootstrap else { return }
    isLoadingBootstrap = true
    refreshDisplayInfoFromWindow()
    do {
      let snapshot: MarcoAppSnapshot = try await bridge.call("bootstrap")
      applySnapshot(snapshot)
      isBootstrapped = true
      if officialNoticeAckVersion != appVersion {
        showOfficialNoticeSheet = true
      }
      async let homeTask: Void = loadHome(forceRefresh: false)
      async let curatedTask: Void = loadCuratedModules(forceRefresh: false)
      _ = await (homeTask, curatedTask)
    } catch {
      showToast("初始化核心失败：\(error.localizedDescription)", isError: true)
    }
    isLoadingBootstrap = false
  }

  func acknowledgeOfficialNotice() async {
    officialNoticeAckVersion = appVersion
    showOfficialNoticeSheet = false
    try? await bridge.callVoid("ackOfficialNotice", params: ["version": appVersion])
  }

  // MARK: - Privacy 5-Tap Trigger

  func handleBrandLogoTap() {
    let now = Date()
    logoTapTimestamps = logoTapTimestamps.filter { now.timeIntervalSince($0) < 2.5 }
    logoTapTimestamps.append(now)
    if logoTapTimestamps.count >= 5 {
      logoTapTimestamps.removeAll()
      if privacyStatus.unlocked {
        Task { await lockPrivacySpace() }
      } else {
        showPrivacyPinSheet = true
      }
    }
  }

  func unlockPrivacySpace(pin: String) async -> Bool {
    do {
      let method = privacyStatus.hasPin ? "privacyUnlock" : "privacySetPin"
      let snapshot: MarcoAppSnapshot = try await bridge.call(method, params: ["pin": pin])
      applySnapshot(snapshot)
      showPrivacyPinSheet = false
      showToast("已进入隐私空间")
      await loadHome(forceRefresh: true)
      return true
    } catch {
      showToast(error.localizedDescription, isError: true)
      return false
    }
  }

  func lockPrivacySpace() async {
    do {
      let snapshot: MarcoAppSnapshot = try await bridge.call("privacyLock")
      applySnapshot(snapshot)
      showToast("已退出隐私空间")
      await loadHome(forceRefresh: true)
    } catch {
      showToast(error.localizedDescription, isError: true)
    }
  }

  // MARK: - Home, Curated & Categories

  func selectSite(_ key: String) async {
    selectedSiteKey = key
    do {
      try await bridge.callVoid("selectSite", params: ["siteKey": key])
      selectedCategoryId = ""
      categoryVideos = []
      await loadHome(forceRefresh: false)
    } catch {
      showToast("切换片源失败：\(error.localizedDescription)", isError: true)
    }
  }

  func loadHome(forceRefresh: Bool) async {
    homeLoadGen += 1
    let gen = homeLoadGen
    guard let site = activeSite else {
      homeCategories = []
      homeVideos = []
      homeError = nil
      isLoadingHome = false
      return
    }
    isLoadingHome = true
    homeError = nil
    do {
      let payload: MarcoHomePayload = try await bridge.call(
        "fetchHome",
        params: ["siteKey": site.key, "forceRefresh": forceRefresh]
      )
      guard gen == homeLoadGen else { return }
      homeCategories = payload.categories
      homeVideos = payload.listing.videos
      if selectedCategoryId.isEmpty, let firstCat = payload.categories.first {
        selectedCategoryId = firstCat.id
      }
    } catch {
      guard gen == homeLoadGen else { return }
      homeError = error.localizedDescription
    }
    if gen == homeLoadGen {
      isLoadingHome = false
    }
  }

  func loadCuratedModules(forceRefresh: Bool) async {
    guard settings.showCuratedDiscovery else { return }
    if !forceRefresh && !curatedModules.isEmpty { return }
    isLoadingCurated = true
    struct CuratedWrapper: Decodable {
      let modules: [MarcoCuratedModule]
    }
    if let res: CuratedWrapper = try? await bridge.call(
      "fetchCuratedModules",
      params: ["forceRefresh": forceRefresh]
    ) {
      curatedModules = res.modules
    }
    isLoadingCurated = false
  }

  func loadCategory(categoryId: String, reset: Bool = true) async {
    guard let site = activeSite else { return }
    categoryLoadGen += 1
    let gen = categoryLoadGen
    if reset {
      selectedCategoryId = categoryId
      categoryPage = 1
      categoryPageCount = 1
      categoryVideos = []
    }
    let nextPage = reset ? 1 : (categoryPage + 1)
    if !reset && nextPage > categoryPageCount { return }
    isLoadingCategory = true
    do {
      var params: [String: Any] = [
        "siteKey": site.key,
        "categoryId": categoryId,
        "page": nextPage,
      ]
      if !categoryAreaFilter.isEmpty { params["area"] = categoryAreaFilter }
      if !categoryYearFilter.isEmpty { params["year"] = categoryYearFilter }
      let listing: MarcoListing = try await bridge.call("fetchCategory", params: params)
      guard gen == categoryLoadGen else { return }
      categoryPage = listing.page
      categoryPageCount = max(listing.pageCount, listing.page)
      if reset {
        categoryVideos = listing.videos
      } else {
        categoryVideos.append(contentsOf: listing.videos)
      }
    } catch {
      guard gen == categoryLoadGen else { return }
      showToast("加载分类失败：\(error.localizedDescription)", isError: true)
    }
    if gen == categoryLoadGen {
      isLoadingCategory = false
    }
  }

  // MARK: - Search

  func startGlobalSearch(_ query: String) async {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    searchQuery = trimmed
    if let prev = activeSearchId {
      try? await bridge.callVoid("searchCancel", params: ["searchId": prev])
    }
    guard !trimmed.isEmpty else {
      searchBatches = []
      isSearching = false
      return
    }
    let sid = UUID().uuidString
    activeSearchId = sid
    searchBatches = []
    searchSelectedSiteKey = ""
    isSearching = true
    if !searchHistory.contains(trimmed) {
      searchHistory.insert(trimmed, at: 0)
    }
    do {
      try await bridge.callVoid("searchStart", params: ["searchId": sid, "keyword": trimmed])
    } catch {
      isSearching = false
      showToast("搜索失败：\(error.localizedDescription)", isError: true)
    }
  }

  func cancelGlobalSearch() async {
    guard let sid = activeSearchId else { return }
    activeSearchId = nil
    isSearching = false
    try? await bridge.callVoid("searchCancel", params: ["searchId": sid])
  }

  func clearSearchHistory() async {
    searchHistory = []
    try? await bridge.callVoid("clearSearchHistory")
  }

  // MARK: - Detail & Cast & Scraping

  func openDetail(video: MarcoVideo, resolveCurated: Bool = false) {
    let target = DetailNavigationTarget(
      siteKey: video.siteKey.isEmpty ? (activeSite?.key ?? "") : video.siteKey,
      videoId: video.id,
      title: video.title,
      poster: video.poster,
      remarks: video.remarks,
      resolveCurated: resolveCurated || video.siteKey == "__curated_discovery__"
    )
    presentedDetailTarget = target
    Task { await loadDetail(for: target) }
  }

  func openDetailFromFavorite(_ fav: MarcoFavorite) {
    let target = DetailNavigationTarget(
      siteKey: fav.site,
      videoId: fav.videoId,
      title: fav.title,
      poster: fav.poster,
      remarks: fav.remarks
    )
    presentedDetailTarget = target
    Task { await loadDetail(for: target) }
  }

  func openDetailFromHistory(_ item: MarcoHistoryItem) {
    let target = DetailNavigationTarget(
      siteKey: item.site,
      videoId: item.videoId,
      title: item.title,
      poster: item.poster
    )
    presentedDetailTarget = target
    Task { await loadDetail(for: target) }
  }

  func loadDetail(for target: DetailNavigationTarget) async {
    detailLoadGen += 1
    let gen = detailLoadGen
    isLoadingDetail = true
    detailError = nil
    detailPayload = nil
    detailCast = []
    do {
      let payload: MarcoDetailPayload = try await bridge.call(
        "fetchDetail",
        params: [
          "siteKey": target.siteKey,
          "videoId": target.videoId,
          "title": target.title,
          "poster": target.poster,
          "remarks": target.remarks,
          "resolveCurated": target.resolveCurated,
        ]
      )
      guard gen == detailLoadGen, presentedDetailTarget?.id == target.id else { return }
      detailPayload = payload
      if !payload.video.actor.isEmpty {
        struct CastWrapper: Decodable { let cast: [MarcoCastMember] }
        if let castRes: CastWrapper = try? await bridge.call(
          "fetchCastAvatars",
          params: [
            "title": payload.video.title,
            "actorRaw": payload.video.actor,
            "year": payload.video.year,
          ]
        ) {
          guard gen == detailLoadGen, presentedDetailTarget?.id == target.id else { return }
          detailCast = castRes.cast
        }
      }
    } catch {
      guard gen == detailLoadGen, presentedDetailTarget?.id == target.id else { return }
      detailError = error.localizedDescription
    }
    if gen == detailLoadGen {
      isLoadingDetail = false
    }
  }

  func toggleFavorite(siteKey: String, video: MarcoVideo) async {
    struct FavResult: Decodable {
      let isFavorite: Bool
      let favorites: [MarcoFavorite]
    }
    do {
      let res: FavResult = try await bridge.call(
        "toggleFavorite",
        params: [
          "siteKey": siteKey,
          "videoId": video.id,
          "title": video.title,
          "poster": video.poster,
          "remarks": video.remarks,
        ]
      )
      favorites = res.favorites
      if let cur = detailPayload, cur.video.id == video.id {
        detailPayload = MarcoDetailPayload(
          siteKey: cur.siteKey,
          siteName: cur.siteName,
          video: cur.video,
          isFavorite: res.isFavorite,
          history: cur.history,
          skipIntroSec: cur.skipIntroSec,
          skipOutroSec: cur.skipOutroSec,
          scrapeOverride: cur.scrapeOverride,
          recommendedLineIndex: cur.recommendedLineIndex
        )
      }
      showToast(res.isFavorite ? "已加入收藏" : "已取消收藏")
    } catch {
      showToast("操作失败：\(error.localizedDescription)", isError: true)
    }
  }

  func removeHistoryItem(_ item: MarcoHistoryItem) async {
    struct HistRes: Decodable { let history: [MarcoHistoryItem] }
    if let res: HistRes = try? await bridge.call(
      "removeHistoryItem",
      params: ["siteKey": item.site, "videoId": item.videoId]
    ) {
      history = res.history
    }
  }

  func clearHistory() async {
    try? await bridge.callVoid("clearHistory")
    history = []
    showToast("已清空观看历史")
  }

  // MARK: - Live TV

  func loadLiveGroups(sourceId: String? = nil, forceRefresh: Bool = false) async {
    let targetId = sourceId ?? (selectedLiveSourceId.isEmpty ? (lives.first?.id ?? "") : selectedLiveSourceId)
    guard !targetId.isEmpty else {
      liveGroups = []
      return
    }
    selectedLiveSourceId = targetId
    isLoadingLive = true
    liveError = nil
    struct LiveRes: Decodable {
      let groups: [MarcoLiveGroup]
      let sourceId: String
    }
    do {
      let res: LiveRes = try await bridge.call(
        "fetchLiveGroups",
        params: ["sourceId": targetId, "forceRefresh": forceRefresh]
      )
      liveGroups = res.groups
    } catch {
      liveError = error.localizedDescription
    }
    isLoadingLive = false
  }

  func probeCurrentLiveSource() async {
    guard !selectedLiveSourceId.isEmpty else { return }
    if isProbingLive, let pid = activeLiveProbeId {
      try? await bridge.callVoid("cancelLiveProbe", params: ["probeId": pid])
      isProbingLive = false
      liveProbeProgressText = ""
      return
    }
    let pid = UUID().uuidString
    activeLiveProbeId = pid
    isProbingLive = true
    liveProbeProgressText = "准备测速…"
    do {
      try await bridge.callVoid(
        "probeLiveChannels",
        params: ["probeId": pid, "sourceId": selectedLiveSourceId]
      )
    } catch {
      isProbingLive = false
      liveProbeProgressText = ""
      showToast("测速失败：\(error.localizedDescription)", isError: true)
    }
  }

  func importStandaloneLive(name: String, url: String, inlineContent: String, userAgent: String) async -> Bool {
    do {
      let snapshot: MarcoAppSnapshot = try await bridge.call(
        "importStandaloneLive",
        params: [
          "name": name,
          "url": url,
          "inlineContent": inlineContent,
          "userAgent": userAgent,
          "autoCategorize": settings.liveAutoCategorize,
        ]
      )
      applySnapshot(snapshot)
      if let last = snapshot.lives.last {
        await loadLiveGroups(sourceId: last.id, forceRefresh: true)
      }
      showToast("已导入独立直播源")
      return true
    } catch {
      showToast("导入直播源失败：\(error.localizedDescription)", isError: true)
      return false
    }
  }

  // MARK: - Playback Bridge Helpers

  func startPlayback(request: MarcoPlaybackRequest) {
    activePlaybackRequest = request
  }

  func closePlayback() {
    activePlaybackRequest = nil
  }

  func resolvePlayback(
    sessionId: String,
    siteKey: String,
    videoId: String,
    title: String,
    lineName: String,
    episodeIndex: Int,
    episode: MarcoEpisode,
    isLive: Bool
  ) async throws -> MarcoPlaybackResolution {
    var epDict: [String: Any] = [
      "name": episode.name,
      "url": episode.url,
      "headers": episode.headers,
      "externalAudioUrl": episode.externalAudioUrl,
      "sourceItemId": episode.sourceItemId,
      "originalFileName": episode.originalFileName,
      "directoryPath": episode.directoryPath,
      "cloudProvider": episode.cloudProvider,
    ]
    if let s = episode.sourceSeasonNumber { epDict["sourceSeasonNumber"] = s }
    if let e = episode.sourceEpisodeNumber { epDict["sourceEpisodeNumber"] = e }
    return try await bridge.call(
      "resolvePlayback",
      params: [
        "sessionId": sessionId,
        "siteKey": siteKey,
        "videoId": videoId,
        "title": title,
        "lineName": lineName,
        "episodeIndex": episodeIndex,
        "episode": epDict,
        "isLive": isLive,
      ]
    )
  }

  func releasePlaybackLease(sessionId: String) async {
    try? await bridge.callVoid("releasePlaybackLease", params: ["sessionId": sessionId])
  }

  func reportPlaybackProgress(
    sessionId: String,
    siteKey: String,
    videoId: String,
    title: String,
    poster: String,
    lineName: String,
    episodeName: String,
    episodeIndex: Int,
    positionMs: Int,
    durationMs: Int,
    paused: Bool
  ) async {
    try? await bridge.callVoid(
      "reportPlaybackProgress",
      params: [
        "sessionId": sessionId,
        "siteKey": siteKey,
        "videoId": videoId,
        "title": title,
        "poster": poster,
        "lineName": lineName,
        "episodeName": episodeName,
        "episodeIndex": episodeIndex,
        "positionMs": positionMs,
        "durationMs": durationMs,
        "paused": paused,
      ]
    )
  }

  func prebufferNextEpisode(siteKey: String, episode: MarcoEpisode, lineName: String) async {
    var epDict: [String: Any] = [
      "name": episode.name,
      "url": episode.url,
      "headers": episode.headers,
      "externalAudioUrl": episode.externalAudioUrl,
      "sourceItemId": episode.sourceItemId,
      "originalFileName": episode.originalFileName,
      "directoryPath": episode.directoryPath,
      "cloudProvider": episode.cloudProvider,
    ]
    if let s = episode.sourceSeasonNumber { epDict["sourceSeasonNumber"] = s }
    if let e = episode.sourceEpisodeNumber { epDict["sourceEpisodeNumber"] = e }
    try? await bridge.callVoid(
      "prebufferNextEpisode",
      params: [
        "siteKey": siteKey,
        "lineName": lineName,
        "episode": epDict,
      ]
    )
  }

  func fetchAnime4kShaderPaths(preset: MarcoAnime4kPreset) async -> [String] {
    struct ShaderRes: Decodable { let shaderPaths: [String] }
    let res: ShaderRes? = try? await bridge.call(
      "getAnime4kShaders",
      params: ["preset": preset.rawValue]
    )
    settings.anime4kPreset = preset.rawValue
    return res?.shaderPaths ?? []
  }

  func setVideoSkip(siteKey: String, videoId: String, introSec: Int?, outroSec: Int?) async {
    var params: [String: Any] = ["siteKey": siteKey, "videoId": videoId]
    if let intro = introSec { params["introSec"] = intro }
    if let outro = outroSec { params["outroSec"] = outro }
    try? await bridge.callVoid("setVideoSkip", params: params)
    showToast("已保存本片片头/片尾跳过设置")
  }

  func clearAllVideoSkips() async {
    struct SkipClearRes: Decodable { let videoSkipRecordCount: Int? }
    do {
      let res: SkipClearRes = try await bridge.call("clearAllVideoSkips")
      settings.videoSkipRecordCount = res.videoSkipRecordCount ?? 0
      showToast("已清空全部单片跳过记录")
    } catch {
      showToast("清空跳过记录失败：\(error.localizedDescription)", isError: true)
    }
  }

  // MARK: - Danmaku

  func loadDanmuSession(
    title: String,
    episodeNumber: Int,
    seasonNumber: Int? = nil,
    fileName: String = "",
    durationSec: Double = 0,
    animeIdOverride: Int? = nil,
    episodeIdOverride: Int? = nil,
    sourceOrigin: String? = nil
  ) async -> MarcoDanmuSessionPayload? {
    var params: [String: Any] = [
      "queryTitle": title,
      "episodeNumber": episodeNumber,
      "fileName": fileName,
      "durationSec": durationSec,
    ]
    if let s = seasonNumber { params["seasonNumber"] = s }
    if let aid = animeIdOverride, aid > 0 { params["animeIdOverride"] = aid }
    if let eid = episodeIdOverride, eid > 0 { params["episodeIdOverride"] = eid }
    if let origin = sourceOrigin, !origin.isEmpty { params["sourceOrigin"] = origin }
    return try? await bridge.call("danmuMatchAndOpen", params: params)
  }

  func fetchDanmuByEpisodeId(episodeId: Int, sourceOrigin: String = "") async -> [MarcoDanmuComment] {
    struct CommentsRes: Decodable { let comments: [MarcoDanmuComment] }
    var params: [String: Any] = ["episodeId": episodeId]
    if !sourceOrigin.isEmpty { params["sourceOrigin"] = sourceOrigin }
    let res: CommentsRes? = try? await bridge.call("danmuFetchByEpisodeId", params: params)
    return res?.comments ?? []
  }

  func saveDanmuSettings(_ updated: MarcoDanmuSettings) async {
    danmuSettings = updated
    do {
      try await bridge.callVoid("danmuSaveSettings", params: ["settings": updated.toDictionary()])
    } catch {
      showToast("保存弹幕设置失败：\(error.localizedDescription)", isError: true)
    }
  }

  // MARK: - Subscriptions, Import, Emby, Depots

  func importConfig(
    url: String = "",
    rawText: String = "",
    filePath: String = "",
    group: String = "默认分组",
    isPrivate: Bool = false,
    name: String = ""
  ) async -> Bool {
    do {
      let snapshot: MarcoAppSnapshot = try await bridge.call(
        "importConfig",
        params: [
          "url": url,
          "rawText": rawText,
          "filePath": filePath,
          "group": group,
          "isPrivate": isPrivate,
          "name": name,
        ]
      )
      applySnapshot(snapshot)
      showToast("配置源导入成功")
      await loadHome(forceRefresh: true)
      return true
    } catch {
      showToast("导入失败：\(error.localizedDescription)", isError: true)
      return false
    }
  }

  func connectEmby(
    useHttps: Bool,
    host: String,
    port: String,
    path: String,
    username: String,
    password: String,
    group: String = "媒体库",
    isPrivate: Bool = false,
    label: String = ""
  ) async -> Bool {
    do {
      let snapshot: MarcoAppSnapshot = try await bridge.call(
        "connectEmby",
        params: [
          "useHttps": useHttps,
          "host": host,
          "port": port,
          "path": path,
          "username": username,
          "password": password,
          "group": group,
          "isPrivate": isPrivate,
          "label": label,
        ]
      )
      applySnapshot(snapshot)
      showToast("Emby 媒体库连接成功")
      await loadHome(forceRefresh: true)
      return true
    } catch {
      showToast("连接 Emby 失败：\(error.localizedDescription)", isError: true)
      return false
    }
  }

  func refreshSubscriptions(subscriptionId: String? = nil) async {
    struct RefreshRes: Decodable {
      let refreshedCount: Int
      let failedCount: Int
      let message: String
      let snapshot: MarcoAppSnapshot?
    }
    do {
      var params: [String: Any] = [:]
      if let sid = subscriptionId { params["subscriptionId"] = sid }
      let res: RefreshRes = try await bridge.call("refreshSubscriptions", params: params)
      if let snap = res.snapshot {
        applySnapshot(snap)
      }
      showToast(res.message.isEmpty ? "已刷新 \(res.refreshedCount) 个订阅" : res.message)
      await loadHome(forceRefresh: true)
    } catch {
      showToast("刷新订阅失败：\(error.localizedDescription)", isError: true)
    }
  }

  func switchDepot(_ depot: MarcoDepot) async {
    do {
      let snapshot: MarcoAppSnapshot = try await bridge.call(
        "switchDepot",
        params: [
          "subscriptionId": depot.subscriptionId,
          "depotName": depot.name,
          "depotUrl": depot.url,
        ]
      )
      applySnapshot(snapshot)
      showToast("已切换仓库：\(depot.name)")
      await loadHome(forceRefresh: true)
    } catch {
      showToast("切换仓库失败：\(error.localizedDescription)", isError: true)
    }
  }

  func updateSubscription(id: String, enabled: Bool? = nil, group: String? = nil, isPrivate: Bool? = nil) async {
    var params: [String: Any] = ["id": id]
    if let e = enabled { params["enabled"] = e }
    if let g = group { params["group"] = g }
    if let p = isPrivate { params["isPrivate"] = p }
    do {
      let snapshot: MarcoAppSnapshot = try await bridge.call("updateSubscription", params: params)
      applySnapshot(snapshot)
    } catch {
      showToast("更新订阅失败：\(error.localizedDescription)", isError: true)
    }
  }

  func deleteSubscription(id: String) async {
    do {
      let snapshot: MarcoAppSnapshot = try await bridge.call("deleteSubscription", params: ["id": id])
      applySnapshot(snapshot)
      showToast("已删除订阅")
      await loadHome(forceRefresh: true)
    } catch {
      showToast("删除订阅失败：\(error.localizedDescription)", isError: true)
    }
  }

  func restoreAllRemovedSites() async {
    if let snapshot: MarcoAppSnapshot = try? await bridge.call("resetRemovedSites") {
      applySnapshot(snapshot)
      showToast("已恢复全部隐藏片源")
    }
  }

  // MARK: - Downloads

  func enqueueDownloads(siteKey: String, video: MarcoVideo, lineName: String, episodes: [(index: Int, episode: MarcoEpisode)]) async {
    struct DlRes: Decodable { let downloads: [MarcoDownloadTask] }
    let items: [[String: Any]] = episodes.map { pair in
      [
        "index": pair.index,
        "episode": [
          "name": pair.episode.name,
          "url": pair.episode.url,
          "headers": pair.episode.headers,
          "externalAudioUrl": pair.episode.externalAudioUrl,
          "sourceItemId": pair.episode.sourceItemId,
          "originalFileName": pair.episode.originalFileName,
        ],
      ]
    }
    do {
      let res: DlRes = try await bridge.call(
        "downloadEnqueue",
        params: [
          "siteKey": siteKey,
          "videoId": video.id,
          "title": video.title,
          "poster": video.poster,
          "lineName": lineName,
          "episodes": items,
        ]
      )
      downloads = res.downloads
      showToast("已添加 \(episodes.count) 集至离线下载")
    } catch {
      showToast("添加下载失败：\(error.localizedDescription)", isError: true)
    }
  }

  func pauseDownload(id: String) async {
    struct DlRes: Decodable { let downloads: [MarcoDownloadTask] }
    if let res: DlRes = try? await bridge.call("downloadPause", params: ["id": id]) {
      downloads = res.downloads
    }
  }

  func resumeDownload(id: String) async {
    struct DlRes: Decodable { let downloads: [MarcoDownloadTask] }
    if let res: DlRes = try? await bridge.call("downloadResume", params: ["id": id]) {
      downloads = res.downloads
    }
  }

  func removeDownload(id: String) async {
    struct DlRes: Decodable { let downloads: [MarcoDownloadTask] }
    if let res: DlRes = try? await bridge.call("downloadRemove", params: ["id": id]) {
      downloads = res.downloads
    }
  }

  func openDownloadsFolder() async {
    try? await bridge.callVoid("downloadOpenFolder")
  }

  // MARK: - Netdisk & Quark Drive

  func startNetdiskQr(drive: String) async throws -> MarcoNetdiskQrSession {
    try await bridge.call("netdiskStartQr", params: ["drive": drive])
  }

  func pollNetdiskQr(drive: String, sessionJson: String) async throws -> MarcoNetdiskPollResult {
    try await bridge.call("netdiskPollQr", params: ["drive": drive, "sessionJson": sessionJson])
  }

  func abortNetdiskPoll(drive: String) async {
    try? await bridge.callVoid("netdiskAbortPoll", params: ["drive": drive])
  }

  func saveNetdiskCredential(drive: String, credential: String) async -> Bool {
    struct NetdiskRes: Decodable {
      let netdiskStatus: [MarcoNetdiskDriveStatus]
      let driveOrder: [String]
    }
    do {
      let res: NetdiskRes = try await bridge.call(
        "netdiskSaveCredential",
        params: ["drive": drive, "credential": credential]
      )
      netdiskStatus = res.netdiskStatus
      driveOrder = res.driveOrder
      showToast("网盘凭据已保存")
      return true
    } catch {
      showToast("保存网盘凭据失败：\(error.localizedDescription)", isError: true)
      return false
    }
  }

  func clearNetdiskCredential(drive: String) async {
    struct NetdiskRes: Decodable {
      let netdiskStatus: [MarcoNetdiskDriveStatus]
      let driveOrder: [String]
    }
    if let res: NetdiskRes = try? await bridge.call("netdiskClearCredential", params: ["drive": drive]) {
      netdiskStatus = res.netdiskStatus
      driveOrder = res.driveOrder
      showToast("已退出网盘账号")
    }
  }

  func setDriveOrder(_ order: [String]) async {
    driveOrder = order
    try? await bridge.callVoid("netdiskSetOrder", params: ["order": order])
  }

  func loadQuarkOwnedFolder(folderId: String = "0", folderName: String? = nil) async {
    isLoadingQuarkFiles = true
    quarkError = nil
    if folderId == "0" {
      quarkFolderStack = [("0", "夸克网盘")]
    } else if let name = folderName, !quarkFolderStack.contains(where: { $0.id == folderId }) {
      quarkFolderStack.append((folderId, name))
    }
    struct QuarkRes: Decodable { let items: [MarcoQuarkFileItem] }
    do {
      let res: QuarkRes = try await bridge.call(
        "quarkListOwned",
        params: ["folderId": folderId, "page": 1]
      )
      quarkFiles = res.items
    } catch {
      quarkError = error.localizedDescription
    }
    isLoadingQuarkFiles = false
  }

  func playQuarkOwnedFile(_ item: MarcoQuarkFileItem) {
    let ep = MarcoEpisode(
      name: item.name,
      url: "mmquark://owned/\(item.id)",
      sourceItemId: item.id,
      originalFileName: item.name,
      cloudProvider: "quark"
    )
    let req = MarcoPlaybackRequest(
      siteKey: "__quark_owned__",
      siteName: "夸克网盘",
      videoId: item.id,
      title: item.name,
      lineName: "夸克原画",
      episodes: [ep],
      initialEpisodeIndex: 0
    )
    startPlayback(request: req)
  }

  // MARK: - Settings, Sync, Backup, Spider, Update & Diagnostics

  func updateSettings(_ patch: [String: Any]) async {
    struct SettingsRes: Decodable {
      let settings: MarcoSettings
      let cacheStats: MarcoCacheStats
    }
    do {
      let res: SettingsRes = try await bridge.call("settingsUpdate", params: ["patch": patch])
      settings = res.settings
      cacheStats = res.cacheStats
      if let mode = patch["appThemeMode"] as? String {
        applyThemeModeToApp(mode)
      }
    } catch {
      showToast("保存设置失败：\(error.localizedDescription)", isError: true)
    }
  }

  func clearCache(scope: String) async {
    if scope == "all" || scope == "poster" {
      MarcoPosterImageCache.shared.clear()
      URLCache.shared.removeAllCachedResponses()
    }
    struct CacheRes: Decodable { let cacheStats: MarcoCacheStats }
    if let res: CacheRes = try? await bridge.call("cacheClear", params: ["scope": scope]) {
      cacheStats = res.cacheStats
    }
    if scope == "all" || scope == "search" {
      searchHistory = []
    }
    showToast("缓存已清理")
  }

  func saveWebdavConfig(
    url: String,
    user: String,
    password: String?,
    autoSync: Bool,
    syncSubs: Bool,
    syncHistory: Bool,
    syncDanmu: Bool
  ) async {
    var params: [String: Any] = [
      "url": url,
      "user": user,
      "autoSync": autoSync,
      "syncSubs": syncSubs,
      "syncHistory": syncHistory,
      "syncDanmu": syncDanmu,
    ]
    if let pw = password, !pw.isEmpty {
      params["password"] = pw
    }
    do {
      let updated: MarcoSyncConfig = try await bridge.call("syncSaveWebdav", params: params)
      syncConfig = updated
      showToast("WebDAV 配置已保存")
    } catch {
      showToast("保存 WebDAV 失败：\(error.localizedDescription)", isError: true)
    }
  }

  func runWebdavSync() async {
    struct SyncRes: Decodable {
      let message: String
      let snapshot: MarcoAppSnapshot?
    }
    do {
      let res: SyncRes = try await bridge.call("syncRunWebdav")
      if let snap = res.snapshot {
        applySnapshot(snap)
      }
      showToast(res.message.isEmpty ? "WebDAV 同步完成" : res.message)
    } catch {
      showToast("WebDAV 同步失败：\(error.localizedDescription)", isError: true)
    }
  }

  func authorizeDanmuOrigin(origin: String, authorized: Bool) async {
    do {
      let updated: MarcoSyncConfig = try await bridge.call(
        "syncAuthorizeDanmuOrigin",
        params: ["origin": origin, "authorized": authorized]
      )
      syncConfig = updated
      showToast(authorized ? "已授权弹幕源：\(origin)" : "已忽略弹幕源：\(origin)")
    } catch {
      showToast("弹幕源授权更新失败：\(error.localizedDescription)", isError: true)
    }
  }

  func startLanSyncServer() async {
    do {
      lanServerInfo = try await bridge.call("lanSyncStartServer")
    } catch {
      showToast("启动局域网快传失败：\(error.localizedDescription)", isError: true)
    }
  }

  func stopLanSyncServer() async {
    try? await bridge.callVoid("lanSyncStopServer")
    lanServerInfo = MarcoLanServerInfo()
  }

  func syncWithLanPeer(_ urlOrQr: String) async {
    struct SyncRes: Decodable {
      let message: String
      let snapshot: MarcoAppSnapshot?
    }
    do {
      let res: SyncRes = try await bridge.call("lanSyncWithPeer", params: ["urlOrQr": urlOrQr])
      if let snap = res.snapshot {
        applySnapshot(snap)
      }
      showToast(res.message.isEmpty ? "局域网同步完成" : res.message)
    } catch {
      showToast("局域网同步失败：\(error.localizedDescription)", isError: true)
    }
  }

  func exportBackupJson() async -> String? {
    do {
      let dict = try await bridge.callDictionary("backupExportJson")
      return dict["json"] as? String
    } catch {
      showToast("导出备份失败：\(error.localizedDescription)", isError: true)
      return nil
    }
  }

  func importBackupJson(_ rawJson: String) async -> Bool {
    do {
      let snapshot: MarcoAppSnapshot = try await bridge.call("backupImportJson", params: ["json": rawJson])
      applySnapshot(snapshot)
      showToast("备份恢复成功")
      await loadHome(forceRefresh: true)
      return true
    } catch {
      showToast("恢复备份失败：\(error.localizedDescription)", isError: true)
      return false
    }
  }

  func saveSpiderGateway(enabled: Bool, url: String, token: String?, deviceName: String) async {
    var params: [String: Any] = [
      "enabled": enabled,
      "url": url,
      "deviceName": deviceName,
    ]
    if let t = token, !t.isEmpty { params["token"] = t }
    do {
      spiderStatus = try await bridge.call("spiderSaveGateway", params: params)
      showToast("Spider 网关配置已保存")
    } catch {
      showToast("保存 Spider 网关失败：\(error.localizedDescription)", isError: true)
    }
  }

  func checkForUpdates(presentSheet: Bool = true) async {
    isCheckingUpdate = true
    if presentSheet { showUpdateSheet = true }
    do {
      updateInfo = try await bridge.call("updateCheck")
    } catch {
      showToast("检查更新失败：\(error.localizedDescription)", isError: true)
    }
    isCheckingUpdate = false
  }

  func downloadUpdatePackage() async {
    updateDownloadProgress = 0
    updateDownloadStatus = "正在准备下载…"
    do {
      let dict = try await bridge.callDictionary("updateDownload")
      let path = (dict["filePath"] as? String) ?? ""
      updateDownloadProgress = 1.0
      updateDownloadStatus = path.isEmpty ? "下载并校验完成" : "已保存到：\(path)"
      showToast("更新包下载并 SHA-256 校验通过，已在访达中显示")
    } catch {
      updateDownloadProgress = nil
      updateDownloadStatus = ""
      showToast("下载更新失败：\(error.localizedDescription)", isError: true)
    }
  }

  func exportDiagnosticsBundle() async {
    do {
      let dict = try await bridge.callDictionary("diagnosticsExport")
      let path = (dict["filePath"] as? String) ?? ""
      showToast(path.isEmpty ? "已导出诊断日志包" : "已导出诊断日志：\(URL(fileURLWithPath: path).lastPathComponent)")
    } catch {
      showToast("导出诊断日志失败：\(error.localizedDescription)", isError: true)
    }
  }

  // MARK: - Series Scrape Helpers

  func searchScrapeCandidates(keyword: String) async -> [MarcoScrapeCandidate] {
    struct Res: Decodable { let candidates: [MarcoScrapeCandidate] }
    let res: Res? = try? await bridge.call("searchScrapeCandidates", params: ["keyword": keyword])
    return res?.candidates ?? []
  }

  func saveScrapeOverride(siteKey: String, videoId: String, override: MarcoScrapeOverride) async {
    do {
      try await bridge.callVoid(
        "saveScrapeOverride",
        params: [
          "siteKey": siteKey,
          "videoId": videoId,
          "override": override.toDictionary(),
        ]
      )
      showToast("已保存剧集刮削校准")
      if let target = presentedDetailTarget, target.videoId == videoId {
        await loadDetail(for: target)
      }
    } catch {
      showToast("保存校准失败：\(error.localizedDescription)", isError: true)
    }
  }
}

// MARK: - Detail Payload Memberwise Helper

extension MarcoDetailPayload {
  init(
    siteKey: String,
    siteName: String,
    video: MarcoVideo,
    isFavorite: Bool,
    history: MarcoHistoryItem?,
    skipIntroSec: Int,
    skipOutroSec: Int,
    scrapeOverride: MarcoScrapeOverride?,
    recommendedLineIndex: Int = 0
  ) {
    self.siteKey = siteKey
    self.siteName = siteName
    self.video = video
    self.isFavorite = isFavorite
    self.history = history
    self.skipIntroSec = skipIntroSec
    self.skipOutroSec = skipOutroSec
    self.scrapeOverride = scrapeOverride
    self.recommendedLineIndex = recommendedLineIndex
  }
}

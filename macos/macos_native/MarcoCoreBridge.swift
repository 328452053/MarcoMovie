// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Combine
import CoreImage
import CryptoKit
import FlutterMacOS
import Foundation
import ImageIO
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
  var onRawSearchBatchEvent: ((String) -> Void)?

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
    if let rawHandler = onRawSearchBatchEvent,
       (jsonString.contains("\"event\":\"searchBatch\"") || jsonString.contains("\"event\": \"searchBatch\"")) {
      rawHandler(jsonString)
      return
    }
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
    onRawSearchBatchEvent = nil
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

// MARK: - Zero-Flicker 120fps Poster ImageIO Cache (Strong 900-Entry LRU + 400MB Disk Cache)

enum MarcoPosterDecodeTier: Int, Sendable, Hashable {
  case card = 480
  case landscape = 720
  case hero = 1920

  var largerOrEqualTiers: [MarcoPosterDecodeTier] {
    switch self {
    case .card:
      return [.card, .landscape, .hero]
    case .landscape:
      return [.landscape, .hero]
    case .hero:
      return [.hero]
    }
  }

  var fallbackSmallerTiers: [MarcoPosterDecodeTier] {
    switch self {
    case .card:
      return []
    case .landscape:
      return [.card]
    case .hero:
      return [.landscape, .card]
    }
  }
}

private struct MarcoPosterLRUKey: Hashable, Sendable {
  let normalizedUrl: String
  let tier: Int
}

private struct MarcoDecodedPosterPayload: @unchecked Sendable {
  let cgImage: CGImage
  let width: Int
  let height: Int
  let dominantRgb: (r: CGFloat, g: CGFloat, b: CGFloat)?
}

/// Thread-safe, strong-reference O(1) LRU cache protected by NSLock.
/// Never evicted spuriously by NSCache memory pressure during 120fps scrolling.
private final class MarcoStrongLRUCache<Key: Hashable, Value>: @unchecked Sendable {
  private final class Node {
    let key: Key
    var value: Value
    weak var prev: Node?
    var next: Node?

    init(key: Key, value: Value) {
      self.key = key
      self.value = value
    }
  }

  private let lock = NSLock()
  private let capacity: Int
  private var dict: [Key: Node] = [:]
  private var head: Node?
  private var tail: Node?

  init(capacity: Int) {
    self.capacity = max(16, capacity)
    self.dict.reserveCapacity(self.capacity + 16)
  }

  var count: Int {
    lock.lock()
    defer { lock.unlock() }
    return dict.count
  }

  func get(_ key: Key) -> Value? {
    lock.lock()
    defer { lock.unlock() }
    guard let node = dict[key] else { return nil }
    moveToHeadLocked(node)
    return node.value
  }

  func set(_ value: Value, forKey key: Key) {
    lock.lock()
    defer { lock.unlock() }
    if let existing = dict[key] {
      existing.value = value
      moveToHeadLocked(existing)
      return
    }
    let node = Node(key: key, value: value)
    dict[key] = node
    insertAtHeadLocked(node)
    while dict.count > capacity, let lru = tail {
      removeNodeLocked(lru)
      dict.removeValue(forKey: lru.key)
    }
  }

  func removeAll() {
    lock.lock()
    var cursor = head
    head = nil
    tail = nil
    dict.removeAll(keepingCapacity: true)
    lock.unlock()
    // Unlink iteratively outside lock to avoid deep recursive release.
    while let node = cursor {
      let next = node.next
      node.next = nil
      node.prev = nil
      cursor = next
    }
  }

  private func insertAtHeadLocked(_ node: Node) {
    node.prev = nil
    node.next = head
    head?.prev = node
    head = node
    if tail == nil {
      tail = node
    }
  }

  private func removeNodeLocked(_ node: Node) {
    let prev = node.prev
    let next = node.next
    if let prev = prev {
      prev.next = next
    } else {
      head = next
    }
    if let next = next {
      next.prev = prev
    } else {
      tail = prev
    }
    node.prev = nil
    node.next = nil
  }

  private func moveToHeadLocked(_ node: Node) {
    guard head !== node else { return }
    removeNodeLocked(node)
    insertAtHeadLocked(node)
  }
}

/// Persistent SHA-256 disk poster cache under ~/Library/Caches/MarcoMovie/Posters (400MB LRU cap).
private final class MarcoPosterDiskCache: @unchecked Sendable {
  let directory: URL
  let maxBytes: Int64 = 400 * 1024 * 1024
  let trimTargetBytes: Int64 = 320 * 1024 * 1024

  private let lock = NSLock()
  private var writesSinceLastTrim: Int = 0
  private var isTrimming: Bool = false

  init() {
    let baseCaches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
      ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
    self.directory = baseCaches
      .appendingPathComponent("MarcoMovie", isDirectory: true)
      .appendingPathComponent("Posters", isDirectory: true)
  }

  func sha256Hex(for key: String) -> String {
    let digest = CryptoKit.SHA256.hash(data: Data(key.utf8))
    return digest.map { String(format: "%02x", $0) }.joined()
  }

  func fileURL(for key: String) -> URL {
    directory.appendingPathComponent(sha256Hex(for: key) + ".img", isDirectory: false)
  }

  func readData(for key: String) -> Data? {
    guard !key.isEmpty else { return nil }
    let url = fileURL(for: key)
    let fm = FileManager.default
    guard fm.fileExists(atPath: url.path) else { return nil }
    guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), data.count > 256 else {
      return nil
    }
    // Touch mtime at most once per hour so LRU eviction keeps hot posters without write amplification.
    if let values = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
       let mtime = values.contentModificationDate,
       Date().timeIntervalSince(mtime) > 3600 {
      try? fm.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
    }
    return data
  }

  func writeData(_ data: Data, for key: String) {
    guard !key.isEmpty, data.count > 256 else { return }
    let fm = FileManager.default
    if !fm.fileExists(atPath: directory.path) {
      try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    let url = fileURL(for: key)
    try? data.write(to: url, options: .atomic)

    var shouldTrim = false
    lock.lock()
    writesSinceLastTrim += 1
    if writesSinceLastTrim >= 24 && !isTrimming {
      writesSinceLastTrim = 0
      isTrimming = true
      shouldTrim = true
    }
    lock.unlock()

    if shouldTrim {
      trimDiskCacheIfNeeded()
    }
  }

  func clearAll() {
    let fm = FileManager.default
    guard let items = try? fm.contentsOfDirectory(
      at: directory,
      includingPropertiesForKeys: nil,
      options: [.skipsHiddenFiles]
    ) else {
      return
    }
    for url in items {
      try? fm.removeItem(at: url)
    }
  }

  private func trimDiskCacheIfNeeded() {
    defer {
      lock.lock()
      isTrimming = false
      lock.unlock()
    }
    let fm = FileManager.default
    guard let urls = try? fm.contentsOfDirectory(
      at: directory,
      includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
      options: [.skipsHiddenFiles]
    ) else {
      return
    }
    var entries: [(url: URL, size: Int64, date: Date)] = []
    var totalBytes: Int64 = 0
    for url in urls {
      guard let rv = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else {
        continue
      }
      let size = Int64(rv.fileSize ?? 0)
      let date = rv.contentModificationDate ?? .distantPast
      entries.append((url, size, date))
      totalBytes += size
    }
    guard totalBytes > maxBytes else { return }
    entries.sort { $0.date < $1.date }
    for entry in entries {
      if totalBytes <= trimTargetBytes { break }
      try? fm.removeItem(at: entry.url)
      totalBytes -= entry.size
    }
  }
}

private struct MarcoBridgePosterFileRes: Decodable {
  let filePath: String
}

@MainActor
final class MarcoPosterImageCache {
  static let shared = MarcoPosterImageCache()
  static let memoryCacheCapacity = 900

  /// Strong-reference 900-entry in-memory LRU keyed by (normalizedUrl, tier.rawValue).
  private let memoryLRU = MarcoStrongLRUCache<MarcoPosterLRUKey, NSImage>(capacity: 900)
  /// Unified strong-reference normalized dominant color cache (composite + rawUrl + resolvedUrl aliases).
  private let colorLRU = MarcoStrongLRUCache<String, NSColor>(capacity: 2400)
  /// Persistent ~/Library/Caches/MarcoMovie/Posters disk store (SHA-256, 400MB LRU cap).
  private let diskCache = MarcoPosterDiskCache()

  private var inflight: [String: Task<NSImage?, Never>] = [:]
  private let doubanBidCookie: String = {
    let chars = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
    var s = "bid="
    for i in 0..<11 {
      s.append(chars[(i * 7 + 13) % chars.count])
    }
    return s
  }()

  private init() {}

  static func recommendedTier(
    preferHd: Bool,
    isLandscape: Bool,
    smartHeroFraming: Bool = false
  ) -> MarcoPosterDecodeTier {
    if preferHd || smartHeroFraming {
      return .hero
    }
    if isLandscape {
      return .landscape
    }
    return .card
  }

  /// Strips TVBox inline header suffixes and normalizes CDN variants so card/detail/hero share cache hits.
  nonisolated static func normalizeUrlKey(_ rawUrl: String) -> String {
    var clean = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
    if clean.isEmpty { return "" }
    if clean.hasPrefix("//") {
      clean = "https:" + clean
    }
    for marker in ["@Referer=", "@referer=", "@User-Agent=", "@user-agent=", "@Cookie=", "@cookie=", "|Referer=", "|User-Agent="] {
      if let range = clean.range(of: marker) {
        clean = String(clean[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        break
      }
    }
    if clean.contains("doubanio.com") {
      if clean.hasPrefix("http://") {
        clean = "https://" + clean.dropFirst("http://".count)
      }
      clean = clean
        .replacingOccurrences(of: "/s_ratio_poster/", with: "/l_ratio_poster/")
        .replacingOccurrences(of: "/m_ratio_poster/", with: "/l_ratio_poster/")
        .replacingOccurrences(of: "://img9.doubanio.com/", with: "://img3.doubanio.com/")
      if !clean.contains("qnmob") && clean.lowercased().hasSuffix(".webp") {
        clean = String(clean.dropLast(5)) + ".jpg"
      }
    } else if clean.contains("hdslb.com") || clean.contains("biliimg.com") {
      if clean.hasPrefix("http://") {
        clean = "https://" + clean.dropFirst("http://".count)
      }
      if let atIdx = clean.range(of: "@") {
        let suffix = clean[atIdx.lowerBound...]
        if suffix.contains("w_") || suffix.contains("h_") || suffix.hasSuffix(".webp") || suffix.hasSuffix(".jpg") {
          clean = String(clean[..<atIdx.lowerBound])
        }
      }
    }
    return clean
  }

  nonisolated static func normalizedColorKey(
    siteKey: String,
    videoId: String,
    title: String,
    rawUrl: String
  ) -> String {
    let sk = siteKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let vid = videoId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let t = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let u = normalizeUrlKey(rawUrl)
    return "c|\(sk)|\(vid)|\(t)|\(u)"
  }

  func cacheKey(
    urlString: String,
    title: String = "",
    year: String = "",
    preferHd: Bool = false,
    isLandscape: Bool = false,
    tier: MarcoPosterDecodeTier? = nil
  ) -> String {
    let u = Self.normalizeUrlKey(urlString)
    let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let y = year.trimmingCharacters(in: .whitespacesAndNewlines)
    let resolvedTier = tier ?? Self.recommendedTier(preferHd: preferHd, isLandscape: isLandscape)
    let mode = isLandscape ? "L" : (preferHd ? "H" : "P")
    return "\(mode)|\(resolvedTier.rawValue)|\(u)|\(t)|\(y)"
  }

  private func primarySlotKey(
    rawUrl: String,
    title: String = "",
    year: String = "",
    isLandscape: Bool = false
  ) -> String {
    let norm = Self.normalizeUrlKey(rawUrl)
    let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let y = year.trimmingCharacters(in: .whitespacesAndNewlines)
    if isLandscape {
      if !t.isEmpty {
        return "backdrop|\(norm)|\(t)|\(y)"
      }
      return norm.isEmpty ? "backdrop||\(t)|\(y)" : norm
    }
    if !norm.isEmpty {
      return norm
    }
    return t.isEmpty ? "" : "title|\(t)|\(y)"
  }

  /// Synchronous O(1) memory lookup by raw URL + decode tier (also checks larger tiers for instant reuse).
  func cachedImageSync(
    rawUrl: String,
    tier: MarcoPosterDecodeTier = .card
  ) -> NSImage? {
    let norm = Self.normalizeUrlKey(rawUrl)
    guard !norm.isEmpty else { return nil }
    for candidate in tier.largerOrEqualTiers {
      if let hit = memoryLRU.get(MarcoPosterLRUKey(normalizedUrl: norm, tier: candidate.rawValue)) {
        return hit
      }
    }
    return nil
  }

  nonisolated static let imageSession: URLSession = {
    let config = URLSessionConfiguration.default
    config.httpMaximumConnectionsPerHost = 12
    config.timeoutIntervalForRequest = 10
    config.timeoutIntervalForResource = 20
    config.requestCachePolicy = .returnCacheDataElseLoad
    return URLSession(configuration: config)
  }()

  private nonisolated static func isLikelyDirectLandscapeUrl(_ rawUrl: String) -> Bool {
    let lower = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !lower.isEmpty else { return false }
    if lower.contains("image.tmdb.org") || lower.contains("/t/p/w1280/") || lower.contains("/t/p/w780/") || lower.contains("/t/p/original/") {
      return true
    }
    return lower.contains("backdrop") || lower.contains("fanart") || lower.contains("landscape")
  }

  /// Synchronous O(1) memory lookup with full poster context and optional smaller-tier instant preview.
  func cachedImageSync(
    rawUrl: String,
    title: String,
    year: String = "",
    preferHd: Bool = false,
    isLandscape: Bool = false,
    tier: MarcoPosterDecodeTier? = nil,
    allowSmallerFallback: Bool = false
  ) -> NSImage? {
    let resolvedTier = tier ?? Self.recommendedTier(preferHd: preferHd, isLandscape: isLandscape)
    let norm = Self.normalizeUrlKey(rawUrl)
    let slot = primarySlotKey(rawUrl: rawUrl, title: title, year: year, isLandscape: isLandscape)

    if !slot.isEmpty {
      for candidate in resolvedTier.largerOrEqualTiers {
        if let hit = memoryLRU.get(MarcoPosterLRUKey(normalizedUrl: slot, tier: candidate.rawValue)) {
          return hit
        }
      }
    }
    if isLandscape && !norm.isEmpty {
      let directBackdropKey = "backdrop_url|\(norm)"
      for candidate in resolvedTier.largerOrEqualTiers {
        if let hit = memoryLRU.get(MarcoPosterLRUKey(normalizedUrl: directBackdropKey, tier: candidate.rawValue)) {
          return hit
        }
      }
    }
    if !norm.isEmpty && norm != slot && !isLandscape {
      for candidate in resolvedTier.largerOrEqualTiers {
        if let hit = memoryLRU.get(MarcoPosterLRUKey(normalizedUrl: norm, tier: candidate.rawValue)) {
          return hit
        }
      }
    }
    if allowSmallerFallback && !isLandscape {
      for smaller in resolvedTier.fallbackSmallerTiers {
        if !slot.isEmpty,
           let hit = memoryLRU.get(MarcoPosterLRUKey(normalizedUrl: slot, tier: smaller.rawValue)) {
          return hit
        }
        if !norm.isEmpty && norm != slot,
           let hit = memoryLRU.get(MarcoPosterLRUKey(normalizedUrl: norm, tier: smaller.rawValue)) {
          return hit
        }
      }
    }
    return nil
  }

  /// Backwards-compatible wrapper forwarding to O(1) strong LRU lookup.
  func cachedImage(
    for urlString: String,
    title: String = "",
    year: String = "",
    preferHd: Bool = false,
    isLandscape: Bool = false
  ) -> NSImage? {
    cachedImageSync(
      rawUrl: urlString,
      title: title,
      year: year,
      preferHd: preferHd,
      isLandscape: isLandscape,
      tier: nil,
      allowSmallerFallback: false
    )
  }

  func clear() {
    memoryLRU.removeAll()
    colorLRU.removeAll()
    for task in inflight.values {
      task.cancel()
    }
    inflight.removeAll()
    let disk = diskCache
    Task.detached(priority: .utility) {
      disk.clearAll()
    }
  }

  // MARK: - Unified Normalized Dominant Color Dictionary

  func registerColorAliases(
    color: NSColor,
    siteKey: String,
    videoId: String,
    title: String,
    rawUrl: String,
    resolvedUrl: String? = nil
  ) {
    let composite = Self.normalizedColorKey(
      siteKey: siteKey,
      videoId: videoId,
      title: title,
      rawUrl: rawUrl
    )
    colorLRU.set(color, forKey: composite)

    let trimmedRaw = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
    let normRaw = Self.normalizeUrlKey(rawUrl)
    if !normRaw.isEmpty {
      colorLRU.set(color, forKey: normRaw)
    }
    if !trimmedRaw.isEmpty && trimmedRaw != normRaw {
      colorLRU.set(color, forKey: trimmedRaw)
    }

    if let resolved = resolvedUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !resolved.isEmpty {
      let normResolved = Self.normalizeUrlKey(resolved)
      if !normResolved.isEmpty {
        colorLRU.set(color, forKey: normResolved)
      }
      if resolved != normResolved {
        colorLRU.set(color, forKey: resolved)
      }
    }

    let siteAgnostic = Self.normalizedColorKey(siteKey: "", videoId: "", title: title, rawUrl: rawUrl)
    colorLRU.set(color, forKey: siteAgnostic)

    let trimmedVid = videoId.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmedVid.isEmpty {
      let vidKey = Self.normalizedColorKey(siteKey: siteKey, videoId: trimmedVid, title: "", rawUrl: "")
      colorLRU.set(color, forKey: vidKey)
    }

    let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmedTitle.isEmpty {
      let titleKey = Self.normalizedColorKey(siteKey: "", videoId: "", title: trimmedTitle, rawUrl: "")
      colorLRU.set(color, forKey: titleKey)
    }
  }

  func cachedDominantColor(
    siteKey: String,
    videoId: String,
    title: String,
    rawUrl: String
  ) -> NSColor? {
    let composite = Self.normalizedColorKey(
      siteKey: siteKey,
      videoId: videoId,
      title: title,
      rawUrl: rawUrl
    )
    if let hit = colorLRU.get(composite) {
      return hit
    }
    let normRaw = Self.normalizeUrlKey(rawUrl)
    if !normRaw.isEmpty, let hit = colorLRU.get(normRaw) {
      return hit
    }
    let trimmedRaw = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmedRaw.isEmpty && trimmedRaw != normRaw, let hit = colorLRU.get(trimmedRaw) {
      return hit
    }
    let siteAgnostic = Self.normalizedColorKey(siteKey: "", videoId: "", title: title, rawUrl: rawUrl)
    if let hit = colorLRU.get(siteAgnostic) {
      return hit
    }
    let trimmedVid = videoId.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmedVid.isEmpty {
      let vidKey = Self.normalizedColorKey(siteKey: siteKey, videoId: trimmedVid, title: "", rawUrl: "")
      if let hit = colorLRU.get(vidKey) {
        return hit
      }
    }
    let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmedTitle.isEmpty {
      let titleKey = Self.normalizedColorKey(siteKey: "", videoId: "", title: trimmedTitle, rawUrl: "")
      if let hit = colorLRU.get(titleKey) {
        return hit
      }
    }
    return nil
  }

  func cachedDominantColor(for key: String) -> NSColor? {
    if let hit = colorLRU.get(key) {
      return hit
    }
    let norm = Self.normalizeUrlKey(key)
    if !norm.isEmpty, let hit = colorLRU.get(norm) {
      return hit
    }
    return nil
  }

  /// Extracts a vibrant atmospheric cinema color off the main thread for silky 120fps scrolling.
  func extractDominantColorAsync(
    for key: String,
    image: NSImage,
    siteKey: String = "",
    videoId: String = "",
    title: String = "",
    rawUrl: String = ""
  ) async -> NSColor {
    if !rawUrl.isEmpty || !title.isEmpty || !videoId.isEmpty {
      if let hit = cachedDominantColor(siteKey: siteKey, videoId: videoId, title: title, rawUrl: rawUrl) {
        return hit
      }
    }
    if let cached = colorLRU.get(key) {
      return cached
    }
    let fallback = NSColor(calibratedRed: 0.18, green: 0.34, blue: 0.62, alpha: 1.0)
    guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
      return fallback
    }
    let rgba: (r: CGFloat, g: CGFloat, b: CGFloat)? = await Task.detached(priority: .utility) {
      Self.sampleDominantRgb(from: cgImage)
    }.value
    guard let rgb = rgba else {
      return fallback
    }
    let tuned = Self.tuneCinemaDominantColor(from: rgb)
    colorLRU.set(tuned, forKey: key)
    if !rawUrl.isEmpty || !title.isEmpty || !videoId.isEmpty {
      registerColorAliases(
        color: tuned,
        siteKey: siteKey,
        videoId: videoId,
        title: title,
        rawUrl: rawUrl
      )
    }
    return tuned
  }

  /// Synchronous wrapper retained for compatibility; prefers cached color.
  func dominantColor(for key: String, image: NSImage) -> NSColor {
    if let cached = colorLRU.get(key) {
      return cached
    }
    let fallback = NSColor(calibratedRed: 0.18, green: 0.34, blue: 0.62, alpha: 1.0)
    guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
          let rgb = Self.sampleDominantRgb(from: cgImage) else {
      return fallback
    }
    let tuned = Self.tuneCinemaDominantColor(from: rgb)
    colorLRU.set(tuned, forKey: key)
    return tuned
  }

  /// Resolves or extracts a poster's dominant color asynchronously from memory, disk, or thumbnail fetch.
  func fetchOrExtractDominantColor(
    siteKey: String,
    videoId: String,
    title: String,
    rawUrl: String
  ) async -> NSColor? {
    if let hit = cachedDominantColor(siteKey: siteKey, videoId: videoId, title: title, rawUrl: rawUrl) {
      return hit
    }
    if let img = cachedImageSync(
      rawUrl: rawUrl,
      title: title,
      preferHd: false,
      isLandscape: false,
      tier: .card,
      allowSmallerFallback: true
    ) {
      let key = Self.normalizedColorKey(siteKey: siteKey, videoId: videoId, title: title, rawUrl: rawUrl)
      return await extractDominantColorAsync(
        for: key,
        image: img,
        siteKey: siteKey,
        videoId: videoId,
        title: title,
        rawUrl: rawUrl
      )
    }
    let _ = await load(
      urlString: rawUrl,
      title: title,
      videoId: videoId,
      siteKey: siteKey,
      preferHd: false,
      isLandscape: false,
      tier: .card
    )
    return cachedDominantColor(siteKey: siteKey, videoId: videoId, title: title, rawUrl: rawUrl)
  }

  // MARK: - Off-Main ImageIO Thumbnail Decode & Vibrant Cinema Color Sampling

  private nonisolated static func decodeThumbnailImageIO(
    data: Data,
    maxPixelSize: Int
  ) -> MarcoDecodedPosterPayload? {
    guard data.count > 256 else { return nil }
    let sourceOpts: [CFString: Any] = [
      kCGImageSourceShouldCache: false,
    ]
    guard let source = CGImageSourceCreateWithData(data as CFData, sourceOpts as CFDictionary) else {
      return nil
    }
    let thumbOpts: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: max(64, maxPixelSize),
    ]
    guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOpts as CFDictionary) else {
      return nil
    }
    if cgImage.width < 32 || cgImage.height < 32 {
      return nil
    }
    let rgb = sampleDominantRgb(from: cgImage)
    return MarcoDecodedPosterPayload(
      cgImage: cgImage,
      width: cgImage.width,
      height: cgImage.height,
      dominantRgb: rgb
    )
  }

  private nonisolated static func tuneCinemaDominantColor(
    from rgb: (r: CGFloat, g: CGFloat, b: CGFloat)
  ) -> NSColor {
    let baseColor = NSColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1.0)
    var h: CGFloat = 0
    var s: CGFloat = 0
    var br: CGFloat = 0
    var al: CGFloat = 1
    baseColor.getHue(&h, saturation: &s, brightness: &br, alpha: &al)
    return NSColor(
      calibratedHue: h,
      saturation: min(0.88, max(0.46, s * 1.32)),
      brightness: min(0.72, max(0.38, br * 1.12)),
      alpha: 1.0
    )
  }

  private nonisolated static func sampleDominantRgb(from cgImage: CGImage) -> (r: CGFloat, g: CGFloat, b: CGFloat)? {
    let side = 12
    var pixels = [UInt8](repeating: 0, count: side * side * 4)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
    let rendered = pixels.withUnsafeMutableBytes { ptr -> Bool in
      guard let base = ptr.baseAddress,
            let ctx = CGContext(
              data: base,
              width: side,
              height: side,
              bitsPerComponent: 8,
              bytesPerRow: side * 4,
              space: colorSpace,
              bitmapInfo: bitmapInfo
            ) else {
        return false
      }
      ctx.interpolationQuality = .medium
      ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
      return true
    }
    guard rendered else { return nil }

    var weightedR: CGFloat = 0
    var weightedG: CGFloat = 0
    var weightedB: CGFloat = 0
    var totalWeight: CGFloat = 0

    for idx in stride(from: 0, to: pixels.count, by: 4) {
      let a = CGFloat(pixels[idx + 3]) / 255.0
      if a < 0.2 { continue }
      let r = CGFloat(pixels[idx]) / 255.0
      let g = CGFloat(pixels[idx + 1]) / 255.0
      let b = CGFloat(pixels[idx + 2]) / 255.0
      let maxC = max(r, max(g, b))
      let minC = min(r, min(g, b))
      let sat = maxC > 0.01 ? (maxC - minC) / maxC : 0
      let luma = 0.299 * r + 0.587 * g + 0.114 * b
      let lumaBias: CGFloat = (luma > 0.09 && luma < 0.87) ? 1.0 : 0.20
      let weight = (0.20 + sat * 2.35) * lumaBias * a
      weightedR += r * weight
      weightedG += g * weight
      weightedB += b * weight
      totalWeight += weight
    }

    guard totalWeight > 0.001 else { return nil }
    return (weightedR / totalWeight, weightedG / totalWeight, weightedB / totalWeight)
  }

  private func sanitizeAndUpgradeRequest(
    rawUrl: String,
    extraHeaders: [String: String]
  ) -> (url: URL, headers: [String: String])? {
    var clean = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
    if clean.isEmpty { return nil }
    if clean.hasPrefix("//") {
      clean = "https:" + clean
    }
    let lowerPrefix = clean.lowercased()
    if lowerPrefix.hasPrefix("catpaw://") || lowerPrefix.hasPrefix("emby://") {
      return nil
    }

    var mergedHeaders = extraHeaders
    // Strip TVBox inline @Referer=... / @User-Agent=... / @Cookie=... or |Referer=... suffixes
    for marker in ["@Referer=", "@referer=", "@User-Agent=", "@user-agent=", "@Cookie=", "@cookie=", "|Referer=", "|User-Agent="] {
      if let range = clean.range(of: marker) {
        let tail = String(clean[range.lowerBound...])
        clean = String(clean[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedTail = tail.replacingOccurrences(of: "|", with: "@")
        let parts = normalizedTail.components(separatedBy: "@").filter { !$0.isEmpty }
        for part in parts {
          if let eq = part.firstIndex(of: "=") {
            let k = String(part[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines)
            let v = String(part[part.index(after: eq)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !k.isEmpty && !v.isEmpty {
              mergedHeaders[k] = v
            }
          }
        }
        break
      }
    }

    // Upgrade known domestic CDNs to crisp HTTPS HD
    if clean.contains("doubanio.com") {
      if clean.hasPrefix("http://") {
        clean = "https://" + clean.dropFirst("http://".count)
      }
      clean = clean
        .replacingOccurrences(of: "/s_ratio_poster/", with: "/l_ratio_poster/")
        .replacingOccurrences(of: "/m_ratio_poster/", with: "/l_ratio_poster/")
        .replacingOccurrences(of: "://img9.doubanio.com/", with: "://img3.doubanio.com/")
      if !clean.contains("qnmob") && clean.lowercased().hasSuffix(".webp") {
        clean = String(clean.dropLast(5)) + ".jpg"
      }
    } else if clean.contains("hdslb.com") || clean.contains("biliimg.com") {
      if clean.hasPrefix("http://") {
        clean = "https://" + clean.dropFirst("http://".count)
      }
      if let atIdx = clean.range(of: "@") {
        let suffix = clean[atIdx.lowerBound...]
        if suffix.contains("w_") || suffix.contains("h_") || suffix.hasSuffix(".webp") || suffix.hasSuffix(".jpg") {
          clean = String(clean[..<atIdx.lowerBound])
        }
      }
    }

    let resolvedUrl: URL? = URL(string: clean) ?? {
      if let encoded = clean.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) {
        return URL(string: encoded)
      }
      return nil
    }()
    guard let url = resolvedUrl,
          let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https" else {
      return nil
    }

    let host = url.host?.lowercased() ?? ""
    if host.hasSuffix("doubanio.com") || host.hasSuffix("douban.com") {
      if mergedHeaders["Referer"] == nil {
        mergedHeaders["Referer"] = "https://movie.douban.com/"
      }
      if mergedHeaders["Cookie"] == nil {
        mergedHeaders["Cookie"] = doubanBidCookie
      }
    } else if host.hasSuffix("hdslb.com") || host.hasSuffix("bilibili.com") || host.hasSuffix("biliimg.com") {
      if mergedHeaders["Referer"] == nil {
        mergedHeaders["Referer"] = "https://www.bilibili.com/"
      }
    } else if host.hasSuffix("sinaimg.cn") || host.hasSuffix("weibo.cn") {
      if mergedHeaders["Referer"] == nil {
        mergedHeaders["Referer"] = "https://weibo.com/"
      }
    } else if mergedHeaders["Referer"] == nil, !host.isEmpty {
      mergedHeaders["Referer"] = "\(scheme)://\(host)/"
    }

    return (url, mergedHeaders)
  }

  private nonisolated static func fetchDirectNetworkData(
    url: URL,
    headers: [String: String]
  ) async -> Data? {
    var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 10)
    request.setValue(
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_5) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15",
      forHTTPHeaderField: "User-Agent"
    )
    request.setValue("image/avif,image/webp,image/apng,image/*,*/*;q=0.8", forHTTPHeaderField: "Accept")
    for (k, v) in headers {
      request.setValue(v, forHTTPHeaderField: k)
    }
    do {
      let (data, response) = try await Self.imageSession.data(for: request)
      if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
        return nil
      }
      guard data.count > 256 else { return nil }
      return data
    } catch {
      return nil
    }
  }

  private func resolveHeadlessCoreFilePath(
    urlString: String,
    title: String,
    year: String,
    videoId: String,
    siteKey: String,
    preferHd: Bool,
    isLandscape: Bool
  ) async -> String? {
    let rpcMethod = isLandscape ? "resolveHeroBackdrop" : "resolvePoster"
    let params: [String: Any] = [
      "url": urlString,
      "title": title,
      "year": year,
      "videoId": videoId,
      "siteKey": siteKey,
      "preferHd": preferHd,
    ]
    for attempt in 0..<2 {
      guard let store = MarcoAppStore.shared else {
        try? await Task.sleep(nanoseconds: 220_000_000)
        continue
      }
      if attempt == 0 && !store.isBootstrapped {
        try? await Task.sleep(nanoseconds: 180_000_000)
      }
      if let res: MarcoBridgePosterFileRes = try? await store.bridge.call(rpcMethod, params: params) {
        let path = res.filePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !path.isEmpty {
          return path
        }
      }
      if store.isBootstrapped {
        break
      }
    }
    return nil
  }

  private func commitDecodedPoster(
    _ payload: MarcoDecodedPosterPayload,
    slotKey: String,
    normalizedUrl: String,
    rawUrl: String,
    resolvedUrl: String?,
    siteKey: String,
    videoId: String,
    title: String,
    cacheKey: String,
    tier: MarcoPosterDecodeTier,
    isLandscape: Bool
  ) -> NSImage {
    let image = NSImage(
      cgImage: payload.cgImage,
      size: NSSize(width: payload.width, height: payload.height)
    )
    if !slotKey.isEmpty {
      memoryLRU.set(image, forKey: MarcoPosterLRUKey(normalizedUrl: slotKey, tier: tier.rawValue))
    }
    if isLandscape && !normalizedUrl.isEmpty && image.size.width > image.size.height * 1.15 {
      memoryLRU.set(image, forKey: MarcoPosterLRUKey(normalizedUrl: "backdrop_url|\(normalizedUrl)", tier: tier.rawValue))
    }
    if !isLandscape && !normalizedUrl.isEmpty && normalizedUrl != slotKey {
      memoryLRU.set(image, forKey: MarcoPosterLRUKey(normalizedUrl: normalizedUrl, tier: tier.rawValue))
    }
    if let rgb = payload.dominantRgb {
      let color = Self.tuneCinemaDominantColor(from: rgb)
      colorLRU.set(color, forKey: cacheKey)
      registerColorAliases(
        color: color,
        siteKey: siteKey,
        videoId: videoId,
        title: title,
        rawUrl: rawUrl,
        resolvedUrl: resolvedUrl
      )
    }
    return image
  }

  private func fetchDirectDecoded(
    req: (url: URL, headers: [String: String])?,
    maxPixels: Int,
    diskKey: String,
    normUrl: String,
    isLandscape: Bool
  ) async -> (MarcoDecodedPosterPayload, String)? {
    guard let req = req else { return nil }
    let reqUrl = req.url
    let reqHeaders = req.headers
    let disk = self.diskCache
    let decoded: MarcoDecodedPosterPayload? = await Task.detached(priority: .userInitiated) {
      guard let data = await Self.fetchDirectNetworkData(url: reqUrl, headers: reqHeaders) else {
        return nil
      }
      guard let payload = Self.decodeThumbnailImageIO(data: data, maxPixelSize: maxPixels) else {
        return nil
      }
      disk.writeData(data, for: diskKey)
      if !isLandscape && !normUrl.isEmpty && normUrl != diskKey {
        disk.writeData(data, for: normUrl)
      }
      return payload
    }.value
    if let decoded = decoded {
      return (decoded, reqUrl.absoluteString)
    }
    return nil
  }

  private func fetchCoreDecoded(
    urlString: String,
    title: String,
    year: String,
    videoId: String,
    siteKey: String,
    preferHd: Bool,
    isLandscape: Bool,
    maxPixels: Int,
    diskKey: String
  ) async -> MarcoDecodedPosterPayload? {
    guard let filePath = await resolveHeadlessCoreFilePath(
      urlString: urlString,
      title: title,
      year: year,
      videoId: videoId,
      siteKey: siteKey,
      preferHd: preferHd,
      isLandscape: isLandscape
    ) else {
      return nil
    }
    let disk = self.diskCache
    return await Task.detached(priority: .userInitiated) {
      let fileUrl = URL(fileURLWithPath: filePath)
      guard let data = try? Data(contentsOf: fileUrl, options: .mappedIfSafe),
            let payload = Self.decodeThumbnailImageIO(data: data, maxPixelSize: maxPixels) else {
        return nil
      }
      disk.writeData(data, for: diskKey)
      return payload
    }.value
  }

  func load(
    urlString: String,
    headers: [String: String] = [:],
    title: String = "",
    year: String = "",
    videoId: String = "",
    siteKey: String = "",
    preferHd: Bool = false,
    isLandscape: Bool = false,
    tier: MarcoPosterDecodeTier? = nil
  ) async -> NSImage? {
    let trimmedUrl = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmedYear = year.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedUrl.isEmpty || !trimmedTitle.isEmpty else { return nil }

    let resolvedTier = tier ?? Self.recommendedTier(preferHd: preferHd, isLandscape: isLandscape)
    let key = cacheKey(
      urlString: trimmedUrl,
      title: trimmedTitle,
      year: trimmedYear,
      preferHd: preferHd,
      isLandscape: isLandscape,
      tier: resolvedTier
    )
    if let hit = cachedImageSync(
      rawUrl: trimmedUrl,
      title: trimmedTitle,
      year: trimmedYear,
      preferHd: preferHd,
      isLandscape: isLandscape,
      tier: resolvedTier,
      allowSmallerFallback: false
    ) {
      return hit
    }
    if let existing = inflight[key] {
      return await existing.value
    }

    let normUrl = Self.normalizeUrlKey(trimmedUrl)
    let slot = primarySlotKey(
      rawUrl: trimmedUrl,
      title: trimmedTitle,
      year: trimmedYear,
      isLandscape: isLandscape
    )
    let diskKey = slot.isEmpty ? key : slot
    let disk = self.diskCache
    let directReq = sanitizeAndUpgradeRequest(rawUrl: trimmedUrl, extraHeaders: headers)
    let maxPixels = resolvedTier.rawValue

    let task = Task<NSImage?, Never> { @MainActor [weak self] in
      // 1. Fast path: persistent SHA-256 disk cache + off-main ImageIO thumbnail decode
      let diskPayload: MarcoDecodedPosterPayload? = await Task.detached(priority: .userInitiated) {
        guard let diskData = disk.readData(for: diskKey) else { return nil }
        return Self.decodeThumbnailImageIO(data: diskData, maxPixelSize: maxPixels)
      }.value

      if let payload = diskPayload, let self = self {
        return self.commitDecodedPoster(
          payload,
          slotKey: slot,
          normalizedUrl: normUrl,
          rawUrl: trimmedUrl,
          resolvedUrl: directReq?.url.absoluteString,
          siteKey: siteKey,
          videoId: videoId,
          title: trimmedTitle,
          cacheKey: key,
          tier: resolvedTier,
          isLandscape: isLandscape
        )
      }

      guard let self = self else { return nil }

      if isLandscape {
        if directReq != nil, Self.isLikelyDirectLandscapeUrl(trimmedUrl),
           let (directLandscape, resolved) = await self.fetchDirectDecoded(
             req: directReq,
             maxPixels: maxPixels,
             diskKey: diskKey,
             normUrl: normUrl,
             isLandscape: true
           ),
           Double(directLandscape.width) > Double(directLandscape.height) * 1.15 {
          return self.commitDecodedPoster(
            directLandscape,
            slotKey: slot,
            normalizedUrl: normUrl,
            rawUrl: trimmedUrl,
            resolvedUrl: resolved,
            siteKey: siteKey,
            videoId: videoId,
            title: trimmedTitle,
            cacheKey: key,
            tier: resolvedTier,
            isLandscape: true
          )
        }
        if let landscapePayload = await self.fetchCoreDecoded(
          urlString: trimmedUrl,
          title: trimmedTitle,
          year: trimmedYear,
          videoId: videoId,
          siteKey: siteKey,
          preferHd: true,
          isLandscape: true,
          maxPixels: maxPixels,
          diskKey: diskKey
        ) {
          return self.commitDecodedPoster(
            landscapePayload,
            slotKey: slot,
            normalizedUrl: normUrl,
            rawUrl: trimmedUrl,
            resolvedUrl: nil,
            siteKey: siteKey,
            videoId: videoId,
            title: trimmedTitle,
            cacheKey: key,
            tier: resolvedTier,
            isLandscape: true
          )
        }
        if let (fallbackPayload, resolved) = await self.fetchDirectDecoded(
          req: directReq,
          maxPixels: maxPixels,
          diskKey: diskKey,
          normUrl: normUrl,
          isLandscape: true
        ) {
          return self.commitDecodedPoster(
            fallbackPayload,
            slotKey: slot,
            normalizedUrl: normUrl,
            rawUrl: trimmedUrl,
            resolvedUrl: resolved,
            siteKey: siteKey,
            videoId: videoId,
            title: trimmedTitle,
            cacheKey: key,
            tier: resolvedTier,
            isLandscape: true
          )
        }
        return nil
      }

      if !preferHd,
         let (directPayload, resolved) = await self.fetchDirectDecoded(
           req: directReq,
           maxPixels: maxPixels,
           diskKey: diskKey,
           normUrl: normUrl,
           isLandscape: false
         ) {
        return self.commitDecodedPoster(
          directPayload,
          slotKey: slot,
          normalizedUrl: normUrl,
          rawUrl: trimmedUrl,
          resolvedUrl: resolved,
          siteKey: siteKey,
          videoId: videoId,
          title: trimmedTitle,
          cacheKey: key,
          tier: resolvedTier,
          isLandscape: false
        )
      }

      if let corePayload = await self.fetchCoreDecoded(
        urlString: trimmedUrl,
        title: trimmedTitle,
        year: trimmedYear,
        videoId: videoId,
        siteKey: siteKey,
        preferHd: preferHd,
        isLandscape: false,
        maxPixels: maxPixels,
        diskKey: diskKey
      ) {
        return self.commitDecodedPoster(
          corePayload,
          slotKey: slot,
          normalizedUrl: normUrl,
          rawUrl: trimmedUrl,
          resolvedUrl: directReq?.url.absoluteString,
          siteKey: siteKey,
          videoId: videoId,
          title: trimmedTitle,
          cacheKey: key,
          tier: resolvedTier,
          isLandscape: false
        )
      }

      if preferHd,
         let (fallbackPayload, resolved) = await self.fetchDirectDecoded(
           req: directReq,
           maxPixels: maxPixels,
           diskKey: diskKey,
           normUrl: normUrl,
           isLandscape: false
         ) {
        return self.commitDecodedPoster(
          fallbackPayload,
          slotKey: slot,
          normalizedUrl: normUrl,
          rawUrl: trimmedUrl,
          resolvedUrl: resolved,
          siteKey: siteKey,
          videoId: videoId,
          title: trimmedTitle,
          cacheKey: key,
          tier: resolvedTier,
          isLandscape: false
        )
      }
      return nil
    }

    inflight[key] = task
    let result = await task.value
    inflight[key] = nil
    return result
  }

  /// Pre-warms newly resolved TMDB / clean HD poster and 16:9 backdrop URLs into memory LRU and disk cache.
  func prewarmTmdbArtwork(
    posterUrl: String,
    backdropUrl: String,
    backdropHeaders: [String: String] = [:],
    title: String = "",
    year: String = "",
    videoId: String = "",
    siteKey: String = ""
  ) {
    let cleanPoster = posterUrl.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanBackdrop = backdropUrl.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanYear = year.trimmingCharacters(in: .whitespacesAndNewlines)

    if !cleanPoster.isEmpty,
       cachedImageSync(rawUrl: cleanPoster, title: cleanTitle, year: cleanYear, tier: .card) == nil {
      Task(priority: .utility) { @MainActor [weak self] in
        _ = await self?.load(
          urlString: cleanPoster,
          title: cleanTitle,
          year: cleanYear,
          videoId: videoId,
          siteKey: siteKey,
          preferHd: false,
          isLandscape: false,
          tier: .card
        )
      }
    }

    if !cleanBackdrop.isEmpty {
      let backdropNorm = Self.normalizeUrlKey(cleanBackdrop)
      let backdropSlot = primarySlotKey(
        rawUrl: cleanBackdrop,
        title: cleanTitle,
        year: cleanYear,
        isLandscape: true
      )
      let posterLinkedSlot = cleanPoster.isEmpty
        ? backdropSlot
        : primarySlotKey(
            rawUrl: cleanPoster,
            title: cleanTitle,
            year: cleanYear,
            isLandscape: true
          )
      let alreadyWarm = cachedImageSync(
        rawUrl: cleanBackdrop,
        title: cleanTitle,
        year: cleanYear,
        preferHd: true,
        isLandscape: true,
        tier: .hero,
        allowSmallerFallback: false
      ) != nil
      if !alreadyWarm {
        Task(priority: .userInitiated) { @MainActor [weak self] in
          guard let self = self,
                let req = self.sanitizeAndUpgradeRequest(rawUrl: cleanBackdrop, extraHeaders: backdropHeaders) else {
            return
          }
          let diskKey = backdropSlot.isEmpty ? backdropNorm : backdropSlot
          guard let (payload, resolved) = await self.fetchDirectDecoded(
            req: req,
            maxPixels: MarcoPosterDecodeTier.hero.rawValue,
            diskKey: diskKey,
            normUrl: backdropNorm,
            isLandscape: true
          ) else {
            return
          }
          let candidateImage = NSImage(
            cgImage: payload.cgImage,
            size: NSSize(width: payload.width, height: payload.height)
          )
          // Strictly validate true widescreen aspect ratio before committing into the Hero landscape slot.
          guard candidateImage.size.width > candidateImage.size.height * 1.15 else {
            return
          }
          let cacheKey = self.cacheKey(
            urlString: cleanBackdrop,
            title: cleanTitle,
            year: cleanYear,
            preferHd: true,
            isLandscape: true,
            tier: .hero
          )
          let image = self.commitDecodedPoster(
            payload,
            slotKey: backdropSlot,
            normalizedUrl: backdropNorm,
            rawUrl: cleanBackdrop,
            resolvedUrl: resolved,
            siteKey: siteKey,
            videoId: videoId,
            title: cleanTitle,
            cacheKey: cacheKey,
            tier: .hero,
            isLandscape: true
          )
          if !posterLinkedSlot.isEmpty && posterLinkedSlot != backdropSlot {
            self.memoryLRU.set(image, forKey: MarcoPosterLRUKey(normalizedUrl: posterLinkedSlot, tier: MarcoPosterDecodeTier.hero.rawValue))
          }
          if !backdropNorm.isEmpty {
            self.memoryLRU.set(image, forKey: MarcoPosterLRUKey(normalizedUrl: "backdrop_url|\(backdropNorm)", tier: MarcoPosterDecodeTier.hero.rawValue))
            self.memoryLRU.set(image, forKey: MarcoPosterLRUKey(normalizedUrl: backdropNorm, tier: MarcoPosterDecodeTier.hero.rawValue))
          }
        }
      }
    }
  }
}

// MARK: - 0ms Shared Transparent PNG ClearLogo Cache (160-Entry Strong O(1) LRU)

private struct MarcoDecodedClearLogoPayload: @unchecked Sendable {
  let cgImage: CGImage
  let width: Int
  let height: Int
}

@MainActor
final class MarcoClearLogoCache {
  static let shared = MarcoClearLogoCache()
  static let memoryCacheCapacity = 160

  private let memoryLRU = MarcoStrongLRUCache<String, NSImage>(capacity: 160)
  private var inflight: [String: Task<NSImage?, Never>] = [:]

  private init() {}

  private func lookupKeys(diskPath: String, urlString: String, title: String) -> [String] {
    var keys: [String] = []
    let cleanPath = diskPath.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanUrl = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if !cleanPath.isEmpty {
      keys.append("path|\(cleanPath)")
    }
    if !cleanUrl.isEmpty {
      keys.append("url|\(cleanUrl)")
    }
    if !cleanTitle.isEmpty {
      keys.append("title|\(cleanTitle)")
    }
    return keys
  }

  private func storeInLRU(_ image: NSImage, diskPath: String, urlString: String, title: String) {
    for key in lookupKeys(diskPath: diskPath, urlString: urlString, title: title) {
      memoryLRU.set(image, forKey: key)
    }
  }

  /// Synchronous O(1) memory LRU lookup with instant local trimmed PNG disk hit for 0ms Home -> Detail sharing.
  func cachedImageSync(
    diskPath: String,
    urlString: String,
    title: String = ""
  ) -> NSImage? {
    for key in lookupKeys(diskPath: diskPath, urlString: urlString, title: title) {
      if let hit = memoryLRU.get(key) {
        return hit
      }
    }
    let cleanPath = diskPath.trimmingCharacters(in: .whitespacesAndNewlines)
    if !cleanPath.isEmpty,
       FileManager.default.fileExists(atPath: cleanPath),
       let img = NSImage(contentsOfFile: cleanPath),
       img.size.width > 1,
       img.size.height > 1 {
      storeInLRU(img, diskPath: cleanPath, urlString: urlString, title: title)
      return img
    }
    return nil
  }

  private nonisolated static func hasPngSignature(_ data: Data) -> Bool {
    guard data.count >= 33 else { return false }
    let bytes = [UInt8](data.prefix(8))
    return bytes[0] == 137
      && bytes[1] == 80
      && bytes[2] == 78
      && bytes[3] == 71
      && bytes[4] == 13
      && bytes[5] == 10
      && bytes[6] == 26
      && bytes[7] == 10
  }

  private nonisolated static func decodeClearLogoPng(_ data: Data) -> MarcoDecodedClearLogoPayload? {
    guard hasPngSignature(data) else { return nil }
    let opts: [CFString: Any] = [
      kCGImageSourceShouldCache: true,
      kCGImageSourceShouldCacheImmediately: true,
    ]
    guard let src = CGImageSourceCreateWithData(data as CFData, opts as CFDictionary),
          let cg = CGImageSourceCreateImageAtIndex(src, 0, opts as CFDictionary),
          cg.width >= 24,
          cg.height >= 10 else {
      return nil
    }
    return MarcoDecodedClearLogoPayload(cgImage: cg, width: cg.width, height: cg.height)
  }

  private nonisolated static func loadFromDiskOrNetwork(
    diskPath: String,
    urlString: String
  ) async -> MarcoDecodedClearLogoPayload? {
    if !diskPath.isEmpty, FileManager.default.fileExists(atPath: diskPath) {
      if let data = try? Data(contentsOf: URL(fileURLWithPath: diskPath), options: .mappedIfSafe),
         let decoded = decodeClearLogoPng(data) {
        return decoded
      }
    }
    guard !urlString.isEmpty,
          let url = URL(string: urlString),
          let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https" else {
      return nil
    }
    var req = URLRequest(url: url)
    req.timeoutInterval = 8
    req.setValue("image/png,image/*;q=0.8", forHTTPHeaderField: "Accept")
    req.setValue(
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
      forHTTPHeaderField: "User-Agent"
    )
    do {
      let (data, response) = try await MarcoPosterImageCache.imageSession.data(for: req)
      guard let http = response as? HTTPURLResponse,
            (200..<300).contains(http.statusCode) else {
        return nil
      }
      return decodeClearLogoPng(data)
    } catch {
      return nil
    }
  }

  /// Loads trimmed PNG ClearLogo off the main thread from local disk path or HTTP/2 session and caches in memory LRU.
  func load(
    diskPath: String,
    urlString: String,
    title: String = ""
  ) async -> NSImage? {
    let cleanPath = diskPath.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanUrl = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)

    for key in lookupKeys(diskPath: cleanPath, urlString: cleanUrl, title: cleanTitle) {
      if let hit = memoryLRU.get(key) {
        return hit
      }
    }

    let dedupKey: String
    if !cleanPath.isEmpty {
      dedupKey = "path|\(cleanPath)"
    } else if !cleanUrl.isEmpty {
      dedupKey = "url|\(cleanUrl)"
    } else {
      return nil
    }

    if let running = inflight[dedupKey] {
      return await running.value
    }

    let task = Task<NSImage?, Never> { @MainActor [weak self] in
      let decoded = await Task.detached(priority: .userInitiated) {
        await MarcoClearLogoCache.loadFromDiskOrNetwork(
          diskPath: cleanPath,
          urlString: cleanUrl
        )
      }.value
      guard !Task.isCancelled, let payload = decoded else { return nil }
      let img = NSImage(
        cgImage: payload.cgImage,
        size: NSSize(width: payload.width, height: payload.height)
      )
      self?.storeInLRU(img, diskPath: cleanPath, urlString: cleanUrl, title: cleanTitle)
      return img
    }

    inflight[dedupKey] = task
    let result = await task.value
    inflight[dedupKey] = nil
    return result
  }

  func prewarm(diskPath: String, urlString: String, title: String = "") {
    let cleanPath = diskPath.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanUrl = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !cleanPath.isEmpty || !cleanUrl.isEmpty else { return }
    for key in lookupKeys(diskPath: cleanPath, urlString: cleanUrl, title: title) {
      if memoryLRU.get(key) != nil {
        return
      }
    }
    Task(priority: .userInitiated) { @MainActor [weak self] in
      _ = await self?.load(diskPath: cleanPath, urlString: cleanUrl, title: title)
    }
  }

  func clear() {
    memoryLRU.removeAll()
    for task in inflight.values {
      task.cancel()
    }
    inflight.removeAll()
  }
}

// MARK: - 120fps Native NSScrollView Live Scroll Activity Monitor (Zero SwiftUI Tree Diffs)

extension Notification.Name {
  static let marcoLiveScrollDidStart = Notification.Name("MarcoLiveScrollDidStart")
}

@MainActor
final class MarcoScrollActivityMonitor {
  static let shared = MarcoScrollActivityMonitor()

  /// Intentionally NOT @Published so toggling during 120fps scroll never triggers SwiftUI tree diffs.
  private(set) var isScrolling: Bool = false

  /// Optional lightweight callback fired once on idle -> active-scroll transition.
  var onScrollStarted: (() -> Void)?

  private var isStarted: Bool = false
  private var isLiveScrollActive: Bool = false
  private var notificationObservers: [NSObjectProtocol] = []
  private var scrollWheelMonitor: Any?
  private var settleWorkItem: DispatchWorkItem?
  private let wheelCooldownInterval: TimeInterval = 0.16

  private init() {}

  func startIfNeeded() {
    guard !isStarted else { return }
    isStarted = true

    let center = NotificationCenter.default

    let willStartObs = center.addObserver(
      forName: NSScrollView.willStartLiveScrollNotification,
      object: nil,
      queue: nil
    ) { [weak self] _ in
      if Thread.isMainThread {
        MainActor.assumeIsolated {
          self?.handleLiveScrollWillStart()
        }
      } else {
        Task { @MainActor [weak self] in
          self?.handleLiveScrollWillStart()
        }
      }
    }

    let didScrollObs = center.addObserver(
      forName: NSScrollView.didLiveScrollNotification,
      object: nil,
      queue: nil
    ) { [weak self] _ in
      if Thread.isMainThread {
        MainActor.assumeIsolated {
          self?.handleLiveScrollDidScroll()
        }
      } else {
        Task { @MainActor [weak self] in
          self?.handleLiveScrollDidScroll()
        }
      }
    }

    let didEndObs = center.addObserver(
      forName: NSScrollView.didEndLiveScrollNotification,
      object: nil,
      queue: nil
    ) { [weak self] _ in
      if Thread.isMainThread {
        MainActor.assumeIsolated {
          self?.handleLiveScrollDidEnd()
        }
      } else {
        Task { @MainActor [weak self] in
          self?.handleLiveScrollDidEnd()
        }
      }
    }

    notificationObservers = [willStartObs, didScrollObs, didEndObs]

    scrollWheelMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
      MainActor.assumeIsolated {
        self?.handleScrollWheelEvent(event)
      }
      return event
    }
  }

  private func handleLiveScrollWillStart() {
    isLiveScrollActive = true
    markScrollingActive(cooldown: 0.36)
  }

  private func handleLiveScrollDidScroll() {
    isLiveScrollActive = true
    markScrollingActive(cooldown: 0.24)
  }

  private func handleLiveScrollDidEnd() {
    isLiveScrollActive = false
    scheduleSettle(after: 0.06)
  }

  private func handleScrollWheelEvent(_ event: NSEvent) {
    let phase = event.phase
    let momentum = event.momentumPhase
    let hasDelta = abs(event.scrollingDeltaY) > 0.01 || abs(event.scrollingDeltaX) > 0.01
    let isEndingPhase =
      ((phase == .ended || phase == .cancelled) && momentum == [])
      || (momentum == .ended || momentum == .cancelled)
    if isEndingPhase && !hasDelta {
      return
    }
    let isActivePhase =
      phase == .began || phase == .changed || momentum == .began || momentum == .changed
    guard hasDelta || isActivePhase else { return }
    markScrollingActive(cooldown: isLiveScrollActive ? 0.24 : wheelCooldownInterval)
  }

  private func markScrollingActive(cooldown: TimeInterval) {
    let didStart = !isScrolling
    isScrolling = true
    if didStart {
      onScrollStarted?()
      NotificationCenter.default.post(name: .marcoLiveScrollDidStart, object: nil)
    }
    scheduleSettle(after: cooldown)
  }

  private func scheduleSettle(after interval: TimeInterval) {
    settleWorkItem?.cancel()
    let work = DispatchWorkItem { [weak self] in
      MainActor.assumeIsolated {
        guard let self = self else { return }
        self.settleWorkItem = nil
        self.isLiveScrollActive = false
        self.isScrolling = false
      }
    }
    settleWorkItem = work
    DispatchQueue.main.asyncAfter(deadline: .now() + interval, execute: work)
  }
}

// MARK: - Decoupled Sticky Ambient Backdrop Store (Zero MarcoAppStore Hover Re-Diffs)

@MainActor
final class MarcoAmbientBackdropStore: ObservableObject {
  static let shared = MarcoAmbientBackdropStore()

  @Published var ambientGlowColor: Color = Color(red: 0.18, green: 0.34, blue: 0.62)
  @Published var secondaryGlowColor: Color = Color(red: 0.42, green: 0.22, blue: 0.56)
  @Published var highlightGlowColor: Color = Color(red: 0.14, green: 0.46, blue: 0.58)

  private(set) var lastFocusedKey: String = ""
  private var pendingFocusKey: String = ""
  private var pendingFocusTask: Task<Void, Never>?

  private init() {}

  /// Updates the 3-orb cinema ambient palette smoothly over 0.38s without touching MarcoAppStore.
  func updateColor(_ nsColor: NSColor) {
    let srgb = nsColor.usingColorSpace(.sRGB)
      ?? NSColor(srgbRed: 0.18, green: 0.34, blue: 0.62, alpha: 1.0)
    var h: CGFloat = 0
    var s: CGFloat = 0
    var b: CGFloat = 0
    var a: CGFloat = 1
    srgb.getHue(&h, saturation: &s, brightness: &b, alpha: &a)

    let primarySat = min(0.92, max(0.52, s * 1.18))
    let primaryBri = min(0.78, max(0.44, b * 1.10))
    let primaryNS = NSColor(calibratedHue: h, saturation: primarySat, brightness: primaryBri, alpha: 1.0)

    let secondaryHue = (h + 0.11).truncatingRemainder(dividingBy: 1.0)
    let secondarySat = min(0.88, max(0.46, s * 1.10))
    let secondaryBri = min(0.68, max(0.36, b * 0.96))
    let secondaryNS = NSColor(
      calibratedHue: secondaryHue,
      saturation: secondarySat,
      brightness: secondaryBri,
      alpha: 1.0
    )

    let highlightHue = (h + 0.91).truncatingRemainder(dividingBy: 1.0)
    let highlightSat = min(0.84, max(0.44, s * 1.05))
    let highlightBri = min(0.82, max(0.48, b * 1.16))
    let highlightNS = NSColor(
      calibratedHue: highlightHue,
      saturation: highlightSat,
      brightness: highlightBri,
      alpha: 1.0
    )

    withAnimation(.easeInOut(duration: 0.38)) {
      self.ambientGlowColor = Color(nsColor: primaryNS)
      self.secondaryGlowColor = Color(nsColor: secondaryNS)
      self.highlightGlowColor = Color(nsColor: highlightNS)
    }
  }

  func updateColor(_ color: Color) {
    updateColor(NSColor(color))
  }

  /// Sticky poster ambient focus: ignores calls during active scrolling and debounces rapid
  /// pointer sweeps by 75ms so sweeping across cards triggers a single smooth ambient transition.
  /// Leaving hover to blank space intentionally retains lastFocusedKey.
  func focusPoster(
    siteKey: String = "",
    videoId: String = "",
    title: String = "",
    rawUrl: String
  ) {
    guard !MarcoScrollActivityMonitor.shared.isScrolling else { return }

    let trimmedUrl = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedUrl.isEmpty || !trimmedTitle.isEmpty || !videoId.isEmpty else { return }

    let focusKey = MarcoPosterImageCache.normalizedColorKey(
      siteKey: siteKey,
      videoId: videoId,
      title: trimmedTitle,
      rawUrl: trimmedUrl
    )
    if focusKey == lastFocusedKey && pendingFocusTask == nil {
      return
    }
    if focusKey == pendingFocusKey && pendingFocusTask != nil {
      return
    }

    pendingFocusKey = focusKey
    pendingFocusTask?.cancel()

    pendingFocusTask = Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: 75_000_000)
      guard !Task.isCancelled,
            let self = self,
            self.pendingFocusKey == focusKey else {
        return
      }
      guard !MarcoScrollActivityMonitor.shared.isScrolling else {
        self.pendingFocusTask = nil
        self.pendingFocusKey = ""
        return
      }

      if let cached = MarcoPosterImageCache.shared.cachedDominantColor(
        siteKey: siteKey,
        videoId: videoId,
        title: trimmedTitle,
        rawUrl: trimmedUrl
      ) {
        self.lastFocusedKey = focusKey
        self.pendingFocusTask = nil
        self.pendingFocusKey = ""
        self.updateColor(cached)
        return
      }

      guard let color = await MarcoPosterImageCache.shared.fetchOrExtractDominantColor(
        siteKey: siteKey,
        videoId: videoId,
        title: trimmedTitle,
        rawUrl: trimmedUrl
      ) else {
        if self.pendingFocusKey == focusKey {
          self.pendingFocusTask = nil
          self.pendingFocusKey = ""
        }
        return
      }
      guard !Task.isCancelled, self.pendingFocusKey == focusKey else { return }
      guard !MarcoScrollActivityMonitor.shared.isScrolling else {
        self.pendingFocusTask = nil
        self.pendingFocusKey = ""
        return
      }
      self.lastFocusedKey = focusKey
      self.pendingFocusTask = nil
      self.pendingFocusKey = ""
      self.updateColor(color)
    }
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

// MARK: - Non-Isolated Core RPC Response Decodables

private struct MarcoBridgeCuratedModulesRes: Decodable {
  let modules: [MarcoCuratedModule]
}

private struct MarcoBridgeCastRes: Decodable {
  let cast: [MarcoCastMember]
}

private struct MarcoBridgeFavoriteToggleRes: Decodable {
  let isFavorite: Bool
  let favorites: [MarcoFavorite]
}

private struct MarcoBridgeHistoryListRes: Decodable {
  let history: [MarcoHistoryItem]
}

private struct MarcoBridgeLiveGroupsRes: Decodable {
  let groups: [MarcoLiveGroup]
  let sourceId: String
}

private struct MarcoBridgeAnime4kShadersRes: Decodable {
  let shaderPaths: [String]
}

private struct MarcoBridgeVideoSkipRes: Decodable {
  let skipIntroSec: Int?
  let skipOutroSec: Int?
  let videoSkipRecordCount: Int?
}

private struct MarcoBridgeVideoSkipClearRes: Decodable {
  let videoSkipRecordCount: Int?
}

private struct MarcoBridgeDanmuCommentsRes: Decodable {
  let comments: [MarcoDanmuComment]
}

private struct MarcoBridgeDanmuCandidatesRes: Decodable {
  let candidates: [MarcoDanmuCandidate]
}

private struct MarcoBridgeSubscriptionRefreshRes: Decodable {
  let refreshedCount: Int
  let failedCount: Int
  let message: String
  let snapshot: MarcoAppSnapshot?
}

private struct MarcoBridgeMergeDepotsRes: Decodable {
  let importedCount: Int
  let failedCount: Int
  let failedNames: [String]?
  let message: String
  let snapshot: MarcoAppSnapshot?
}

private struct MarcoBridgeDownloadEnqueueRes: Decodable {
  let addedCount: Int?
  let downloads: [MarcoDownloadTask]
}

private struct MarcoBridgeDownloadsRes: Decodable {
  let downloads: [MarcoDownloadTask]
}

private struct MarcoBridgeNetdiskStatusRes: Decodable {
  let netdiskStatus: [MarcoNetdiskDriveStatus]
  let driveOrder: [String]
}

private struct MarcoBridgeQuarkListRes: Decodable {
  let items: [MarcoQuarkFileItem]
}

private struct MarcoBridgeSettingsUpdateRes: Decodable {
  let settings: MarcoSettings
  let cacheStats: MarcoCacheStats
}

private struct MarcoBridgeCacheClearRes: Decodable {
  let cacheStats: MarcoCacheStats
}

private struct MarcoBridgeSyncRunRes: Decodable {
  let message: String
  let snapshot: MarcoAppSnapshot?
}

private struct MarcoBridgeScrapeCandidatesRes: Decodable {
  let candidates: [MarcoScrapeCandidate]
}

private struct MarcoBridgeEpisodeMetaRes: Decodable {
  let episodes: [MarcoEpisodeMeta]
  let stills: [String]?
}

private struct MarcoBridgeTmdbClearCacheRes: Decodable {
  let success: Bool?
  let cacheCount: Int?
}

private struct MarcoSearchBatchPayload: Decodable, Sendable {
  let searchId: String
  let siteKey: String
  let siteName: String
  let videos: [MarcoVideo]

  enum CodingKeys: String, CodingKey {
    case searchId, siteKey, siteName, videos
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    self.searchId = c.decodeString(.searchId)
    self.siteKey = c.decodeString(.siteKey)
    let fallbackSiteKey = self.siteKey
    self.siteName = c.decodeString(.siteName, default: fallbackSiteKey)
    self.videos = (try? c.decodeIfPresent([MarcoVideo].self, forKey: .videos)) ?? []
  }
}

private struct MarcoSearchBatchEventEnvelope: Decodable, Sendable {
  let event: String
  let payload: MarcoSearchBatchPayload?
}

// MARK: - Decoupled 100x Global Search Store (Zero MarcoAppStore Streaming Redraws)

@MainActor
final class MarcoSearchStore: ObservableObject {
  @Published var query: String = ""
  @Published var batches: [MarcoSearchResultBatch] = []
  @Published var isSearching: Bool = false
  @Published var selectedSiteKey: String = ""
  @Published var completedSites: Int = 0
  @Published var totalSites: Int = 0
  @Published var hitSiteCount: Int = 0
  @Published var elapsedMs: Int = 0
  @Published var localPreviewVideos: [MarcoVideo] = []

  var activeSearchId: String?

  private var pendingBatches: [String: MarcoSearchResultBatch] = [:]
  private var hasFlushedFirstBatch: Bool = false
  private var flushTask: Task<Void, Never>?
  private var inFlightDecodes: Int = 0
  private var deferredDone: (searchId: String, totalSites: Int, elapsedMs: Int)? = nil
  private var searchStartedAt: Date? = nil

  nonisolated static func titleRelevanceTier(title: String, normalizedQuery: String) -> Int {
    guard !normalizedQuery.isEmpty else { return 3 }
    let t = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if t == normalizedQuery { return 0 }
    if t.hasPrefix(normalizedQuery) { return 1 }
    if t.contains(normalizedQuery) { return 2 }
    return 3
  }

  nonisolated static func sortVideosByRelevance(_ videos: [MarcoVideo], query: String) -> [MarcoVideo] {
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !q.isEmpty, videos.count > 1 else { return videos }
    return videos
      .enumerated()
      .sorted { lhs, rhs in
        let lr = titleRelevanceTier(title: lhs.element.title, normalizedQuery: q)
        let rr = titleRelevanceTier(title: rhs.element.title, normalizedQuery: q)
        if lr != rr { return lr < rr }
        return lhs.offset < rhs.offset
      }
      .map(\.element)
  }

  func resetForNewSearch(
    searchId: String,
    keyword: String,
    estimatedTotalSites: Int,
    localPreview: [MarcoVideo]
  ) {
    flushTask?.cancel()
    flushTask = nil
    pendingBatches.removeAll(keepingCapacity: true)
    deferredDone = nil
    hasFlushedFirstBatch = false
    activeSearchId = searchId
    query = keyword
    batches = []
    selectedSiteKey = ""
    completedSites = 0
    totalSites = max(0, estimatedTotalSites)
    hitSiteCount = 0
    elapsedMs = 0
    localPreviewVideos = localPreview
    searchStartedAt = Date()
    isSearching = true
  }

  func updateTotalSites(_ count: Int, forSearchId searchId: String) {
    guard searchId == activeSearchId, count > 0 else { return }
    totalSites = count
  }

  func cancelActive() -> String? {
    let sid = activeSearchId
    flushTask?.cancel()
    flushTask = nil
    pendingBatches.removeAll()
    deferredDone = nil
    activeSearchId = nil
    isSearching = false
    return sid
  }

  func clearAll() {
    flushTask?.cancel()
    flushTask = nil
    pendingBatches.removeAll()
    deferredDone = nil
    hasFlushedFirstBatch = false
    activeSearchId = nil
    query = ""
    batches = []
    selectedSiteKey = ""
    isSearching = false
    completedSites = 0
    totalSites = 0
    hitSiteCount = 0
    elapsedMs = 0
    localPreviewVideos = []
    searchStartedAt = nil
  }

  func updateProgress(
    searchId: String,
    completed: Int,
    total: Int,
    hitSites: Int,
    elapsedMs: Int
  ) {
    guard searchId == activeSearchId else { return }
    if completed > completedSites {
      completedSites = completed
    }
    if total > 0 && total != totalSites {
      totalSites = total
    }
    let effectiveHits = max(hitSiteCount, hitSites, batches.count)
    if effectiveHits != hitSiteCount {
      hitSiteCount = effectiveHits
    }
    if elapsedMs > 0 {
      self.elapsedMs = elapsedMs
    } else if let started = searchStartedAt {
      self.elapsedMs = max(self.elapsedMs, Int(Date().timeIntervalSince(started) * 1000))
    }
  }

  /// Decodes raw JSON `searchBatch` event and sorts videos off the main thread.
  func decodeAndIngestRawBatchEvent(_ jsonString: String) {
    guard let expectedSearchId = activeSearchId else { return }
    let currentQuery = query
    inFlightDecodes += 1

    Task.detached(priority: .userInitiated) { [weak self] in
      let decoded: (String, String, String, [MarcoVideo])? = {
        guard let data = jsonString.data(using: .utf8),
              let env = try? JSONDecoder().decode(MarcoSearchBatchEventEnvelope.self, from: data),
              env.event == "searchBatch",
              let payload = env.payload,
              payload.searchId == expectedSearchId,
              !payload.videos.isEmpty else {
          return nil
        }
        let sorted = Self.sortVideosByRelevance(payload.videos, query: currentQuery)
        return (payload.searchId, payload.siteKey, payload.siteName, sorted)
      }()

      await MainActor.run { [weak self] in
        guard let self = self else { return }
        self.inFlightDecodes = max(0, self.inFlightDecodes - 1)
        if let (sid, siteKey, siteName, videos) = decoded {
          self.enqueueDecodedBatch(
            searchId: sid,
            siteKey: siteKey,
            siteName: siteName,
            videos: videos
          )
        }
        if self.inFlightDecodes == 0, let done = self.deferredDone {
          self.deferredDone = nil
          self.finalizeSearchDone(
            searchId: done.searchId,
            totalSites: done.totalSites,
            elapsedMs: done.elapsedMs
          )
        }
      }
    }
  }

  /// Fallback off-main decoder when `searchBatch` arrives as serialized `Data`.
  func decodeAndIngestBatchData(
    searchId: String,
    siteKey: String,
    siteName: String,
    rawVideosData: Data
  ) {
    guard searchId == activeSearchId else { return }
    let currentQuery = query
    inFlightDecodes += 1

    Task.detached(priority: .userInitiated) { [weak self] in
      let sortedVideos: [MarcoVideo]? = {
        guard let videos = try? JSONDecoder().decode([MarcoVideo].self, from: rawVideosData),
              !videos.isEmpty else {
          return nil
        }
        return Self.sortVideosByRelevance(videos, query: currentQuery)
      }()

      await MainActor.run { [weak self] in
        guard let self = self else { return }
        self.inFlightDecodes = max(0, self.inFlightDecodes - 1)
        if let videos = sortedVideos {
          self.enqueueDecodedBatch(
            searchId: searchId,
            siteKey: siteKey,
            siteName: siteName,
            videos: videos
          )
        }
        if self.inFlightDecodes == 0, let done = self.deferredDone {
          self.deferredDone = nil
          self.finalizeSearchDone(
            searchId: done.searchId,
            totalSites: done.totalSites,
            elapsedMs: done.elapsedMs
          )
        }
      }
    }
  }

  func enqueueDecodedBatch(
    searchId: String,
    siteKey: String,
    siteName: String,
    videos: [MarcoVideo]
  ) {
    guard searchId == activeSearchId, !videos.isEmpty else { return }
    let resolvedName = siteName.isEmpty ? siteKey : siteName
    let batch = MarcoSearchResultBatch(
      id: "\(searchId)|\(siteKey)",
      siteKey: siteKey,
      siteName: resolvedName,
      videos: videos
    )
    pendingBatches[siteKey] = batch

    if !hasFlushedFirstBatch || !isSearching {
      hasFlushedFirstBatch = true
      flushTask?.cancel()
      flushTask = nil
      flushPendingBatchesNow()
    } else if flushTask == nil {
      flushTask = Task { @MainActor [weak self] in
        try? await Task.sleep(nanoseconds: 55_000_000)
        guard !Task.isCancelled, let self = self else { return }
        self.flushTask = nil
        self.flushPendingBatchesNow()
      }
    }
  }

  func markSearchDone(searchId: String, totalSites: Int, elapsedMs: Int) {
    guard searchId == activeSearchId else { return }
    if inFlightDecodes > 0 {
      deferredDone = (searchId, totalSites, elapsedMs)
      return
    }
    finalizeSearchDone(searchId: searchId, totalSites: totalSites, elapsedMs: elapsedMs)
  }

  private func finalizeSearchDone(searchId: String, totalSites: Int, elapsedMs: Int) {
    guard searchId == activeSearchId else { return }
    flushTask?.cancel()
    flushTask = nil
    flushPendingBatchesNow()

    if totalSites > 0 {
      self.totalSites = totalSites
      self.completedSites = max(self.completedSites, totalSites)
    } else if self.totalSites > 0 {
      self.completedSites = max(self.completedSites, self.totalSites)
    }
    self.hitSiteCount = max(self.hitSiteCount, batches.count)
    if elapsedMs > 0 {
      self.elapsedMs = elapsedMs
    } else if let started = searchStartedAt {
      self.elapsedMs = max(self.elapsedMs, Int(Date().timeIntervalSince(started) * 1000))
    }
    self.isSearching = false
  }

  private func flushPendingBatchesNow() {
    guard !pendingBatches.isEmpty else { return }
    var mergedBySite: [String: MarcoSearchResultBatch] = Dictionary(
      uniqueKeysWithValues: batches.map { ($0.siteKey, $0) }
    )
    for (k, v) in pendingBatches {
      mergedBySite[k] = v
    }
    pendingBatches.removeAll(keepingCapacity: true)

    let normQ = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let ranked: [(batch: MarcoSearchResultBatch, bestTier: Int, topHits: Int)] = mergedBySite.values.map { batch in
      var best = 3
      var topHits = 0
      for video in batch.videos {
        let tier = Self.titleRelevanceTier(title: video.title, normalizedQuery: normQ)
        if tier < best { best = tier }
        if tier <= 1 { topHits += 1 }
      }
      return (batch, best, topHits)
    }

    let sorted = ranked.sorted { lhs, rhs in
      if lhs.bestTier != rhs.bestTier { return lhs.bestTier < rhs.bestTier }
      if lhs.topHits != rhs.topHits { return lhs.topHits > rhs.topHits }
      if lhs.batch.videos.count != rhs.batch.videos.count {
        return lhs.batch.videos.count > rhs.batch.videos.count
      }
      return lhs.batch.siteName.localizedCaseInsensitiveCompare(rhs.batch.siteName) == .orderedAscending
    }.map(\.batch)

    batches = sorted
    hitSiteCount = max(hitSiteCount, sorted.count)
    if elapsedMs == 0, let started = searchStartedAt {
      elapsedMs = max(1, Int(Date().timeIntervalSince(started) * 1000))
    }
  }
}

// MARK: - Decoupled Site Connectivity Probe Store (Zero Discover/RootShell Redraws)

private struct MarcoBridgeRemoveSitesBatchRes: Decodable {
  let removedCount: Int
  let selectedSiteKey: String
  let sites: [MarcoSite]
  let removedSiteKeys: [String]

  enum CodingKeys: String, CodingKey {
    case removedCount, selectedSiteKey, sites, removedSiteKeys
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    self.removedCount = c.decodeInt(.removedCount)
    self.selectedSiteKey = c.decodeString(.selectedSiteKey)
    self.sites = (try? c.decodeIfPresent([MarcoSite].self, forKey: .sites)) ?? []
    self.removedSiteKeys = (try? c.decodeIfPresent([String].self, forKey: .removedSiteKeys)) ?? []
  }
}

@MainActor
final class MarcoSiteProbeStore: ObservableObject {
  @Published var isProbing: Bool = false
  @Published var isCleaning: Bool = false
  @Published var completed: Int = 0
  @Published var total: Int = 0
  @Published var reachableCount: Int = 0
  @Published var unreachableCount: Int = 0
  @Published var elapsedMs: Int = 0
  @Published var results: [MarcoSiteConnectivityResult] = []
  @Published var lastCleanupMessage: String = ""

  var activeProbeId: String?

  var unreachableResults: [MarcoSiteConnectivityResult] {
    results.filter { !$0.reachable }
  }

  var reachableResults: [MarcoSiteConnectivityResult] {
    results.filter { $0.reachable }
  }

  var progressFraction: Double {
    guard total > 0 else { return 0 }
    return min(1.0, max(0.0, Double(completed) / Double(total)))
  }

  func resetForNewProbe(probeId: String, estimatedTotal: Int) {
    activeProbeId = probeId
    isProbing = true
    completed = 0
    total = max(0, estimatedTotal)
    reachableCount = 0
    unreachableCount = 0
    elapsedMs = 0
    results = []
    lastCleanupMessage = ""
  }

  func applyProgress(
    probeId: String,
    completed: Int,
    total: Int,
    reachableCount: Int,
    unreachableCount: Int,
    elapsedMs: Int,
    latest: MarcoSiteConnectivityResult?
  ) {
    guard probeId == activeProbeId else { return }
    if completed >= self.completed {
      self.completed = completed
    }
    if total > 0 {
      self.total = total
    }
    self.reachableCount = max(0, reachableCount)
    self.unreachableCount = max(0, unreachableCount)
    if elapsedMs >= 0 {
      self.elapsedMs = elapsedMs
    }
    if let latest = latest, !latest.siteKey.isEmpty {
      if let idx = results.firstIndex(where: { $0.siteKey == latest.siteKey }) {
        results[idx] = latest
      } else {
        results.append(latest)
      }
    }
  }

  func applyDone(
    probeId: String,
    total: Int,
    reachableCount: Int,
    unreachableCount: Int,
    elapsedMs: Int,
    results finalResults: [MarcoSiteConnectivityResult]
  ) {
    guard probeId == activeProbeId else { return }
    let merged = finalResults.isEmpty ? self.results : finalResults
    let sorted = merged.sorted { lhs, rhs in
      if lhs.reachable != rhs.reachable {
        return !lhs.reachable
      }
      if lhs.reachable && lhs.latencyMs != rhs.latencyMs {
        return lhs.latencyMs < rhs.latencyMs
      }
      return lhs.siteName.localizedCaseInsensitiveCompare(rhs.siteName) == .orderedAscending
    }
    self.results = sorted
    let effectiveTotal = max(total, sorted.count)
    self.total = effectiveTotal
    self.completed = max(self.completed, effectiveTotal)
    if !sorted.isEmpty {
      self.reachableCount = sorted.filter(\.reachable).count
      self.unreachableCount = sorted.filter { !$0.reachable }.count
    } else {
      self.reachableCount = max(0, reachableCount)
      self.unreachableCount = max(0, unreachableCount)
    }
    if elapsedMs >= 0 {
      self.elapsedMs = elapsedMs
    }
    self.isProbing = false
  }

  func markCancelled() -> String? {
    let pid = activeProbeId
    activeProbeId = nil
    isProbing = false
    return pid
  }

  func removeCleanedSiteKeys(_ cleanedKeys: Set<String>, message: String) {
    guard !cleanedKeys.isEmpty else { return }
    results.removeAll { cleanedKeys.contains($0.siteKey) }
    reachableCount = results.filter(\.reachable).count
    unreachableCount = results.filter { !$0.reachable }.count
    total = results.count
    completed = min(completed, results.count)
    lastCleanupMessage = message
  }
}

// MARK: - Unified App Store

@MainActor
final class MarcoAppStore: ObservableObject {
  static weak var shared: MarcoAppStore?

  let bridge: MarcoCoreBridge
  let searchStore = MarcoSearchStore()
  let siteProbeStore = MarcoSiteProbeStore()
  weak var mainWindow: MainFlutterWindow?

  // Bootstrap & Meta
  @Published var isBootstrapped = false
  @Published var isLoadingBootstrap = false
  @Published var appVersion = "0.6.3"
  @Published var buildNumber = "75"
  @Published var officialNoticeAckVersion = ""
  @Published var showOfficialNoticeSheet = false

  // Global Poster-Adaptive Ambient Glow forwarded to decoupled MarcoAmbientBackdropStore
  // (never @Published here so hover updates never re-diff MarcoAppStore observers!)
  var ambientGlowColor: Color {
    get { MarcoAmbientBackdropStore.shared.ambientGlowColor }
    set { MarcoAmbientBackdropStore.shared.updateColor(newValue) }
  }

  // Navigation & Overlays
  @Published var selectedSection: MarcoSidebarSection = .discover
  @Published var presentedDetailTarget: DetailNavigationTarget?
  @Published var activePlaybackRequest: MarcoPlaybackRequest?
  @Published var showImportConfigSheet = false
  @Published var showEmbyConnectSheet = false
  @Published var showSubscriptionManagerSheet = false
  @Published var showSiteConnectivitySheet = false
  @Published var showMultiDepotSheet = false
  @Published var multiDepotTargetSubId: String? = nil
  @Published var showNetdiskSheet = false
  @Published var netdiskInitialDrive: String = ""
  @Published var isSyncingNetdisk = false
  @Published var lastNetdiskSyncMessage: String = ""
  @Published var isAuditingNetdisk = false
  @Published var lastNetdiskSyncAudit: MarcoNetdiskSyncAudit? = nil
  @Published var showPrivacyPinSheet = false
  @Published var showUpdateSheet = false
  @Published var showAuthorContactSheet = false

  // TMDB Poster & Backdrop Scraping
  @Published var tmdbConfig = MarcoTmdbConfig()
  @Published var isSavingTmdbConfig = false
  @Published var isTestingTmdb = false
  @Published var lastTmdbTestResult: MarcoTmdbTestResult? = nil

  // Status Toast
  @Published var toastMessage: String?
  @Published var toastIsError = false
  private var toastDismissTask: Task<Void, Never>?

  // Core Snapshot Data
  @Published var settings = MarcoSettings()
  @Published var subscriptions: [MarcoSubscription] = []
  @Published var depots: [MarcoDepot] = []
  @Published var activeDepotName = ""
  @Published var activeDepotUrl = ""
  @Published var isSwitchingDepot = false
  @Published var sites: [MarcoSite] = []
  @Published var removedSiteKeys: [String] = []
  @Published var selectedSiteKey = ""
  @Published var lives: [MarcoLiveSource] = []
  @Published var favorites: [MarcoFavorite] = []
  @Published var history: [MarcoHistoryItem] = []
  @Published var downloads: [MarcoDownloadTask] = []
  @Published var searchHistory: [String] = []
  @Published var netdiskStatus: [MarcoNetdiskDriveStatus] = []
  @Published var driveOrder: [String] = [
    "quark", "uc", "baidu", "ali", "pan115", "thunder", "tianyi", "guangya", "yidong", "pikpak"
  ]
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

  // Global Search (forwarded to decoupled searchStore so streaming causes 0 redraws on Discover/TopBar/RootShell)
  var searchQuery: String {
    get { searchStore.query }
    set { searchStore.query = newValue }
  }
  var searchBatches: [MarcoSearchResultBatch] {
    get { searchStore.batches }
    set { searchStore.batches = newValue }
  }
  var isSearching: Bool {
    get { searchStore.isSearching }
    set { searchStore.isSearching = newValue }
  }
  var searchSelectedSiteKey: String {
    get { searchStore.selectedSiteKey }
    set { searchStore.selectedSiteKey = newValue }
  }

  // Detail (optimistic seed video populated synchronously at 0ms on openDetail)
  @Published var detailSeedVideo: MarcoVideo? = nil
  @Published var detailPayload: MarcoDetailPayload?
  @Published var isLoadingDetail = false
  @Published var detailError: String?
  @Published var detailCast: [MarcoCastMember] = []
  @Published var detailEpisodeMeta: [Int: MarcoEpisodeMeta] = [:]
  @Published var isLoadingEpisodeMeta = false

  var activeDetailVideo: MarcoVideo? {
    detailPayload?.video ?? detailSeedVideo
  }

  // Quark Owned Drive
  @Published var quarkFolderStack: [(id: String, name: String)] = [("0", "夸克网盘")]
  @Published var quarkFiles: [MarcoQuarkFileItem] = []
  @Published var isLoadingQuarkFiles = false
  @Published var quarkError: String?

  // LAN Sync & Updates
  @Published var lanServerInfo = MarcoLanServerInfo()
  @Published var updateInfo: MarcoUpdateInfo?
  @Published var isCheckingUpdate = false
  @Published var updateCheckError: String? = nil
  @Published var updateDownloadProgress: Double?
  @Published var updateDownloadStatus: String = ""
  @Published var updateDownloadedFilePath: String? = nil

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
    self.bridge.onRawSearchBatchEvent = { [weak self] rawJson in
      self?.searchStore.decodeAndIngestRawBatchEvent(rawJson)
    }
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
    case "searchProgress":
      guard let sid = payload["searchId"] as? String else { return }
      let completed = (payload["completed"] as? NSNumber)?.intValue ?? 0
      let total = (payload["total"] as? NSNumber)?.intValue ?? 0
      let hitSites = (payload["hitSites"] as? NSNumber)?.intValue ?? 0
      let elapsedMs = (payload["elapsedMs"] as? NSNumber)?.intValue ?? 0
      searchStore.updateProgress(
        searchId: sid,
        completed: completed,
        total: total,
        hitSites: hitSites,
        elapsedMs: elapsedMs
      )
    case "searchBatch":
      guard let sid = payload["searchId"] as? String, sid == searchStore.activeSearchId else { return }
      let siteKey = (payload["siteKey"] as? String) ?? ""
      let siteName = (payload["siteName"] as? String) ?? siteKey
      if let rawVideos = payload["videos"],
         JSONSerialization.isValidJSONObject(rawVideos),
         let data = try? JSONSerialization.data(withJSONObject: rawVideos) {
        searchStore.decodeAndIngestBatchData(
          searchId: sid,
          siteKey: siteKey,
          siteName: siteName,
          rawVideosData: data
        )
      }
    case "searchDone":
      if let sid = payload["searchId"] as? String {
        let total = (payload["totalSites"] as? NSNumber)?.intValue ?? 0
        let elapsed = (payload["elapsedMs"] as? NSNumber)?.intValue ?? 0
        searchStore.markSearchDone(searchId: sid, totalSites: total, elapsedMs: elapsed)
      }
    case "tmdbPostersUpdated":
      applyTmdbPosterUpdates(payload)
    case "heroArtworkUpdated":
      applyHeroArtworkUpdate(payload)
    case "downloadsUpdated":
      if let raw = payload["downloads"],
         JSONSerialization.isValidJSONObject(raw),
         let data = try? JSONSerialization.data(withJSONObject: raw),
         let decoded = try? JSONDecoder().decode([MarcoDownloadTask].self, from: data) {
        downloads = decoded
      }
    case "historyUpdated":
      if let raw = payload["history"],
         JSONSerialization.isValidJSONObject(raw),
         let data = try? JSONSerialization.data(withJSONObject: raw),
         let decoded = try? JSONDecoder().decode([MarcoHistoryItem].self, from: data) {
        history = decoded
      }
    case "liveProbeProgress":
      if let pid = payload["probeId"] as? String, pid == activeLiveProbeId {
        let done = (payload["completed"] as? NSNumber)?.intValue ?? 0
        let total = (payload["total"] as? NSNumber)?.intValue ?? 0
        liveProbeProgressText = "测速中 \(done)/\(total)"
      }
    case "liveProbeDone":
      if let pid = payload["probeId"] as? String, pid == activeLiveProbeId {
        isProbingLive = false
        liveProbeProgressText = ""
        if let raw = payload["groups"],
           JSONSerialization.isValidJSONObject(raw),
           let data = try? JSONSerialization.data(withJSONObject: raw),
           let decoded = try? JSONDecoder().decode([MarcoLiveGroup].self, from: data) {
          liveGroups = decoded
        }
        if let err = payload["error"] as? String, !err.isEmpty {
          showToast("直播源测速失败：\(err)", isError: true)
        } else {
          showToast("直播源测速完成")
        }
      }
    case "sitesProbeProgress":
      guard let pid = payload["probeId"] as? String, pid == siteProbeStore.activeProbeId else { return }
      let completed = (payload["completed"] as? NSNumber)?.intValue ?? 0
      let total = (payload["total"] as? NSNumber)?.intValue ?? 0
      let reachableCount = (payload["reachableCount"] as? NSNumber)?.intValue ?? 0
      let unreachableCount = (payload["unreachableCount"] as? NSNumber)?.intValue ?? 0
      let elapsedMs = (payload["elapsedMs"] as? NSNumber)?.intValue ?? 0
      var latestItem: MarcoSiteConnectivityResult? = nil
      if let rawLatest = payload["latest"],
         JSONSerialization.isValidJSONObject(rawLatest),
         let data = try? JSONSerialization.data(withJSONObject: rawLatest),
         let decoded = try? JSONDecoder().decode(MarcoSiteConnectivityResult.self, from: data) {
        latestItem = decoded
      }
      siteProbeStore.applyProgress(
        probeId: pid,
        completed: completed,
        total: total,
        reachableCount: reachableCount,
        unreachableCount: unreachableCount,
        elapsedMs: elapsedMs,
        latest: latestItem
      )
    case "sitesProbeDone":
      guard let pid = payload["probeId"] as? String, pid == siteProbeStore.activeProbeId else { return }
      let total = (payload["total"] as? NSNumber)?.intValue ?? 0
      let reachableCount = (payload["reachableCount"] as? NSNumber)?.intValue ?? 0
      let unreachableCount = (payload["unreachableCount"] as? NSNumber)?.intValue ?? 0
      let elapsedMs = (payload["elapsedMs"] as? NSNumber)?.intValue ?? 0
      var decodedResults: [MarcoSiteConnectivityResult] = []
      if let rawResults = payload["results"],
         JSONSerialization.isValidJSONObject(rawResults),
         let data = try? JSONSerialization.data(withJSONObject: rawResults),
         let decoded = try? JSONDecoder().decode([MarcoSiteConnectivityResult].self, from: data) {
        decodedResults = decoded
      }
      siteProbeStore.applyDone(
        probeId: pid,
        total: total,
        reachableCount: reachableCount,
        unreachableCount: unreachableCount,
        elapsedMs: elapsedMs,
        results: decodedResults
      )
      if let err = payload["error"] as? String, !err.isEmpty {
        showToast("片源联通核验失败：\(err)", isError: true)
      } else if siteProbeStore.unreachableCount > 0 {
        showToast("片源核验完成：联通 \(siteProbeStore.reachableCount) · 失联 \(siteProbeStore.unreachableCount)")
      } else if siteProbeStore.total > 0 {
        showToast("片源核验完成：全部 \(siteProbeStore.reachableCount) 个片源联通正常")
      }
    case "refreshProgress":
      if let msg = payload["message"] as? String, !msg.isEmpty {
        showToast(msg)
      }
    case "updateDownloadProgress":
      let rawProgress = (payload["progress"] as? NSNumber)?.doubleValue ?? 0
      let progress = rawProgress.isFinite ? min(1.0, max(0.0, rawProgress)) : 0
      updateDownloadProgress = progress
      let received = max(0, (payload["receivedBytes"] as? NSNumber)?.intValue ?? 0)
      let total = max(0, (payload["totalBytes"] as? NSNumber)?.intValue ?? 0)
      updateDownloadStatus = total > 0
        ? "正在下载 \(MarcoFormatters.byteSize(received)) / \(MarcoFormatters.byteSize(total))"
        : "正在下载 \(MarcoFormatters.byteSize(received))"
    case "detailEnriched":
      let evVideoId = (payload["videoId"] as? String) ?? ""
      let evSiteKey = (payload["siteKey"] as? String) ?? ""
      let evTitle = (payload["title"] as? String) ?? ""
      let currentVideoId = detailPayload?.video.id ?? detailSeedVideo?.id ?? presentedDetailTarget?.videoId ?? ""
      let currentSiteKey = detailPayload?.siteKey ?? detailSeedVideo?.siteKey ?? presentedDetailTarget?.siteKey ?? ""
      let currentTitle = detailPayload?.video.title ?? detailSeedVideo?.title ?? presentedDetailTarget?.title ?? ""
      let matchesCurrent =
        (!evVideoId.isEmpty && evVideoId == currentVideoId && (evSiteKey.isEmpty || currentSiteKey.isEmpty || evSiteKey == currentSiteKey))
        || (!evTitle.isEmpty && evTitle == currentTitle && currentVideoId.isEmpty)
      guard matchesCurrent else { return }

      if let rawCast = payload["cast"],
         JSONSerialization.isValidJSONObject(rawCast),
         let data = try? JSONSerialization.data(withJSONObject: rawCast),
         let decoded = try? JSONDecoder().decode([MarcoCastMember].self, from: data),
         !decoded.isEmpty {
        detailCast = decoded
      }
      if let rawEpisodes = payload["episodes"],
         JSONSerialization.isValidJSONObject(rawEpisodes),
         let data = try? JSONSerialization.data(withJSONObject: rawEpisodes),
         let decoded = try? JSONDecoder().decode([MarcoEpisodeMeta].self, from: data),
         !decoded.isEmpty {
        var merged = detailEpisodeMeta
        for item in decoded where item.episodeNumber > 0 {
          merged[item.episodeNumber] = item
        }
        detailEpisodeMeta = merged
        isLoadingEpisodeMeta = false
      }

      let evPoster = ((payload["poster"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let evLandscapePoster = ((payload["landscapePoster"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let evBackdropRaw = ((payload["backdrop"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let bestLandscape = !evLandscapePoster.isEmpty ? evLandscapePoster : evBackdropRaw
      let evCleanBackdrop = ((payload["cleanBackdrop"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let evCleanBackdropHeaders = (payload["cleanBackdropHeaders"] as? [String: String]) ?? [:]
      let evClearLogoPath = ((payload["clearLogoPath"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let evClearLogoUrl = ((payload["clearLogoUrl"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let evClearLogoAspectRaw = (payload["clearLogoAspect"] as? NSNumber)?.doubleValue ?? 0
      let evClearLogoAspect: Double? = (evClearLogoAspectRaw.isFinite && evClearLogoAspectRaw > 0) ? evClearLogoAspectRaw : nil
      let evOverview = ((payload["overview"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      if !evPoster.isEmpty || !bestLandscape.isEmpty || !evCleanBackdrop.isEmpty || !evClearLogoPath.isEmpty || !evClearLogoUrl.isEmpty || !evOverview.isEmpty {
        if let cur = detailPayload {
          let nextPoster: String? = !evPoster.isEmpty
            ? evPoster
            : (cur.video.poster.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !bestLandscape.isEmpty ? bestLandscape : nil)
          let nextBackdrop: String? = (!bestLandscape.isEmpty && bestLandscape != cur.video.backdrop) ? bestLandscape : nil
          let nextCleanBackdrop: String? = (!evCleanBackdrop.isEmpty && evCleanBackdrop != cur.video.cleanBackdrop) ? evCleanBackdrop : nil
          let nextClearLogoPath: String? = (!evClearLogoPath.isEmpty && evClearLogoPath != cur.video.clearLogoPath) ? evClearLogoPath : nil
          let nextClearLogoUrl: String? = (!evClearLogoUrl.isEmpty && evClearLogoUrl != cur.video.clearLogoUrl) ? evClearLogoUrl : nil
          let nextClearLogoAspect: Double? = (evClearLogoAspect != nil && evClearLogoAspect != cur.video.clearLogoAspect) ? evClearLogoAspect : nil
          let nextDesc: String? = (!evOverview.isEmpty && (cur.video.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || evOverview.count > cur.video.description.count))
            ? evOverview
            : nil
          if (nextPoster != nil && nextPoster != cur.video.poster)
              || nextBackdrop != nil
              || nextCleanBackdrop != nil
              || nextClearLogoPath != nil
              || nextClearLogoUrl != nil
              || nextClearLogoAspect != nil
              || nextDesc != nil {
            let upgradedVideo = cur.video.replacingArtwork(
              poster: nextPoster,
              backdrop: nextBackdrop,
              cleanBackdrop: nextCleanBackdrop,
              clearLogoPath: nextClearLogoPath,
              clearLogoUrl: nextClearLogoUrl,
              clearLogoAspect: nextClearLogoAspect,
              description: nextDesc
            )
            detailPayload = MarcoDetailPayload(
              siteKey: cur.siteKey,
              siteName: cur.siteName,
              video: upgradedVideo,
              isFavorite: cur.isFavorite,
              history: cur.history,
              skipIntroSec: cur.skipIntroSec,
              skipOutroSec: cur.skipOutroSec,
              scrapeOverride: cur.scrapeOverride,
              recommendedLineIndex: cur.recommendedLineIndex
            )
            detailSeedVideo = upgradedVideo
          }
        } else if let seed = detailSeedVideo {
          let nextPoster: String? = !evPoster.isEmpty
            ? evPoster
            : (seed.poster.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !bestLandscape.isEmpty ? bestLandscape : nil)
          let nextBackdrop: String? = (!bestLandscape.isEmpty && bestLandscape != seed.backdrop) ? bestLandscape : nil
          let nextCleanBackdrop: String? = (!evCleanBackdrop.isEmpty && evCleanBackdrop != seed.cleanBackdrop) ? evCleanBackdrop : nil
          let nextClearLogoPath: String? = (!evClearLogoPath.isEmpty && evClearLogoPath != seed.clearLogoPath) ? evClearLogoPath : nil
          let nextClearLogoUrl: String? = (!evClearLogoUrl.isEmpty && evClearLogoUrl != seed.clearLogoUrl) ? evClearLogoUrl : nil
          let nextClearLogoAspect: Double? = (evClearLogoAspect != nil && evClearLogoAspect != seed.clearLogoAspect) ? evClearLogoAspect : nil
          let nextDesc: String? = (!evOverview.isEmpty && seed.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            ? evOverview
            : nil
          if (nextPoster != nil && nextPoster != seed.poster)
              || nextBackdrop != nil
              || nextCleanBackdrop != nil
              || nextClearLogoPath != nil
              || nextClearLogoUrl != nil
              || nextClearLogoAspect != nil
              || nextDesc != nil {
            detailSeedVideo = seed.replacingArtwork(
              poster: nextPoster,
              backdrop: nextBackdrop,
              cleanBackdrop: nextCleanBackdrop,
              clearLogoPath: nextClearLogoPath,
              clearLogoUrl: nextClearLogoUrl,
              clearLogoAspect: nextClearLogoAspect,
              description: nextDesc
            )
          }
        }
        let resolvedDetailTitle = currentTitle.isEmpty ? evTitle : currentTitle
        if !evClearLogoPath.isEmpty || !evClearLogoUrl.isEmpty {
          MarcoClearLogoCache.shared.prewarm(
            diskPath: evClearLogoPath,
            urlString: evClearLogoUrl,
            title: resolvedDetailTitle
          )
        }
        let prewarmBackdrop = !evCleanBackdrop.isEmpty ? evCleanBackdrop : bestLandscape
        if !evPoster.isEmpty || !prewarmBackdrop.isEmpty {
          MarcoPosterImageCache.shared.prewarmTmdbArtwork(
            posterUrl: evPoster,
            backdropUrl: prewarmBackdrop,
            backdropHeaders: !evCleanBackdrop.isEmpty ? evCleanBackdropHeaders : [:],
            title: resolvedDetailTitle,
            year: detailPayload?.video.year ?? detailSeedVideo?.year ?? "",
            videoId: currentVideoId.isEmpty ? evVideoId : currentVideoId,
            siteKey: currentSiteKey.isEmpty ? evSiteKey : currentSiteKey
          )
          let ambientUrl = !prewarmBackdrop.isEmpty ? prewarmBackdrop : evPoster
          if !ambientUrl.isEmpty {
            MarcoAmbientBackdropStore.shared.focusPoster(
              siteKey: currentSiteKey.isEmpty ? evSiteKey : currentSiteKey,
              videoId: currentVideoId.isEmpty ? evVideoId : currentVideoId,
              title: resolvedDetailTitle,
              rawUrl: ambientUrl
            )
          }
        }
      }
    default:
      break
    }
  }

  private func applyTmdbPosterUpdates(_ payload: [String: Any]) {
    guard let updates = payload["updates"] as? [[String: Any]], !updates.isEmpty else { return }

    struct PosterUpgrade {
      let siteKey: String
      let videoId: String
      let titleKey: String
      let rawTitle: String
      let poster: String
      let backdrop: String

      func matches(_ video: MarcoVideo) -> Bool {
        if !videoId.isEmpty && video.id == videoId {
          if siteKey.isEmpty || video.siteKey.isEmpty || video.siteKey == siteKey {
            return true
          }
        }
        if !titleKey.isEmpty && video.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == titleKey {
          if siteKey.isEmpty || video.siteKey.isEmpty || video.siteKey == siteKey {
            return true
          }
        }
        return false
      }
    }

    var parsed: [PosterUpgrade] = []
    parsed.reserveCapacity(updates.count)
    for item in updates {
      let siteKey = ((item["siteKey"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let videoId = ((item["videoId"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let rawTitle = ((item["title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let poster = ((item["poster"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let landscapePoster = ((item["landscapePoster"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let backdrop = ((item["backdrop"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let bestLandscape = !landscapePoster.isEmpty ? landscapePoster : backdrop
      guard !poster.isEmpty || !bestLandscape.isEmpty else { continue }
      parsed.append(
        PosterUpgrade(
          siteKey: siteKey,
          videoId: videoId,
          titleKey: rawTitle.lowercased(),
          rawTitle: rawTitle,
          poster: poster,
          backdrop: bestLandscape
        )
      )
    }
    guard !parsed.isEmpty else { return }

    var matchedYears: [String: String] = [:]

    func upgradeVideo(_ video: MarcoVideo) -> (MarcoVideo, Bool) {
      guard let hit = parsed.first(where: { $0.matches(video) }) else {
        return (video, false)
      }
      if !video.year.isEmpty {
        matchedYears["\(hit.siteKey)|\(hit.videoId)|\(hit.titleKey)"] = video.year
      }
      let nextPoster: String
      if !hit.poster.isEmpty {
        nextPoster = hit.poster
      } else if video.poster.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !hit.backdrop.isEmpty {
        nextPoster = hit.backdrop
      } else {
        nextPoster = video.poster
      }
      let nextBackdrop: String = !hit.backdrop.isEmpty ? hit.backdrop : video.backdrop
      let posterChanged = !nextPoster.isEmpty && nextPoster != video.poster
      let backdropChanged = !nextBackdrop.isEmpty && nextBackdrop != video.backdrop
      guard posterChanged || backdropChanged else {
        return (video, false)
      }
      return (
        video.replacingArtwork(
          poster: posterChanged ? nextPoster : nil,
          backdrop: backdropChanged ? nextBackdrop : nil
        ),
        true
      )
    }

    var homeChanged = false
    let nextHome = homeVideos.map { video -> MarcoVideo in
      let (updated, changed) = upgradeVideo(video)
      if changed { homeChanged = true }
      return updated
    }
    if homeChanged {
      homeVideos = nextHome
    }

    var curatedChanged = false
    let nextCurated = curatedModules.map { module -> MarcoCuratedModule in
      var modChanged = false
      let nextVids = module.videos.map { video -> MarcoVideo in
        let (updated, changed) = upgradeVideo(video)
        if changed { modChanged = true }
        return updated
      }
      if modChanged {
        curatedChanged = true
        return MarcoCuratedModule(
          id: module.id,
          title: module.title,
          subtitle: module.subtitle,
          badgeText: module.badgeText,
          videos: nextVids
        )
      }
      return module
    }
    if curatedChanged {
      curatedModules = nextCurated
    }

    var categoryChanged = false
    let nextCategory = categoryVideos.map { video -> MarcoVideo in
      let (updated, changed) = upgradeVideo(video)
      if changed { categoryChanged = true }
      return updated
    }
    if categoryChanged {
      categoryVideos = nextCategory
    }

    if let seed = detailSeedVideo {
      let (updated, changed) = upgradeVideo(seed)
      if changed {
        detailSeedVideo = updated
      }
    }
    if let cur = detailPayload {
      let (updated, changed) = upgradeVideo(cur.video)
      if changed {
        detailPayload = MarcoDetailPayload(
          siteKey: cur.siteKey,
          siteName: cur.siteName,
          video: updated,
          isFavorite: cur.isFavorite,
          history: cur.history,
          skipIntroSec: cur.skipIntroSec,
          skipOutroSec: cur.skipOutroSec,
          scrapeOverride: cur.scrapeOverride,
          recommendedLineIndex: cur.recommendedLineIndex
        )
      }
    }

    for hit in parsed.prefix(12) {
      let year = matchedYears["\(hit.siteKey)|\(hit.videoId)|\(hit.titleKey)"] ?? ""
      MarcoPosterImageCache.shared.prewarmTmdbArtwork(
        posterUrl: hit.poster,
        backdropUrl: hit.backdrop,
        title: hit.rawTitle,
        year: year,
        videoId: hit.videoId,
        siteKey: hit.siteKey
      )
    }
  }

  private func applyHeroArtworkUpdate(_ payload: [String: Any]) {
    let siteKey = ((payload["siteKey"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let videoId = ((payload["videoId"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let rawTitle = ((payload["title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let titleKey = rawTitle.lowercased()
    let cleanBackdrop = ((payload["cleanBackdrop"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanBackdropHeaders = (payload["cleanBackdropHeaders"] as? [String: String]) ?? [:]
    let clearLogoPath = ((payload["clearLogoPath"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let clearLogoUrl = ((payload["clearLogoUrl"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let rawAspect = (payload["clearLogoAspect"] as? NSNumber)?.doubleValue ?? 0
    let clearLogoAspect: Double = (rawAspect.isFinite && rawAspect > 0) ? rawAspect : 0

    guard !cleanBackdrop.isEmpty || !clearLogoPath.isEmpty || !clearLogoUrl.isEmpty else { return }

    var matchedYear = ""

    func matches(_ video: MarcoVideo) -> Bool {
      if !videoId.isEmpty && video.id == videoId {
        if siteKey.isEmpty || video.siteKey.isEmpty || video.siteKey == siteKey {
          return true
        }
      }
      if !titleKey.isEmpty && video.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == titleKey {
        if siteKey.isEmpty || video.siteKey.isEmpty || video.siteKey == siteKey {
          return true
        }
      }
      return false
    }

    func upgradeVideo(_ video: MarcoVideo) -> (MarcoVideo, Bool) {
      guard matches(video) else { return (video, false) }
      if matchedYear.isEmpty && !video.year.isEmpty {
        matchedYear = video.year
      }
      let nextCleanBackdrop: String? = (!cleanBackdrop.isEmpty && cleanBackdrop != video.cleanBackdrop) ? cleanBackdrop : nil
      let nextBackdrop: String? = (video.backdrop.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !cleanBackdrop.isEmpty) ? cleanBackdrop : nil
      let nextLogoPath: String? = (!clearLogoPath.isEmpty && clearLogoPath != video.clearLogoPath) ? clearLogoPath : nil
      let nextLogoUrl: String? = (!clearLogoUrl.isEmpty && clearLogoUrl != video.clearLogoUrl) ? clearLogoUrl : nil
      let nextLogoAspect: Double? = (clearLogoAspect > 0 && clearLogoAspect != video.clearLogoAspect) ? clearLogoAspect : nil
      guard nextCleanBackdrop != nil
          || nextBackdrop != nil
          || nextLogoPath != nil
          || nextLogoUrl != nil
          || nextLogoAspect != nil else {
        return (video, false)
      }
      // Preserve vertical `poster` intact for grid cards while upgrading Hero/Detail artwork cleanly.
      return (
        video.replacingArtwork(
          backdrop: nextBackdrop,
          cleanBackdrop: nextCleanBackdrop,
          clearLogoPath: nextLogoPath,
          clearLogoUrl: nextLogoUrl,
          clearLogoAspect: nextLogoAspect
        ),
        true
      )
    }

    var homeChanged = false
    let nextHome = homeVideos.map { video -> MarcoVideo in
      let (updated, changed) = upgradeVideo(video)
      if changed { homeChanged = true }
      return updated
    }
    if homeChanged {
      homeVideos = nextHome
    }

    var curatedChanged = false
    let nextCurated = curatedModules.map { module -> MarcoCuratedModule in
      var modChanged = false
      let nextVids = module.videos.map { video -> MarcoVideo in
        let (updated, changed) = upgradeVideo(video)
        if changed { modChanged = true }
        return updated
      }
      if modChanged {
        curatedChanged = true
        return MarcoCuratedModule(
          id: module.id,
          title: module.title,
          subtitle: module.subtitle,
          badgeText: module.badgeText,
          videos: nextVids
        )
      }
      return module
    }
    if curatedChanged {
      curatedModules = nextCurated
    }

    var categoryChanged = false
    let nextCategory = categoryVideos.map { video -> MarcoVideo in
      let (updated, changed) = upgradeVideo(video)
      if changed { categoryChanged = true }
      return updated
    }
    if categoryChanged {
      categoryVideos = nextCategory
    }

    if let seed = detailSeedVideo {
      let (updated, changed) = upgradeVideo(seed)
      if changed {
        detailSeedVideo = updated
      }
    }
    if let cur = detailPayload {
      let (updated, changed) = upgradeVideo(cur.video)
      if changed {
        detailPayload = MarcoDetailPayload(
          siteKey: cur.siteKey,
          siteName: cur.siteName,
          video: updated,
          isFavorite: cur.isFavorite,
          history: cur.history,
          skipIntroSec: cur.skipIntroSec,
          skipOutroSec: cur.skipOutroSec,
          scrapeOverride: cur.scrapeOverride,
          recommendedLineIndex: cur.recommendedLineIndex
        )
      }
    }

    if !clearLogoPath.isEmpty || !clearLogoUrl.isEmpty {
      MarcoClearLogoCache.shared.prewarm(
        diskPath: clearLogoPath,
        urlString: clearLogoUrl,
        title: rawTitle
      )
    }
    if !cleanBackdrop.isEmpty {
      MarcoPosterImageCache.shared.prewarmTmdbArtwork(
        posterUrl: "",
        backdropUrl: cleanBackdrop,
        backdropHeaders: cleanBackdropHeaders,
        title: rawTitle,
        year: matchedYear,
        videoId: videoId,
        siteKey: siteKey
      )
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
      refreshRateHz: (info["refreshRateHz"] as? NSNumber)?.doubleValue ?? 60.0,
      vsyncPaced: (info["vsyncPaced"] as? Bool) ?? true,
      isVariableRefresh: (info["isVariableRefresh"] as? Bool) ?? false,
      source: (info["source"] as? String) ?? "unknown",
      screenName: (info["screenName"] as? String) ?? ""
    )
  }

  func applyThemeModeToApp(_ mode: String) {
    switch mode.lowercased() {
    case "light":
      NSApp.appearance = NSAppearance(named: NSAppearance.Name.aqua)
    case "dark":
      NSApp.appearance = NSAppearance(named: NSAppearance.Name.darkAqua)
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
    activeDepotUrl = snapshot.activeDepotUrl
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
      Task { @MainActor [weak self] in
        await self?.loadTmdbConfig()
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
    if let res: MarcoBridgeCuratedModulesRes = try? await bridge.call(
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

  private func buildLocalSearchPreview(for keyword: String) -> [MarcoVideo] {
    let q = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !q.isEmpty else { return [] }
    var seen = Set<String>()
    var scored: [(video: MarcoVideo, rank: Int, order: Int)] = []
    var order = 0

    func consider(_ video: MarcoVideo) {
      let title = video.title.trimmingCharacters(in: .whitespacesAndNewlines)
      let actor = video.actor.trimmingCharacters(in: .whitespacesAndNewlines)
      let lowerTitle = title.lowercased()
      let lowerActor = actor.lowercased()
      let rank: Int
      if lowerTitle == q {
        rank = 0
      } else if lowerTitle.hasPrefix(q) {
        rank = 1
      } else if lowerTitle.contains(q) {
        rank = 2
      } else if !lowerActor.isEmpty && lowerActor.contains(q) {
        rank = 3
      } else {
        return
      }
      let dedupKey = video.id.isEmpty
        ? "\(video.siteKey)|\(lowerTitle)"
        : "\(video.siteKey)|\(video.id)"
      guard !seen.contains(dedupKey) else { return }
      seen.insert(dedupKey)
      scored.append((video, rank, order))
      order += 1
    }

    for video in homeVideos {
      consider(video)
    }
    for module in curatedModules {
      for video in module.videos {
        consider(video)
      }
    }
    for video in categoryVideos {
      consider(video)
    }

    return scored
      .sorted { lhs, rhs in
        if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
        return lhs.order < rhs.order
      }
      .prefix(24)
      .map(\.video)
  }

  func startGlobalSearch(_ query: String, forceRefresh: Bool = false) async {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if let prev = searchStore.cancelActive(), !prev.isEmpty {
      Task { [weak self] in
        try? await self?.bridge.callVoid("searchCancel", params: ["searchId": prev])
      }
    }
    guard !trimmed.isEmpty else {
      searchStore.clearAll()
      return
    }
    let sid = UUID().uuidString
    let estimatedTotal = sites.filter { $0.searchable && $0.supported }.count
    let localPreview = buildLocalSearchPreview(for: trimmed)
    searchStore.resetForNewSearch(
      searchId: sid,
      keyword: trimmed,
      estimatedTotalSites: estimatedTotal,
      localPreview: localPreview
    )
    if !searchHistory.contains(trimmed) {
      searchHistory.insert(trimmed, at: 0)
    }
    do {
      let resp = try await bridge.callDictionary(
        "searchStart",
        params: [
          "searchId": sid,
          "keyword": trimmed,
          "forceRefresh": forceRefresh,
        ]
      )
      let totalSites = (resp["totalSites"] as? NSNumber)?.intValue ?? 0
      searchStore.updateTotalSites(totalSites, forSearchId: sid)
    } catch {
      if searchStore.activeSearchId == sid {
        searchStore.isSearching = false
      }
      showToast("搜索失败：\(error.localizedDescription)", isError: true)
    }
  }

  func cancelGlobalSearch() async {
    guard let sid = searchStore.cancelActive(), !sid.isEmpty else { return }
    try? await bridge.callVoid("searchCancel", params: ["searchId": sid])
  }

  func clearSearchHistory() async {
    searchHistory = []
    try? await bridge.callVoid("clearSearchHistory")
  }

  // MARK: - Detail & Cast & Scraping

  private func presentDetailOptimistically(
    target: DetailNavigationTarget,
    seedVideo: MarcoVideo
  ) {
    let isSwitchingVideo: Bool = {
      guard let existing = detailPayload else { return true }
      if existing.video.id != target.videoId { return true }
      if !target.siteKey.isEmpty && !existing.siteKey.isEmpty && existing.siteKey != target.siteKey {
        return true
      }
      return false
    }()

    detailSeedVideo = seedVideo
    if isSwitchingVideo {
      detailPayload = nil
      detailCast = []
      detailEpisodeMeta = [:]
    }
    detailError = nil
    presentedDetailTarget = target
    MarcoAmbientBackdropStore.shared.focusPoster(
      siteKey: target.siteKey,
      videoId: target.videoId,
      title: target.title,
      rawUrl: seedVideo.preferredHeroCleanBackdropUrl
    )
    Task { await loadDetail(for: target) }
  }

  func openDetail(video: MarcoVideo, resolveCurated: Bool = false) {
    let resolvedSiteKey = video.siteKey.isEmpty ? (activeSite?.key ?? "") : video.siteKey
    let resolvedSiteName = video.siteName.isEmpty
      ? (sites.first(where: { $0.key == resolvedSiteKey })?.name ?? "")
      : video.siteName
    let seed = MarcoVideo(
      id: video.id,
      siteKey: resolvedSiteKey,
      siteName: resolvedSiteName,
      title: video.title,
      poster: video.poster,
      backdrop: video.backdrop,
      posterHeaders: video.posterHeaders,
      remarks: video.remarks,
      year: video.year,
      area: video.area,
      actor: video.actor,
      description: video.description,
      tag: video.tag,
      doubanScore: video.doubanScore,
      rtScore: video.rtScore,
      lines: video.lines,
      sourceWarnings: video.sourceWarnings,
      badges: video.badges,
      cleanBackdrop: video.cleanBackdrop,
      clearLogoPath: video.clearLogoPath,
      clearLogoUrl: video.clearLogoUrl,
      clearLogoAspect: video.clearLogoAspect
    )
    let target = DetailNavigationTarget(
      siteKey: resolvedSiteKey,
      videoId: video.id,
      title: video.title,
      poster: video.poster,
      remarks: video.remarks,
      resolveCurated: resolveCurated || video.siteKey == "__curated_discovery__"
    )
    presentDetailOptimistically(target: target, seedVideo: seed)
  }

  func openDetailFromFavorite(_ fav: MarcoFavorite) {
    let resolvedSiteName = sites.first(where: { $0.key == fav.site })?.name ?? ""
    let seed = MarcoVideo(
      id: fav.videoId,
      siteKey: fav.site,
      siteName: resolvedSiteName,
      title: fav.title,
      poster: fav.poster,
      remarks: fav.remarks
    )
    let target = DetailNavigationTarget(
      siteKey: fav.site,
      videoId: fav.videoId,
      title: fav.title,
      poster: fav.poster,
      remarks: fav.remarks
    )
    presentDetailOptimistically(target: target, seedVideo: seed)
  }

  func openDetailFromHistory(_ item: MarcoHistoryItem) {
    let resolvedSiteName = sites.first(where: { $0.key == item.site })?.name ?? ""
    let seed = MarcoVideo(
      id: item.videoId,
      siteKey: item.site,
      siteName: resolvedSiteName,
      title: item.title,
      poster: item.poster,
      remarks: item.episode
    )
    let target = DetailNavigationTarget(
      siteKey: item.site,
      videoId: item.videoId,
      title: item.title,
      poster: item.poster,
      remarks: item.episode
    )
    presentDetailOptimistically(target: target, seedVideo: seed)
  }

  func prefetchHeroArtwork(videos: [MarcoVideo], activeIndex: Int) {
    guard !videos.isEmpty else { return }
    let safeIndex = min(max(0, activeIndex), videos.count - 1)
    for offset in [0, 1, 2] {
      let idx = safeIndex + offset
      guard idx >= 0 && idx < videos.count else { continue }
      let v = videos[idx]
      if !v.clearLogoPath.isEmpty || !v.clearLogoUrl.isEmpty {
        MarcoClearLogoCache.shared.prewarm(
          diskPath: v.clearLogoPath,
          urlString: v.clearLogoUrl,
          title: v.title
        )
      }
      if !v.cleanBackdrop.isEmpty {
        MarcoPosterImageCache.shared.prewarmTmdbArtwork(
          posterUrl: "",
          backdropUrl: v.cleanBackdrop,
          title: v.title,
          year: v.year,
          videoId: v.id,
          siteKey: v.siteKey
        )
      }
    }
    let items: [[String: Any]] = videos.map { v in
      [
        "siteKey": v.siteKey,
        "videoId": v.id,
        "title": v.title,
        "year": v.year,
        "remarks": v.remarks,
        "tag": v.tag,
      ]
    }
    Task { [weak self] in
      guard let self = self else { return }
      _ = try? await self.bridge.callDictionary(
        "prefetchHeroArtwork",
        params: [
          "items": items,
          "activeIndex": safeIndex,
        ]
      )
    }
  }

  func focusAmbient(
    siteKey: String = "",
    videoId: String = "",
    title: String = "",
    rawUrl: String
  ) {
    MarcoAmbientBackdropStore.shared.focusPoster(
      siteKey: siteKey,
      videoId: videoId,
      title: title,
      rawUrl: rawUrl
    )
  }

  func updateAmbientColor(_ nsColor: NSColor) {
    MarcoAmbientBackdropStore.shared.updateColor(nsColor)
  }

  func updateAmbientGlow(_ color: Color) {
    MarcoAmbientBackdropStore.shared.updateColor(color)
  }

  func updateAmbientGlowFromPoster(
    urlString: String,
    title: String = "",
    year: String = "",
    videoId: String = "",
    siteKey: String = "",
    preferHd: Bool = false,
    isLandscape: Bool = false
  ) {
    MarcoAmbientBackdropStore.shared.focusPoster(
      siteKey: siteKey,
      videoId: videoId,
      title: title,
      rawUrl: urlString
    )
  }

  func loadDetail(for target: DetailNavigationTarget) async {
    detailLoadGen += 1
    let gen = detailLoadGen
    isLoadingDetail = true
    detailError = nil
    let shouldResetExisting: Bool = {
      guard let existing = detailPayload else { return true }
      if existing.video.id != target.videoId { return true }
      if !target.siteKey.isEmpty && !existing.siteKey.isEmpty && existing.siteKey != target.siteKey {
        return true
      }
      return false
    }()
    if shouldResetExisting {
      detailPayload = nil
      detailCast = []
      detailEpisodeMeta = [:]
    }
    if detailSeedVideo == nil || detailSeedVideo?.id != target.videoId {
      detailSeedVideo = MarcoVideo(
        id: target.videoId,
        siteKey: target.siteKey,
        siteName: sites.first(where: { $0.key == target.siteKey })?.name ?? "",
        title: target.title,
        poster: target.poster,
        remarks: target.remarks
      )
    }
    isLoadingEpisodeMeta = false
    do {
      let payload: MarcoDetailPayload = try await bridge.call(
        "fetchDetail",
        params: [
          "siteKey": target.siteKey,
          "videoId": target.videoId,
          "title": target.title,
          "poster": target.poster,
          "remarks": target.remarks,
          "resolveCurated": target.resolveCurated || target.videoId.hasPrefix("curated:"),
        ]
      )
      guard gen == detailLoadGen, presentedDetailTarget?.id == target.id else { return }
      let preservedBackdrop = payload.video.backdrop.isEmpty ? (detailSeedVideo?.backdrop ?? "") : payload.video.backdrop
      let preservedCleanBackdrop = payload.video.cleanBackdrop.isEmpty ? (detailSeedVideo?.cleanBackdrop ?? "") : payload.video.cleanBackdrop
      let preservedLogoPath = payload.video.clearLogoPath.isEmpty ? (detailSeedVideo?.clearLogoPath ?? "") : payload.video.clearLogoPath
      let preservedLogoUrl = payload.video.clearLogoUrl.isEmpty ? (detailSeedVideo?.clearLogoUrl ?? "") : payload.video.clearLogoUrl
      let preservedLogoAspect = payload.video.clearLogoAspect > 0 ? payload.video.clearLogoAspect : (detailSeedVideo?.clearLogoAspect ?? 0)
      let needsArtworkCarry =
        (!preservedBackdrop.isEmpty && preservedBackdrop != payload.video.backdrop)
        || (!preservedCleanBackdrop.isEmpty && preservedCleanBackdrop != payload.video.cleanBackdrop)
        || (!preservedLogoPath.isEmpty && preservedLogoPath != payload.video.clearLogoPath)
        || (!preservedLogoUrl.isEmpty && preservedLogoUrl != payload.video.clearLogoUrl)
        || (preservedLogoAspect > 0 && preservedLogoAspect != payload.video.clearLogoAspect)
      let effectivePayload: MarcoDetailPayload
      if needsArtworkCarry {
        effectivePayload = MarcoDetailPayload(
          siteKey: payload.siteKey,
          siteName: payload.siteName,
          video: payload.video.replacingArtwork(
            backdrop: preservedBackdrop.isEmpty ? nil : preservedBackdrop,
            cleanBackdrop: preservedCleanBackdrop.isEmpty ? nil : preservedCleanBackdrop,
            clearLogoPath: preservedLogoPath.isEmpty ? nil : preservedLogoPath,
            clearLogoUrl: preservedLogoUrl.isEmpty ? nil : preservedLogoUrl,
            clearLogoAspect: preservedLogoAspect > 0 ? preservedLogoAspect : nil
          ),
          isFavorite: payload.isFavorite,
          history: payload.history,
          skipIntroSec: payload.skipIntroSec,
          skipOutroSec: payload.skipOutroSec,
          scrapeOverride: payload.scrapeOverride,
          recommendedLineIndex: payload.recommendedLineIndex
        )
      } else {
        effectivePayload = payload
      }
      detailPayload = effectivePayload
      detailSeedVideo = effectivePayload.video
      isLoadingDetail = false
      let resolvedAmbientUrl = effectivePayload.video.preferredHeroCleanBackdropUrl.isEmpty
        ? target.poster
        : effectivePayload.video.preferredHeroCleanBackdropUrl
      if !resolvedAmbientUrl.isEmpty {
        MarcoAmbientBackdropStore.shared.focusPoster(
          siteKey: effectivePayload.siteKey.isEmpty ? target.siteKey : effectivePayload.siteKey,
          videoId: effectivePayload.video.id.isEmpty ? target.videoId : effectivePayload.video.id,
          title: effectivePayload.video.title.isEmpty ? target.title : effectivePayload.video.title,
          rawUrl: resolvedAmbientUrl
        )
      }

      // Fetch cast avatars & per-episode real synopses/stills in parallel without blocking detail display
      let resolvedTitle = payload.video.title.isEmpty ? target.title : payload.video.title
      let resolvedYear = payload.video.year
      let maxEpCount = payload.video.lines.map(\.episodes.count).max() ?? 0

      if !payload.video.actor.isEmpty {
        Task { @MainActor [weak self] in
          guard let self = self else { return }
          if let castRes: MarcoBridgeCastRes = try? await self.bridge.call(
            "fetchCastAvatars",
            params: [
              "title": resolvedTitle,
              "actorRaw": payload.video.actor,
              "year": resolvedYear,
            ]
          ) {
            guard gen == self.detailLoadGen, self.presentedDetailTarget?.id == target.id else { return }
            self.detailCast = castRes.cast
          }
        }
      }

      if !resolvedTitle.isEmpty {
        isLoadingEpisodeMeta = true
        Task { @MainActor [weak self] in
          guard let self = self else { return }
          defer {
            if gen == self.detailLoadGen {
              self.isLoadingEpisodeMeta = false
            }
          }
          if let metaRes: MarcoBridgeEpisodeMetaRes = try? await self.bridge.call(
            "fetchEpisodeMetadata",
            params: [
              "title": resolvedTitle,
              "year": resolvedYear,
              "episodeCount": maxEpCount,
            ]
          ) {
            guard gen == self.detailLoadGen, self.presentedDetailTarget?.id == target.id else { return }
            var map: [Int: MarcoEpisodeMeta] = [:]
            for item in metaRes.episodes where item.episodeNumber > 0 {
              map[item.episodeNumber] = item
            }
            self.detailEpisodeMeta = map
          }
        }
      }
      return
    } catch {
      guard gen == detailLoadGen, presentedDetailTarget?.id == target.id else { return }
      detailError = error.localizedDescription
    }
    if gen == detailLoadGen {
      isLoadingDetail = false
    }
  }

  func toggleFavorite(siteKey: String, video: MarcoVideo) async {
    do {
      let res: MarcoBridgeFavoriteToggleRes = try await bridge.call(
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
    if let res: MarcoBridgeHistoryListRes = try? await bridge.call(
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
    do {
      let res: MarcoBridgeLiveGroupsRes = try await bridge.call(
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

  func deleteStandaloneLive(id: String) async {
    do {
      let snapshot: MarcoAppSnapshot = try await bridge.call(
        "deleteStandaloneLive",
        params: ["id": id]
      )
      if selectedLiveSourceId == id || !snapshot.lives.contains(where: { $0.id == selectedLiveSourceId }) {
        selectedLiveSourceId = snapshot.lives.first?.id ?? ""
      }
      applySnapshot(snapshot)
      if selectedLiveSourceId.isEmpty {
        liveGroups = []
      } else {
        await loadLiveGroups(sourceId: selectedLiveSourceId, forceRefresh: true)
      }
      showToast("已删除自建直播源")
    } catch {
      showToast("删除直播源失败：\(error.localizedDescription)", isError: true)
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
    let res: MarcoBridgeAnime4kShadersRes? = try? await bridge.call(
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
    do {
      let res: MarcoBridgeVideoSkipRes = try await bridge.call("setVideoSkip", params: params)
      let resolvedIntro = max(0, res.skipIntroSec ?? introSec ?? 0)
      let resolvedOutro = max(0, res.skipOutroSec ?? outroSec ?? 0)
      if let count = res.videoSkipRecordCount {
        settings.videoSkipRecordCount = count
      }
      if let cur = detailPayload,
         cur.video.id == videoId && (cur.siteKey == siteKey || siteKey.isEmpty) {
        detailPayload = MarcoDetailPayload(
          siteKey: cur.siteKey,
          siteName: cur.siteName,
          video: cur.video,
          isFavorite: cur.isFavorite,
          history: cur.history,
          skipIntroSec: resolvedIntro,
          skipOutroSec: resolvedOutro,
          scrapeOverride: cur.scrapeOverride,
          recommendedLineIndex: cur.recommendedLineIndex
        )
      }
      NotificationCenter.default.post(
        name: Notification.Name("MarcoVideoSkipUpdated"),
        object: nil,
        userInfo: [
          "siteKey": siteKey,
          "videoId": videoId,
          "skipIntroSec": resolvedIntro,
          "skipOutroSec": resolvedOutro,
        ]
      )
      showToast("已保存本片片头/片尾跳过设置")
    } catch {
      showToast("保存跳过设置失败：\(error.localizedDescription)", isError: true)
    }
  }

  func clearAllVideoSkips() async {
    do {
      let res: MarcoBridgeVideoSkipClearRes = try await bridge.call("clearAllVideoSkips")
      settings.videoSkipRecordCount = res.videoSkipRecordCount ?? 0
      if let cur = detailPayload {
        detailPayload = MarcoDetailPayload(
          siteKey: cur.siteKey,
          siteName: cur.siteName,
          video: cur.video,
          isFavorite: cur.isFavorite,
          history: cur.history,
          skipIntroSec: 0,
          skipOutroSec: 0,
          scrapeOverride: cur.scrapeOverride,
          recommendedLineIndex: cur.recommendedLineIndex
        )
      }
      NotificationCenter.default.post(
        name: Notification.Name("MarcoVideoSkipUpdated"),
        object: nil,
        userInfo: ["clearAll": true]
      )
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
    animeIdOverride: String? = nil,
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
    if let aid = animeIdOverride?.trimmingCharacters(in: .whitespacesAndNewlines), !aid.isEmpty {
      params["animeIdOverride"] = aid
    }
    if let eid = episodeIdOverride, eid > 0 { params["episodeIdOverride"] = eid }
    if let origin = sourceOrigin, !origin.isEmpty { params["sourceOrigin"] = origin }
    return try? await bridge.call("danmuMatchAndOpen", params: params)
  }

  func searchDanmuCandidates(keyword: String) async -> [MarcoDanmuCandidate] {
    let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return [] }
    let res: MarcoBridgeDanmuCandidatesRes? = try? await bridge.call(
      "danmuSearchCandidates",
      params: ["keyword": trimmed]
    )
    return res?.candidates ?? []
  }

  func fetchDanmuByEpisodeId(episodeId: Int, sourceOrigin: String = "") async -> [MarcoDanmuComment] {
    var params: [String: Any] = ["episodeId": episodeId]
    if !sourceOrigin.isEmpty { params["sourceOrigin"] = sourceOrigin }
    let res: MarcoBridgeDanmuCommentsRes? = try? await bridge.call("danmuFetchByEpisodeId", params: params)
    return res?.comments ?? []
  }

  func saveDanmuSettings(_ updated: MarcoDanmuSettings) async {
    danmuSettings = updated
    do {
      let saved: MarcoDanmuSettings = try await bridge.call(
        "danmuSaveSettings",
        params: ["settings": updated.toDictionary()]
      )
      self.danmuSettings = saved
    } catch {
      showToast("保存弹幕设置失败：\(error.localizedDescription)", isError: true)
    }
  }

  // MARK: - Subscriptions, Import, Emby, Depots

  func isDepotActive(_ depot: MarcoDepot) -> Bool {
    if !depot.subscriptionId.isEmpty,
       let sub = subscriptions.first(where: { $0.id == depot.subscriptionId }) {
      if !sub.url.isEmpty && !depot.url.isEmpty {
        return sub.url == depot.url
      }
      if !sub.activeDepotName.isEmpty {
        return sub.activeDepotName == depot.name
      }
    }
    if !activeDepotUrl.isEmpty && !depot.url.isEmpty {
      return activeDepotUrl == depot.url
    }
    return !activeDepotName.isEmpty && activeDepotName == depot.name
  }

  func openMultiDepotManager(subscriptionId: String? = nil) {
    multiDepotTargetSubId = subscriptionId
    showMultiDepotSheet = true
  }

  func importConfig(
    url: String = "",
    rawText: String = "",
    filePath: String = "",
    group: String = "默认分组",
    isPrivate: Bool = false,
    name: String = ""
  ) async -> Bool {
    let priorDepotCount = depots.count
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
      selectedCategoryId = ""
      categoryVideos = []
      if snapshot.depots.count > priorDepotCount && !snapshot.depots.isEmpty {
        let currentLabel = snapshot.activeDepotName.isEmpty ? "默认子仓" : snapshot.activeDepotName
        showToast("已导入多仓配置（共 \(snapshot.depots.count) 个子仓库，当前：\(currentLabel)）")
      } else {
        showToast("配置源导入成功")
      }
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
    do {
      var params: [String: Any] = [:]
      if let sid = subscriptionId { params["subscriptionId"] = sid }
      let res: MarcoBridgeSubscriptionRefreshRes = try await bridge.call("refreshSubscriptions", params: params)
      if let snap = res.snapshot {
        applySnapshot(snap)
      }
      showToast(res.message.isEmpty ? "已刷新 \(res.refreshedCount) 个订阅" : res.message)
      await loadHome(forceRefresh: true)
    } catch {
      showToast("刷新订阅失败：\(error.localizedDescription)", isError: true)
    }
  }

  @discardableResult
  func switchDepot(_ depot: MarcoDepot) async -> Bool {
    guard !isSwitchingDepot else { return false }
    isSwitchingDepot = true
    defer { isSwitchingDepot = false }
    showToast("正在切换子仓库：\(depot.name)…")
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
      selectedCategoryId = ""
      categoryVideos = []
      showToast("已切换至子仓库：\(depot.name)")
      await loadHome(forceRefresh: true)
      return true
    } catch {
      showToast("切换失败（已保留原线路）：\(error.localizedDescription)", isError: true)
      return false
    }
  }

  func mergeDepots(_ selected: [MarcoDepot], isPrivate: Bool? = nil) async -> Bool {
    guard !selected.isEmpty, !isSwitchingDepot else { return false }
    isSwitchingDepot = true
    defer { isSwitchingDepot = false }
    let items: [[String: Any]] = selected.map { d -> [String: Any] in
      [
        "name": d.name,
        "url": d.url,
        "subscriptionId": d.subscriptionId,
      ]
    }
    var params: [String: Any] = ["depots": items]
    if let priv = isPrivate {
      params["isPrivate"] = priv
    }
    do {
      let res: MarcoBridgeMergeDepotsRes = try await bridge.call("mergeDepots", params: params)
      if let snap = res.snapshot {
        applySnapshot(snap)
      }
      selectedCategoryId = ""
      categoryVideos = []
      showToast(res.message.isEmpty ? "已合并导入 \(res.importedCount) 个子仓库" : res.message)
      await loadHome(forceRefresh: true)
      return true
    } catch {
      showToast("合并子仓库失败：\(error.localizedDescription)", isError: true)
      return false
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
      siteProbeStore.lastCleanupMessage = ""
      showToast("已恢复全部隐藏片源")
    }
  }

  // MARK: - Site Connectivity Probe & One-Click Cleanup

  func startSitesConnectivityProbe(siteKeys: [String]? = nil, timeoutMs: Int = 5000) async {
    if siteProbeStore.isProbing {
      await cancelSitesConnectivityProbe()
    }
    let candidateKeys: [String]? = siteKeys.map { keys in
      keys.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
    let estimatedTotal = candidateKeys?.count ?? sites.count
    guard estimatedTotal > 0 else {
      showToast("当前暂无可核验的片源")
      return
    }
    let probeId = UUID().uuidString
    siteProbeStore.resetForNewProbe(probeId: probeId, estimatedTotal: estimatedTotal)

    var params: [String: Any] = [
      "probeId": probeId,
      "timeoutMs": max(1500, min(15000, timeoutMs)),
    ]
    if let keys = candidateKeys, !keys.isEmpty {
      params["siteKeys"] = keys
    }

    do {
      let resp = try await bridge.callDictionary("probeSitesConnectivity", params: params)
      if siteProbeStore.activeProbeId == probeId,
         let total = (resp["total"] as? NSNumber)?.intValue,
         total > 0 {
        siteProbeStore.total = total
      }
    } catch {
      if siteProbeStore.activeProbeId == probeId {
        siteProbeStore.isProbing = false
      }
      showToast("启动片源联通核验失败：\(error.localizedDescription)", isError: true)
    }
  }

  func cancelSitesConnectivityProbe() async {
    guard let pid = siteProbeStore.markCancelled(), !pid.isEmpty else { return }
    try? await bridge.callVoid("cancelSitesProbe", params: ["probeId": pid])
  }

  @discardableResult
  func removeUnreachableSites(siteKeys: [String]) async -> Int {
    let uniqueKeys: [String] = {
      var seen = Set<String>()
      var out: [String] = []
      for raw in siteKeys {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && seen.insert(trimmed).inserted {
          out.append(trimmed)
        }
      }
      return out
    }()
    guard !uniqueKeys.isEmpty, !siteProbeStore.isCleaning else { return 0 }
    if siteProbeStore.isProbing {
      await cancelSitesConnectivityProbe()
    }
    siteProbeStore.isCleaning = true
    defer { siteProbeStore.isCleaning = false }

    let previousSelectedKey = selectedSiteKey
    do {
      let res: MarcoBridgeRemoveSitesBatchRes = try await bridge.call(
        "removeSitesBatch",
        params: ["siteKeys": uniqueKeys]
      )
      sites = res.sites
      removedSiteKeys = res.removedSiteKeys
      selectedSiteKey = res.selectedSiteKey
      let cleanedCount = res.removedCount > 0 ? res.removedCount : uniqueKeys.count
      let msg = "已一键清理 \(cleanedCount) 个无法联通片源"
      siteProbeStore.removeCleanedSiteKeys(Set(uniqueKeys), message: msg)
      showToast(msg)
      if selectedSiteKey != previousSelectedKey {
        Task { await loadHome(forceRefresh: false) }
      }
      return cleanedCount
    } catch {
      showToast("清理失联片源失败：\(error.localizedDescription)", isError: true)
      return 0
    }
  }

  // MARK: - Downloads

  func enqueueDownloads(siteKey: String, video: MarcoVideo, lineName: String, episodes: [(index: Int, episode: MarcoEpisode)]) async {
    let items: [[String: Any]] = episodes.map { pair -> [String: Any] in
      var epDict: [String: Any] = [
        "name": pair.episode.name,
        "url": pair.episode.url,
        "headers": pair.episode.headers,
        "externalAudioUrl": pair.episode.externalAudioUrl,
        "sourceItemId": pair.episode.sourceItemId,
        "originalFileName": pair.episode.originalFileName,
        "directoryPath": pair.episode.directoryPath,
        "cloudProvider": pair.episode.cloudProvider,
      ]
      if let s = pair.episode.sourceSeasonNumber {
        epDict["sourceSeasonNumber"] = s
      }
      if let e = pair.episode.sourceEpisodeNumber {
        epDict["sourceEpisodeNumber"] = e
      }
      let itemDict: [String: Any] = [
        "index": pair.index,
        "episode": epDict,
      ]
      return itemDict
    }
    do {
      let res: MarcoBridgeDownloadEnqueueRes = try await bridge.call(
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
      if (res.addedCount ?? res.downloads.count) == 0 {
        showToast("所选剧集已在下载列表中")
      } else {
        showToast("已添加 \(res.addedCount ?? episodes.count) 集至离线下载")
      }
    } catch {
      showToast("添加下载失败：\(error.localizedDescription)", isError: true)
    }
  }

  func pauseDownload(id: String) async {
    if let res: MarcoBridgeDownloadsRes = try? await bridge.call("downloadPause", params: ["id": id]) {
      downloads = res.downloads
    }
  }

  func resumeDownload(id: String) async {
    if let res: MarcoBridgeDownloadsRes = try? await bridge.call("downloadResume", params: ["id": id]) {
      downloads = res.downloads
    }
  }

  func removeDownload(id: String) async {
    if let res: MarcoBridgeDownloadsRes = try? await bridge.call("downloadRemove", params: ["id": id]) {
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
    do {
      let res: MarcoBridgeNetdiskStatusRes = try await bridge.call(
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
    if let res: MarcoBridgeNetdiskStatusRes = try? await bridge.call("netdiskClearCredential", params: ["drive": drive]) {
      netdiskStatus = res.netdiskStatus
      driveOrder = res.driveOrder
      lastNetdiskSyncAudit = nil
      showToast("已退出网盘账号")
    }
  }

  func openNetdiskCenter(drive: String = "") {
    netdiskInitialDrive = drive
    showNetdiskSheet = true
  }

  func syncNetdiskToAllSources() async -> MarcoNetdiskSyncResult? {
    guard !isSyncingNetdisk else { return nil }
    isSyncingNetdisk = true
    defer { isSyncingNetdisk = false }
    do {
      let res: MarcoNetdiskSyncResult = try await bridge.call("netdiskSyncToAllSources")
      if !res.netdiskStatus.isEmpty {
        netdiskStatus = res.netdiskStatus
      }
      if !res.driveOrder.isEmpty {
        driveOrder = res.driveOrder
      }
      lastNetdiskSyncMessage = res.message
      if let audit = res.audit {
        lastNetdiskSyncAudit = audit
      } else if res.syncedDriveCount > 0 {
        if let fetchedAudit: MarcoNetdiskSyncAudit = try? await bridge.call("netdiskAuditSync") {
          lastNetdiskSyncAudit = fetchedAudit
        }
      }
      showToast(res.message, isError: res.syncedDriveCount == 0)
      return res
    } catch {
      let msg = "同步网盘 Cookie 失败：\(error.localizedDescription)"
      lastNetdiskSyncMessage = msg
      showToast(msg, isError: true)
      return nil
    }
  }

  func auditNetdiskSync() async -> MarcoNetdiskSyncAudit? {
    guard !isAuditingNetdisk else { return lastNetdiskSyncAudit }
    isAuditingNetdisk = true
    defer { isAuditingNetdisk = false }
    do {
      let audit: MarcoNetdiskSyncAudit = try await bridge.call("netdiskAuditSync")
      lastNetdiskSyncAudit = audit
      if !audit.summaryMessage.isEmpty {
        lastNetdiskSyncMessage = audit.summaryMessage
        showToast(audit.summaryMessage, isError: !audit.allSynced && audit.configuredDriveCount > 0)
      }
      return audit
    } catch {
      showToast("核验网盘同步状态失败：\(error.localizedDescription)", isError: true)
      return nil
    }
  }

  // MARK: - TMDB Poster & Backdrop Scraping

  func loadTmdbConfig() async {
    if let cfg: MarcoTmdbConfig = try? await bridge.call("tmdbGetConfig") {
      tmdbConfig = cfg
    }
  }

  func saveTmdbConfig(
    enabled: Bool,
    apiKey: String,
    clearApiKey: Bool = false,
    apiBaseUrl: String,
    imageBaseUrl: String,
    language: String
  ) async -> Bool {
    guard !isSavingTmdbConfig else { return false }
    isSavingTmdbConfig = true
    defer { isSavingTmdbConfig = false }
    do {
      let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
      var params: [String: Any] = [
        "enabled": enabled,
        "clearApiKey": clearApiKey,
        "apiBaseUrl": apiBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines),
        "imageBaseUrl": imageBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines),
        "language": language.trimmingCharacters(in: .whitespacesAndNewlines),
      ]
      if !clearApiKey && !trimmedKey.isEmpty {
        params["apiKey"] = trimmedKey
      }
      let updated: MarcoTmdbConfig = try await bridge.call("tmdbSaveConfig", params: params)
      tmdbConfig = updated
      if clearApiKey {
        lastTmdbTestResult = nil
        showToast("已清除 TMDB 凭据")
      } else {
        showToast("TMDB 海报配置已保存")
      }
      return true
    } catch {
      showToast("保存 TMDB 配置失败：\(error.localizedDescription)", isError: true)
      return false
    }
  }

  func testTmdbConnection(
    apiKey: String,
    apiBaseUrl: String,
    imageBaseUrl: String,
    language: String
  ) async -> MarcoTmdbTestResult? {
    guard !isTestingTmdb else { return lastTmdbTestResult }
    isTestingTmdb = true
    defer { isTestingTmdb = false }
    do {
      let params: [String: Any] = [
        "apiKey": apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
        "apiBaseUrl": apiBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines),
        "imageBaseUrl": imageBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines),
        "language": language.trimmingCharacters(in: .whitespacesAndNewlines),
      ]
      let result: MarcoTmdbTestResult = try await bridge.call("tmdbTestConnection", params: params)
      lastTmdbTestResult = result
      if !result.message.isEmpty {
        showToast(result.message, isError: !result.ok)
      } else {
        showToast(result.ok ? "TMDB 连接测试通过（\(result.latencyMs) ms）" : "TMDB 连接测试失败", isError: !result.ok)
      }
      return result
    } catch {
      let failed = MarcoTmdbTestResult(
        ok: false,
        latencyMs: 0,
        statusCode: 0,
        message: error.localizedDescription,
        imageBaseUrl: ""
      )
      lastTmdbTestResult = failed
      showToast("TMDB 连接测试失败：\(error.localizedDescription)", isError: true)
      return failed
    }
  }

  func resolveTmdbPoster(
    title: String,
    year: String = "",
    preferTv: Bool = false
  ) async -> MarcoTmdbPosterResolution? {
    let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedTitle.isEmpty else { return nil }
    return try? await bridge.call(
      "tmdbResolvePoster",
      params: [
        "title": trimmedTitle,
        "year": year.trimmingCharacters(in: .whitespacesAndNewlines),
        "preferTv": preferTv,
      ]
    )
  }

  func clearTmdbCache() async {
    do {
      let res: MarcoBridgeTmdbClearCacheRes = try await bridge.call("tmdbClearCache")
      tmdbConfig.cacheCount = res.cacheCount ?? 0
      showToast("已清空 TMDB 海报缓存")
    } catch {
      showToast("清空 TMDB 缓存失败：\(error.localizedDescription)", isError: true)
    }
  }

  func setDriveOrder(_ order: [String]) async {
    driveOrder = order
    do {
      let res: MarcoBridgeNetdiskStatusRes = try await bridge.call(
        "netdiskSetOrder",
        params: ["order": order]
      )
      netdiskStatus = res.netdiskStatus
      driveOrder = res.driveOrder
    } catch {
      showToast("更新网盘优先级失败：\(error.localizedDescription)", isError: true)
    }
  }

  func loadQuarkOwnedFolder(folderId: String = "0", folderName: String? = nil) async {
    isLoadingQuarkFiles = true
    quarkError = nil
    if folderId == "0" {
      quarkFolderStack = [("0", "夸克网盘")]
    } else if let name = folderName, !quarkFolderStack.contains(where: { $0.id == folderId }) {
      quarkFolderStack.append((folderId, name))
    }
    do {
      let res: MarcoBridgeQuarkListRes = try await bridge.call(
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
    do {
      let res: MarcoBridgeSettingsUpdateRes = try await bridge.call("settingsUpdate", params: ["patch": patch])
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
      MarcoClearLogoCache.shared.clear()
      URLCache.shared.removeAllCachedResponses()
    }
    if let res: MarcoBridgeCacheClearRes = try? await bridge.call("cacheClear", params: ["scope": scope]) {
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
    do {
      let res: MarcoBridgeSyncRunRes = try await bridge.call("syncRunWebdav")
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
    do {
      let res: MarcoBridgeSyncRunRes = try await bridge.call("lanSyncWithPeer", params: ["urlOrQr": urlOrQr])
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

  func importSpiderPack(url: String = "", rawJson: String = "") async {
    do {
      spiderStatus = try await bridge.call(
        "spiderImportPack",
        params: [
          "url": url,
          "rawJson": rawJson,
          "json": rawJson,
        ]
      )
      showToast("已导入蜘蛛扩展适配包")
    } catch {
      showToast("导入蜘蛛扩展适配包失败：\(error.localizedDescription)", isError: true)
    }
  }

  func toggleSpiderPack(packId: String, enabled: Bool) async {
    do {
      spiderStatus = try await bridge.call(
        "spiderTogglePack",
        params: [
          "packId": packId,
          "id": packId,
          "enabled": enabled,
        ]
      )
    } catch {
      showToast("切换蜘蛛扩展适配包失败：\(error.localizedDescription)", isError: true)
    }
  }

  func removeSpiderPack(packId: String) async {
    do {
      spiderStatus = try await bridge.call(
        "spiderRemovePack",
        params: [
          "packId": packId,
          "id": packId,
        ]
      )
      showToast("已移除蜘蛛扩展适配包")
    } catch {
      showToast("移除蜘蛛扩展适配包失败：\(error.localizedDescription)", isError: true)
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

  func checkSpiderGatewayHealth() async {
    do {
      let dict = try await bridge.callDictionary("spiderCheckGatewayHealth")
      let isHealthy = (dict["ok"] as? Bool) ?? true
      let msg = (dict["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      if !msg.isEmpty {
        showToast(msg, isError: !isHealthy)
      } else if isHealthy {
        let latency = (dict["latencyMs"] as? NSNumber)?.intValue ?? 0
        showToast(latency > 0 ? "Spider 网关连接正常（\(latency) ms）" : "Spider 网关连接正常")
      } else {
        showToast("Spider 网关连接异常", isError: true)
      }
    } catch {
      showToast("检测 Spider 网关失败：\(error.localizedDescription)", isError: true)
    }
  }

  func discoverLanSpiderGateways() async -> [String] {
    do {
      let dict = try await bridge.callDictionary("spiderDiscoverLanGateways")
      var discovered: [String] = []
      if let items = dict["gateways"] as? [[String: Any]] {
        for item in items {
          let rawUrl = ((item["baseUrl"] as? String) ?? (item["url"] as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
          if !rawUrl.isEmpty && !discovered.contains(rawUrl) {
            discovered.append(rawUrl)
          }
        }
      } else if let urls = dict["gateways"] as? [String] {
        for rawUrl in urls {
          let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
          if !trimmed.isEmpty && !discovered.contains(trimmed) {
            discovered.append(trimmed)
          }
        }
      }
      if let extraUrls = dict["urls"] as? [String] {
        for rawUrl in extraUrls {
          let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
          if !trimmed.isEmpty && !discovered.contains(trimmed) {
            discovered.append(trimmed)
          }
        }
      }
      return discovered
    } catch {
      showToast("扫描局域网 Spider 网关失败：\(error.localizedDescription)", isError: true)
      return []
    }
  }

  func checkForUpdates(presentSheet: Bool = true) async {
    isCheckingUpdate = true
    updateCheckError = nil
    if presentSheet { showUpdateSheet = true }
    do {
      updateInfo = try await bridge.call("updateCheck")
    } catch {
      updateCheckError = error.localizedDescription
      showToast("检查更新失败：\(error.localizedDescription)", isError: true)
    }
    isCheckingUpdate = false
  }

  func downloadUpdatePackage() async {
    updateDownloadProgress = 0
    updateDownloadedFilePath = nil
    updateDownloadStatus = "正在准备下载…"
    do {
      let dict = try await bridge.callDictionary("updateDownload")
      let path = (dict["filePath"] as? String) ?? ""
      updateDownloadProgress = 1.0
      updateDownloadedFilePath = path.isEmpty ? nil : path
      updateDownloadStatus = path.isEmpty ? "下载并校验完成" : "已保存到：\(path)"
      showToast("更新包下载并 SHA-256 校验通过")
    } catch {
      updateDownloadProgress = nil
      updateDownloadStatus = ""
      showToast("下载更新失败：\(error.localizedDescription)", isError: true)
    }
  }

  func revealDownloadedUpdateInFinder() {
    guard let path = updateDownloadedFilePath, !path.isEmpty else { return }
    let fileURL = URL(fileURLWithPath: path)
    NSWorkspace.shared.activateFileViewerSelecting([fileURL])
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
    let res: MarcoBridgeScrapeCandidatesRes? = try? await bridge.call(
      "searchScrapeCandidates",
      params: ["keyword": keyword]
    )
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

  func clearScrapeOverride(siteKey: String, videoId: String) async {
    do {
      try await bridge.callVoid(
        "clearScrapeOverride",
        params: ["siteKey": siteKey, "videoId": videoId]
      )
      showToast("已恢复默认刮削配置")
      if let target = presentedDetailTarget,
         target.videoId == videoId && (target.siteKey == siteKey || siteKey.isEmpty) {
        await loadDetail(for: target)
      }
    } catch {
      showToast("清除刮削配置失败：\(error.localizedDescription)", isError: true)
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

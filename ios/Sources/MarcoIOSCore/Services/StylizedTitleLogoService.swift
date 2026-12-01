// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(ImageIO)
import ImageIO
#endif
#if canImport(CryptoKit)
import CryptoKit
#elseif canImport(CommonCrypto)
import CommonCrypto
#endif

/// Diagnostic outcome of validating a transparent PNG stylized title logo candidate.
public struct TransparentLogoValidationResult: Equatable, Sendable {
    public let isValid: Bool
    public let reason: String
    public let transparentRatio: Double
    public let trimmedWidth: Int
    public let trimmedHeight: Int
    public let trimmedAspectRatio: Double
    public let trimmedCropRect: CGRect

    public init(
        isValid: Bool,
        reason: String,
        transparentRatio: Double = 0,
        trimmedWidth: Int = 0,
        trimmedHeight: Int = 0,
        trimmedAspectRatio: Double = 0,
        trimmedCropRect: CGRect = .zero
    ) {
        self.isValid = isValid
        self.reason = reason
        self.transparentRatio = transparentRatio
        self.trimmedWidth = trimmedWidth
        self.trimmedHeight = trimmedHeight
        self.trimmedAspectRatio = trimmedAspectRatio
        self.trimmedCropRect = trimmedCropRect
    }
}

/// Pure CoreGraphics / ImageIO transparent logo validator and tight PNG trimmer.
/// Rejects solid rectangular banners, opaque backgrounds, portrait posters, and low-res icons.
public enum TransparentLogoValidator {
    private static let minDimension = 16
    private static let maxDimension = 4096
    private static let cornerBlockSize = 8
    private static let cornerAlphaThreshold: UInt8 = 10
    private static let transparentAlphaThreshold: UInt8 = 16
    private static let visibleAlphaThreshold: UInt8 = 20

    public static func validate(imageData: Data, strict: Bool = true) -> TransparentLogoValidationResult {
        #if canImport(CoreGraphics) && canImport(ImageIO)
        guard !imageData.isEmpty,
              let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            return TransparentLogoValidationResult(isValid: false, reason: "invalid-image-data")
        }
        return validate(cgImage: cgImage, strict: strict)
        #else
        return TransparentLogoValidationResult(isValid: false, reason: "imageio-unavailable")
        #endif
    }

    #if canImport(CoreGraphics)
    public static func validate(cgImage: CGImage, strict: Bool = true) -> TransparentLogoValidationResult {
        let width = cgImage.width
        let height = cgImage.height
        guard width >= minDimension, height >= minDimension, width <= maxDimension, height <= maxDimension else {
            return TransparentLogoValidationResult(
                isValid: false,
                reason: "dimensions-out-of-range(\(width)x\(height))"
            )
        }

        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue

        let rendered: Bool = pixels.withUnsafeMutableBytes { rawBuffer -> Bool in
            guard let baseAddress = rawBuffer.baseAddress,
                  let ctx = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: bitmapInfo
                  )
            else {
                return false
            }
            ctx.setBlendMode(.copy)
            ctx.interpolationQuality = .none
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }

        guard rendered else {
            return TransparentLogoValidationResult(isValid: false, reason: "rgba-render-failed")
        }

        var transparentCount = 0
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1

        for y in 0..<height {
            let rowStart = y * bytesPerRow
            for x in 0..<width {
                let alpha = pixels[rowStart + x * 4 + 3]
                if alpha <= transparentAlphaThreshold {
                    transparentCount += 1
                }
                if alpha > visibleAlphaThreshold {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
            }
        }

        let totalPixels = width * height
        let transparentRatio = Double(transparentCount) / Double(totalPixels)

        guard maxX >= minX, maxY >= minY else {
            return TransparentLogoValidationResult(
                isValid: false,
                reason: "empty-visible-bounds",
                transparentRatio: transparentRatio
            )
        }

        let trimmedWidth = maxX - minX + 1
        let trimmedHeight = maxY - minY + 1
        let trimmedAspectRatio = Double(trimmedWidth) / Double(max(1, trimmedHeight))
        let trimmedCropRect = CGRect(x: minX, y: minY, width: trimmedWidth, height: trimmedHeight)

        if strict {
            let cornerBlocks: [(Range<Int>, Range<Int>)] = [
                (0..<cornerBlockSize, 0..<cornerBlockSize),
                ((width - cornerBlockSize)..<width, 0..<cornerBlockSize),
                (0..<cornerBlockSize, (height - cornerBlockSize)..<height),
                ((width - cornerBlockSize)..<width, (height - cornerBlockSize)..<height),
            ]
            for (xRange, yRange) in cornerBlocks {
                for cy in yRange {
                    let rowStart = cy * bytesPerRow
                    for cx in xRange {
                        if pixels[rowStart + cx * 4 + 3] > cornerAlphaThreshold {
                            return TransparentLogoValidationResult(
                                isValid: false,
                                reason: "opaque-corner-pixel",
                                transparentRatio: transparentRatio,
                                trimmedWidth: trimmedWidth,
                                trimmedHeight: trimmedHeight,
                                trimmedAspectRatio: trimmedAspectRatio,
                                trimmedCropRect: trimmedCropRect
                            )
                        }
                    }
                }
            }
        } else {
            let outerCorners: [UInt8] = [
                pixels[3],
                pixels[(width - 1) * 4 + 3],
                pixels[(height - 1) * bytesPerRow + 3],
                pixels[(height - 1) * bytesPerRow + (width - 1) * 4 + 3],
            ]
            if outerCorners.allSatisfy({ $0 > cornerAlphaThreshold }) {
                return TransparentLogoValidationResult(
                    isValid: false,
                    reason: "all-corners-opaque",
                    transparentRatio: transparentRatio,
                    trimmedWidth: trimmedWidth,
                    trimmedHeight: trimmedHeight,
                    trimmedAspectRatio: trimmedAspectRatio,
                    trimmedCropRect: trimmedCropRect
                )
            }
        }

        let ratioRange: ClosedRange<Double> = strict ? 0.35...0.94 : 0.15...0.97
        guard ratioRange.contains(transparentRatio) else {
            return TransparentLogoValidationResult(
                isValid: false,
                reason: "transparent-ratio-out-of-range",
                transparentRatio: transparentRatio,
                trimmedWidth: trimmedWidth,
                trimmedHeight: trimmedHeight,
                trimmedAspectRatio: trimmedAspectRatio,
                trimmedCropRect: trimmedCropRect
            )
        }

        let minTrimmedWidth = strict ? 220 : 100
        guard trimmedWidth >= minTrimmedWidth else {
            return TransparentLogoValidationResult(
                isValid: false,
                reason: "trimmed-width-too-small",
                transparentRatio: transparentRatio,
                trimmedWidth: trimmedWidth,
                trimmedHeight: trimmedHeight,
                trimmedAspectRatio: trimmedAspectRatio,
                trimmedCropRect: trimmedCropRect
            )
        }

        let aspectRange: ClosedRange<Double> = strict ? 1.5...6.8 : 1.1...9.0
        guard aspectRange.contains(trimmedAspectRatio) else {
            return TransparentLogoValidationResult(
                isValid: false,
                reason: "trimmed-aspect-out-of-range",
                transparentRatio: transparentRatio,
                trimmedWidth: trimmedWidth,
                trimmedHeight: trimmedHeight,
                trimmedAspectRatio: trimmedAspectRatio,
                trimmedCropRect: trimmedCropRect
            )
        }

        return TransparentLogoValidationResult(
            isValid: true,
            reason: "ok",
            transparentRatio: transparentRatio,
            trimmedWidth: trimmedWidth,
            trimmedHeight: trimmedHeight,
            trimmedAspectRatio: trimmedAspectRatio,
            trimmedCropRect: trimmedCropRect
        )
    }

    public static func trim(cgImage: CGImage, cropRect: CGRect) -> CGImage? {
        let imageBounds = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
        let clamped = cropRect.integral.intersection(imageBounds)
        guard !clamped.isNull, !clamped.isEmpty, clamped.width >= 1, clamped.height >= 1 else {
            return nil
        }
        return cgImage.cropping(to: clamped)
    }
    #endif

    public static func trimAndEncodePng(imageData: Data, validation: TransparentLogoValidationResult) -> Data? {
        trimAndEncodePngWithSize(imageData: imageData, validation: validation)?.data
    }

    internal static func trimAndEncodePngWithSize(
        imageData: Data,
        validation: TransparentLogoValidationResult
    ) -> (data: Data, width: Int, height: Int)? {
        #if canImport(CoreGraphics) && canImport(ImageIO)
        guard validation.isValid,
              !validation.trimmedCropRect.isEmpty,
              let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            return nil
        }
        return encodeTrimmedPng(cgImage: cgImage, validation: validation)
        #else
        return nil
        #endif
    }

    /// Single-decode fast path: decodes `imageData` once, validates transparency/bounds,
    /// tightly crops with 2px padding, and encodes the resulting PNG.
    internal static func validateTrimAndEncodePngWithSize(
        imageData: Data,
        strict: Bool
    ) -> (data: Data, width: Int, height: Int)? {
        #if canImport(CoreGraphics) && canImport(ImageIO)
        guard !imageData.isEmpty,
              let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            return nil
        }
        let validation = validate(cgImage: cgImage, strict: strict)
        guard validation.isValid, !validation.trimmedCropRect.isEmpty else {
            return nil
        }
        return encodeTrimmedPng(cgImage: cgImage, validation: validation)
        #else
        return nil
        #endif
    }

    #if canImport(CoreGraphics) && canImport(ImageIO)
    private static func encodeTrimmedPng(
        cgImage: CGImage,
        validation: TransparentLogoValidationResult
    ) -> (data: Data, width: Int, height: Int)? {
        let imageBounds = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
        let padded = validation.trimmedCropRect.insetBy(dx: -2, dy: -2).intersection(imageBounds).integral
        let targetRect = padded.isEmpty ? validation.trimmedCropRect.intersection(imageBounds).integral : padded
        guard let cropped = trim(cgImage: cgImage, cropRect: targetRect) else {
            return nil
        }
        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData as CFMutableData,
            "public.png" as CFString,
            1,
            nil
        ) else {
            return nil
        }
        CGImageDestinationAddImage(destination, cropped, nil)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return (mutableData as Data, cropped.width, cropped.height)
    }
    #endif
}

/// Resolved transparent PNG title logo ready for Hero depth compositing.
public struct StylizedLogoResolved: Equatable, Sendable {
    public let imageData: Data
    public let sourceUrl: String
    public let tier: Int
    public let pixelWidth: Int
    public let pixelHeight: Int

    public init(
        imageData: Data,
        sourceUrl: String,
        tier: Int,
        pixelWidth: Int,
        pixelHeight: Int
    ) {
        self.imageData = imageData
        self.sourceUrl = sourceUrl
        self.tier = tier
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
    }
}

/// Resolves validated transparent PNG title logos across a 3-tier waterfall:
/// - Tier 1: Direct URL from `SeriesScrapeOverride.logoUrl` or `CmsVideo.logoUrl` (Emby/Jellyfin/Plex/CMS)
/// - Tier 2: Optional personal TMDB API Key (`/3/search/multi` + `/images`)
/// - Tier 3: Zero-key Bing transparent wide logo search with strict pixel-level alpha validation
/// Privacy space (`isPrivate == true`) strictly stops after Tier 1 and never reads or writes disk cache.
public final class StylizedTitleLogoService: @unchecked Sendable {
    public static let shared = StylizedTitleLogoService()

    private static let maxDownloadBytes = 3 * 1024 * 1024
    private static let maxMemoryEntries = 48
    private static let maxBingCandidatesToProbe = 4
    private static let tmdbGraceWindowNs: UInt64 = 300_000_000
    private static let candidateDownloadTimeoutSeconds: TimeInterval = 4.5
    private static let missCacheTtlSeconds: TimeInterval = 15 * 60

    private static let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"

    private static let bingCardRegex = try! NSRegularExpression(
        pattern: #"m=(?:"(\{[^"]*?\})"|'(\{[^']*?\})')"#,
        options: []
    )
    private static let bingMurlRegex = try! NSRegularExpression(
        pattern: #""murl"\s*:\s*"(https?:[^"]+)""#,
        options: [.caseInsensitive]
    )
    private static let yearRegex = try! NSRegularExpression(
        pattern: #"((?:19|20)\d{2})"#,
        options: []
    )

    private struct DiskLogoMeta: Codable {
        let sourceUrl: String
        let tier: Int
        let pixelWidth: Int
        let pixelHeight: Int
    }

    private enum LogoRaceEvent: Sendable {
        case tmdb(StylizedLogoResolved?)
        case bing(StylizedLogoResolved?)
        case graceTimeout
    }

    private let lock = NSLock()
    private var publicMemoryCache: [String: StylizedLogoResolved] = [:]
    private var publicCacheOrder: [String] = []
    private var privateMemoryCache: [String: StylizedLogoResolved] = [:]
    private var privateCacheOrder: [String] = []
    private var missCache: [String: Date] = [:]
    private var inFlightResolutions: [String: (token: UUID, task: Task<StylizedLogoResolved?, Never>)] = [:]
    private let diskCacheDirectory: URL?

    private static let sharedApiSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 6
        cfg.timeoutIntervalForResource = 12
        cfg.httpShouldSetCookies = false
        cfg.httpCookieAcceptPolicy = .never
        return URLSession(configuration: cfg)
    }()

    private static let sharedBingSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 6
        cfg.timeoutIntervalForResource = 12
        cfg.httpShouldSetCookies = true
        cfg.httpCookieAcceptPolicy = .always
        if cfg.httpCookieStorage == nil {
            cfg.httpCookieStorage = HTTPCookieStorage()
        }
        return URLSession(configuration: cfg)
    }()

    public init(cacheDirectory: URL? = nil) {
        if let custom = cacheDirectory {
            self.diskCacheDirectory = custom
        } else {
            self.diskCacheDirectory = FileManager.default
                .urls(for: .cachesDirectory, in: .userDomainMask)
                .first?
                .appendingPathComponent("MarcoTitleLogos", isDirectory: true)
        }
    }

    // MARK: - Cache Management

    public func purgePrivateMemoryCache() {
        lock.lock()
        privateMemoryCache.removeAll()
        privateCacheOrder.removeAll()
        missCache = missCache.filter { !$0.key.hasPrefix("priv|") }
        let privTasks = inFlightResolutions.filter { $0.key.hasPrefix("priv|") }
        for key in privTasks.keys {
            inFlightResolutions.removeValue(forKey: key)
        }
        lock.unlock()
        for entry in privTasks.values {
            entry.task.cancel()
        }
    }

    public func clearAllCaches() {
        lock.lock()
        publicMemoryCache.removeAll()
        publicCacheOrder.removeAll()
        privateMemoryCache.removeAll()
        privateCacheOrder.removeAll()
        missCache.removeAll()
        let activeTasks = Array(inFlightResolutions.values)
        inFlightResolutions.removeAll()
        lock.unlock()

        for entry in activeTasks {
            entry.task.cancel()
        }

        if let dir = diskCacheDirectory {
            try? FileManager.default.removeItem(at: dir)
        }
    }

    /// Synchronous memory-only cache lookup safe on the Main Thread during Hero scrolling.
    /// Disk cache reads happen asynchronously inside `resolveLogo`.
    public func cachedLogo(
        for video: CmsVideo,
        override: SeriesScrapeOverride? = nil,
        isPrivate: Bool = false
    ) -> StylizedLogoResolved? {
        let key = Self.cacheKey(for: video, override: override)
        guard !key.isEmpty else { return nil }

        lock.lock()
        let memHit = isPrivate ? privateMemoryCache[key] : publicMemoryCache[key]
        lock.unlock()
        return memHit
    }

    // MARK: - Domestic-First Concurrent Logo Resolution

    public func resolveLogo(
        for video: CmsVideo,
        override: SeriesScrapeOverride? = nil,
        headers: [String: String] = [:],
        tmdbApiKey: String = "",
        isPrivate: Bool = false,
        session: URLSession? = nil
    ) async -> StylizedLogoResolved? {
        if let hit = cachedLogo(for: video, override: override, isPrivate: isPrivate) {
            return hit
        }

        let key = Self.cacheKey(for: video, override: override)
        let trimmedTmdbKey = tmdbApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let missKey = "\(isPrivate ? "priv" : "pub")|\(trimmedTmdbKey.isEmpty ? "0" : "1")|\(key)"

        if isRecentlyMissed(missKey) {
            return nil
        }

        // Coalesce concurrent `resolveLogo` calls for the same title key so rapid scrolling or
        // duplicate Hero binds share a single disk check and network race.
        guard !key.isEmpty else {
            return await performResolveLogo(
                for: video,
                override: override,
                headers: headers,
                trimmedTmdbKey: trimmedTmdbKey,
                key: key,
                missKey: missKey,
                isPrivate: isPrivate,
                session: session
            )
        }

        let sessionTag = session.map { String(UInt(bitPattern: ObjectIdentifier($0))) } ?? "default"
        let inFlightKey = "\(missKey)|\(sessionTag)"

        let sharedTask: Task<StylizedLogoResolved?, Never>
        lock.lock()
        if let existing = inFlightResolutions[inFlightKey] {
            sharedTask = existing.task
            lock.unlock()
        } else {
            let token = UUID()
            let newTask = Task<StylizedLogoResolved?, Never> { [weak self] in
                guard let self = self else { return nil }
                let resolved = await self.performResolveLogo(
                    for: video,
                    override: override,
                    headers: headers,
                    trimmedTmdbKey: trimmedTmdbKey,
                    key: key,
                    missKey: missKey,
                    isPrivate: isPrivate,
                    session: session
                )
                self.removeInFlightResolution(forKey: inFlightKey, token: token)
                return resolved
            }
            inFlightResolutions[inFlightKey] = (token: token, task: newTask)
            sharedTask = newTask
            lock.unlock()
        }

        let result = await sharedTask.value
        return Task.isCancelled ? nil : result
    }

    private func removeInFlightResolution(forKey key: String, token: UUID) {
        lock.lock()
        if let existing = inFlightResolutions[key], existing.token == token {
            inFlightResolutions.removeValue(forKey: key)
        }
        lock.unlock()
    }

    private func performResolveLogo(
        for video: CmsVideo,
        override: SeriesScrapeOverride?,
        headers: [String: String],
        trimmedTmdbKey: String,
        key: String,
        missKey: String,
        isPrivate: Bool,
        session: URLSession?
    ) async -> StylizedLogoResolved? {
        if let memHit = cachedLogo(for: video, override: override, isPrivate: isPrivate) {
            return memHit
        }

        // Off-main-thread disk cache lookup for public items.
        if !isPrivate, !key.isEmpty {
            let diskHit: StylizedLogoResolved? = await Task.detached(priority: .utility) { [weak self] in
                self?.readDiskCache(forKey: key)
            }.value
            if let diskHit = diskHit {
                storeInMemory(diskHit, forKey: key, isPrivate: false)
                return diskHit
            }
        }

        if isRecentlyMissed(missKey) {
            return nil
        }

        let apiSession = session ?? Self.sharedApiSession

        // Tier 1: Direct URL from SeriesScrapeOverride.logoUrl or CmsVideo.logoUrl
        let directUrls = Self.directLogoCandidates(video: video, override: override)
        for rawUrl in directUrls {
            if let resolved = await fetchAndValidateCandidate(
                rawUrl: rawUrl,
                headers: headers,
                tier: 1,
                strict: false,
                session: apiSession
            ) {
                await storeCacheAsync(resolved, forKey: key, isPrivate: isPrivate)
                clearMiss(missKey)
                return resolved
            }
        }

        // Strict privacy isolation: never query external metadata/search services for private space items,
        // and never hit live external image search for offline synthetic simulator demo fixtures.
        let lowerVidId = video.id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if isPrivate || lowerVidId.hasPrefix("demo_") || lowerVidId.hasPrefix("sim_") {
            recordMiss(missKey)
            return nil
        }

        let effectiveTitle: String = {
            let overrideTitle = override?.matchedTitle.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return !overrideTitle.isEmpty ? overrideTitle : video.title
        }()
        let cleanedTitle = EpisodeScraperService.cleanSeriesTitle(effectiveTitle)
        guard !cleanedTitle.isEmpty else {
            recordMiss(missKey)
            return nil
        }

        let effectiveYear: String = {
            let overrideYear = Self.extractFourDigitYear(override?.matchedYear ?? "")
            if !overrideYear.isEmpty { return overrideYear }
            return Self.extractFourDigitYear(video.year)
        }()

        // Domestic-first concurrent racing: start cn.bing.com immediately; only race TMDB concurrently
        // if an API key is configured AND the TMDB circuit breaker allows probing.
        let bingSession = session ?? Self.sharedBingSession
        let allowWarmupRetry = (session == nil)
        let shouldRaceTmdb = !trimmedTmdbKey.isEmpty && TmdbNetworkCoordinator.shared.canAttemptApi()

        let resolved: StylizedLogoResolved?
        if shouldRaceTmdb {
            resolved = await raceDomesticBingAndTmdb(
                cleanedTitle: cleanedTitle,
                year: effectiveYear,
                tmdbApiKey: trimmedTmdbKey,
                apiSession: apiSession,
                bingSession: bingSession,
                allowWarmupRetry: allowWarmupRetry
            )
        } else {
            resolved = await resolveFromBing(
                cleanedTitle: cleanedTitle,
                year: effectiveYear,
                session: bingSession,
                allowWarmupRetry: allowWarmupRetry
            )
        }

        if let resolved = resolved {
            await storeCacheAsync(resolved, forKey: key, isPrivate: false)
            clearMiss(missKey)
            return resolved
        }

        recordMiss(missKey)
        return nil
    }

    private func raceDomesticBingAndTmdb(
        cleanedTitle: String,
        year: String,
        tmdbApiKey: String,
        apiSession: URLSession,
        bingSession: URLSession,
        allowWarmupRetry: Bool
    ) async -> StylizedLogoResolved? {
        await withTaskGroup(of: LogoRaceEvent.self) { group in
            group.addTask { [self] in
                let bingHit = await self.resolveFromBing(
                    cleanedTitle: cleanedTitle,
                    year: year,
                    session: bingSession,
                    allowWarmupRetry: allowWarmupRetry
                )
                return .bing(bingHit)
            }
            group.addTask { [self] in
                let tmdbHit = await self.resolveFromTmdb(
                    cleanedTitle: cleanedTitle,
                    year: year,
                    apiKey: tmdbApiKey,
                    session: apiSession
                )
                return .tmdb(tmdbHit)
            }

            var bingResult: StylizedLogoResolved?
            var bingFinished = false
            var tmdbFinished = false

            while let event = await group.next() {
                switch event {
                case .tmdb(let tmdbResolved):
                    tmdbFinished = true
                    if let tmdbResolved = tmdbResolved {
                        group.cancelAll()
                        return tmdbResolved
                    }
                    if bingFinished {
                        group.cancelAll()
                        return bingResult
                    }

                case .bing(let resolved):
                    bingFinished = true
                    bingResult = resolved
                    if tmdbFinished {
                        group.cancelAll()
                        return bingResult
                    }
                    if let resolved = resolved {
                        if !TmdbNetworkCoordinator.shared.canAttemptApi() {
                            group.cancelAll()
                            return resolved
                        }
                        group.addTask {
                            try? await Task.sleep(nanoseconds: Self.tmdbGraceWindowNs)
                            return .graceTimeout
                        }
                    }

                case .graceTimeout:
                    group.cancelAll()
                    return bingResult
                }
            }
            return bingResult
        }
    }

    // MARK: - Pure Static Parsers (Deterministic & Testable)

    private static let bingLogoSpamTokens: [String] = [
        "教育", "培训", "有限公司", "集团", "科技", "学校", "学院", "医院", "招聘",
        "银行", "房产", "律师", "地产", "建材", "医疗", "装修", "餐饮", "物流",
        "素材", "模板", "千图", "摄图", "昵图", "包图", "我图", "觅知", "千库",
        "58pic", "ibaotu", "699pic", "nipic", "51miz", "pngtree", "vecteezy",
    ]

    private static let bingEntertainmentCues: [String] = [
        "电影", "电视", "剧集", "动漫", "番剧", "动画", "影院", "片名", "海报",
        "clearlogo", "tmdb", "fanart", "douban", "imdb", "movie", "series", "anime", "film", "drama",
    ]

    /// Extracts prioritized transparent logo candidate URLs (`murl`) from Bing `images/async` HTML.
    public static func parseBingTransparentLogoCandidates(
        html: String,
        targetTitle: String = ""
    ) -> [String] {
        guard !html.isEmpty else { return [] }
        let normTarget = CuratedDiscoveryService.normalizeMatchKey(targetTitle)
        let targetCjkChars: [Character] = normTarget.filter { ch in
            guard let scalar = ch.unicodeScalars.first else { return false }
            return (0x4E00...0x9FFF).contains(scalar.value)
        }
        var seen = Set<String>()
        var candidates: [(url: String, priority: Int, index: Int)] = []

        let fullRange = NSRange(html.startIndex..., in: html)
        for cardMatch in bingCardRegex.matches(in: html, range: fullRange) {
            let captureRange: NSRange
            if cardMatch.range(at: 1).location != NSNotFound {
                captureRange = cardMatch.range(at: 1)
            } else if cardMatch.range(at: 2).location != NSNotFound {
                captureRange = cardMatch.range(at: 2)
            } else {
                continue
            }
            guard let swiftRange = Range(captureRange, in: html) else { continue }
            let rawAttr = decodeHtmlEntities(String(html[swiftRange]))

            var murl = ""
            var cardTitle = ""
            var cardDesc = ""
            var cardPurl = ""
            if let obj = (try? JSONSerialization.jsonObject(with: Data(rawAttr.utf8))) as? [String: Any] {
                if let directMurl = obj["murl"] as? String {
                    murl = directMurl.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                cardTitle = (obj["t"] as? String) ?? ""
                cardDesc = (obj["desc"] as? String) ?? ""
                cardPurl = (obj["purl"] as? String) ?? ""
            } else if let mMatch = bingMurlRegex.firstMatch(in: rawAttr, range: NSRange(rawAttr.startIndex..., in: rawAttr)),
                      let mRange = Range(mMatch.range(at: 1), in: rawAttr)
            {
                murl = String(rawAttr[mRange])
                    .replacingOccurrences(of: "\\/", with: "/")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }

            let lower = murl.lowercased()
            guard (lower.hasPrefix("http://") || lower.hasPrefix("https://")),
                  seen.insert(murl).inserted
            else {
                continue
            }

            let metaLower = "\(cardTitle) \(cardDesc) \(cardPurl) \(murl)".lowercased()
            if bingLogoSpamTokens.contains(where: { metaLower.contains($0) }) {
                continue
            }

            var relevanceBonus = 0
            if !normTarget.isEmpty {
                let normMeta = CuratedDiscoveryService.normalizeMatchKey("\(cardTitle) \(cardDesc) \(cardPurl) \(murl)")
                let exactMatch = !normMeta.isEmpty && normMeta.contains(normTarget)
                let cjkOverlapOk: Bool = {
                    guard targetCjkChars.count >= 2 else { return false }
                    let hits = targetCjkChars.filter { normMeta.contains($0) }.count
                    let needed = max(2, Int(ceil(Double(targetCjkChars.count) * 0.72)))
                    return hits >= needed
                }()
                let hasEntertainmentCue = bingEntertainmentCues.contains(where: { metaLower.contains($0) })
                guard exactMatch || (cjkOverlapOk && hasEntertainmentCue) else {
                    continue
                }
                if exactMatch && hasEntertainmentCue {
                    relevanceBonus = 4
                } else if exactMatch {
                    relevanceBonus = 2
                } else {
                    relevanceBonus = 1
                }
            }

            let pathLower = (URLComponents(string: murl)?.path ?? lower).lowercased()
            let isPng = pathLower.hasSuffix(".png")
            let hasLogoHint = lower.contains("clearlogo") || lower.contains("logo")
            let hasPngHint = lower.contains("png")

            let priority: Int
            if isPng && hasLogoHint {
                priority = 3 + relevanceBonus
            } else if isPng {
                priority = 2 + relevanceBonus
            } else if hasLogoHint || hasPngHint {
                priority = 1 + relevanceBonus
            } else {
                priority = relevanceBonus
            }
            candidates.append((murl, priority, candidates.count))
        }

        return candidates
            .sorted { lhs, rhs in
                if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
                return lhs.index < rhs.index
            }
            .map(\.url)
    }

    /// Parses TMDB `/images` response JSON and returns `.png` logo `file_path`s ranked by
    /// language (`zh`/`cn`/`tw` -> `en` -> `ja` -> `null`), then `vote_average` and `width`.
    public static func parseTmdbLogoPaths(data: Data) -> [String] {
        guard let decoded = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let logos = decoded["logos"] as? [[String: Any]]
        else {
            return []
        }

        var scored: [(path: String, langRank: Int, vote: Double, width: Int)] = []
        var seen = Set<String>()

        for entry in logos {
            guard let rawPath = entry["file_path"] as? String else { continue }
            let path = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !path.isEmpty,
                  path.lowercased().hasSuffix(".png"),
                  seen.insert(path).inserted
            else {
                continue
            }

            let lang = ((entry["iso_639_1"] as? String) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            let langRank: Int
            switch lang {
            case "zh", "cn", "tw":
                langRank = 4
            case "en":
                langRank = 3
            case "ja":
                langRank = 2
            case "":
                langRank = 1
            default:
                langRank = 0
            }

            let vote = (entry["vote_average"] as? NSNumber)?.doubleValue ?? 0
            let width = (entry["width"] as? NSNumber)?.intValue ?? 0
            scored.append((path, langRank, vote, width))
        }

        return scored
            .sorted { lhs, rhs in
                if lhs.langRank != rhs.langRank { return lhs.langRank > rhs.langRank }
                if lhs.vote != rhs.vote { return lhs.vote > rhs.vote }
                return lhs.width > rhs.width
            }
            .map(\.path)
    }

    // MARK: - Private Waterfall Fetchers

    private func resolveFromTmdb(
        cleanedTitle: String,
        year: String,
        apiKey: String,
        session: URLSession
    ) async -> StylizedLogoResolved? {
        let coordinator = TmdbNetworkCoordinator.shared
        guard coordinator.canAttemptApi() else {
            return nil
        }

        let encKey = Self.encodeQueryParam(apiKey)
        let encTitle = Self.encodeQueryParam(cleanedTitle)
        let searchUrlString = "https://api.themoviedb.org/3/search/multi?api_key=\(encKey)&query=\(encTitle)&language=zh-CN"

        guard let searchData = await coordinator.fetchApiData(urlString: searchUrlString, session: session),
              let match = Self.pickBestTmdbMultiMatch(data: searchData, title: cleanedTitle, year: year)
        else {
            return nil
        }

        let imagesUrlString = "https://api.themoviedb.org/3/\(match.mediaType)/\(match.id)/images?api_key=\(encKey)&include_image_language=zh,cn,tw,en,ja,null"
        guard let imgData = await coordinator.fetchApiData(urlString: imagesUrlString, session: session) else {
            return nil
        }

        guard coordinator.isImageLikelyReachable() else {
            return nil
        }

        let paths = Self.parseTmdbLogoPaths(data: imgData)
        for path in paths.prefix(3) {
            if Task.isCancelled { return nil }
            let normalizedPath = path.hasPrefix("/") ? path : "/\(path)"
            let rawUrl = "https://image.tmdb.org/t/p/w500\(normalizedPath)"
            let effectiveUrl = coordinator.normalizeTmdbImageUrl(rawUrl, preferredSize: .card)

            guard let (data, resp) = await coordinator.fetchImageData(
                rawUrl: rawUrl,
                preferredSize: .card,
                session: session
            ),
                  let http = resp as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  !data.isEmpty,
                  data.count <= Self.maxDownloadBytes
            else {
                if !coordinator.isImageLikelyReachable() {
                    return nil
                }
                continue
            }

            let trimmed = await Task.detached(priority: .utility) {
                TransparentLogoValidator.validateTrimAndEncodePngWithSize(imageData: data, strict: false)
            }.value
            if let trimmed = trimmed {
                return StylizedLogoResolved(
                    imageData: trimmed.data,
                    sourceUrl: effectiveUrl,
                    tier: 2,
                    pixelWidth: trimmed.width,
                    pixelHeight: trimmed.height
                )
            }
        }
        return nil
    }

    private func resolveFromBing(
        cleanedTitle: String,
        year: String,
        session: URLSession,
        allowWarmupRetry: Bool
    ) async -> StylizedLogoResolved? {
        let query: String
        if cleanedTitle.count <= 3 && !year.isEmpty {
            query = "\"\(cleanedTitle)\" \(year) 电影 电视剧 logo png -教育 -培训 -公司 -企业 -科技"
        } else {
            query = "\"\(cleanedTitle)\" 电影 电视剧 logo png -教育 -培训 -公司 -企业 -科技"
        }
        let encQuery = Self.encodeQueryParam(query)
        guard let url = URL(
            string: "https://cn.bing.com/images/async?q=\(encQuery)&first=1&count=18&qft=+filterui:photo-transparent+filterui:aspect-wide"
        ) else {
            return nil
        }

        func fetchCandidatesHtml() async -> [String] {
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
            req.httpMethod = "GET"
            req.setValue(Self.desktopUserAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("https://cn.bing.com/", forHTTPHeaderField: "Referer")
            req.setValue("text/html,application/xhtml+xml,*/*;q=0.8", forHTTPHeaderField: "Accept")
            req.setValue("zh-CN,zh;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")

            guard let (data, resp) = try? await session.marcoData(for: req),
                  let http = resp as? HTTPURLResponse,
                  (200...299).contains(http.statusCode)
            else {
                return []
            }
            let html = String(decoding: data, as: UTF8.self)
            return Self.parseBingTransparentLogoCandidates(html: html, targetTitle: cleanedTitle)
        }

        var candidateUrls = await fetchCandidatesHtml()
        if candidateUrls.isEmpty && allowWarmupRetry, let warmUrl = URL(string: "https://cn.bing.com/") {
            var warmReq = URLRequest(url: warmUrl, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3.5)
            warmReq.httpMethod = "GET"
            warmReq.setValue(Self.desktopUserAgent, forHTTPHeaderField: "User-Agent")
            warmReq.setValue("zh-CN,zh;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
            _ = try? await session.marcoData(for: warmReq)
            candidateUrls = await fetchCandidatesHtml()
        }

        let topCandidates = Array(candidateUrls.prefix(Self.maxBingCandidatesToProbe))
        guard !topCandidates.isEmpty else { return nil }

        // Race top 4 Bing candidate downloads concurrently so a slow third-party host cannot stall resolution.
        return await withTaskGroup(of: StylizedLogoResolved?.self) { group in
            for candidateUrl in topCandidates {
                group.addTask { [self] in
                    await self.fetchAndValidateCandidate(
                        rawUrl: candidateUrl,
                        headers: ["Referer": "https://cn.bing.com/"],
                        tier: 3,
                        strict: true,
                        session: session
                    )
                }
            }
            for await outcome in group {
                if let resolved = outcome {
                    group.cancelAll()
                    return resolved
                }
            }
            return nil
        }
    }

    private func fetchAndValidateCandidate(
        rawUrl: String,
        headers: [String: String],
        tier: Int,
        strict: Bool,
        session: URLSession
    ) async -> StylizedLogoResolved? {
        if Task.isCancelled { return nil }
        let extracted = CmsParser.extractPosterUrlAndHeaders(rawUrl)
        let cleanUrl = extracted.url.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = cleanUrl.lowercased()
        guard (lower.hasPrefix("http://") || lower.hasPrefix("https://")),
              let url = URL(string: cleanUrl)
        else {
            return nil
        }

        var req = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: Self.candidateDownloadTimeoutSeconds
        )
        req.httpMethod = "GET"
        req.setValue(Self.desktopUserAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("image/png,image/webp,image/*;q=0.8", forHTTPHeaderField: "Accept")
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        for (k, v) in extracted.headers {
            req.setValue(v, forHTTPHeaderField: k)
        }

        guard let (data, resp) = try? await session.marcoData(for: req),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              !data.isEmpty,
              data.count <= Self.maxDownloadBytes
        else {
            return nil
        }

        if Task.isCancelled { return nil }
        let trimmed = await Task.detached(priority: .utility) {
            TransparentLogoValidator.validateTrimAndEncodePngWithSize(imageData: data, strict: strict)
        }.value
        guard let trimmed = trimmed else {
            return nil
        }

        return StylizedLogoResolved(
            imageData: trimmed.data,
            sourceUrl: cleanUrl,
            tier: tier,
            pixelWidth: trimmed.width,
            pixelHeight: trimmed.height
        )
    }

    // MARK: - Private Cache & Helpers

    private func storeCacheAsync(_ resolved: StylizedLogoResolved, forKey key: String, isPrivate: Bool) async {
        guard !key.isEmpty else { return }
        storeInMemory(resolved, forKey: key, isPrivate: isPrivate)
        if !isPrivate {
            await Task.detached(priority: .utility) { [weak self] in
                self?.writeDiskCache(resolved, forKey: key)
            }.value
        }
    }

    private func storeInMemory(_ resolved: StylizedLogoResolved, forKey key: String, isPrivate: Bool) {
        lock.lock()
        defer { lock.unlock() }
        if isPrivate {
            privateMemoryCache[key] = resolved
            privateCacheOrder.removeAll { $0 == key }
            privateCacheOrder.append(key)
            while privateCacheOrder.count > Self.maxMemoryEntries {
                let evicted = privateCacheOrder.removeFirst()
                privateMemoryCache.removeValue(forKey: evicted)
            }
        } else {
            publicMemoryCache[key] = resolved
            publicCacheOrder.removeAll { $0 == key }
            publicCacheOrder.append(key)
            while publicCacheOrder.count > Self.maxMemoryEntries {
                let evicted = publicCacheOrder.removeFirst()
                publicMemoryCache.removeValue(forKey: evicted)
            }
        }
    }

    private func isRecentlyMissed(_ missKey: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let stamped = missCache[missKey] else { return false }
        if Date().timeIntervalSince(stamped) < Self.missCacheTtlSeconds {
            return true
        }
        missCache.removeValue(forKey: missKey)
        return false
    }

    private func recordMiss(_ missKey: String) {
        lock.lock()
        missCache[missKey] = Date()
        lock.unlock()
    }

    private func clearMiss(_ missKey: String) {
        lock.lock()
        missCache.removeValue(forKey: missKey)
        lock.unlock()
    }

    private func readDiskCache(forKey key: String) -> StylizedLogoResolved? {
        guard let dir = diskCacheDirectory else { return nil }
        let hash = Self.sha256Hex(key)
        let pngUrl = dir.appendingPathComponent("\(hash).png")
        guard FileManager.default.fileExists(atPath: pngUrl.path),
              let pngData = try? Data(contentsOf: pngUrl),
              !pngData.isEmpty
        else {
            return nil
        }

        let metaUrl = dir.appendingPathComponent("\(hash).meta.json")
        if let metaData = try? Data(contentsOf: metaUrl),
           let meta = try? JSONDecoder().decode(DiskLogoMeta.self, from: metaData)
        {
            return StylizedLogoResolved(
                imageData: pngData,
                sourceUrl: meta.sourceUrl,
                tier: meta.tier,
                pixelWidth: meta.pixelWidth,
                pixelHeight: meta.pixelHeight
            )
        }

        var width = 0
        var height = 0
        #if canImport(CoreGraphics) && canImport(ImageIO)
        if let source = CGImageSourceCreateWithData(pngData as CFData, nil),
           let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        {
            width = cgImage.width
            height = cgImage.height
        }
        #endif
        return StylizedLogoResolved(
            imageData: pngData,
            sourceUrl: "",
            tier: 1,
            pixelWidth: width,
            pixelHeight: height
        )
    }

    private func writeDiskCache(_ resolved: StylizedLogoResolved, forKey key: String) {
        guard let dir = diskCacheDirectory else { return }
        let hash = Self.sha256Hex(key)
        let pngUrl = dir.appendingPathComponent("\(hash).png")
        let metaUrl = dir.appendingPathComponent("\(hash).meta.json")
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try resolved.imageData.write(to: pngUrl, options: [.atomic])
            let meta = DiskLogoMeta(
                sourceUrl: resolved.sourceUrl,
                tier: resolved.tier,
                pixelWidth: resolved.pixelWidth,
                pixelHeight: resolved.pixelHeight
            )
            let metaData = try JSONEncoder().encode(meta)
            try metaData.write(to: metaUrl, options: [.atomic])
        } catch {
            // Non-fatal cache write failure
        }
    }

    private static func directLogoCandidates(video: CmsVideo, override: SeriesScrapeOverride?) -> [String] {
        var out: [String] = []
        var seen = Set<String>()
        for raw in [override?.logoUrl ?? "", video.logoUrl] {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            out.append(trimmed)
        }
        return out
    }

    private static func cacheKey(for video: CmsVideo, override: SeriesScrapeOverride?) -> String {
        let directOverride = override?.logoUrl.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let directVideo = video.logoUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let direct = !directOverride.isEmpty ? directOverride : directVideo

        let overrideTitle = override?.matchedTitle.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let effectiveTitle = !overrideTitle.isEmpty ? overrideTitle : video.title
        let cleaned = EpisodeScraperService.cleanSeriesTitle(effectiveTitle)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        let overrideYear = extractFourDigitYear(override?.matchedYear ?? "")
        let effectiveYear = !overrideYear.isEmpty ? overrideYear : extractFourDigitYear(video.year)

        if !direct.isEmpty {
            return "direct|\(direct)|\(cleaned)|\(effectiveYear)"
        }
        guard !cleaned.isEmpty else { return "" }
        return "title|\(cleaned)|\(effectiveYear)"
    }

    private static func pickBestTmdbMultiMatch(
        data: Data,
        title: String,
        year: String
    ) -> (mediaType: String, id: Int)? {
        guard let decoded = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let results = decoded["results"] as? [[String: Any]]
        else {
            return nil
        }

        let targetYearInt = Int(year)
        var best: (mediaType: String, id: Int, score: Double)?

        for item in results {
            let mediaType = ((item["media_type"] as? String) ?? "").lowercased()
            guard mediaType == "tv" || mediaType == "movie",
                  let id = (item["id"] as? NSNumber)?.intValue,
                  id > 0
            else {
                continue
            }

            let candidateTitles = [
                item["name"] as? String,
                item["title"] as? String,
                item["original_name"] as? String,
                item["original_title"] as? String,
            ].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

            var titleScore = 0
            for candTitle in candidateTitles {
                titleScore = max(
                    titleScore,
                    CuratedDiscoveryService.titleMatchScore(targetTitle: title, candidateTitle: candTitle)
                )
            }

            var yearBonus = 0.0
            if let ty = targetYearInt {
                let rawDate = (item["first_air_date"] as? String) ?? (item["release_date"] as? String) ?? ""
                if let candYear = Int(extractFourDigitYear(rawDate)) {
                    if candYear == ty {
                        yearBonus = 50.0
                    } else if abs(candYear - ty) == 1 {
                        yearBonus = 15.0
                    }
                }
            }

            let popularity = (item["popularity"] as? NSNumber)?.doubleValue ?? 0
            let totalScore = Double(titleScore) + yearBonus + min(popularity, 200.0) * 0.05
            if best == nil || totalScore > best!.score {
                best = (mediaType, id, totalScore)
            }
        }

        guard let winner = best else { return nil }
        return (winner.mediaType, winner.id)
    }

    private static func extractFourDigitYear(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let match = yearRegex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
              let range = Range(match.range(at: 1), in: trimmed)
        else {
            return ""
        }
        return String(trimmed[range])
    }

    private static func decodeHtmlEntities(_ s: String) -> String {
        s.replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    private static func encodeQueryParam(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#/")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private static func sha256Hex(_ input: String) -> String {
        let data = Data(input.utf8)
        #if canImport(CryptoKit)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
        #elseif canImport(CommonCrypto)
        var hash = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        data.withUnsafeBytes { ptr in
            _ = CC_SHA256(ptr.baseAddress, CC_LONG(data.count), &hash)
        }
        return hash.map { String(format: "%02x", $0) }.joined()
        #else
        return String(input.hashValue, radix: 16)
        #endif
    }
}

// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Dolby Vision MKV/MP4 Bitstream & RPU Probe + libplacebo Color Matrices

import Foundation

// MARK: - Dolby Vision Color Matrices (libplacebo & dovi_tool Profile 5 Parity)

/// Linear & nonlinear Dolby Vision Profile 5 (`IPT-PQ-C2`) conversion matrices matching
/// `libplacebo` (`src/colorspace.c:552-558`) and `dovi_tool` (`Profile5::dm_data()`).
public struct DolbyVisionColorMatrices: Equatable, Hashable, Sendable {
    /// 3x3 row-major `ycc_to_rgb` matrix (`ycc_to_rgb_coef[0..8] / 8192.0`) mapping
    /// `(I, P, T) - yccToRgbOffset` to nonlinear `(L', M', S')` in PQ code domain.
    public let yccToRgbMatrix: [Float]
    /// 3-element `ycc_to_rgb_offset` (`ycc_to_rgb_offset[0..2] / 2^28`), typically `[0.0, 0.5, 0.5]`.
    public let yccToRgbOffset: [Float]
    /// 3x3 row-major `rgb_to_lms` matrix (`rgb_to_lms_coef[0..8] / 16384.0`) inverting cross-talk in linear LMS.
    public let rgbToLmsMatrix: [Float]
    /// 3x3 row-major `lmsToBt2020Matrix = dovi_lms2rgb * rgb_to_lms` with unit row sums (`== 1.0`)
    /// guaranteeing exact neutral D65 white/gray preservation with zero tint drift.
    public let lmsToBt2020Matrix: [Float]
    /// Whether `yccToRgbMatrix` and `rgbToLmsMatrix` came from an uncompressed HEVC RPU `VdrDmData`.
    public let isFromRpu: Bool

    /// Exact `libplacebo` (`src/colorspace.c:552-558`) `dovi_lms2rgb` matrix mapping linear D65 HPE LMS
    /// to linear ITU-R BT.2020 RGB (each row sums to `1.000000`).
    public static let libplaceboDoviLms2Rgb: [Float] = [
         3.064853, -2.166290,  0.101437,
        -0.656121,  1.785541, -0.129420,
         0.017363, -0.047251,  1.029888,
    ]

    /// Default `dovi_tool` `Profile5::dm_data()` `IPT-PQ-C2` coefficients (`ycc_to_rgb_coef / 8192`,
    /// `ycc_to_rgb_offset = [0, 0.5, 0.5]`, `rgb_to_lms_coef / 16384` for 2% cross-talk inverse).
    public static let profile5Default: DolbyVisionColorMatrices = {
        let ycc: [Float] = [
            8192.0 / 8192.0,   799.0 / 8192.0,  1681.0 / 8192.0,
            8192.0 / 8192.0,  -933.0 / 8192.0,  1091.0 / 8192.0,
            8192.0 / 8192.0,   267.0 / 8192.0, -5545.0 / 8192.0,
        ]
        let offset: [Float] = [0.0, 0.5, 0.5]
        let rgbToLms: [Float] = [
            17082.0 / 16384.0,  -349.0 / 16384.0,  -349.0 / 16384.0,
             -349.0 / 16384.0, 17082.0 / 16384.0,  -349.0 / 16384.0,
             -349.0 / 16384.0,  -349.0 / 16384.0, 17082.0 / 16384.0,
        ]
        return DolbyVisionColorMatrices(
            yccToRgbMatrix: ycc,
            yccToRgbOffset: offset,
            rgbToLmsMatrix: rgbToLms,
            isFromRpu: false
        )
    }()

    public init(
        yccToRgbMatrix: [Float],
        yccToRgbOffset: [Float],
        rgbToLmsMatrix: [Float],
        isFromRpu: Bool
    ) {
        let safeYcc = yccToRgbMatrix.count == 9 ? yccToRgbMatrix : Self.fallbackYccMatrix
        let safeOffset = yccToRgbOffset.count == 3 ? yccToRgbOffset : [0.0, 0.5, 0.5]
        let safeRgbToLms = rgbToLmsMatrix.count == 9 ? rgbToLmsMatrix : Self.fallbackRgbToLmsMatrix
        self.yccToRgbMatrix = safeYcc
        self.yccToRgbOffset = safeOffset
        self.rgbToLmsMatrix = safeRgbToLms
        self.lmsToBt2020Matrix = Self.computeLmsToBt2020Matrix(rgbToLms: safeRgbToLms)
        self.isFromRpu = isFromRpu
    }

    private static let fallbackYccMatrix: [Float] = [
        1.0,  799.0 / 8192.0,  1681.0 / 8192.0,
        1.0, -933.0 / 8192.0,  1091.0 / 8192.0,
        1.0,  267.0 / 8192.0, -5545.0 / 8192.0,
    ]

    private static let fallbackRgbToLmsMatrix: [Float] = [
        17082.0 / 16384.0,  -349.0 / 16384.0,  -349.0 / 16384.0,
         -349.0 / 16384.0, 17082.0 / 16384.0,  -349.0 / 16384.0,
         -349.0 / 16384.0,  -349.0 / 16384.0, 17082.0 / 16384.0,
    ]

    /// Computes `dovi_lms2rgb * rgb_to_lms` in Double precision and normalizes each row sum to `1.0`
    /// so neutral D65 white/gray `(L == M == S)` maps to exact `(R == G == B)` with zero color cast.
    public static func computeLmsToBt2020Matrix(rgbToLms: [Float]) -> [Float] {
        guard rgbToLms.count == 9 else { return libplaceboDoviLms2Rgb }
        let a = libplaceboDoviLms2Rgb.map(Double.init)
        let b = rgbToLms.map(Double.init)
        var out = [Float](repeating: 0.0, count: 9)
        for row in 0..<3 {
            var rowVals = [Double](repeating: 0.0, count: 3)
            for col in 0..<3 {
                var sum = 0.0
                for k in 0..<3 {
                    sum += a[row * 3 + k] * b[k * 3 + col]
                }
                rowVals[col] = sum
            }
            let rowSum = rowVals[0] + rowVals[1] + rowVals[2]
            if rowSum.isFinite && abs(rowSum) > 1e-4 {
                for col in 0..<3 {
                    out[row * 3 + col] = Float(rowVals[col] / rowSum)
                }
            } else {
                for col in 0..<3 {
                    out[row * 3 + col] = libplaceboDoviLms2Rgb[row * 3 + col]
                }
            }
        }
        return out
    }
}

// MARK: - Parsed Dolby Vision Configuration & RPU Records

/// Parsed 24-byte Dolby Vision configuration record (`dvcC` / `dvvC`) from MP4/fMP4 or Matroska
/// `BlockAdditionMapping` (`0x41E4 -> BlockAddIDExtraData 0x41ED`).
public struct DolbyVisionDvcCConfig: Equatable, Hashable, Sendable {
    public let versionMajor: Int
    public let versionMinor: Int
    public let profile: Int
    public let level: Int
    public let rpuPresent: Bool
    public let elPresent: Bool
    public let blPresent: Bool
    public let blSignalCompatibilityId: Int
    public let fourCC: String

    public init(
        versionMajor: Int,
        versionMinor: Int,
        profile: Int,
        level: Int,
        rpuPresent: Bool,
        elPresent: Bool,
        blPresent: Bool,
        blSignalCompatibilityId: Int,
        fourCC: String = "dvcC"
    ) {
        self.versionMajor = versionMajor
        self.versionMinor = versionMinor
        self.profile = profile
        self.level = level
        self.rpuPresent = rpuPresent
        self.elPresent = elPresent
        self.blPresent = blPresent
        self.blSignalCompatibilityId = blSignalCompatibilityId
        self.fourCC = fourCC
    }
}

/// Parsed HEVC `NAL_UNSPEC62` (`nal_unit_type == 62`, `rpu_nal_prefix == 25`) RPU metadata.
public struct DolbyVisionRpuMetadata: Equatable, Hashable, Sendable {
    public let rpuType: Int
    public let rpuFormat: Int
    public let vdrRpuProfile: Int
    public let blVideoFullRange: Bool
    public let disableResidual: Bool
    public let inferredProfile: Int
    public let hasUncompressedDmData: Bool
    public let signalColorSpace: Int?
    public let matrices: DolbyVisionColorMatrices

    public init(
        rpuType: Int,
        rpuFormat: Int,
        vdrRpuProfile: Int,
        blVideoFullRange: Bool,
        disableResidual: Bool,
        inferredProfile: Int,
        hasUncompressedDmData: Bool,
        signalColorSpace: Int?,
        matrices: DolbyVisionColorMatrices
    ) {
        self.rpuType = rpuType
        self.rpuFormat = rpuFormat
        self.vdrRpuProfile = vdrRpuProfile
        self.blVideoFullRange = blVideoFullRange
        self.disableResidual = disableResidual
        self.inferredProfile = inferredProfile
        self.hasUncompressedDmData = hasUncompressedDmData
        self.signalColorSpace = signalColorSpace
        self.matrices = matrices
    }
}

/// Unified outcome returned by `DolbyVisionStreamProbe`.
public struct DolbyVisionProbeResult: Equatable, Hashable, Sendable {
    public enum Source: String, Equatable, Hashable, Sendable {
        case mp4DvcC
        case mkvBlockAddition
        case hevcRpuNal
        case heuristic
        case none
    }

    public let isDolbyVision: Bool
    public let profile: Int
    public let blSignalCompatibilityId: Int
    public let source: Source
    public let rpuDetected: Bool
    public let rpuDmDataExtracted: Bool
    public let matrices: DolbyVisionColorMatrices

    public var isProfile5: Bool {
        guard isDolbyVision else { return false }
        if profile == 5 { return true }
        if profile == 7 || profile == 8 { return false }
        return profile == 0 && blSignalCompatibilityId == 0
    }

    public static let notDolbyVision = DolbyVisionProbeResult(
        isDolbyVision: false,
        profile: 0,
        blSignalCompatibilityId: 0,
        source: .none,
        rpuDetected: false,
        rpuDmDataExtracted: false,
        matrices: .profile5Default
    )

    public init(
        isDolbyVision: Bool,
        profile: Int,
        blSignalCompatibilityId: Int,
        source: Source,
        rpuDetected: Bool,
        rpuDmDataExtracted: Bool,
        matrices: DolbyVisionColorMatrices = .profile5Default
    ) {
        self.isDolbyVision = isDolbyVision
        self.profile = profile
        self.blSignalCompatibilityId = blSignalCompatibilityId
        self.source = source
        self.rpuDetected = rpuDetected
        self.rpuDmDataExtracted = rpuDmDataExtracted
        self.matrices = matrices
    }
}

// MARK: - Dolby Vision MKV / MP4 Bitstream & RPU Probe

/// Non-blocking first-384KB container & HEVC RPU bitstream sniffer supporting local files,
/// loopback range proxies, and remote HTTP(S) `Range: bytes=0-393215` streams with normalized-URL caching.
public final class DolbyVisionStreamProbe: @unchecked Sendable {
    public static let shared = DolbyVisionStreamProbe()

    /// Exact 384 KiB prefix (`bytes=0-393215`) covering MP4 `moov`/`stsd`/`dvcC`, MKV `Tracks`/`BlockAdditionMapping`,
    /// and the first MKV `Cluster` containing keyframe HEVC `NAL_UNSPEC62` RPU units.
    public static let probeByteCount: Int = 393_216
    public static let defaultTimeoutSeconds: TimeInterval = 2.5

    private static let maxCacheEntries: Int = 128

    private let lock = NSLock()
    private var cache: [String: DolbyVisionProbeResult] = [:]
    private var cacheOrder: [String] = []

    private static let probeSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.urlCache = nil
        cfg.timeoutIntervalForRequest = 2.5
        cfg.timeoutIntervalForResource = 3.5
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    public init() {}

    // MARK: - Cache Normalization & Access

    private static let volatileCacheQueryKeys: Set<String> = [
        "token", "sig", "sign", "signature", "auth_key", "auth", "expires", "expire",
        "x-oss-expires", "x-oss-signature", "x-oss-security-token", "x-oss-access-key-id",
        "wssecret", "wstime", "t", "k", "st", "e", "response-content-disposition",
    ]

    public static func normalizedCacheKey(for url: URL) -> String {
        if url.isFileURL {
            return "file://" + url.standardizedFileURL.path
        }
        guard var comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url.absoluteString
        }
        comps.scheme = comps.scheme?.lowercased()
        comps.host = comps.host?.lowercased()
        comps.fragment = nil
        if let items = comps.queryItems {
            let stableItems = items
                .filter { !volatileCacheQueryKeys.contains($0.name.lowercased()) }
                .sorted { lhs, rhs in
                    if lhs.name != rhs.name { return lhs.name < rhs.name }
                    return (lhs.value ?? "") < (rhs.value ?? "")
                }
            comps.queryItems = stableItems.isEmpty ? nil : stableItems
        }
        return comps.url?.absoluteString ?? url.absoluteString
    }

    public func cachedResult(for url: URL) -> DolbyVisionProbeResult? {
        let key = Self.normalizedCacheKey(for: url)
        lock.lock()
        defer { lock.unlock() }
        return cache[key]
    }

    public func clearCache() {
        lock.lock()
        cache.removeAll()
        cacheOrder.removeAll()
        lock.unlock()
    }

    private func storeCachedResult(_ result: DolbyVisionProbeResult, for url: URL) {
        let key = Self.normalizedCacheKey(for: url)
        lock.lock()
        defer { lock.unlock() }
        if cache[key] == nil {
            cacheOrder.append(key)
            if cacheOrder.count > Self.maxCacheEntries {
                let evicted = cacheOrder.removeFirst()
                cache.removeValue(forKey: evicted)
            }
        }
        cache[key] = result
    }

    // MARK: - Async Non-Blocking Prefix Sniffing (Local / Proxy / Remote Range)

    /// Sniffs the first 384 KiB (`Range: bytes=0-393215`) asynchronously without blocking playback startup.
    /// Caches results by normalized URL.
    public func probe(
        url: URL,
        headers: [String: String] = [:],
        session: URLSession? = nil,
        timeoutSeconds: TimeInterval = DolbyVisionStreamProbe.defaultTimeoutSeconds
    ) async -> DolbyVisionProbeResult {
        if let cached = cachedResult(for: url) {
            return cached
        }

        if url.isFileURL {
            let result = await Task.detached(priority: .userInitiated) {
                guard let handle = try? FileHandle(forReadingFrom: url) else {
                    return DolbyVisionProbeResult.notDolbyVision
                }
                defer { try? handle.close() }
                let prefixData: Data
                if #available(iOS 13.4, macOS 10.15.4, *) {
                    prefixData = (try? handle.read(upToCount: Self.probeByteCount)) ?? Data()
                } else {
                    prefixData = handle.readData(ofLength: Self.probeByteCount)
                }
                guard !prefixData.isEmpty else { return DolbyVisionProbeResult.notDolbyVision }
                return Self.probeData(prefixData)
            }.value
            storeCachedResult(result, for: url)
            return result
        }

        let scheme = url.scheme?.lowercased() ?? ""
        guard scheme == "http" || scheme == "https" else {
            return .notDolbyVision
        }

        let targetSession = session ?? Self.probeSession
        let safeTimeout = max(0.25, min(timeoutSeconds, 8.0))
        var req = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: safeTimeout
        )
        req.httpMethod = "GET"
        var hasRange = false
        for (k, v) in headers {
            if k.lowercased() == "range" {
                hasRange = true
                continue
            }
            req.setValue(v, forHTTPHeaderField: k)
        }
        _ = hasRange
        req.setValue("bytes=0-\(Self.probeByteCount - 1)", forHTTPHeaderField: "Range")

        let fetchedData: Data? = await withTaskGroup(of: Data?.self) { group in
            group.addTask {
                guard let (data, resp) = try? await targetSession.marcoData(for: req) else {
                    return nil
                }
                if let http = resp as? HTTPURLResponse {
                    guard http.statusCode == 206 || (http.statusCode == 200 && data.count <= Self.probeByteCount * 2) else {
                        return nil
                    }
                }
                guard !data.isEmpty else { return nil }
                if data.count > Self.probeByteCount {
                    return Data(data.prefix(Self.probeByteCount))
                }
                return data
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(safeTimeout * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }

        guard let data = fetchedData, !data.isEmpty else {
            return .notDolbyVision
        }
        let result = Self.probeData(data)
        storeCachedResult(result, for: url)
        return result
    }

    // MARK: - Unified Binary Container + Bitstream Probe

    /// Inspects raw stream prefix bytes for:
    /// 1) MP4/fMP4 `dvcC`/`dvvC` 24-byte configuration boxes,
    /// 2) Matroska EBML `TrackEntry -> BlockAdditionMapping (0x41E4 -> 0x41ED)` `dvcC`/`dvvC`,
    /// 3) HEVC `NAL_UNSPEC62` (`nal_unit_type == 62`, `rpu_nal_prefix == 25`) RPU headers & `VdrDmData`.
    public static func probeData(_ data: Data) -> DolbyVisionProbeResult {
        guard data.count >= 12 else { return .notDolbyVision }

        let bytes = [UInt8](data)
        let isEbml = bytes.count >= 4
            && bytes[0] == 0x1A && bytes[1] == 0x45 && bytes[2] == 0xDF && bytes[3] == 0xA3

        var mkvDvcC: DolbyVisionDvcCConfig?
        var mp4DvcC: DolbyVisionDvcCConfig?

        if isEbml {
            mkvDvcC = probeMatroskaBlockAdditionDvcC(in: bytes)
        } else {
            mp4DvcC = probeMp4DvcC(in: bytes)
            if mp4DvcC == nil {
                mkvDvcC = probeMatroskaBlockAdditionDvcC(in: bytes)
            }
        }

        let rpuMeta = scanHevcRpuNals(in: bytes)

        if let dvcc = mkvDvcC ?? mp4DvcC {
            let source: DolbyVisionProbeResult.Source = (mkvDvcC != nil) ? .mkvBlockAddition : .mp4DvcC
            let matrices: DolbyVisionColorMatrices
            if dvcc.profile == 5, let rpu = rpuMeta, rpu.hasUncompressedDmData {
                matrices = rpu.matrices
            } else {
                matrices = .profile5Default
            }
            return DolbyVisionProbeResult(
                isDolbyVision: true,
                profile: dvcc.profile,
                blSignalCompatibilityId: dvcc.blSignalCompatibilityId,
                source: source,
                rpuDetected: rpuMeta != nil || dvcc.rpuPresent,
                rpuDmDataExtracted: rpuMeta?.hasUncompressedDmData ?? false,
                matrices: matrices
            )
        }

        if let rpu = rpuMeta {
            let blCompat: Int
            switch rpu.inferredProfile {
            case 5: blCompat = 0
            case 7: blCompat = 6
            case 8: blCompat = 1
            default: blCompat = 0
            }
            return DolbyVisionProbeResult(
                isDolbyVision: true,
                profile: rpu.inferredProfile,
                blSignalCompatibilityId: blCompat,
                source: .hevcRpuNal,
                rpuDetected: true,
                rpuDmDataExtracted: rpu.hasUncompressedDmData,
                matrices: rpu.matrices
            )
        }

        return .notDolbyVision
    }

    // MARK: - Heuristic DV5 Pre-Activation (Before Range Probe Completes / Non-Range Streams)

    /// Immediately pre-activates DV Profile 5 when the decoded stream is 10-bit HEVC with VUI
    /// unspecified (`colormatrix == "bt.709"` or empty, no HDR10/HLG VUI) AND title/URL/remarks
    /// carry an explicit Dolby Vision tag without HDR10/HLG/Profile 7/8 compatibility-layer cues.
    public static func shouldPreActivateHeuristicProfile5(
        videoCodec: String,
        videoFormat: String,
        colormatrix: String,
        gamma: String,
        primaries: String,
        title: String,
        originalUrl: String,
        remarks: String
    ) -> Bool {
        let codecLower = "\(videoCodec) \(videoFormat)".lowercased()
        let isHevc = codecLower.contains("hevc")
            || codecLower.contains("h265")
            || codecLower.contains("h.265")
            || codecLower.contains("hvc1")
            || codecLower.contains("hev1")
            || codecLower.contains("dvh1")
            || codecLower.contains("dvhe")
        guard isHevc else { return false }

        let isTenBitOrHw10 = codecLower.contains("10")
            || codecLower.contains("p010")
            || codecLower.contains("videotoolbox")
            || codecLower.contains("main 10")
            || codecLower.contains("main10")
            || codecLower.isEmpty
        guard isTenBitOrHw10 else { return false }

        let cmLower = colormatrix.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let gammaLower = gamma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let primLower = primaries.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // Must be VUI unspecified (mpv maps unspecified HD/UHD VUI to bt.709 / bt.1886).
        let isVuiUnspecified = (cmLower.isEmpty || cmLower == "bt.709" || cmLower == "auto")
            && !(gammaLower == "pq" || gammaLower == "hlg" || gammaLower.contains("st2084")
                || gammaLower.contains("smpte2084") || gammaLower.contains("arib"))
            && !primLower.contains("bt.2020")
        guard isVuiUnspecified else { return false }

        let combinedText = "\(title) \(remarks) \(originalUrl)"
        let lowerText = combinedText.lowercased()

        // Exclude HDR10 / HLG / Profile 7 / Profile 8 compatibility-layer releases.
        let hdrCompatPatterns = [
            "hdr10+", "hdr10plus", "hdr10", "hdr.10", "hdr_10", "hdr 10",
            "hlg", "profile 8", "profile.8", "profile_8", "dv.p8", "dv_p8", "dvp8", "dv8", "p8.1", "p8.4",
            "profile 7", "profile.7", "profile_7", "dv.p7", "dv_p7", "dvp7", "dv7", "bl+el", "fel", "mel",
            "sdr",
        ]
        for token in hdrCompatPatterns {
            if lowerText.contains(token) {
                return false
            }
        }
        // Standalone `hdr` combined with `dv` (e.g. "DV.HDR", "DoVi.HDR") almost always denotes DV Profile 8.1 (HDR10 BL).
        if matchesWordToken("hdr", in: lowerText) {
            return false
        }

        if combinedText.contains("杜比视界")
            || lowerText.contains("dolby vision")
            || lowerText.contains("dolby.vision")
            || lowerText.contains("dolby_vision")
            || lowerText.contains("dolbyvision")
            || matchesWordToken("dovi", in: lowerText)
            || matchesWordToken("dv", in: lowerText)
        {
            return true
        }
        return false
    }

    private static func matchesWordToken(_ token: String, in text: String) -> Bool {
        let separators = CharacterSet.alphanumerics.inverted
        let parts = text.components(separatedBy: separators)
        return parts.contains(token)
    }

    // MARK: - 1a. MP4 / fMP4 `dvcC` / `dvvC` 24-Byte Configuration Record Parser

    /// Parses a 24-byte raw `dvcC` / `dvvC` configuration payload (without the 8-byte MP4 box header).
    public static func parseDvcCRecord(_ bytes: ArraySlice<UInt8>, fourCC: String = "dvcC") -> DolbyVisionDvcCConfig? {
        guard bytes.count >= 24 else { return nil }
        let base = bytes.startIndex
        let versionMajor = Int(bytes[base])
        let versionMinor = Int(bytes[base + 1])
        let b2 = bytes[base + 2]
        let b3 = bytes[base + 3]
        let b4 = bytes[base + 4]

        let profile = Int((b2 >> 1) & 0x7F)
        let level = Int(((b2 & 0x01) << 5) | ((b3 >> 3) & 0x1F))
        let rpuPresent = ((b3 >> 2) & 0x01) != 0
        let elPresent = ((b3 >> 1) & 0x01) != 0
        let blPresent = (b3 & 0x01) != 0
        let blSignalCompatibilityId = Int((b4 >> 4) & 0x0F)

        // Strict field validation to prevent random byte false positives.
        guard (1...2).contains(versionMajor),
              versionMinor <= 2,
              (1...20).contains(profile),
              (1...15).contains(level),
              (rpuPresent || elPresent || blPresent),
              (b4 & 0x0F) == 0
        else {
            return nil
        }

        // Verify reserved trailing bytes (bytes 5..23) are predominantly zero (per Dolby spec).
        var nonZeroReserved = 0
        for i in 5..<24 where bytes[base + i] != 0 {
            nonZeroReserved += 1
        }
        guard nonZeroReserved <= 2 else { return nil }

        return DolbyVisionDvcCConfig(
            versionMajor: versionMajor,
            versionMinor: versionMinor,
            profile: profile,
            level: level,
            rpuPresent: rpuPresent,
            elPresent: elPresent,
            blPresent: blPresent,
            blSignalCompatibilityId: blSignalCompatibilityId,
            fourCC: fourCC
        )
    }

    public static func probeMp4DvcC(in data: Data) -> DolbyVisionDvcCConfig? {
        probeMp4DvcC(in: [UInt8](data))
    }

    private static func probeMp4DvcC(in bytes: [UInt8]) -> DolbyVisionDvcCConfig? {
        // First try structured ISOBMFF box walk (handles truncated prefix where `moov` > buffer length).
        if let structured = walkIsobmffForDvcC(bytes: bytes, start: 0, end: bytes.count, depth: 0) {
            return structured
        }
        // Fallback validated FourCC scan for `dvcC` (`64 76 63 43`) or `dvvC` (`64 76 76 43`).
        guard bytes.count >= 32 else { return nil }
        for i in 4...(bytes.count - 28) {
            guard bytes[i] == 0x64 && bytes[i + 1] == 0x76 && bytes[i + 3] == 0x43 else { continue }
            let isDvcC = bytes[i + 2] == 0x63
            let isDvvC = bytes[i + 2] == 0x76
            guard isDvcC || isDvvC else { continue }

            let boxSize = readUInt32BE(bytes, at: i - 4)
            guard boxSize == 32 || (boxSize >= 32 && boxSize <= 64) else { continue }
            let fourCC = isDvcC ? "dvcC" : "dvvC"
            if let cfg = parseDvcCRecord(bytes[(i + 4)..<(i + 28)], fourCC: fourCC) {
                return cfg
            }
        }
        return nil
    }

    private static let isobmffContainerBoxes: Set<UInt32> = [
        0x6D6F6F76, // moov
        0x7472616B, // trak
        0x6D646961, // mdia
        0x6D696E66, // minf
        0x7374626C, // stbl
        0x73747364, // stsd (8-byte FullBox + entry_count prefix)
        0x64766831, // dvh1 (VisualSampleEntry: 78-byte payload prefix)
        0x64766865, // dvhe
        0x68766331, // hvc1
        0x68657631, // hev1
        0x61763031, // av01
        0x64617631, // dav1
        0x61766331, // avc1
        0x64766131, // dva1
        0x64766176, // dvav
    ]

    private static func walkIsobmffForDvcC(
        bytes: [UInt8],
        start: Int,
        end: Int,
        depth: Int
    ) -> DolbyVisionDvcCConfig? {
        guard depth < 10, end - start >= 8 else { return nil }
        var offset = start
        while offset + 8 <= end {
            let size32 = readUInt32BE(bytes, at: offset)
            let boxType = readUInt32BE(bytes, at: offset + 4)
            var headerLen = 8
            let boxSize: Int
            if size32 == 1 {
                guard offset + 16 <= end else { break }
                let size64 = readUInt64BE(bytes, at: offset + 8)
                guard size64 >= 16, size64 <= UInt64(Int.max) else { break }
                headerLen = 16
                boxSize = Int(size64)
            } else if size32 == 0 {
                boxSize = end - offset
            } else {
                guard size32 >= 8 else { break }
                boxSize = Int(size32)
            }

            let payloadStart = offset + headerLen
            let boxEnd = min(end, offset.addingReportingOverflow(boxSize).partialValue)
            guard payloadStart <= boxEnd else { break }

            // `dvcC` (0x64766343) or `dvvC` (0x64767643)
            if boxType == 0x64766343 || boxType == 0x64767643 {
                if payloadStart + 24 <= boxEnd {
                    let fourCC = (boxType == 0x64766343) ? "dvcC" : "dvvC"
                    if let cfg = parseDvcCRecord(bytes[payloadStart..<(payloadStart + 24)], fourCC: fourCC) {
                        return cfg
                    }
                }
            } else if isobmffContainerBoxes.contains(boxType) {
                let childStart: Int
                if boxType == 0x73747364 { // stsd: 4B version/flags + 4B entry_count
                    childStart = payloadStart + 8
                } else if boxType == 0x64766831 || boxType == 0x64766865
                    || boxType == 0x68766331 || boxType == 0x68657631
                    || boxType == 0x61763031 || boxType == 0x64617631
                    || boxType == 0x61766331 || boxType == 0x64766131 || boxType == 0x64766176
                {
                    // VisualSampleEntry fixed fields occupy 78 bytes before nested configuration boxes.
                    childStart = payloadStart + 78
                } else {
                    childStart = payloadStart
                }
                if childStart < boxEnd,
                   let found = walkIsobmffForDvcC(bytes: bytes, start: childStart, end: boxEnd, depth: depth + 1)
                {
                    return found
                }
            }

            if boxSize == 0 || boxEnd <= offset { break }
            // If this container box extends beyond our 384KB prefix, we already descended into it above.
            if offset + boxSize > end { break }
            offset = boxEnd
        }
        return nil
    }

    // MARK: - 1b-i. Matroska EBML `BlockAdditionMapping (0x41E4 -> 0x41ED)` Parser

    public static func probeMatroskaBlockAdditionDvcC(in data: Data) -> DolbyVisionDvcCConfig? {
        probeMatroskaBlockAdditionDvcC(in: [UInt8](data))
    }

    private static func probeMatroskaBlockAdditionDvcC(in bytes: [UInt8]) -> DolbyVisionDvcCConfig? {
        guard bytes.count >= 32 else { return nil }
        // Structured EBML descent into Segment -> Tracks -> TrackEntry -> BlockAdditionMapping
        if bytes[0] == 0x1A && bytes[1] == 0x45 && bytes[2] == 0xDF && bytes[3] == 0xA3 {
            if let structured = walkEbmlForBlockAdditionDvcC(bytes: bytes, start: 0, end: bytes.count, depth: 0) {
                return structured
            }
        }

        // Resilient scan for BlockAdditionMapping (0x41 0xE4) even if Segment/Tracks sizes exceed prefix.
        for i in 0..<(bytes.count - 30) {
            guard bytes[i] == 0x41 && bytes[i + 1] == 0xE4 else { continue }
            guard let (sizeVal, sizeLen, _) = readEbmlVintSize(bytes, at: i + 2) else { continue }
            let payloadStart = i + 2 + sizeLen
            let payloadEnd = min(bytes.count, payloadStart + min(sizeVal, 512))
            if payloadEnd > payloadStart,
               let cfg = parseBlockAdditionMappingChildren(bytes: bytes, start: payloadStart, end: payloadEnd)
            {
                return cfg
            }
        }
        return nil
    }

    private static let ebmlMasterElementIds: Set<UInt32> = [
        0x18538067, // Segment
        0x1654AE6B, // Tracks
        0xAE,       // TrackEntry
        0x41E4,     // BlockAdditionMapping
    ]

    private static func walkEbmlForBlockAdditionDvcC(
        bytes: [UInt8],
        start: Int,
        end: Int,
        depth: Int
    ) -> DolbyVisionDvcCConfig? {
        guard depth < 8, start < end else { return nil }
        var offset = start
        while offset < end {
            guard let (elemId, idLen) = readEbmlElementId(bytes, at: offset),
                  offset + idLen < end,
                  let (elemSize, sizeLen, isUnknownSize) = readEbmlVintSize(bytes, at: offset + idLen)
            else {
                break
            }
            let payloadStart = offset + idLen + sizeLen
            guard payloadStart <= end else { break }
            let payloadEnd = isUnknownSize ? end : min(end, payloadStart.addingReportingOverflow(elemSize).partialValue)

            if elemId == 0x41E4 { // BlockAdditionMapping
                if let cfg = parseBlockAdditionMappingChildren(bytes: bytes, start: payloadStart, end: payloadEnd) {
                    return cfg
                }
            } else if ebmlMasterElementIds.contains(elemId) {
                if let cfg = walkEbmlForBlockAdditionDvcC(bytes: bytes, start: payloadStart, end: payloadEnd, depth: depth + 1) {
                    return cfg
                }
            }

            if isUnknownSize { break }
            if elemId == 0x1F43B675 { // Reached first Cluster — Tracks section is complete.
                break
            }
            if payloadStart + elemSize > end { break }
            offset = payloadEnd
        }
        return nil
    }

    private static func parseBlockAdditionMappingChildren(
        bytes: [UInt8],
        start: Int,
        end: Int
    ) -> DolbyVisionDvcCConfig? {
        var offset = start
        var detectedFourCC: String?
        var extraDataRange: Range<Int>?

        while offset < end {
            guard let (elemId, idLen) = readEbmlElementId(bytes, at: offset),
                  offset + idLen < end,
                  let (elemSize, sizeLen, isUnknown) = readEbmlVintSize(bytes, at: offset + idLen),
                  !isUnknown
            else {
                break
            }
            let payloadStart = offset + idLen + sizeLen
            let payloadEnd = payloadStart + elemSize
            guard payloadEnd <= end else { break }

            if elemId == 0x41E7 { // BlockAddIDType
                let typeVal = readBigEndianUInt(bytes, start: payloadStart, length: elemSize)
                if typeVal == 0x64766343 { // 'dvcC'
                    detectedFourCC = "dvcC"
                } else if typeVal == 0x64767643 { // 'dvvC'
                    detectedFourCC = "dvvC"
                }
            } else if elemId == 0x41ED { // BlockAddIDExtraData
                extraDataRange = payloadStart..<payloadEnd
            }

            offset = payloadEnd
        }

        guard let range = extraDataRange, range.count >= 24 else { return nil }
        let fourCC = detectedFourCC ?? "dvcC"
        return parseDvcCRecord(bytes[range.lowerBound..<(range.lowerBound + 24)], fourCC: fourCC)
    }

    private static func readEbmlElementId(_ bytes: [UInt8], at offset: Int) -> (UInt32, Int)? {
        guard offset < bytes.count else { return nil }
        let first = bytes[offset]
        guard first != 0 else { return nil }
        let len: Int
        if (first & 0x80) != 0 { len = 1 }
        else if (first & 0x40) != 0 { len = 2 }
        else if (first & 0x20) != 0 { len = 3 }
        else if (first & 0x10) != 0 { len = 4 }
        else { return nil }
        guard offset + len <= bytes.count else { return nil }
        var value: UInt32 = 0
        for i in 0..<len {
            value = (value << 8) | UInt32(bytes[offset + i])
        }
        return (value, len)
    }

    private static func readEbmlVintSize(_ bytes: [UInt8], at offset: Int) -> (Int, Int, Bool)? {
        guard offset < bytes.count else { return nil }
        let first = bytes[offset]
        guard first != 0 else { return nil }
        var mask: UInt8 = 0x80
        var len = 1
        while len <= 8 && (first & mask) == 0 {
            mask >>= 1
            len += 1
        }
        guard len <= 8, offset + len <= bytes.count else { return nil }
        var value: UInt64 = UInt64(first & ~mask)
        var allOnesMask: UInt64 = UInt64(mask - 1)
        for i in 1..<len {
            value = (value << 8) | UInt64(bytes[offset + i])
            allOnesMask = (allOnesMask << 8) | 0xFF
        }
        let isUnknown = (value == allOnesMask)
        if isUnknown {
            return (0, len, true)
        }
        guard value <= UInt64(Int.max) else { return nil }
        return (Int(value), len, false)
    }

    // MARK: - 1b-ii. HEVC `NAL_UNSPEC62` (`rpu_nal_prefix == 25`) Scanner & RPU Bitstream Parser

    /// Removes HEVC/H.264 emulation prevention bytes (`00 00 03` -> `00 00`).
    public static func removeEmulationPreventionBytes(_ bytes: ArraySlice<UInt8>) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var zeroCount = 0
        for b in bytes {
            if zeroCount >= 2 && b == 0x03 {
                zeroCount = 0
                continue
            }
            out.append(b)
            if b == 0x00 {
                zeroCount += 1
            } else {
                zeroCount = 0
            }
        }
        return out
    }

    /// Scans container/elementary stream bytes for HEVC `NAL_UNSPEC62` (`nal_unit_type == 62`,
    /// `rpu_nal_prefix == 25`) RPU NAL units in HVCC length-prefixed blocks, Matroska `BlockAdditional`,
    /// and Annex-B byte streams.
    public static func scanHevcRpuNals(in data: Data) -> DolbyVisionRpuMetadata? {
        scanHevcRpuNals(in: [UInt8](data))
    }

    private static func scanHevcRpuNals(in bytes: [UInt8]) -> DolbyVisionRpuMetadata? {
        guard bytes.count >= 12 else { return nil }
        var bestFallback: DolbyVisionRpuMetadata?

        var i = 0
        let limit = bytes.count - 6
        while i < limit {
            let b0 = bytes[i]
            let b1 = bytes[i + 1]
            let b2 = bytes[i + 2]

            // HEVC 2-byte NAL header for NAL_UNSPEC62:
            // forbidden_zero_bit(1)=0, nal_unit_type(6)=62 (0x7C/0x7D), nuh_temporal_id_plus1(3)>=1,
            // immediately followed by rpu_nal_prefix == 25 (0x19).
            if (b0 & 0x80) == 0 && ((b0 >> 1) & 0x3F) == 62 && (b1 & 0x07) >= 1 && b2 == 0x19 {
                let payloadStart = i + 3
                var payloadEnd = min(bytes.count, payloadStart + 2048)

                // If preceded by a plausible 4-byte big-endian HVCC NAL length matching the slice, clamp precisely.
                if i >= 4 {
                    let len4 = Int(readUInt32BE(bytes, at: i - 4))
                    if len4 >= 8 && len4 <= 4096 && i + len4 <= bytes.count {
                        payloadEnd = i + len4
                    }
                }
                // Also clamp at the next Annex-B start code (`00 00 01` or `00 00 00 01`) if encountered earlier.
                if let nextStart = findNextAnnexBStartCode(in: bytes, from: payloadStart, limit: payloadEnd) {
                    payloadEnd = nextStart
                }

                if payloadEnd - payloadStart >= 6,
                   let parsed = parseHevcRpuNalPayload(bytes[payloadStart..<payloadEnd])
                {
                    if parsed.hasUncompressedDmData {
                        return parsed
                    }
                    if bestFallback == nil {
                        bestFallback = parsed
                    }
                    i = payloadEnd
                    continue
                }
            }
            i += 1
        }
        return bestFallback
    }

    private static func findNextAnnexBStartCode(in bytes: [UInt8], from start: Int, limit: Int) -> Int? {
        guard limit - start >= 4 else { return nil }
        var idx = start
        while idx + 3 < limit {
            if bytes[idx] == 0x00 && bytes[idx + 1] == 0x00 {
                if bytes[idx + 2] == 0x01 {
                    return idx
                }
                if idx + 3 < limit && bytes[idx + 2] == 0x00 && bytes[idx + 3] == 0x01 {
                    return idx
                }
            }
            idx += 1
        }
        return nil
    }

    /// Parses an HEVC `NAL_UNSPEC62` RPU payload (starting right after `rpu_nal_prefix == 0x19`),
    /// stripping `00 00 03` emulation prevention bytes and extracting `vdr_rpu_profile` plus
    /// uncompressed `VdrDmData` (`ycc_to_rgb_coef/8192`, `ycc_to_rgb_offset/2^28`, `rgb_to_lms_coef/16384`).
    /// Falls back to `dovi_tool` `Profile5::dm_data()` when DM data is compressed or absent.
    public static func parseHevcRpuNalPayload(_ rawAfterPrefix: ArraySlice<UInt8>) -> DolbyVisionRpuMetadata? {
        let rbsp = removeEmulationPreventionBytes(rawAfterPrefix)
        guard rbsp.count >= 5 else { return nil }

        var reader = BitReader(bytes: rbsp)
        guard let rpuType = reader.readUInt(6), rpuType == 2,
              let rpuFormat = reader.readUInt(11),
              let vdrRpuProfile = reader.readUInt(4),
              let vdrRpuLevel = reader.readUInt(4),
              vdrRpuLevel == 0,
              let vdrSeqInfoPresent = reader.readBit()
        else {
            return nil
        }

        var coeffDataType = 0
        var coeffLog2Denom = 23
        var blFullRange = false
        var blBitDepth = 10
        var elBitDepth = 10
        var disableResidual = true

        if vdrSeqInfoPresent {
            guard reader.readBit() != nil, // chroma_resampling_explicit_filter_flag
                  let cdt = reader.readUInt(2), cdt <= 1
            else {
                return nil
            }
            coeffDataType = cdt
            if coeffDataType == 0 {
                guard let denom = reader.readUE(), denom <= 32 else { return nil }
                coeffLog2Denom = denom
            }
            guard reader.readUInt(2) != nil, // vdr_rpu_normalized_idc
                  let fullRange = reader.readBit()
            else {
                return nil
            }
            blFullRange = fullRange

            if (rpuFormat & 0x700) == 0 {
                guard let blMinus8 = reader.readUE(), blMinus8 <= 8,
                      let elMinus8 = reader.readUE(), elMinus8 <= 8,
                      let vdrMinus8 = reader.readUE(), vdrMinus8 <= 8,
                      reader.readBit() != nil, // spatial_resampling_filter_flag
                      reader.readUInt(3) != nil, // reserved_zero_3bits
                      reader.readBit() != nil, // el_spatial_resampling_filter_flag
                      let disRes = reader.readBit()
                else {
                    return nil
                }
                blBitDepth = blMinus8 + 8
                elBitDepth = elMinus8 + 8
                _ = vdrMinus8
                disableResidual = disRes
            }
        }

        guard let dmMetadataPresent = reader.readBit(),
              let usePrevVdrRpu = reader.readBit()
        else {
            return nil
        }

        let inferredProfile = inferDolbyProfileFromRpu(
            vdrRpuProfile: vdrRpuProfile,
            blFullRange: blFullRange,
            disableResidual: disableResidual,
            signalColorSpace: nil
        )

        var dmMatrices: DolbyVisionColorMatrices?
        var parsedSignalColorSpace: Int?

        if usePrevVdrRpu {
            _ = reader.readUE() // prev_vdr_rpu_id
        } else {
            let skippedMapping = skipRpuDataMappingAndNlq(
                reader: &reader,
                rpuFormat: rpuFormat,
                coeffDataType: coeffDataType,
                coeffLog2Denom: coeffLog2Denom,
                blBitDepth: blBitDepth,
                elBitDepth: elBitDepth,
                disableResidual: disableResidual
            )
            if !skippedMapping {
                // Header was valid; fallback to `dovi_tool` Profile 5 default matrices.
                return DolbyVisionRpuMetadata(
                    rpuType: rpuType,
                    rpuFormat: rpuFormat,
                    vdrRpuProfile: vdrRpuProfile,
                    blVideoFullRange: blFullRange,
                    disableResidual: disableResidual,
                    inferredProfile: inferredProfile,
                    hasUncompressedDmData: false,
                    signalColorSpace: nil,
                    matrices: .profile5Default
                )
            }
        }

        if dmMetadataPresent {
            if let dm = parseUncompressedVdrDmData(reader: &reader) {
                dmMatrices = dm.matrices
                parsedSignalColorSpace = dm.signalColorSpace
            }
        }

        let finalProfile = inferDolbyProfileFromRpu(
            vdrRpuProfile: vdrRpuProfile,
            blFullRange: blFullRange,
            disableResidual: disableResidual,
            signalColorSpace: parsedSignalColorSpace
        )

        return DolbyVisionRpuMetadata(
            rpuType: rpuType,
            rpuFormat: rpuFormat,
            vdrRpuProfile: vdrRpuProfile,
            blVideoFullRange: blFullRange,
            disableResidual: disableResidual,
            inferredProfile: finalProfile,
            hasUncompressedDmData: dmMatrices != nil,
            signalColorSpace: parsedSignalColorSpace,
            matrices: dmMatrices ?? .profile5Default
        )
    }

    private static func inferDolbyProfileFromRpu(
        vdrRpuProfile: Int,
        blFullRange: Bool,
        disableResidual: Bool,
        signalColorSpace: Int?
    ) -> Int {
        if vdrRpuProfile == 5 {
            return 5
        }
        if vdrRpuProfile == 1 {
            return 7
        }
        if signalColorSpace == 2 { // IPT-PQ-C2
            return 5
        }
        if vdrRpuProfile == 0 {
            if blFullRange && disableResidual {
                return 5
            }
            return disableResidual ? 8 : 4
        }
        return blFullRange ? 5 : 8
    }

    private static func skipRpuDataMappingAndNlq(
        reader: inout BitReader,
        rpuFormat: Int,
        coeffDataType: Int,
        coeffLog2Denom: Int,
        blBitDepth: Int,
        elBitDepth: Int,
        disableResidual: Bool
    ) -> Bool {
        guard reader.readUE() != nil, // vdr_rpu_id
              reader.readUE() != nil, // mapping_color_space
              reader.readUE() != nil  // mapping_chroma_format_idc
        else {
            return false
        }

        var numPivots: [Int] = []
        numPivots.reserveCapacity(3)
        for _ in 0..<3 {
            guard let nMinus2 = reader.readUE(), nMinus2 <= 32 else { return false }
            let count = nMinus2 + 2
            numPivots.append(count)
            for _ in 0..<count {
                guard reader.readUInt(blBitDepth) != nil else { return false }
            }
        }

        var nlqMethodIdc = 0
        if (rpuFormat & 0x700) == 0 && !disableResidual {
            guard let method = reader.readUInt(3) else { return false }
            nlqMethodIdc = method
        }

        guard let numXMinus1 = reader.readUE(), numXMinus1 == 0,
              let numYMinus1 = reader.readUE(), numYMinus1 == 0
        else {
            return false
        }

        let fpBits = (coeffDataType == 0) ? coeffLog2Denom : 32

        // rpu_data_mapping
        for cmp in 0..<3 {
            let pieces = max(0, numPivots[cmp] - 1)
            for _ in 0..<pieces {
                guard let mappingIdc = reader.readUE(), mappingIdc <= 1 else { return false }
                if mappingIdc == 0 {
                    // Polynomial
                    guard let orderMinus1 = reader.readUE(), orderMinus1 <= 2 else { return false }
                    let order = orderMinus1 + 1
                    var linearInterp = false
                    if order == 1 {
                        guard let lin = reader.readBit() else { return false }
                        linearInterp = lin
                    }
                    if order == 1 && linearInterp {
                        if coeffDataType == 0 {
                            guard reader.readSE() != nil else { return false }
                        }
                        guard reader.skipBits(fpBits) else { return false }
                    } else {
                        for _ in 0...order {
                            if coeffDataType == 0 {
                                guard reader.readSE() != nil else { return false }
                            }
                            guard reader.skipBits(fpBits) else { return false }
                        }
                    }
                } else {
                    // MMR
                    guard let mmrOrderMinus1 = reader.readUInt(2) else { return false }
                    let mmrOrder = mmrOrderMinus1 + 1
                    if coeffDataType == 0 {
                        guard reader.readSE() != nil else { return false }
                    }
                    guard reader.skipBits(fpBits) else { return false }
                    for _ in 1...mmrOrder {
                        for _ in 0..<7 {
                            if coeffDataType == 0 {
                                guard reader.readSE() != nil else { return false }
                            }
                            guard reader.skipBits(fpBits) else { return false }
                        }
                    }
                }
            }
        }

        // rpu_data_nlq (present only when disable_residual_flag == 0)
        if !disableResidual {
            for _ in 0..<3 {
                guard reader.readUInt(elBitDepth) != nil else { return false } // nlq_offset
                if coeffDataType == 0 {
                    guard reader.readSE() != nil else { return false }
                }
                guard reader.skipBits(fpBits) else { return false } // vdr_in_max
                if nlqMethodIdc == 0 {
                    for _ in 0..<2 { // linear_deadzone_slope & linear_deadzone_threshold
                        if coeffDataType == 0 {
                            guard reader.readSE() != nil else { return false }
                        }
                        guard reader.skipBits(fpBits) else { return false }
                    }
                }
            }
        }

        return true
    }

    private static func parseUncompressedVdrDmData(
        reader: inout BitReader
    ) -> (matrices: DolbyVisionColorMatrices, signalColorSpace: Int)? {
        guard let affectedId = reader.readUE(),
              let currentId = reader.readUE(),
              reader.readUE() != nil // scene_refresh_flag
        else {
            return nil
        }
        // Compressed / differential DM metadata references a different metadata ID.
        guard affectedId == currentId else { return nil }

        // ycc_to_rgb_coef0..8: 9 x int16 / 8192.0
        var yccCoefs: [Float] = []
        yccCoefs.reserveCapacity(9)
        for _ in 0..<9 {
            guard let raw = reader.readSignedInt16() else { return nil }
            yccCoefs.append(Float(raw) / 8192.0)
        }

        // ycc_to_rgb_offset0..2: 3 x uint32 / 2^28 (268435456.0)
        var yccOffsets: [Float] = []
        yccOffsets.reserveCapacity(3)
        for _ in 0..<3 {
            guard let raw = reader.readUInt32() else { return nil }
            yccOffsets.append(Float(Double(raw) / 268_435_456.0))
        }

        // rgb_to_lms_coef0..8: 9 x int16 / 16384.0
        var rgbToLmsCoefs: [Float] = []
        rgbToLmsCoefs.reserveCapacity(9)
        for _ in 0..<9 {
            guard let raw = reader.readSignedInt16() else { return nil }
            rgbToLmsCoefs.append(Float(raw) / 16384.0)
        }

        // Trailing VdrDmData signal descriptor fields for strict structural validation.
        guard reader.readUInt(16) != nil, // signal_eotf
              reader.readUInt(16) != nil, // signal_eotf_param0
              reader.readUInt(16) != nil, // signal_eotf_param1
              reader.readUInt32() != nil, // signal_eotf_param2
              let signalBitDepth = reader.readUInt(5),
              let signalColorSpace = reader.readUInt(2),
              reader.readUInt(2) != nil,  // signal_chroma_format
              reader.readUInt(2) != nil   // signal_full_range_flag
        else {
            return nil
        }

        guard (8...16).contains(signalBitDepth),
              (0...2).contains(signalColorSpace)
        else {
            return nil
        }

        // Validate matrix sanity: ycc_to_rgb column 0 (luma/intensity weights) ~1.0,
        // offsets in [0, 1], and rgb_to_lms row sums ~1.0.
        guard yccCoefs[0] >= 0.5 && yccCoefs[0] <= 2.0,
              yccCoefs[3] >= 0.5 && yccCoefs[3] <= 2.0,
              yccCoefs[6] >= 0.5 && yccCoefs[6] <= 2.0
        else {
            return nil
        }
        for offset in yccOffsets where !offset.isFinite || offset < -0.1 || offset > 1.1 {
            return nil
        }
        for row in 0..<3 {
            let rowSum = rgbToLmsCoefs[row * 3] + rgbToLmsCoefs[row * 3 + 1] + rgbToLmsCoefs[row * 3 + 2]
            guard rowSum.isFinite && rowSum >= 0.80 && rowSum <= 1.20 else {
                return nil
            }
        }

        let matrices = DolbyVisionColorMatrices(
            yccToRgbMatrix: yccCoefs,
            yccToRgbOffset: yccOffsets,
            rgbToLmsMatrix: rgbToLmsCoefs,
            isFromRpu: true
        )
        return (matrices, signalColorSpace)
    }

    // MARK: - Low-Level Big-Endian & Bitstream Readers

    private static func readUInt32BE(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        (UInt32(bytes[offset]) << 24)
            | (UInt32(bytes[offset + 1]) << 16)
            | (UInt32(bytes[offset + 2]) << 8)
            | UInt32(bytes[offset + 3])
    }

    private static func readUInt64BE(_ bytes: [UInt8], at offset: Int) -> UInt64 {
        (UInt64(readUInt32BE(bytes, at: offset)) << 32)
            | UInt64(readUInt32BE(bytes, at: offset + 4))
    }

    private static func readBigEndianUInt(_ bytes: [UInt8], start: Int, length: Int) -> UInt64 {
        var value: UInt64 = 0
        for i in 0..<min(length, 8) {
            value = (value << 8) | UInt64(bytes[start + i])
        }
        return value
    }

    private struct BitReader {
        private let bytes: [UInt8]
        private var bitOffset: Int = 0
        private var totalBits: Int { bytes.count * 8 }

        init(bytes: [UInt8]) {
            self.bytes = bytes
        }

        mutating func readBit() -> Bool? {
            guard bitOffset < totalBits else { return nil }
            let byteIdx = bitOffset >> 3
            let shift = 7 - (bitOffset & 7)
            bitOffset += 1
            return ((bytes[byteIdx] >> shift) & 1) != 0
        }

        mutating func readUInt(_ count: Int) -> Int? {
            guard count >= 0, count <= 31, bitOffset + count <= totalBits else { return nil }
            var result = 0
            for _ in 0..<count {
                let byteIdx = bitOffset >> 3
                let shift = 7 - (bitOffset & 7)
                result = (result << 1) | Int((bytes[byteIdx] >> shift) & 1)
                bitOffset += 1
            }
            return result
        }

        mutating func readUInt32() -> UInt32? {
            guard bitOffset + 32 <= totalBits else { return nil }
            var result: UInt32 = 0
            for _ in 0..<32 {
                let byteIdx = bitOffset >> 3
                let shift = 7 - (bitOffset & 7)
                result = (result << 1) | UInt32((bytes[byteIdx] >> shift) & 1)
                bitOffset += 1
            }
            return result
        }

        mutating func readSignedInt16() -> Int16? {
            guard let u = readUInt(16) else { return nil }
            return Int16(bitPattern: UInt16(u & 0xFFFF))
        }

        mutating func skipBits(_ count: Int) -> Bool {
            guard count >= 0, bitOffset + count <= totalBits else { return false }
            bitOffset += count
            return true
        }

        mutating func readUE() -> Int? {
            var leadingZeros = 0
            while leadingZeros < 24 {
                guard let bit = readBit() else { return nil }
                if bit { break }
                leadingZeros += 1
            }
            if leadingZeros >= 24 { return nil }
            if leadingZeros == 0 { return 0 }
            guard let suffix = readUInt(leadingZeros) else { return nil }
            return ((1 << leadingZeros) - 1) + suffix
        }

        mutating func readSE() -> Int? {
            guard let codeNum = readUE() else { return nil }
            if codeNum == 0 { return 0 }
            let mag = (codeNum + 1) >> 1
            return (codeNum & 1) == 1 ? mag : -mag
        }
    }
}

// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import CryptoKit
import Foundation

/// Device thermal pressure state mapped from `ProcessInfo.ThermalState`.
public enum IosThermalState: Int, Codable, CaseIterable, Hashable, Sendable {
    case nominal = 0
    case fair = 1
    case serious = 2
    case critical = 3

    public var isElevated: Bool {
        rawValue >= IosThermalState.fair.rawValue
    }

    public var isThrottled: Bool {
        self == .serious || self == .critical
    }

    public var labelZh: String {
        switch self {
        case .nominal: return "正常"
        case .fair: return "轻微升温"
        case .serious: return "严重发热"
        case .critical: return "临界高温"
        }
    }

    public static func from(_ state: ProcessInfo.ThermalState) -> IosThermalState {
        switch state {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return .nominal
        }
    }
}

/// RAM-tiered libmpv demuxer cache sizing resolving the default 33 MiB mobile buffer bottleneck.
public enum IosRamBufferTier: String, CaseIterable, Hashable, Sendable {
    case standardUnder6Gb
    case high6GbPlusDefault
    case high6GbPlusLarge
    case liveLean

    public var maxBytes: Int {
        switch self {
        case .standardUnder6Gb: return 67_108_864 // 64 MiB
        case .high6GbPlusDefault: return 134_217_728 // 128 MiB
        case .high6GbPlusLarge: return 268_435_456 // 256 MiB
        case .liveLean: return 16_777_216 // 16 MiB
        }
    }

    public var maxBackBytes: Int {
        switch self {
        case .standardUnder6Gb: return 16_777_216 // 16 MiB
        case .high6GbPlusDefault: return 33_554_432 // 32 MiB
        case .high6GbPlusLarge: return 67_108_864 // 64 MiB
        case .liveLean: return 4_194_304 // 4 MiB
        }
    }

    public var readaheadSecs: Int {
        switch self {
        case .standardUnder6Gb: return 30
        case .high6GbPlusDefault: return 60
        case .high6GbPlusLarge: return 90
        case .liveLean: return 5
        }
    }
}

/// Builds iOS-tuned libmpv properties for 4K/10-bit NV12 zero-copy VideoToolbox decoding,
/// RAM-tiered demuxer buffering, HDR tone mapping, thermal backoff, and 4-tier vocal loudness.
public enum IosMpvProfile {
    /// ~5.2 GiB threshold cleanly separating 6 GB+ devices (~5.5-5.9 GiB reported) from 4 GB devices (~3.6-3.9 GiB).
    public static let highRamPhysicalBytesThreshold: UInt64 = 5_583_457_485

    public static func isHighRamDevice(_ physicalMemoryBytes: UInt64?) -> Bool {
        guard let bytes = physicalMemoryBytes, bytes > 0 else { return false }
        return bytes >= highRamPhysicalBytesThreshold
    }

    public static func resolveBufferTier(
        physicalMemoryBytes: UInt64? = nil,
        largeBuffer: Bool = false,
        isLive: Bool = false
    ) -> IosRamBufferTier {
        if isLive { return .liveLean }
        if isHighRamDevice(physicalMemoryBytes) {
            return largeBuffer ? .high6GbPlusLarge : .high6GbPlusDefault
        }
        return .standardUnder6Gb
    }

    /// Activates low-power thermal mode (`hdr-compute-peak=no`, `dither-depth=no`, `video-sync=audio`)
    /// when thermal state reaches `.fair` or higher, or on legacy iOS < 16.
    public static func shouldUseLowPowerThermalMode(
        thermalState: IosThermalState = .nominal,
        iosMajorVersion: Int = 0
    ) -> Bool {
        if thermalState.isElevated { return true }
        if iosMajorVersion > 0 && iosMajorVersion < 16 { return true }
        return false
    }

    public static func buildVocalLoudnessProperties(_ preset: VocalLoudnessPreset) -> [String: String] {
        [
            "volume-max": "\(preset.volumeMax)",
            "af": preset.audioFilter,
        ]
    }

    public static func buildMpvProperties(
        physicalMemoryBytes: UInt64? = nil,
        largeBuffer: Bool = false,
        isLive: Bool = false,
        hdrToneMapping: IosHdrToneMappingMode = .auto,
        vocalLoudness: VocalLoudnessPreset = .off,
        hwdec: String = "videotoolbox",
        lowPowerThermalMode: Bool = false
    ) -> [String: String] {
        let tier = resolveBufferTier(
            physicalMemoryBytes: physicalMemoryBytes,
            largeBuffer: largeBuffer,
            isLive: isLive
        )
        var props: [String: String] = [
            "cache": "yes",
            "cache-on-disk": "no",
            "hwdec": hwdec,
            "hwdec-image-format": "nv12",
            "vd-lavc-threads": "0",
            "vd-lavc-dr": "yes",
            "framedrop": "vo",
            "demuxer-max-bytes": "\(tier.maxBytes)",
            "demuxer-max-back-bytes": "\(tier.maxBackBytes)",
            "demuxer-readahead-secs": "\(tier.readaheadSecs)",
            "hr-seek": "yes",
            "sub-ass-override": "scale",
            "tone-mapping": hdrToneMapping.mpvToneMapping,
            "hdr-compute-peak": lowPowerThermalMode ? "no" : hdrToneMapping.computePeak,
            "gamut-mapping-mode": "perceptual",
            "dither-depth": lowPowerThermalMode ? "no" : "auto",
            "target-colorspace-hint": "yes",
        ]
        if lowPowerThermalMode {
            props["video-sync"] = "audio"
        }
        for (k, v) in buildVocalLoudnessProperties(vocalLoudness) {
            props[k] = v
        }
        return props
    }
}

/// Manages SHA-256 integrity verification and thermal throttling guard for bundled
/// `bloc97/Anime4K v4.0.1` GLSL shaders (`Anime4K_Upscale_CNN_x2_S.glsl` single-pass tier on iOS).
public enum Anime4kShaderManager {
    public static let upstreamTag = "v4.0.1"
    public static let iosSinglePassShaderFile = "Anime4K_Upscale_CNN_x2_S.glsl"

    /// Pinned SHA-256 digests matching `flutter/assets/shaders/anime4k/manifest.json`.
    public static let expectedShaderSha256: [String: String] = [
        "Anime4K_Clamp_Highlights.glsl":
            "8c5fb67c76bed3021f8a27b050c3b97a6ac1b284f9ce91c04189015c354c0217",
        "Anime4K_Restore_CNN_S.glsl":
            "97c24dc370ab300c108bfaa09db7f175aeff343674842c299cf3940a3d330427",
        "Anime4K_Restore_CNN_M.glsl":
            "67ea3ed26539e8de3b7d307688535d2ff17e8d147e11dda0247da7770dbecf41",
        "Anime4K_Restore_CNN_VL.glsl":
            "35036722733305cd4d4e57660b883bbe2569ba2914033c254327107d7b77e35e",
        "Anime4K_Upscale_CNN_x2_S.glsl":
            "4c53ec2e287908f7ee7bcb266b0170421626d663576468b7d7dafc62962649a4",
        "Anime4K_Upscale_CNN_x2_M.glsl":
            "716e02098a68f0d648761f2b96b4dd139e1cb09b174bb369fca3aa34328fff7e",
    ]

    public static func isAllowed(thermalState: IosThermalState) -> Bool {
        !thermalState.isThrottled
    }

    public static func shouldShowUltraHdWarning(videoHeight: Int) -> Bool {
        videoHeight > 1080
    }

    public static func verifyShaderIntegrity(fileName: String, data: Data) -> Bool {
        guard let expected = expectedShaderSha256[fileName], !data.isEmpty else { return false }
        let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return actual == expected
    }

    public static func candidateShaderDirectories() -> [URL] {
        var dirs: [URL] = []
        #if SWIFT_PACKAGE
        if let resUrl = Bundle.module.resourceURL {
            dirs.append(resUrl.appendingPathComponent("shaders/anime4k", isDirectory: true))
            dirs.append(resUrl.appendingPathComponent("anime4k", isDirectory: true))
        }
        #endif
        if let mainRes = Bundle.main.resourceURL {
            dirs.append(mainRes.appendingPathComponent("shaders/anime4k", isDirectory: true))
            dirs.append(mainRes.appendingPathComponent("anime4k", isDirectory: true))
        }
        let coreRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        dirs.append(coreRoot.appendingPathComponent("Resources/shaders/anime4k", isDirectory: true))
        let repoRoot = coreRoot
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        dirs.append(repoRoot.appendingPathComponent("flutter/assets/shaders/anime4k", isDirectory: true))
        return dirs
    }

    /// Resolves and verifies the SHA-256 digest of a bundled Anime4K GLSL shader file.
    /// Throws when throttled (`serious`/`critical`), missing, or integrity check fails.
    public static func resolveVerifiedShaderPath(
        fileName: String = iosSinglePassShaderFile,
        searchDirectories: [URL]? = nil,
        thermalState: IosThermalState = .nominal
    ) throws -> URL {
        guard isAllowed(thermalState: thermalState) else {
            throw MarcoError.unsupported("设备发热达到 \(thermalState.labelZh)，已自动暂停 Anime4K 超分着色器")
        }
        guard expectedShaderSha256[fileName] != nil else {
            throw MarcoError.invalidFormat("未知的 Anime4K 着色器文件：\(fileName)")
        }
        let dirs = searchDirectories ?? candidateShaderDirectories()
        var foundTampered = false
        for dir in dirs {
            let candidate = dir.appendingPathComponent(fileName)
            guard FileManager.default.fileExists(atPath: candidate.path),
                  let data = try? Data(contentsOf: candidate)
            else { continue }
            if verifyShaderIntegrity(fileName: fileName, data: data) {
                return candidate
            }
            foundTampered = true
        }
        if foundTampered {
            throw MarcoError.invalidFormat("Anime4K 着色器 SHA-256 完整性校验失败：\(fileName)")
        }
        throw MarcoError.storageError("未找到内置 Anime4K 着色器资源：\(fileName)")
    }

    /// Returns the verified single-pass shader path for iOS `libmpv` `glsl-shaders`, or `nil`
    /// if thermally throttled or unavailable.
    public static func resolveIosLightweightShaderChain(
        searchDirectories: [URL]? = nil,
        thermalState: IosThermalState = .nominal
    ) -> String? {
        guard let url = try? resolveVerifiedShaderPath(
            fileName: iosSinglePassShaderFile,
            searchDirectories: searchDirectories,
            thermalState: thermalState
        ) else {
            return nil
        }
        return url.path
    }
}

// MARK: - AVPlayer vs libmpv Static Precheck & Engine Selector

public struct IosAvPlayerPrecheckResult: Equatable, Sendable {
    public let supported: Bool
    public let reason: String?
    public let detectedExtension: String?

    public init(supported: Bool, reason: String? = nil, detectedExtension: String? = nil) {
        self.supported = supported
        self.reason = reason
        self.detectedExtension = detectedExtension
    }
}

public struct IosPlaybackEngineDecision: Equatable, Sendable {
    public let engine: IosPlaybackEngineMode
    public let reason: String
    public let fellBackFromPreferred: Bool

    public init(engine: IosPlaybackEngineMode, reason: String, fellBackFromPreferred: Bool = false) {
        self.engine = engine
        self.reason = reason
        self.fellBackFromPreferred = fellBackFromPreferred
    }
}

/// Deterministic playback kernel router deciding between Apple native `AVPlayer` (low-power
/// VideoToolbox, native Dolby Vision, PiP, AirPlay 2) and `libmpv` (MKV/FLV/TS/RTSP/ASS/PGS).
public enum IosPlaybackEngineSelector {
    public static let incompatibleSchemes: Set<String> = [
        "rtsp", "rtsps", "rtmp", "rtmps", "rtp", "udp", "mms", "mmsh", "mmst", "igmp",
    ]

    public static let incompatibleContainers: Set<String> = [
        ".mkv", ".flv", ".avi", ".wmv", ".rmvb", ".rm", ".webm", ".vob",
        ".ogv", ".divx", ".asf", ".3gp", ".smil", ".ts", ".m2ts", ".mts",
        ".mpeg", ".mpg", ".mxf", ".iso",
    ]

    public static let incompatibleSubtitles: Set<String> = [
        ".ass", ".ssa", ".sup", ".pgs", ".idx", ".sub",
    ]

    public static func precheckAvPlayer(
        url rawUrl: String,
        episodeName: String = "",
        subtitleUrl: String = ""
    ) -> IosAvPlayerPrecheckResult {
        let trimmedUrl = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if let parsed = URL(string: trimmedUrl), let scheme = parsed.scheme?.lowercased() {
            if incompatibleSchemes.contains(scheme) {
                return IosAvPlayerPrecheckResult(
                    supported: false,
                    reason: "AVPlayer 不支持 \(scheme.uppercased()) 流媒体协议，切换至 libmpv",
                    detectedExtension: scheme
                )
            }
            let pathLower = parsed.path.lowercased()
            for ext in incompatibleContainers where pathLower.hasSuffix(ext) {
                return IosAvPlayerPrecheckResult(
                    supported: false,
                    reason: "AVPlayer 不支持 \(ext.uppercased()) 容器格式，切换至 libmpv",
                    detectedExtension: ext
                )
            }
        }

        let epLower = episodeName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for ext in incompatibleContainers where epLower.hasSuffix(ext) {
            return IosAvPlayerPrecheckResult(
                supported: false,
                reason: "分集文件为 \(ext.uppercased()) 容器格式，切换至 libmpv",
                detectedExtension: ext
            )
        }

        let subLower = subtitleUrl.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !subLower.isEmpty {
            let cleanSubPath = URL(string: subLower)?.path.lowercased() ?? subLower
            for ext in incompatibleSubtitles where cleanSubPath.hasSuffix(ext) {
                return IosAvPlayerPrecheckResult(
                    supported: false,
                    reason: "外挂 \(ext.uppercased()) 特效/图形字幕需要 libmpv 渲染",
                    detectedExtension: ext
                )
            }
        }

        return IosAvPlayerPrecheckResult(supported: true)
    }

    public static func selectEngine(
        preferredMode: IosPlaybackEngineMode,
        url: String,
        episodeName: String = "",
        lineName: String = "",
        videoTitle: String = "",
        videoRemarks: String = "",
        subtitleUrl: String = "",
        isLive: Bool = false,
        mpvAvailable: Bool = MarcoBuildCapabilities.hasMpv
    ) -> IosPlaybackEngineDecision {
        let precheck = precheckAvPlayer(url: url, episodeName: episodeName, subtitleUrl: subtitleUrl)

        if preferredMode == .mpv {
            if mpvAvailable {
                return IosPlaybackEngineDecision(engine: .mpv, reason: "用户首选用 libmpv 全能内核")
            }
            return IosPlaybackEngineDecision(
                engine: .avplayer,
                reason: "当前轻量构建未链接 libmpv，回退至 Apple AVPlayer",
                fellBackFromPreferred: true
            )
        }

        if !precheck.supported {
            if mpvAvailable {
                return IosPlaybackEngineDecision(
                    engine: .mpv,
                    reason: precheck.reason ?? "AVPlayer 不支持当前格式，自动回退至 libmpv",
                    fellBackFromPreferred: true
                )
            }
            return IosPlaybackEngineDecision(
                engine: .avplayer,
                reason: "检测到 \(precheck.detectedExtension ?? "非原生容器") 但未链接 libmpv，继续尝试 AVPlayer"
            )
        }

        if EpisodeScraperService.isLikelyDolbyVision(
            url: url,
            episodeName: episodeName,
            lineName: lineName,
            videoTitle: videoTitle,
            videoRemarks: videoRemarks
        ) {
            return IosPlaybackEngineDecision(
                engine: .avplayer,
                reason: "杜比视界兼容封装优先使用 Apple AVPlayer 硬件渲染"
            )
        }

        return IosPlaybackEngineDecision(
            engine: .avplayer,
            reason: isLive ? "直播流优先使用低功耗 Apple AVPlayer" : "原生封装优先使用低功耗 Apple AVPlayer"
        )
    }
}

// MARK: - Hardware & Stream Adaptive Playback AutoTuner

/// Pure-Swift snapshot of current device hardware, display EDR capability, thermal pressure,
/// and power mode used by `AdaptivePlaybackAutoTuner`.
public struct DeviceHardwareProfile: Equatable, Sendable {
    /// Device RAM tier classifying Apple mobile hardware into 4GB, 6GB, and 8GB+ profiles.
    public enum RamClass: String, CaseIterable, Equatable, Hashable, Sendable {
        case compact4Gb
        case standard6Gb
        case pro8GbPlus
    }

    /// ~5.2 GiB threshold separating 4 GB devices from 6 GB devices.
    public static let standard6GbBytesThreshold: UInt64 = 5_583_457_485

    /// ~7.2 GiB threshold separating 6 GB devices from 8 GB+ Pro / iPad Pro devices.
    public static let pro8GbBytesThreshold: UInt64 = 7_730_941_132

    public let physicalMemoryBytes: UInt64
    public let maxPotentialEdrHeadroom: Double
    public let thermalState: IosThermalState
    public let isLowPowerModeEnabled: Bool
    public let processorCount: Int
    public let iosMajorVersion: Int

    public init(
        physicalMemoryBytes: UInt64,
        maxPotentialEdrHeadroom: Double = 1.0,
        thermalState: IosThermalState = .nominal,
        isLowPowerModeEnabled: Bool = false,
        processorCount: Int = 6,
        iosMajorVersion: Int = 17
    ) {
        self.physicalMemoryBytes = physicalMemoryBytes
        self.maxPotentialEdrHeadroom = maxPotentialEdrHeadroom
        self.thermalState = thermalState
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.processorCount = processorCount
        self.iosMajorVersion = iosMajorVersion
    }

    public var ramClass: RamClass {
        if physicalMemoryBytes < Self.standard6GbBytesThreshold {
            return .compact4Gb
        }
        if physicalMemoryBytes < Self.pro8GbBytesThreshold {
            return .standard6Gb
        }
        return .pro8GbPlus
    }

    public var supportsHighEdr: Bool {
        maxPotentialEdrHeadroom >= 1.8
    }

    public static func current(maxPotentialEdrHeadroom: Double = 1.0) -> DeviceHardwareProfile {
        let info = ProcessInfo.processInfo
        let sanitizedEdr = maxPotentialEdrHeadroom.isFinite ? max(1.0, maxPotentialEdrHeadroom) : 1.0
        return DeviceHardwareProfile(
            physicalMemoryBytes: info.physicalMemory,
            maxPotentialEdrHeadroom: sanitizedEdr,
            thermalState: IosThermalState.from(info.thermalState),
            isLowPowerModeEnabled: info.isLowPowerModeEnabled,
            processorCount: max(1, info.processorCount),
            iosMajorVersion: info.operatingSystemVersion.majorVersion
        )
    }
}

/// Stream container, protocol, netdisk source, subtitle, and HDR feature profile extracted
/// purely from playback metadata without performing network I/O.
public struct StreamFeatureProfile: Equatable, Sendable {
    public let url: String
    public let episodeName: String
    public let lineName: String
    public let videoTitle: String
    public let videoRemarks: String
    public let subtitleUrl: String
    public let isLive: Bool

    public init(
        url: String,
        episodeName: String = "",
        lineName: String = "",
        videoTitle: String = "",
        videoRemarks: String = "",
        subtitleUrl: String = "",
        isLive: Bool = false
    ) {
        self.url = url
        self.episodeName = episodeName
        self.lineName = lineName
        self.videoTitle = videoTitle
        self.videoRemarks = videoRemarks
        self.subtitleUrl = subtitleUrl
        self.isLive = isLive
    }

    private static let customNetdiskSchemes: Set<String> = [
        "mmquark", "mm115", "mmcloud", "mmwogg", "mmcloudlib",
    ]

    private static let netdiskUrlMarkers: [String] = [
        "115.com", "115cdn.com", "anxia.com", "cdnfhnfile",
        "quark.cn", "quark.sm.cn",
        "drive.uc.cn", "fast.uc.cn", ".uc.cn/",
        "alipan.com", "aliyundrive.com", "aliyundrive.net", "aliyunpds.com",
        "pan.xunlei.com", "xunlei.com", "sandai.net",
        "pan.baidu.com", "baidupcs.com",
        "cloud.189.cn", ".189.cn", "ctyunxs.cn",
        "yun.139.com", "caiyun.139.com", "mcloud.139.com", ".139.com",
        "123pan.com", "123pan.cn", "123684.com", "123865.com", "123912.com",
        "mypikpak.com", "pikpak.com", "pikpakdrive.com",
        "guangya",
    ]

    private static let netdiskTextMarkers: [String] = [
        "夸克", "夸父", "优汐", "阿里云盘", "阿里盘", "阿狸", "迅雷",
        "百度网盘", "百度云", "嘟嘟", "光鸭", "天翼", "移动云盘", "和彩云",
        "123云盘", "123盘", "网盘", "云盘",
        "115网盘", "115云盘", "115盘", "115原画", "115原盘", "115直连", "115分享",
    ]

    private static let netdiskLineMarkers: [String] = [
        "阿里", "百度",
    ]

    private static let highBitrateSubstrings: [String] = [
        "原盘", "原画", "蓝光原盘", "杜比", "高码", "超高清",
        "remux", "bdmv", "bluray", "blu-ray", "bdrip",
        "hdr10", "truehd", "atmos", "dts-hd", "dtshd", "dolby",
    ]

    private static let remuxContainerExtensions: [String] = [
        ".mkv", ".m2ts", ".mts", ".iso",
    ]

    private static let appleNativeExtensions: [String] = [
        ".m3u8", ".mp4", ".mov", ".m4v",
    ]

    private static let netdiskAsciiTokenRegex = try! NSRegularExpression(
        pattern: #"(?<![a-z0-9])(?:quark|xunlei|baidu|guangya|tianyi|yidong|pan123|123pan|pikpak|alipan|aliyundrive|aliyunpds)(?![a-z0-9])"#,
        options: [.caseInsensitive]
    )

    private static let netdiskLineShortTokenRegex = try! NSRegularExpression(
        pattern: #"(?<![a-z0-9])(?:115|uc|ali)(?![a-z0-9])"#,
        options: [.caseInsensitive]
    )

    private static let netdisk115MetaRegex = try! NSRegularExpression(
        pattern: #"(?<![a-z0-9第集话期#])115(?![a-z0-9集话期章])"#,
        options: [.caseInsensitive]
    )

    private static let highBitrateTokenRegex = try! NSRegularExpression(
        pattern: #"(?<![a-z0-9])(?:4k|2160p|uhd|hdr|dovi|dvhe|dvh1|dv|10bit|flac|60fps)(?![a-z0-9])"#,
        options: [.caseInsensitive]
    )

    private static let remuxKeywordRegex = try! NSRegularExpression(
        pattern: #"(?:原盘|(?<![a-z0-9])(?:remux|bdmv|bluray|blu-ray)(?![a-z0-9]))"#,
        options: [.caseInsensitive]
    )

    private static let remuxExtensionRegex = try! NSRegularExpression(
        pattern: #"\.(?:mkv|m2ts|mts|iso)(?:$|[?&#\s\]）\)])"#,
        options: [.caseInsensitive]
    )

    private static let liveLegacyExtensionRegex = try! NSRegularExpression(
        pattern: #"\.(?:flv|ts)(?:$|[?&#\s\]）\)])"#,
        options: [.caseInsensitive]
    )

    private static let styledSubtitleExtensionRegex = try! NSRegularExpression(
        pattern: #"\.(?:ass|ssa|sup|pgs|idx|sub)(?:$|[?&#\s\]）\)])"#,
        options: [.caseInsensitive]
    )

    private static let styledSubtitleKeywordRegex = try! NSRegularExpression(
        pattern: #"(?:特效字幕|图形字幕|vobsub|(?<![a-z0-9])(?:ass|ssa|pgs|sup)(?![a-z0-9]))"#,
        options: [.caseInsensitive]
    )

    private static let dolbyVisionTokenRegex = try! NSRegularExpression(
        pattern: #"(?:杜比视界|dolby[\s._\-]*vision|(?<![a-z0-9])(?:dovi|dvhe|dvh1|dv)(?![a-z0-9]))"#,
        options: [.caseInsensitive]
    )

    private static let appleNativeExtensionRegex = try! NSRegularExpression(
        pattern: #"\.(?:m3u8|mp4|mov|m4v)(?:$|[?&#\s\]）\)])"#,
        options: [.caseInsensitive]
    )

    private static let dashManifestExtensionRegex = try! NSRegularExpression(
        pattern: #"\.mpd(?:$|[?&#\s\]）\)])"#,
        options: [.caseInsensitive]
    )

    private static func matches(_ regex: NSRegularExpression, in text: String) -> Bool {
        guard !text.isEmpty else { return false }
        return regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private var trimmedUrl: String {
        url.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var lowerUrl: String {
        trimmedUrl.lowercased()
    }

    private var decodedLowerUrl: String {
        (trimmedUrl.removingPercentEncoding ?? trimmedUrl).lowercased()
    }

    private var parsedUrl: URL? {
        if let direct = URL(string: trimmedUrl) {
            return direct
        }
        if let encoded = trimmedUrl.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) {
            return URL(string: encoded)
        }
        return nil
    }

    private var urlSchemeLower: String? {
        if let scheme = parsedUrl?.scheme?.lowercased(), !scheme.isEmpty {
            return scheme
        }
        if let range = lowerUrl.range(of: "://") {
            let prefix = String(lowerUrl[..<range.lowerBound])
            if !prefix.isEmpty, prefix.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "+" || $0 == "-" || $0 == "." }) {
                return prefix
            }
        }
        return nil
    }

    private var urlPathLower: String {
        if let parsed = parsedUrl {
            return parsed.path.lowercased()
        }
        let withoutFragment = lowerUrl.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? lowerUrl
        let withoutQuery = withoutFragment.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? withoutFragment
        if let schemeRange = withoutQuery.range(of: "://") {
            let afterScheme = withoutQuery[schemeRange.upperBound...]
            if let slash = afterScheme.firstIndex(of: "/") {
                return String(afterScheme[slash...])
            }
            return ""
        }
        return withoutQuery
    }

    private var urlPathAndQueryLower: String {
        let dec = decodedLowerUrl
        if let schemeRange = dec.range(of: "://") {
            let afterScheme = dec[schemeRange.upperBound...]
            if let splitIndex = afterScheme.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) {
                return String(afterScheme[splitIndex...])
            }
            return ""
        }
        return dec
    }

    private var hasCustomNetdiskScheme: Bool {
        guard let scheme = urlSchemeLower else { return false }
        return Self.customNetdiskSchemes.contains(scheme)
    }

    /// True when URL or metadata indicates a netdisk / cloud drive source (115, Quark, UC, Ali,
    /// Xunlei, Baidu, Guangya, Tianyi, Yidong, 123Pan, PikPak).
    public var isNetdiskSource: Bool {
        if hasCustomNetdiskScheme { return true }
        let decUrl = decodedLowerUrl
        if Self.netdiskUrlMarkers.contains(where: { decUrl.contains($0) }) {
            return true
        }
        let lineLower = lineName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if Self.netdiskLineMarkers.contains(where: { lineLower.contains($0) }) {
            return true
        }
        if Self.matches(Self.netdiskLineShortTokenRegex, in: lineLower) {
            return true
        }
        let metaText = "\(lineName) \(episodeName) \(videoTitle) \(videoRemarks)"
        if Self.matches(Self.netdisk115MetaRegex, in: metaText) {
            return true
        }
        let combinedMeta = "\(metaText) \(decUrl)".lowercased()
        if Self.netdiskTextMarkers.contains(where: { combinedMeta.contains($0) }) {
            return true
        }
        return Self.matches(Self.netdiskAsciiTokenRegex, in: combinedMeta)
    }

    private var hasHighBitrateIndicator: Bool {
        if isRemuxOrHighBitrateContainer { return true }
        let combined = "\(lineName) \(episodeName) \(videoTitle) \(videoRemarks) \(urlPathAndQueryLower)".lowercased()
        if Self.highBitrateSubstrings.contains(where: { combined.contains($0) }) {
            return true
        }
        return Self.matches(Self.highBitrateTokenRegex, in: combined)
    }

    /// True when the stream originates from a custom netdisk scheme (`mmquark://`, `mm115://`,
    /// `mmcloud://`, `mmwogg://`) or a netdisk/cloud source paired with high-bitrate / 4K /
    /// original-disc / HDR / Dolby indicators.
    public var isNetdiskHighBitrateSource: Bool {
        if hasCustomNetdiskScheme { return true }
        return isNetdiskSource && hasHighBitrateIndicator
    }

    /// True when URL, episode, line, or remarks indicate `.mkv`, `.m2ts`, `.mts`, `.iso`,
    /// `remux`, `bdmv`, `bluray`, or original disc packaging.
    public var isRemuxOrHighBitrateContainer: Bool {
        let pathLower = urlPathLower
        let pathAndQuery = urlPathAndQueryLower
        let epLower = episodeName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for ext in Self.remuxContainerExtensions {
            if pathLower.hasSuffix(ext) || epLower.hasSuffix(ext) {
                return true
            }
        }
        if Self.matches(Self.remuxExtensionRegex, in: pathAndQuery)
            || Self.matches(Self.remuxExtensionRegex, in: epLower)
        {
            return true
        }
        let combined = "\(pathAndQuery) \(episodeName) \(lineName) \(videoRemarks)"
        return Self.matches(Self.remuxKeywordRegex, in: combined)
    }

    /// True when URL or episode indicates legacy live transport or container formats
    /// (`.flv`, `.ts`, `rtmp://`, `rtsp://`, `mms://`, `udp://`, etc.).
    public var isLiveLegacyContainer: Bool {
        if let scheme = urlSchemeLower, IosPlaybackEngineSelector.incompatibleSchemes.contains(scheme) {
            return true
        }
        let pathLower = urlPathLower
        let pathAndQuery = urlPathAndQueryLower
        let epLower = episodeName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if pathLower.hasSuffix(".flv") || pathLower.hasSuffix(".ts")
            || epLower.hasSuffix(".flv") || epLower.hasSuffix(".ts")
        {
            return true
        }
        return Self.matches(Self.liveLegacyExtensionRegex, in: pathAndQuery)
            || Self.matches(Self.liveLegacyExtensionRegex, in: epLower)
    }

    /// True when an external subtitle uses `.ass`/`.ssa`/`.sup`/`.pgs`/`.idx`/`.sub` or
    /// episode/remarks explicitly indicate embedded ASS/PGS styled or bitmap subtitles.
    public var hasStyledOrBitmapSubtitle: Bool {
        let subTrimmed = subtitleUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !subTrimmed.isEmpty {
            let subLower = subTrimmed.lowercased()
            let subDecoded = (subTrimmed.removingPercentEncoding ?? subTrimmed).lowercased()
            let subPath = URL(string: subLower)?.path.lowercased() ?? subLower
            for ext in IosPlaybackEngineSelector.incompatibleSubtitles where subPath.hasSuffix(ext) {
                return true
            }
            if Self.matches(Self.styledSubtitleExtensionRegex, in: subDecoded) {
                return true
            }
        }
        let subtitleMeta = "\(episodeName) \(videoRemarks)"
        return Self.matches(Self.styledSubtitleKeywordRegex, in: subtitleMeta)
    }

    /// True when URL or metadata cleanly identifies Dolby Vision (`dvh1`, `dvhe`, `DoVi`,
    /// `Dolby Vision`, `杜比视界`, or token-bounded `DV`).
    public var isLikelyDolbyVision: Bool {
        if EpisodeScraperService.isLikelyDolbyVision(
            url: url,
            episodeName: episodeName,
            lineName: lineName,
            videoTitle: videoTitle,
            videoRemarks: videoRemarks
        ) {
            return true
        }
        let combined = "\(episodeName) \(lineName) \(videoTitle) \(videoRemarks) \(urlPathAndQueryLower)"
        return Self.matches(Self.dolbyVisionTokenRegex, in: combined)
    }

    fileprivate var isDashManifest: Bool {
        urlPathLower.hasSuffix(".mpd") || Self.matches(Self.dashManifestExtensionRegex, in: urlPathAndQueryLower)
    }

    /// True when the stream uses an Apple-native container (`.m3u8`, `.mp4`, `.mov`, `.m4v`)
    /// over a standard HTTP(S)/file URL without incompatible containers, legacy schemes,
    /// styled/bitmap subtitles, or high-bitrate netdisk/remux sources.
    public var isAppleNativeFriendly: Bool {
        if isNetdiskHighBitrateSource
            || isRemuxOrHighBitrateContainer
            || isLiveLegacyContainer
            || hasStyledOrBitmapSubtitle
            || isDashManifest
        {
            return false
        }
        let precheck = IosPlaybackEngineSelector.precheckAvPlayer(
            url: url,
            episodeName: episodeName,
            subtitleUrl: subtitleUrl
        )
        guard precheck.supported else { return false }

        if let scheme = urlSchemeLower,
           scheme != "http" && scheme != "https" && scheme != "file"
        {
            return false
        }

        let pathLower = urlPathLower
        let pathAndQuery = urlPathAndQueryLower
        let epLower = episodeName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for ext in Self.appleNativeExtensions {
            if pathLower.hasSuffix(ext) || epLower.hasSuffix(ext) {
                return true
            }
        }
        return Self.matches(Self.appleNativeExtensionRegex, in: pathAndQuery)
            || Self.matches(Self.appleNativeExtensionRegex, in: epLower)
    }
}

/// Complete, immutable playback strategy output from `AdaptivePlaybackAutoTuner`.
public struct AdaptivePlaybackPlan: Equatable, Sendable {
    public let engine: IosPlaybackEngineMode
    public let isAutoSelected: Bool
    public let avPreferredForwardBufferSeconds: Double
    public let mpvCacheMaxMiB: Int
    public let mpvCacheBackMiB: Int
    public let mpvHwdec: String
    public let mpvHwdecImageFormat: String
    public let effectiveToneMapping: IosHdrToneMappingMode
    public let thermalDowngradeActive: Bool
    public let strategyBadge: String
    public let reason: String
    public let mpvProperties: [String: String]

    public init(
        engine: IosPlaybackEngineMode,
        isAutoSelected: Bool,
        avPreferredForwardBufferSeconds: Double,
        mpvCacheMaxMiB: Int,
        mpvCacheBackMiB: Int,
        mpvHwdec: String = "videotoolbox",
        mpvHwdecImageFormat: String = "nv12",
        effectiveToneMapping: IosHdrToneMappingMode,
        thermalDowngradeActive: Bool,
        strategyBadge: String,
        reason: String,
        mpvProperties: [String: String]
    ) {
        self.engine = engine
        self.isAutoSelected = isAutoSelected
        self.avPreferredForwardBufferSeconds = avPreferredForwardBufferSeconds
        self.mpvCacheMaxMiB = mpvCacheMaxMiB
        self.mpvCacheBackMiB = mpvCacheBackMiB
        self.mpvHwdec = mpvHwdec
        self.mpvHwdecImageFormat = mpvHwdecImageFormat
        self.effectiveToneMapping = effectiveToneMapping
        self.thermalDowngradeActive = thermalDowngradeActive
        self.strategyBadge = strategyBadge
        self.reason = reason
        self.mpvProperties = mpvProperties
    }
}

/// Deterministic hardware- and stream-aware playback auto-tuner selecting engine kernel,
/// RAM-tiered buffering, HDR tone mapping, thermal backoff, and libmpv properties.
public enum AdaptivePlaybackAutoTuner {
    public static func buildPlan(
        preferredMode: IosPlaybackEngineMode,
        stream: StreamFeatureProfile,
        hardware: DeviceHardwareProfile,
        preferredToneMapping: IosHdrToneMappingMode = .auto,
        vocalLoudness: VocalLoudnessPreset = .off,
        mpvAvailable: Bool = true
    ) -> AdaptivePlaybackPlan {
        let thermalDowngradeActive = hardware.thermalState.isThrottled || hardware.isLowPowerModeEnabled
        let ramClass = hardware.ramClass

        // 1. RAM-tiered & thermal-aware libmpv demuxer cache sizing
        let mpvCacheMaxMiB: Int
        let mpvReadaheadSecs: Int
        if stream.isLive {
            if thermalDowngradeActive {
                mpvCacheMaxMiB = 16
                mpvReadaheadSecs = 3
            } else {
                switch ramClass {
                case .compact4Gb:
                    mpvCacheMaxMiB = 16
                case .standard6Gb:
                    mpvCacheMaxMiB = 20
                case .pro8GbPlus:
                    mpvCacheMaxMiB = 24
                }
                mpvReadaheadSecs = 5
            }
        } else {
            let baseVodMiB: Int
            let baseReadahead: Int
            switch ramClass {
            case .compact4Gb:
                baseVodMiB = 64
                baseReadahead = 30
            case .standard6Gb:
                baseVodMiB = 160
                baseReadahead = 60
            case .pro8GbPlus:
                baseVodMiB = 320
                baseReadahead = 90
            }
            if thermalDowngradeActive {
                mpvCacheMaxMiB = min(baseVodMiB, 64)
                mpvReadaheadSecs = 20
            } else {
                mpvCacheMaxMiB = baseVodMiB
                mpvReadaheadSecs = baseReadahead
            }
        }
        let mpvCacheBackMiB = max(4, mpvCacheMaxMiB / 4)

        // 2. AVPlayer preferred forward buffer duration
        let avPreferredForwardBufferSeconds: Double
        if stream.isLive {
            avPreferredForwardBufferSeconds = thermalDowngradeActive ? 2.0 : 3.0
        } else {
            let baseVodSeconds: Double
            switch ramClass {
            case .compact4Gb:
                baseVodSeconds = 18.0
            case .standard6Gb:
                baseVodSeconds = 30.0
            case .pro8GbPlus:
                baseVodSeconds = 45.0
            }
            avPreferredForwardBufferSeconds = thermalDowngradeActive ? (baseVodSeconds * 0.5) : baseVodSeconds
        }

        // 3. Dynamic HDR tone-mapping selection
        let effectiveToneMapping: IosHdrToneMappingMode
        if preferredToneMapping == .auto {
            if thermalDowngradeActive {
                effectiveToneMapping = .hable
            } else if hardware.supportsHighEdr {
                effectiveToneMapping = .bt2390
            } else {
                effectiveToneMapping = .bt2446a
            }
        } else {
            effectiveToneMapping = preferredToneMapping
        }

        // 4. Engine selection (preferred MPV vs default automatic smart routing)
        let precheck = IosPlaybackEngineSelector.precheckAvPlayer(
            url: stream.url,
            episodeName: stream.episodeName,
            subtitleUrl: stream.subtitleUrl
        )

        let selectedEngine: IosPlaybackEngineMode
        let isAutoSelected: Bool
        var reason: String

        if preferredMode == .mpv {
            if mpvAvailable {
                selectedEngine = .mpv
                isAutoSelected = false
                reason = stream.isLive
                    ? "用户首选用 libmpv 播放直播流（\(mpvCacheMaxMiB)MiB 缓冲）"
                    : "用户首选用 libmpv 全能内核（\(mpvCacheMaxMiB)MiB 缓冲）"
            } else {
                selectedEngine = .avplayer
                isAutoSelected = true
                reason = "当前构建未链接 libmpv，自动回退至 Apple AVPlayer"
            }
        } else {
            isAutoSelected = true
            let mpvTriggerReason = resolveAutomaticMpvTriggerReason(
                stream: stream,
                precheck: precheck,
                mpvCacheMaxMiB: mpvCacheMaxMiB
            )
            if let triggerReason = mpvTriggerReason {
                if mpvAvailable {
                    selectedEngine = .mpv
                    reason = triggerReason
                } else {
                    selectedEngine = .avplayer
                    reason = "\(triggerReason)（当前构建未链接 libmpv，继续尝试 AVPlayer）"
                }
            } else {
                selectedEngine = .avplayer
                if stream.isLikelyDolbyVision {
                    reason = "杜比视界兼容封装优先使用 Apple AVPlayer 原生硬解与 EDR 渲染"
                } else if stream.isLive {
                    reason = "直播流优先使用低功耗 Apple AVPlayer"
                } else if stream.isAppleNativeFriendly {
                    reason = "Apple 原生兼容封装优先使用低功耗 AVPlayer 硬解"
                } else {
                    reason = "默认使用低功耗 Apple AVPlayer 硬解"
                }
            }
        }

        if thermalDowngradeActive {
            reason += "；已启用温控/低电量降载保护"
        }

        // 5. Crisp HUD strategy badge
        let strategyBadge: String
        if thermalDowngradeActive {
            strategyBadge = "智能·温控降载"
        } else if selectedEngine == .avplayer {
            strategyBadge = stream.isLive ? "智能·直播AV" : "智能·AV硬解"
        } else {
            strategyBadge = stream.isLive ? "智能·直播MPV" : "智能·MPV \(mpvCacheMaxMiB)M"
        }

        // 6. Complete tuned libmpv properties
        let mpvHwdec = "videotoolbox"
        let mpvHwdecImageFormat = "nv12"
        let maxBytes = mpvCacheMaxMiB * 1024 * 1024
        let maxBackBytes = mpvCacheBackMiB * 1024 * 1024

        var mpvProperties: [String: String] = [
            "cache": "yes",
            "cache-on-disk": "no",
            "hwdec": mpvHwdec,
            "hwdec-image-format": mpvHwdecImageFormat,
            "demuxer-max-bytes": "\(maxBytes)",
            "demuxer-max-back-bytes": "\(maxBackBytes)",
            "demuxer-readahead-secs": "\(mpvReadaheadSecs)",
            "vd-lavc-threads": "0",
            "vd-lavc-dr": "yes",
            "framedrop": "vo",
            "hr-seek": "yes",
            "sub-ass-override": "scale",
            "tone-mapping": effectiveToneMapping.mpvToneMapping,
            "hdr-compute-peak": thermalDowngradeActive ? "no" : effectiveToneMapping.computePeak,
            "gamut-mapping-mode": "perceptual",
            "dither-depth": thermalDowngradeActive ? "no" : "auto",
            "target-colorspace-hint": "yes",
        ]
        if thermalDowngradeActive {
            mpvProperties["video-sync"] = "audio"
        }
        for (key, value) in IosMpvProfile.buildVocalLoudnessProperties(vocalLoudness) {
            mpvProperties[key] = value
        }

        return AdaptivePlaybackPlan(
            engine: selectedEngine,
            isAutoSelected: isAutoSelected,
            avPreferredForwardBufferSeconds: avPreferredForwardBufferSeconds,
            mpvCacheMaxMiB: mpvCacheMaxMiB,
            mpvCacheBackMiB: mpvCacheBackMiB,
            mpvHwdec: mpvHwdec,
            mpvHwdecImageFormat: mpvHwdecImageFormat,
            effectiveToneMapping: effectiveToneMapping,
            thermalDowngradeActive: thermalDowngradeActive,
            strategyBadge: strategyBadge,
            reason: reason,
            mpvProperties: mpvProperties
        )
    }

    private static func resolveAutomaticMpvTriggerReason(
        stream: StreamFeatureProfile,
        precheck: IosAvPlayerPrecheckResult,
        mpvCacheMaxMiB: Int
    ) -> String? {
        if stream.isLiveLegacyContainer {
            return "检测到 FLV/TS 或 RTMP/RTSP/MMS/UDP 传统流媒体，自动切换至 libmpv"
        }
        if stream.hasStyledOrBitmapSubtitle {
            return "检测到 ASS/PGS 特效或图形字幕，自动切换至 libmpv 渲染"
        }
        if stream.isRemuxOrHighBitrateContainer {
            return "检测到 MKV/原盘/Remux 高码封装，自动切换至 libmpv（\(mpvCacheMaxMiB)MiB 缓存）"
        }
        if stream.isNetdiskHighBitrateSource {
            return "检测到网盘高码/原画源，自动切换至 libmpv（\(mpvCacheMaxMiB)MiB 缓存）"
        }
        if stream.isDashManifest {
            return "AVPlayer 不支持 MPEG-DASH (.mpd) 流，自动切换至 libmpv"
        }
        if !precheck.supported {
            return precheck.reason ?? "AVPlayer 不支持当前格式，自动切换至 libmpv"
        }
        return nil
    }
}

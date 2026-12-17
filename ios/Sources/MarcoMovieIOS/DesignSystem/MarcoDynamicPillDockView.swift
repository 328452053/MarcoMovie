// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Native UIKit Tactile Dynamic Pill Dock
// Sculpted Ceramic/Gemstone 6-Card Deck + macOS-Style Semi-Arc Fan Showcase + Scroll Slim Capsule

import MarcoIOSCore
import UIKit

// MARK: - Dynamic Pill Card Content Model

/// Live display snapshot bound to one card slot of `MarcoDynamicPillDockView`.
public struct MarcoDynamicPillCardContent: Equatable {
    public var title: String
    public var subtitle: String
    public var badge: String
    public var progress: Float?
    public var poster: UIImage?
    public var isLiveIndicatorVisible: Bool

    public init(
        title: String,
        subtitle: String,
        badge: String = "",
        progress: Float? = nil,
        poster: UIImage? = nil,
        isLiveIndicatorVisible: Bool = false
    ) {
        self.title = title
        self.subtitle = subtitle
        self.badge = badge
        self.progress = progress
        self.poster = poster
        self.isLiveIndicatorVisible = isLiveIndicatorVisible
    }
}

// MARK: - Tactile Ceramic & Anodized Gemstone Palette (Native iOS Port of Android MobileDynamicPill)

private struct MarcoTactileCardTheme {
    let topColor: UIColor
    let midColor: UIColor
    let botColor: UIColor
    let glowColor: UIColor
    let rimTopColor: UIColor
    let rimBotColor: UIColor
    let accentColor: UIColor
    let medallionFill: UIColor
    let medallionRim: UIColor
    let badgeText: UIColor
    let badgeFill: UIColor
    let badgeRim: UIColor
    let subtitleColor: UIColor
}

private enum MarcoDynamicPillPalette {
    static func hex(_ argb: UInt32) -> UIColor {
        let a = CGFloat((argb >> 24) & 0xFF) / 255.0
        let r = CGFloat((argb >> 16) & 0xFF) / 255.0
        let g = CGFloat((argb >> 8) & 0xFF) / 255.0
        let b = CGFloat(argb & 0xFF) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: a)
    }

    static func titleInk(dark: Bool) -> UIColor {
        dark ? .white : hex(0xFF0F172A)
    }

    static func symbolName(for kind: DynamicPillCardKind) -> String {
        switch kind {
        case .brand: return "sparkles"
        case .resume: return "play.fill"
        case .source: return "arrow.triangle.2.circlepath"
        case .live: return "tv.fill"
        case .cloud: return "icloud.fill"
        case .favorites: return "heart.fill"
        }
    }

    static func cardTheme(for kind: DynamicPillCardKind, dark: Bool) -> MarcoTactileCardTheme {
        switch kind {
        case .brand:
            // Light: Luminous Pearl-Ivory Ceramic / Dark: Obsidian Titanium
            return MarcoTactileCardTheme(
                topColor: hex(dark ? 0xFF2D3346 : 0xFFFFFFFF),
                midColor: hex(dark ? 0xFF1B202E : 0xFFF6F8FC),
                botColor: hex(dark ? 0xFF11141E : 0xFFE8EEF7),
                glowColor: hex(dark ? 0x4293C5FD : 0x2660A5FA),
                rimTopColor: hex(dark ? 0x5AFFFFFF : 0xFFFFFFFF),
                rimBotColor: hex(dark ? 0x1AFFFFFF : 0x260F172A),
                accentColor: hex(dark ? 0xFF93C5FD : 0xFF2563EB),
                medallionFill: hex(dark ? 0x2B60A5FA : 0x1A2563EB),
                medallionRim: hex(dark ? 0x5493C5FD : 0x332563EB),
                badgeText: hex(dark ? 0xFFDBEAFE : 0xFF1D4ED8),
                badgeFill: hex(dark ? 0x2E60A5FA : 0x1F2563EB),
                badgeRim: hex(dark ? 0x5493C5FD : 0x382563EB),
                subtitleColor: hex(dark ? 0xFFBBD0EE : 0xFF52637A)
            )
        case .resume:
            // Light: Rose-Porcelain Ceramic / Dark: Ruby Velvet
            return MarcoTactileCardTheme(
                topColor: hex(dark ? 0xFF422130 : 0xFFFFFDFE),
                midColor: hex(dark ? 0xFF271722 : 0xFFFDF1F4),
                botColor: hex(dark ? 0xFF16111B : 0xFFF4DFE6),
                glowColor: hex(dark ? 0x4EFF5A79 : 0x2AFF4D6D),
                rimTopColor: hex(dark ? 0x58FFB3C2 : 0xFFFFFFFF),
                rimBotColor: hex(dark ? 0x1AFFFFFF : 0x2C9F1239),
                accentColor: hex(dark ? 0xFFFF6B86 : 0xFFE11D48),
                medallionFill: hex(dark ? 0x30FF5A79 : 0x1EE11D48),
                medallionRim: hex(dark ? 0x58FF8CA2 : 0x38E11D48),
                badgeText: hex(dark ? 0xFFFFDCE4 : 0xFFBE123C),
                badgeFill: hex(dark ? 0x30FF5A79 : 0x22E11D48),
                badgeRim: hex(dark ? 0x58FF8CA2 : 0x3CE11D48),
                subtitleColor: hex(dark ? 0xD4FFDCE4 : 0xFF7B4A58)
            )
        case .source:
            // Light: Glacier-Sky Ceramic / Dark: Deep Sapphire
            return MarcoTactileCardTheme(
                topColor: hex(dark ? 0xFF1A3554 : 0xFFFCFEFF),
                midColor: hex(dark ? 0xFF13243B : 0xFFEEF6FF),
                botColor: hex(dark ? 0xFF0D1827 : 0xFFDCEBFE),
                glowColor: hex(dark ? 0x4838BDF8 : 0x2E38BDF8),
                rimTopColor: hex(dark ? 0x587DD3FC : 0xFFFFFFFF),
                rimBotColor: hex(dark ? 0x1AFFFFFF : 0x2A0369A1),
                accentColor: hex(dark ? 0xFF7DD3FC : 0xFF0284C7),
                medallionFill: hex(dark ? 0x2E38BDF8 : 0x1F0284C7),
                medallionRim: hex(dark ? 0x587DD3FC : 0x380284C7),
                badgeText: hex(dark ? 0xFFE0F2FE : 0xFF0369A1),
                badgeFill: hex(dark ? 0x2E38BDF8 : 0x240284C7),
                badgeRim: hex(dark ? 0x587DD3FC : 0x3C0284C7),
                subtitleColor: hex(dark ? 0xC4CDE9FE : 0xFF476282)
            )
        case .live:
            // Light: Meadow-Emerald Ceramic / Dark: Forest Emerald
            return MarcoTactileCardTheme(
                topColor: hex(dark ? 0xFF173D2B : 0xFFFCFFFD),
                midColor: hex(dark ? 0xFF102A1E : 0xFFEDFBF3),
                botColor: hex(dark ? 0xFF0A1C15 : 0xFFD6F4E4),
                glowColor: hex(dark ? 0x4822C55E : 0x2A16A34A),
                rimTopColor: hex(dark ? 0x5886EFAC : 0xFFFFFFFF),
                rimBotColor: hex(dark ? 0x1AFFFFFF : 0x2A15803D),
                accentColor: hex(dark ? 0xFF4ADE80 : 0xFF16A34A),
                medallionFill: hex(dark ? 0x2E22C55E : 0x1F16A34A),
                medallionRim: hex(dark ? 0x5886EFAC : 0x3816A34A),
                badgeText: hex(dark ? 0xFFDCFCE7 : 0xFF15803D),
                badgeFill: hex(dark ? 0x2E22C55E : 0x2416A34A),
                badgeRim: hex(dark ? 0x5886EFAC : 0x3C16A34A),
                subtitleColor: hex(dark ? 0xC4CFFAE0 : 0xFF3D6950)
            )
        case .cloud:
            // Light: Jade-Mint Ceramic / Dark: Emerald Jade
            return MarcoTactileCardTheme(
                topColor: hex(dark ? 0xFF153D36 : 0xFFFAFFFD),
                midColor: hex(dark ? 0xFF0F2B26 : 0xFFECFAF4),
                botColor: hex(dark ? 0xFF0A1D1B : 0xFFD5F3E6),
                glowColor: hex(dark ? 0x4834D399 : 0x2C10B981),
                rimTopColor: hex(dark ? 0x586EE7B7 : 0xFFFFFFFF),
                rimBotColor: hex(dark ? 0x1AFFFFFF : 0x2A047857),
                accentColor: hex(dark ? 0xFF6EE7B7 : 0xFF059669),
                medallionFill: hex(dark ? 0x2E34D399 : 0x1F059669),
                medallionRim: hex(dark ? 0x586EE7B7 : 0x38059669),
                badgeText: hex(dark ? 0xFFD1FAE5 : 0xFF047857),
                badgeFill: hex(dark ? 0x2E34D399 : 0x24059669),
                badgeRim: hex(dark ? 0x586EE7B7 : 0x3C059669),
                subtitleColor: hex(dark ? 0xC4C9F6E5 : 0xFF3F6B5D)
            )
        case .favorites:
            // Light: Amber-Ivory Ceramic / Dark: Warm Bronze
            return MarcoTactileCardTheme(
                topColor: hex(dark ? 0xFF47331B : 0xFFFFFEFA),
                midColor: hex(dark ? 0xFF2E2113 : 0xFFFFF5E4),
                botColor: hex(dark ? 0xFF1D150D : 0xFFFCE7C6),
                glowColor: hex(dark ? 0x4CFBBF24 : 0x2CEAB308),
                rimTopColor: hex(dark ? 0x58FDE68A : 0xFFFFFFFF),
                rimBotColor: hex(dark ? 0x1AFFFFFF : 0x2AB45309),
                accentColor: hex(dark ? 0xFFFDE68A : 0xFFD97706),
                medallionFill: hex(dark ? 0x30FBBF24 : 0x1FD97706),
                medallionRim: hex(dark ? 0x58FDE68A : 0x38D97706),
                badgeText: hex(dark ? 0xFFFEF3C7 : 0xFFB45309),
                badgeFill: hex(dark ? 0x30FBBF24 : 0x24D97706),
                badgeRim: hex(dark ? 0x58FDE68A : 0x3CD97706),
                subtitleColor: hex(dark ? 0xD0FEF3C7 : 0xFF7A5620)
            )
        }
    }
}

// MARK: - Native CoreAnimation Tactile Surface View (135° Ceramic/Gemstone + Ambient Glow + Specular Bevel)

/// GPU-composited tactile surface mirroring Android `MobileDynamicPill.TactileCardDrawable`
/// in pure native iOS Core Animation (`CAGradientLayer` + radial glow + top bevel catchlight).
private final class MarcoTactileSurfaceLayerView: UIView {
    let contentContainer = UIView()

    private let baseGradientLayer = CAGradientLayer()
    private let glowGradientLayer = CAGradientLayer()
    private let sheenGradientLayer = CAGradientLayer()
    private let rimGradientLayer = CAGradientLayer()
    private let rimMaskLayer = CAShapeLayer()
    private let topCatchlightLayer = CAGradientLayer()

    private var cornerRadiusValue: CGFloat = 18.0
    private var usesFullCapsuleRadius: Bool = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupLayers()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupLayers() {
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = false

        contentContainer.backgroundColor = .clear
        contentContainer.layer.cornerCurve = .continuous
        contentContainer.clipsToBounds = true
        addSubview(contentContainer)

        baseGradientLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        baseGradientLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        baseGradientLayer.locations = [0.0, 0.52, 1.0]
        contentContainer.layer.addSublayer(baseGradientLayer)

        glowGradientLayer.type = .radial
        glowGradientLayer.startPoint = CGPoint(x: 0.22, y: 0.44)
        glowGradientLayer.endPoint = CGPoint(x: 0.85, y: 1.45)
        glowGradientLayer.locations = [0.0, 0.55, 1.0]
        contentContainer.layer.addSublayer(glowGradientLayer)

        sheenGradientLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        sheenGradientLayer.endPoint = CGPoint(x: 0.62, y: 1.0)
        sheenGradientLayer.locations = [0.0, 0.34, 0.68]
        contentContainer.layer.addSublayer(sheenGradientLayer)

        rimGradientLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        rimGradientLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        rimMaskLayer.fillColor = UIColor.clear.cgColor
        rimMaskLayer.strokeColor = UIColor.black.cgColor
        rimGradientLayer.mask = rimMaskLayer
        contentContainer.layer.addSublayer(rimGradientLayer)

        topCatchlightLayer.startPoint = CGPoint(x: 0.04, y: 0.5)
        topCatchlightLayer.endPoint = CGPoint(x: 0.96, y: 0.5)
        topCatchlightLayer.locations = [0.0, 0.28, 0.72, 1.0]
        contentContainer.layer.addSublayer(topCatchlightLayer)
    }

    func setCornerStyle(radius: CGFloat, fullCapsule: Bool = false) {
        cornerRadiusValue = radius
        usesFullCapsuleRadius = fullCapsule
        setNeedsLayout()
    }

    func applyCardTheme(_ theme: MarcoTactileCardTheme, dark: Bool, shadowStrength: Float = 1.0) {
        baseGradientLayer.colors = [
            theme.topColor.cgColor,
            theme.midColor.cgColor,
            theme.botColor.cgColor,
        ]
        glowGradientLayer.colors = [
            theme.glowColor.cgColor,
            theme.glowColor.withAlphaComponent(dark ? 0.09 : 0.06).cgColor,
            UIColor.clear.cgColor,
        ]
        sheenGradientLayer.colors = dark
            ? [
                UIColor.white.withAlphaComponent(0.14).cgColor,
                UIColor.white.withAlphaComponent(0.045).cgColor,
                UIColor.clear.cgColor,
            ]
            : [
                UIColor.white.withAlphaComponent(0.42).cgColor,
                UIColor.white.withAlphaComponent(0.14).cgColor,
                UIColor.clear.cgColor,
            ]
        rimGradientLayer.colors = [
            theme.rimTopColor.cgColor,
            theme.rimBotColor.cgColor,
        ]
        topCatchlightLayer.colors = [
            UIColor.clear.cgColor,
            UIColor.white.withAlphaComponent(dark ? 0.28 : 0.80).cgColor,
            UIColor.white.withAlphaComponent(dark ? 0.15 : 0.50).cgColor,
            UIColor.clear.cgColor,
        ]

        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = (dark ? 0.30 : 0.10) * shadowStrength
        layer.shadowRadius = dark ? 7.0 : 5.5
        layer.shadowOffset = CGSize(width: 0, height: dark ? 3.0 : 2.0)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        guard b.width > 1.0, b.height > 1.0 else { return }

        let r = usesFullCapsuleRadius ? (min(b.width, b.height) * 0.5) : min(cornerRadiusValue, min(b.width, b.height) * 0.5)
        let scale = window?.screen.scale ?? UIScreen.main.scale
        let pixel = 1.0 / max(scale, 1.0)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentContainer.frame = b
        contentContainer.layer.cornerRadius = r
        baseGradientLayer.frame = b
        glowGradientLayer.frame = b
        sheenGradientLayer.frame = b
        rimGradientLayer.frame = b
        rimMaskLayer.lineWidth = pixel * 1.15
        rimMaskLayer.path = UIBezierPath(
            roundedRect: b.insetBy(dx: pixel * 0.6, dy: pixel * 0.6),
            cornerRadius: max(1.0, r - pixel * 0.6)
        ).cgPath
        topCatchlightLayer.frame = CGRect(
            x: max(10.0, r * 0.45),
            y: pixel,
            width: max(0.0, b.width - max(20.0, r * 0.90)),
            height: pixel
        )
        layer.shadowPath = UIBezierPath(roundedRect: b, cornerRadius: r).cgPath
        CATransaction.commit()
    }
}

// MARK: - Tactile Stacked Deck Card View

private final class MarcoTactilePillCardView: UIView {
    private let surfaceView = MarcoTactileSurfaceLayerView()

    private let brandWordmarkView = UIImageView()
    private let brandFallbackLabel = UILabel()
    private let brandHintLabel = UILabel()
    private let brandHintMaskLayer = CAGradientLayer()

    private let medallionContainer = UIView()
    private let symbolImageView = UIImageView()
    private let posterContainer = UIView()
    private let posterImageView = UIImageView()
    private let posterPlayScrim = UIView()
    private let posterPlayIcon = UIImageView()
    private let livePulseDot = UIView()

    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let badgeContainer = UIView()
    private let badgeLabel = UILabel()
    private let progressTrackView = UIView()
    private let progressFillView = UIView()

    private(set) var kind: DynamicPillCardKind = .brand
    private var content = MarcoDynamicPillCardContent(title: "Marco Movie", subtitle: "点击回到首页顶部")
    private var brandHintPresence: CGFloat = 0.0
    private var isCompactMetrics: Bool = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupHierarchy() {
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        clipsToBounds = false

        surfaceView.setCornerStyle(radius: 18.0)
        addSubview(surfaceView)

        let host = surfaceView.contentContainer

        brandWordmarkView.contentMode = .scaleAspectFit
        brandWordmarkView.isUserInteractionEnabled = false
        host.addSubview(brandWordmarkView)

        brandFallbackLabel.font = UIFont.systemFont(ofSize: 15.5, weight: .bold)
        brandFallbackLabel.textAlignment = .center
        brandFallbackLabel.text = "Marco Movie"
        brandFallbackLabel.isHidden = true
        host.addSubview(brandFallbackLabel)

        brandHintLabel.font = UIFont.systemFont(ofSize: 9.8, weight: .medium)
        brandHintLabel.textAlignment = .center
        brandHintLabel.lineBreakMode = .byTruncatingTail
        brandHintLabel.alpha = 0
        host.addSubview(brandHintLabel)

        brandHintMaskLayer.startPoint = CGPoint(x: 0.0, y: 0.5)
        brandHintMaskLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
        brandHintMaskLayer.colors = [
            UIColor.black.withAlphaComponent(0.32).cgColor,
            UIColor.black.cgColor,
            UIColor.black.cgColor,
            UIColor.black.withAlphaComponent(0.32).cgColor,
        ]
        brandHintMaskLayer.locations = [0.0, 0.16, 0.84, 1.0]
        brandHintLabel.layer.mask = brandHintMaskLayer

        medallionContainer.layer.cornerCurve = .continuous
        medallionContainer.clipsToBounds = true
        host.addSubview(medallionContainer)

        symbolImageView.contentMode = .scaleAspectFit
        medallionContainer.addSubview(symbolImageView)

        posterContainer.layer.cornerCurve = .continuous
        posterContainer.clipsToBounds = true
        posterContainer.isHidden = true
        host.addSubview(posterContainer)

        posterImageView.contentMode = .scaleAspectFill
        posterContainer.addSubview(posterImageView)

        posterPlayScrim.backgroundColor = UIColor.black.withAlphaComponent(0.28)
        posterContainer.addSubview(posterPlayScrim)

        posterPlayIcon.contentMode = .scaleAspectFit
        posterPlayIcon.image = MarcoSymbols.image("play.fill", pointSize: 10.5, weight: .bold, hierarchicalColor: .white)
        posterPlayScrim.addSubview(posterPlayIcon)

        livePulseDot.layer.cornerRadius = 3.25
        livePulseDot.isHidden = true
        host.addSubview(livePulseDot)

        titleLabel.font = UIFont.systemFont(ofSize: 13.0, weight: .bold)
        titleLabel.lineBreakMode = .byTruncatingTail
        host.addSubview(titleLabel)

        subtitleLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 10.2, weight: .medium)
        subtitleLabel.lineBreakMode = .byTruncatingTail
        host.addSubview(subtitleLabel)

        badgeContainer.layer.cornerCurve = .continuous
        badgeContainer.clipsToBounds = true
        host.addSubview(badgeContainer)

        badgeLabel.font = UIFont.systemFont(ofSize: 9.8, weight: .bold)
        badgeLabel.textAlignment = .center
        badgeContainer.addSubview(badgeLabel)

        progressTrackView.layer.cornerCurve = .continuous
        progressTrackView.clipsToBounds = true
        progressTrackView.isHidden = true
        host.addSubview(progressTrackView)

        progressFillView.layer.cornerCurve = .continuous
        progressFillView.clipsToBounds = true
        progressTrackView.addSubview(progressFillView)

        refreshPalette()
    }

    func setCompactMetrics(_ compact: Bool) {
        guard isCompactMetrics != compact else { return }
        isCompactMetrics = compact
        surfaceView.setCornerStyle(radius: compact ? 15.5 : 18.0)
        titleLabel.font = UIFont.systemFont(ofSize: compact ? 12.2 : 13.0, weight: .bold)
        subtitleLabel.font = UIFont.monospacedDigitSystemFont(ofSize: compact ? 9.6 : 10.2, weight: .medium)
        setNeedsLayout()
    }

    func configure(kind: DynamicPillCardKind, content: MarcoDynamicPillCardContent, shadowStrength: Float = 1.0) {
        self.kind = kind
        self.content = content

        let isBrand = (kind == .brand)
        let hasPoster = (!isBrand && content.poster != nil)

        brandWordmarkView.isHidden = !isBrand
        brandHintLabel.isHidden = !isBrand
        medallionContainer.isHidden = isBrand || hasPoster
        posterContainer.isHidden = !hasPoster
        titleLabel.isHidden = isBrand
        subtitleLabel.isHidden = isBrand
        badgeContainer.isHidden = isBrand || content.badge.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        progressTrackView.isHidden = isBrand || content.progress == nil
        livePulseDot.isHidden = !(kind == .live && content.isLiveIndicatorVisible)

        if isBrand {
            brandHintLabel.text = content.subtitle.isEmpty ? "点击回到首页顶部" : content.subtitle
        } else {
            titleLabel.text = content.title
            subtitleLabel.text = content.subtitle
            badgeLabel.text = content.badge
            posterImageView.image = content.poster
        }

        refreshPalette(shadowStrength: shadowStrength)
        setNeedsLayout()
    }

    func applyBrandHintVisual(alpha: CGFloat) {
        let clamped = min(1.0, max(0.0, alpha))
        let presence = min(1.0, clamped / 0.84)
        brandHintPresence = presence
        brandHintLabel.alpha = clamped
        let yShift = -4.8 * presence
        let scale = 1.02 - 0.08 * presence
        let transform = CGAffineTransform(translationX: 0, y: yShift).scaledBy(x: scale, y: scale)
        brandWordmarkView.transform = transform
        brandFallbackLabel.transform = transform
    }

    func accessibilitySummary() -> String {
        let parts = [content.title, content.subtitle, content.badge]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.joined(separator: "，")
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            refreshPalette()
        }
    }

    func refreshPalette(shadowStrength: Float = 1.0) {
        let dark = traitCollection.userInterfaceStyle == .dark
        let theme = MarcoDynamicPillPalette.cardTheme(for: kind, dark: dark)
        let titleInk = MarcoDynamicPillPalette.titleInk(dark: dark)
        let scale = window?.screen.scale ?? UIScreen.main.scale
        let pixel = 1.0 / max(scale, 1.0)

        surfaceView.applyCardTheme(theme, dark: dark, shadowStrength: shadowStrength)

        if kind == .brand {
            let assetName = dark ? "BrandHorizontalDark" : "BrandHorizontalLight"
            let wordmark = UIImage(named: assetName)?.withRenderingMode(.alwaysOriginal)
            brandWordmarkView.image = wordmark
            brandWordmarkView.isHidden = (wordmark == nil)
            brandFallbackLabel.isHidden = (wordmark != nil)
            brandFallbackLabel.textColor = titleInk
            brandHintLabel.textColor = theme.subtitleColor
        } else {
            brandFallbackLabel.isHidden = true
            let symbolSize: CGFloat = isCompactMetrics ? 14.0 : 15.5
            let symbolName = MarcoDynamicPillPalette.symbolName(for: kind)
            symbolImageView.image = MarcoSymbols.image(
                symbolName,
                pointSize: symbolSize,
                weight: .semibold,
                hierarchicalColor: theme.accentColor
            )
            medallionContainer.backgroundColor = theme.medallionFill
            medallionContainer.layer.borderWidth = pixel
            medallionContainer.layer.borderColor = theme.medallionRim.cgColor

            posterContainer.backgroundColor = dark
                ? MarcoDynamicPillPalette.hex(0xFF1D1520)
                : MarcoDynamicPillPalette.hex(0xFFF3E5EA)
            posterContainer.layer.borderWidth = pixel
            posterContainer.layer.borderColor = (dark ? UIColor.white : MarcoDynamicPillPalette.hex(0xFF9F1239))
                .withAlphaComponent(dark ? 0.30 : 0.16).cgColor

            livePulseDot.backgroundColor = MarcoDynamicPillPalette.cardTheme(for: .live, dark: dark).accentColor

            titleLabel.textColor = titleInk
            subtitleLabel.textColor = theme.subtitleColor

            badgeContainer.backgroundColor = theme.badgeFill
            badgeContainer.layer.borderWidth = pixel
            badgeContainer.layer.borderColor = theme.badgeRim.cgColor
            badgeLabel.textColor = theme.badgeText

            progressTrackView.backgroundColor = (dark ? UIColor.white : MarcoDynamicPillPalette.hex(0xFFBE123C))
                .withAlphaComponent(dark ? 0.20 : 0.14)
            progressFillView.backgroundColor = theme.accentColor
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        let h = bounds.height
        guard w > 1.0, h > 1.0 else { return }

        surfaceView.frame = bounds

        if kind == .brand {
            let wordmarkH: CGFloat = isCompactMetrics ? 21.0 : 26.0
            let wordmarkW = max(78.0, w - 28.0)
            brandWordmarkView.bounds = CGRect(x: 0, y: 0, width: wordmarkW, height: wordmarkH)
            brandWordmarkView.center = CGPoint(x: w * 0.5, y: h * 0.5)

            brandFallbackLabel.bounds = CGRect(x: 0, y: 0, width: wordmarkW, height: wordmarkH)
            brandFallbackLabel.center = CGPoint(x: w * 0.5, y: h * 0.5)

            let hintH: CGFloat = 12.5
            brandHintLabel.frame = CGRect(
                x: 12.0,
                y: h - hintH - (isCompactMetrics ? 3.5 : 4.5),
                width: max(0.0, w - 24.0),
                height: hintH
            )
            brandHintMaskLayer.frame = brandHintLabel.bounds
            applyBrandHintVisual(alpha: brandHintPresence * 0.84)
            return
        }

        let sidePad: CGFloat = isCompactMetrics ? 8.5 : 10.0
        let leadingVisualMaxX: CGFloat

        if !posterContainer.isHidden {
            let posterH: CGFloat = min(h - 10.0, isCompactMetrics ? 31.0 : 36.0)
            let posterW: CGFloat = isCompactMetrics ? 24.0 : 28.0
            posterContainer.frame = CGRect(
                x: sidePad,
                y: (h - posterH) * 0.5,
                width: posterW,
                height: posterH
            )
            posterContainer.layer.cornerRadius = 7.5
            posterImageView.frame = posterContainer.bounds
            posterPlayScrim.frame = posterContainer.bounds
            posterPlayIcon.frame = CGRect(
                x: (posterW - 11.0) * 0.5,
                y: (posterH - 11.0) * 0.5,
                width: 11.0,
                height: 11.0
            )
            leadingVisualMaxX = posterContainer.frame.maxX
        } else {
            let medallionSize: CGFloat = isCompactMetrics ? 28.0 : 32.0
            medallionContainer.frame = CGRect(
                x: sidePad,
                y: (h - medallionSize) * 0.5,
                width: medallionSize,
                height: medallionSize
            )
            medallionContainer.layer.cornerRadius = isCompactMetrics ? 9.0 : 10.0
            let symSize: CGFloat = isCompactMetrics ? 14.5 : 16.0
            symbolImageView.frame = CGRect(
                x: (medallionSize - symSize) * 0.5,
                y: (medallionSize - symSize) * 0.5,
                width: symSize,
                height: symSize
            )
            leadingVisualMaxX = medallionContainer.frame.maxX
        }

        if !livePulseDot.isHidden {
            livePulseDot.frame = CGRect(
                x: medallionContainer.frame.maxX - 6.0,
                y: medallionContainer.frame.minY - 1.0,
                width: 6.5,
                height: 6.5
            )
        }

        let showBadge = !badgeContainer.isHidden && w >= 164.0
        if showBadge {
            let textW = badgeLabel.intrinsicContentSize.width
            let badgeW = min(56.0, max(34.0, ceil(textW) + 14.0))
            let badgeH: CGFloat = isCompactMetrics ? 18.0 : 20.0
            badgeContainer.frame = CGRect(
                x: w - sidePad - badgeW,
                y: (h - badgeH) * 0.5,
                width: badgeW,
                height: badgeH
            )
            badgeContainer.layer.cornerRadius = badgeH * 0.5
            badgeLabel.frame = badgeContainer.bounds.insetBy(dx: 5.0, dy: 0.0)
        } else {
            badgeContainer.frame = .zero
        }

        let textX = leadingVisualMaxX + 9.0
        let textRight = showBadge ? (badgeContainer.frame.minX - 6.0) : (w - sidePad)
        let textW = max(0.0, textRight - textX)

        if !progressTrackView.isHidden {
            let titleH: CGFloat = isCompactMetrics ? 15.0 : 16.0
            let subH: CGFloat = isCompactMetrics ? 12.0 : 13.0
            let trackH: CGFloat = 2.5
            let totalH = titleH + 1.5 + subH + 3.5 + trackH
            let startY = (h - totalH) * 0.5
            titleLabel.frame = CGRect(x: textX, y: startY, width: textW, height: titleH)
            subtitleLabel.frame = CGRect(x: textX, y: titleLabel.frame.maxY + 1.5, width: textW, height: subH)
            progressTrackView.frame = CGRect(x: textX, y: subtitleLabel.frame.maxY + 3.5, width: textW, height: trackH)
            progressTrackView.layer.cornerRadius = trackH * 0.5
            let ratio = CGFloat(min(1.0, max(0.06, content.progress ?? 0.06)))
            progressFillView.frame = CGRect(x: 0, y: 0, width: max(trackH, textW * ratio), height: trackH)
            progressFillView.layer.cornerRadius = trackH * 0.5
        } else {
            let titleH: CGFloat = isCompactMetrics ? 15.5 : 16.5
            let subH: CGFloat = isCompactMetrics ? 12.5 : 13.5
            let totalH = titleH + 1.5 + subH
            let startY = (h - totalH) * 0.5
            titleLabel.frame = CGRect(x: textX, y: startY, width: textW, height: titleH)
            subtitleLabel.frame = CGRect(x: textX, y: titleLabel.frame.maxY + 1.5, width: textW, height: subH)
        }
    }
}

// MARK: - Sculpted Circular Action Medallion Button (Search / Settings)

private final class MarcoTactileCircleButton: UIButton {
    private let medallionLayer = CAGradientLayer()
    private let rimLayer = CAGradientLayer()
    private let rimMaskLayer = CAShapeLayer()
    private let pressSpecularLayer = CALayer()
    private var isActiveHighlight: Bool = false
    private var visualDiameter: CGFloat = 42.0

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupLayers()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupLayers() {
        backgroundColor = .clear
        clipsToBounds = false
        adjustsImageWhenHighlighted = false

        medallionLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        medallionLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        layer.insertSublayer(medallionLayer, at: 0)

        rimLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        rimLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        rimMaskLayer.fillColor = UIColor.clear.cgColor
        rimMaskLayer.strokeColor = UIColor.black.cgColor
        rimLayer.mask = rimMaskLayer
        layer.insertSublayer(rimLayer, above: medallionLayer)

        pressSpecularLayer.opacity = 0
        layer.insertSublayer(pressSpecularLayer, above: rimLayer)
    }

    func setVisualDiameter(_ diameter: CGFloat) {
        visualDiameter = diameter
        setNeedsLayout()
    }

    func applyStyle(dark: Bool, active: Bool, accentColor: UIColor) {
        isActiveHighlight = active
        if active {
            let topTint = accentColor.blended(with: .white, fraction: 0.22)
            medallionLayer.colors = [topTint.cgColor, accentColor.cgColor]
            rimLayer.colors = [
                UIColor.white.withAlphaComponent(0.45).cgColor,
                UIColor.white.withAlphaComponent(0.10).cgColor,
            ]
        } else {
            medallionLayer.colors = dark
                ? [
                    UIColor.white.withAlphaComponent(0.18).cgColor,
                    UIColor.white.withAlphaComponent(0.07).cgColor,
                ]
                : [
                    UIColor.white.withAlphaComponent(0.98).cgColor,
                    MarcoDynamicPillPalette.hex(0xE6E4EAF4).cgColor,
                ]
            rimLayer.colors = dark
                ? [
                    UIColor.white.withAlphaComponent(0.28).cgColor,
                    UIColor.white.withAlphaComponent(0.08).cgColor,
                ]
                : [
                    UIColor.white.cgColor,
                    MarcoDynamicPillPalette.hex(0x240F172A).cgColor,
                ]
        }
        pressSpecularLayer.backgroundColor = (dark ? UIColor.white : accentColor)
            .withAlphaComponent(dark ? 0.18 : 0.14).cgColor
    }

    override var isHighlighted: Bool {
        didSet {
            guard oldValue != isHighlighted else { return }
            let pressed = isHighlighted
            if UIAccessibility.isReduceMotionEnabled {
                pressSpecularLayer.opacity = pressed ? 1 : 0
                return
            }
            UIView.animate(
                withDuration: pressed ? 0.12 : 0.26,
                delay: 0,
                usingSpringWithDamping: pressed ? 0.92 : 0.72,
                initialSpringVelocity: pressed ? 0.2 : 0.4,
                options: [.allowUserInteraction, .beginFromCurrentState]
            ) {
                self.transform = pressed ? CGAffineTransform(scaleX: 0.90, y: 0.90) : .identity
                self.pressSpecularLayer.opacity = pressed ? 1 : 0
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = min(visualDiameter, min(bounds.width, bounds.height))
        guard side > 4.0 else { return }
        let circleRect = CGRect(
            x: (bounds.width - side) * 0.5,
            y: (bounds.height - side) * 0.5,
            width: side,
            height: side
        )
        let r = side * 0.5
        let scale = window?.screen.scale ?? UIScreen.main.scale
        let pixel = 1.0 / max(scale, 1.0)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        medallionLayer.frame = circleRect
        medallionLayer.cornerRadius = r
        rimLayer.frame = circleRect
        rimMaskLayer.lineWidth = pixel * 1.1
        rimMaskLayer.path = UIBezierPath(
            ovalIn: CGRect(origin: .zero, size: circleRect.size).insetBy(dx: pixel * 0.55, dy: pixel * 0.55)
        ).cgPath
        pressSpecularLayer.frame = circleRect
        pressSpecularLayer.cornerRadius = r
        CATransaction.commit()
    }
}

private extension UIColor {
    func blended(with other: UIColor, fraction: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        guard getRed(&r1, green: &g1, blue: &b1, alpha: &a1),
              other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        else { return self }
        let f = min(1.0, max(0.0, fraction))
        return UIColor(
            red: r1 + (r2 - r1) * f,
            green: g1 + (g2 - g1) * f,
            blue: b1 + (b2 - b1) * f,
            alpha: a1 + (a2 - a1) * f
        )
    }
}

// MARK: - macOS Dock-Style Semi-Arc Fan Card Item & Window Overlay

private final class MarcoArcFanCardItemView: UIControl {
    let kind: DynamicPillCardKind
    private let surfaceView = MarcoTactileSurfaceLayerView()
    private let activeRingLayer = CAShapeLayer()
    private let iconBox = UIView()
    private let iconImageView = UIImageView()
    private let posterImageView = UIImageView()
    private let titleLabel = UILabel()

    var baseCenter: CGPoint = .zero
    var baseRotation: CGFloat = 0.0
    var isCurrentCard: Bool = false {
        didSet { updateRingAppearance() }
    }
    var isHovered: Bool = false {
        didSet {
            guard oldValue != isHovered else { return }
            updateHoverPresentation(animated: true)
        }
    }

    init(kind: DynamicPillCardKind) {
        self.kind = kind
        super.init(frame: CGRect(x: 0, y: 0, width: 58, height: 66))
        setupHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupHierarchy() {
        backgroundColor = .clear
        clipsToBounds = false
        accessibilityIdentifier = "marco.dynamic_pill.arc_fan.\(kind.rawValue)"
        accessibilityLabel = kind.displayName

        surfaceView.isUserInteractionEnabled = false
        surfaceView.setCornerStyle(radius: 17.0)
        addSubview(surfaceView)

        activeRingLayer.fillColor = UIColor.clear.cgColor
        activeRingLayer.lineWidth = 2.0
        activeRingLayer.opacity = 0
        layer.addSublayer(activeRingLayer)

        let host = surfaceView.contentContainer

        iconBox.isUserInteractionEnabled = false
        iconBox.layer.cornerCurve = .continuous
        iconBox.clipsToBounds = true
        host.addSubview(iconBox)

        iconImageView.contentMode = .scaleAspectFit
        iconBox.addSubview(iconImageView)

        posterImageView.contentMode = .scaleAspectFill
        posterImageView.layer.cornerCurve = .continuous
        posterImageView.clipsToBounds = true
        posterImageView.isHidden = true
        host.addSubview(posterImageView)

        titleLabel.font = UIFont.systemFont(ofSize: 10.8, weight: .bold)
        titleLabel.textAlignment = .center
        titleLabel.text = kind.shortTitle
        host.addSubview(titleLabel)
    }

    func configure(content: MarcoDynamicPillCardContent, isCurrent: Bool, dark: Bool) {
        isCurrentCard = isCurrent
        let theme = MarcoDynamicPillPalette.cardTheme(for: kind, dark: dark)
        surfaceView.applyCardTheme(theme, dark: dark, shadowStrength: 1.25)

        let scale = window?.screen.scale ?? UIScreen.main.scale
        let pixel = 1.0 / max(scale, 1.0)
        titleLabel.textColor = MarcoDynamicPillPalette.titleInk(dark: dark)

        if kind == .brand, let logoMark = UIImage(named: "BrandLogoMark")?.withRenderingMode(.alwaysOriginal) {
            posterImageView.isHidden = true
            iconBox.isHidden = false
            iconBox.backgroundColor = theme.medallionFill
            iconBox.layer.borderWidth = pixel
            iconBox.layer.borderColor = theme.medallionRim.cgColor
            iconImageView.image = logoMark
        } else if kind == .resume, let poster = content.poster {
            posterImageView.image = poster
            posterImageView.isHidden = false
            posterImageView.layer.borderWidth = pixel
            posterImageView.layer.borderColor = theme.medallionRim.cgColor
            iconBox.isHidden = true
        } else {
            posterImageView.isHidden = true
            iconBox.isHidden = false
            iconBox.backgroundColor = theme.medallionFill
            iconBox.layer.borderWidth = pixel
            iconBox.layer.borderColor = theme.medallionRim.cgColor
            iconImageView.image = MarcoSymbols.image(
                MarcoDynamicPillPalette.symbolName(for: kind),
                pointSize: 15.5,
                weight: .semibold,
                hierarchicalColor: theme.accentColor
            )
        }

        activeRingLayer.strokeColor = theme.accentColor.cgColor
        updateRingAppearance()
        setNeedsLayout()
    }

    private func updateRingAppearance() {
        activeRingLayer.opacity = (isHovered || isCurrentCard) ? 1.0 : 0.0
        activeRingLayer.lineWidth = isHovered ? 2.2 : 1.5
    }

    private func updateHoverPresentation(animated: Bool) {
        updateRingAppearance()
        let liftY: CGFloat = isHovered ? -11.0 : 0.0
        let scale: CGFloat = isHovered ? 1.18 : 1.0
        let rot: CGFloat = isHovered ? (baseRotation * 0.25) : baseRotation
        let apply = {
            self.center = CGPoint(x: self.baseCenter.x, y: self.baseCenter.y + liftY)
            self.transform = CGAffineTransform(rotationAngle: rot).scaledBy(x: scale, y: scale)
            self.layer.zPosition = self.isHovered ? 30 : CGFloat(self.kind.rawValue + 2)
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.24,
                delay: 0,
                usingSpringWithDamping: 0.68,
                initialSpringVelocity: 0.35,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: apply
            )
        } else {
            apply()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        let h = bounds.height
        guard w > 1, h > 1 else { return }

        surfaceView.frame = bounds
        activeRingLayer.frame = bounds
        activeRingLayer.path = UIBezierPath(
            roundedRect: bounds.insetBy(dx: -1.5, dy: -1.5),
            cornerRadius: 18.5
        ).cgPath

        let boxSize: CGFloat = 32.0
        let boxFrame = CGRect(x: (w - boxSize) * 0.5, y: 9.0, width: boxSize, height: boxSize)
        iconBox.frame = boxFrame
        iconBox.layer.cornerRadius = 10.0
        let icSide: CGFloat = (kind == .brand) ? 20.0 : 16.5
        iconImageView.frame = CGRect(
            x: (boxSize - icSide) * 0.5,
            y: (boxSize - icSide) * 0.5,
            width: icSide,
            height: icSide
        )

        posterImageView.frame = CGRect(x: (w - 26.0) * 0.5, y: 8.0, width: 26.0, height: 34.0)
        posterImageView.layer.cornerRadius = 6.5

        titleLabel.frame = CGRect(x: 4.0, y: h - 20.0, width: w - 8.0, height: 14.0)
    }
}

/// Full-window overlay rendering the macOS Dock-style curved semi-arc showcase above the Dynamic Pill.
private final class MarcoDynamicPillArcFanOverlay: UIView {
    private let backdropBlurView = UIVisualEffectView(effect: nil)
    private let backdropDimView = UIView()
    private let previewPill = UIView()
    private let previewTitleLabel = UILabel()
    private let previewSubtitleLabel = UILabel()

    private var itemViews: [MarcoArcFanCardItemView] = []
    private var itemLayouts: [DynamicPillArcFanItemLayout] = []
    private var contentsSnapshot: [DynamicPillCardKind: MarcoDynamicPillCardContent] = [:]
    private var currentFrontKind: DynamicPillCardKind = .brand
    private var anchorPointInSelf: CGPoint = .zero
    private var hoveredIndex: Int?
    private let selectionFeedback = UISelectionFeedbackGenerator()

    var onSelectKind: ((DynamicPillCardKind) -> Void)?
    var onDismiss: (() -> Void)?

    var itemCount: Int { itemViews.count }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupHierarchy() {
        accessibilityIdentifier = "marco.dynamic_pill.arc_fan_overlay"
        backgroundColor = .clear
        clipsToBounds = false

        backdropBlurView.alpha = 0
        backdropBlurView.isUserInteractionEnabled = false
        addSubview(backdropBlurView)

        backdropDimView.alpha = 0
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleBackdropTapped))
        backdropDimView.addGestureRecognizer(tap)
        addSubview(backdropDimView)

        previewPill.layer.cornerCurve = .continuous
        previewPill.layer.shadowColor = UIColor.black.cgColor
        previewPill.layer.shadowOpacity = 0.24
        previewPill.layer.shadowRadius = 12
        previewPill.layer.shadowOffset = CGSize(width: 0, height: 4)
        previewPill.alpha = 0
        previewPill.isUserInteractionEnabled = false
        addSubview(previewPill)

        previewTitleLabel.font = UIFont.systemFont(ofSize: 13.0, weight: .bold)
        previewTitleLabel.textAlignment = .center
        previewTitleLabel.lineBreakMode = .byTruncatingTail
        previewPill.addSubview(previewTitleLabel)

        previewSubtitleLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .medium)
        previewSubtitleLabel.textAlignment = .center
        previewSubtitleLabel.lineBreakMode = .byTruncatingTail
        previewPill.addSubview(previewSubtitleLabel)

        for kind in DynamicPillCardKind.allCases {
            let item = MarcoArcFanCardItemView(kind: kind)
            item.addTarget(self, action: #selector(handleItemTapped(_:)), for: .touchUpInside)
            addSubview(item)
            itemViews.append(item)
        }
    }

    func present(
        in hostView: UIView,
        anchorPointInHost: CGPoint,
        contents: [DynamicPillCardKind: MarcoDynamicPillCardContent],
        currentKind: DynamicPillCardKind,
        animated: Bool
    ) {
        frame = hostView.bounds
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        hostView.addSubview(self)

        contentsSnapshot = contents
        currentFrontKind = currentKind
        anchorPointInSelf = anchorPointInHost
        hoveredIndex = nil
        selectionFeedback.prepare()

        let dark = traitCollection.userInterfaceStyle == .dark
        backdropBlurView.frame = bounds
        backdropBlurView.effect = UIBlurEffect(style: dark ? .systemUltraThinMaterialDark : .systemUltraThinMaterialLight)
        backdropDimView.frame = bounds
        backdropDimView.backgroundColor = (dark ? UIColor.black : UIColor(white: 0.08, alpha: 1.0))
            .withAlphaComponent(dark ? 0.34 : 0.18)

        let scale = hostView.window?.screen.scale ?? UIScreen.main.scale
        let pixel = 1.0 / max(scale, 1.0)
        previewPill.backgroundColor = dark
            ? MarcoDynamicPillPalette.hex(0xEB151A25)
            : MarcoDynamicPillPalette.hex(0xF5FFFFFF)
        previewPill.layer.borderWidth = pixel
        previewPill.layer.borderColor = (dark ? UIColor.white : UIColor.black)
            .withAlphaComponent(dark ? 0.22 : 0.10).cgColor
        previewTitleLabel.textColor = MarcoDynamicPillPalette.titleInk(dark: dark)
        previewSubtitleLabel.textColor = (dark ? UIColor.white : MarcoDynamicPillPalette.hex(0xFF334155))
            .withAlphaComponent(0.76)

        let preferredRadius: Double = (bounds.height < 520) ? 116.0 : 152.0
        itemLayouts = DynamicPillDeckMath.arcFanItemLayouts(
            count: itemViews.count,
            preferredRadius: preferredRadius,
            startAngleDeg: -65.0,
            endAngleDeg: 65.0,
            anchorX: Double(anchorPointInHost.x),
            anchorY: Double(anchorPointInHost.y),
            containerWidth: Double(bounds.width),
            itemHalfWidth: 29.0,
            horizontalInset: 14.0
        )

        updatePreviewPill(for: currentKind, isHovering: false)
        let previewW = min(bounds.width - 56.0, 236.0)
        let previewH: CGFloat = 42.0
        let lowestArcY = itemLayouts.map(\.centerY).max() ?? Double(anchorPointInHost.y - 60)
        let previewCenterY = min(anchorPointInHost.y - 44.0, CGFloat(lowestArcY) + 12.0)
        previewPill.bounds = CGRect(x: 0, y: 0, width: previewW, height: previewH)
        previewPill.center = CGPoint(x: bounds.width * 0.5, y: max(84.0, previewCenterY))
        previewPill.layer.cornerRadius = previewH * 0.5
        previewTitleLabel.frame = CGRect(x: 14, y: 5, width: previewW - 28, height: 16)
        previewSubtitleLabel.frame = CGRect(x: 14, y: 22, width: previewW - 28, height: 14)

        for (i, item) in itemViews.enumerated() {
            let content = contents[item.kind] ?? MarcoDynamicPillCardContent(title: item.kind.displayName, subtitle: "")
            item.configure(content: content, isCurrent: item.kind == currentKind, dark: dark)
            let layout = itemLayouts[i]
            item.baseCenter = CGPoint(x: layout.centerX, y: layout.centerY)
            item.baseRotation = CGFloat(layout.rotationRadians)
            item.isHovered = false
            item.layer.zPosition = CGFloat(i + 2)

            if animated && !UIAccessibility.isReduceMotionEnabled {
                item.center = anchorPointInHost
                item.transform = CGAffineTransform(scaleX: 0.28, y: 0.28)
                item.alpha = 0
            } else {
                item.center = item.baseCenter
                item.transform = CGAffineTransform(rotationAngle: item.baseRotation)
                item.alpha = 1
            }
        }

        if !animated || UIAccessibility.isReduceMotionEnabled {
            backdropBlurView.alpha = 0.72
            backdropDimView.alpha = 1.0
            previewPill.alpha = 1.0
            previewPill.transform = .identity
            return
        }

        previewPill.transform = CGAffineTransform(translationX: 0, y: 12).scaledBy(x: 0.90, y: 0.90)
        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.backdropBlurView.alpha = 0.72
            self.backdropDimView.alpha = 1.0
            self.previewPill.alpha = 1.0
            self.previewPill.transform = .identity
        }

        for (i, item) in itemViews.enumerated() {
            let layout = itemLayouts[i]
            UIView.animate(
                withDuration: 0.42,
                delay: layout.staggerDelay,
                usingSpringWithDamping: 0.70,
                initialSpringVelocity: 0.55,
                options: [.allowUserInteraction, .beginFromCurrentState]
            ) {
                item.center = item.baseCenter
                item.transform = CGAffineTransform(rotationAngle: item.baseRotation)
                item.alpha = 1.0
            }
        }
    }

    func updateDragLocation(inOverlay point: CGPoint) {
        let hitIdx = DynamicPillDeckMath.nearestArcFanIndex(
            pointX: Double(point.x),
            pointY: Double(point.y),
            layouts: itemLayouts,
            maxHitDistance: 54.0
        )
        guard hitIdx != hoveredIndex else { return }
        hoveredIndex = hitIdx
        for (i, item) in itemViews.enumerated() {
            item.isHovered = (i == hitIdx)
        }
        if let idx = hitIdx, itemViews.indices.contains(idx) {
            selectionFeedback.selectionChanged()
            updatePreviewPill(for: itemViews[idx].kind, isHovering: true)
        } else {
            updatePreviewPill(for: currentFrontKind, isHovering: false)
        }
    }

    /// Returns the hovered card if the user dragged onto an arc item before releasing; otherwise keeps the fan open for tapping.
    func commitHoveredSelectionIfAny() -> DynamicPillCardKind? {
        guard let idx = hoveredIndex, itemViews.indices.contains(idx) else {
            return nil
        }
        return itemViews[idx].kind
    }

    func dismiss(animated: Bool, completion: (() -> Void)? = nil) {
        isUserInteractionEnabled = false
        if !animated || UIAccessibility.isReduceMotionEnabled {
            removeFromSuperview()
            completion?()
            return
        }
        UIView.animate(
            withDuration: 0.22,
            delay: 0,
            options: [.curveEaseIn, .beginFromCurrentState],
            animations: {
                self.backdropBlurView.alpha = 0
                self.backdropDimView.alpha = 0
                self.previewPill.alpha = 0
                self.previewPill.transform = CGAffineTransform(translationX: 0, y: 10).scaledBy(x: 0.90, y: 0.90)
                for item in self.itemViews {
                    item.center = self.anchorPointInSelf
                    item.transform = CGAffineTransform(scaleX: 0.30, y: 0.30)
                    item.alpha = 0
                }
            },
            completion: { _ in
                self.removeFromSuperview()
                completion?()
            }
        )
    }

    private func updatePreviewPill(for kind: DynamicPillCardKind, isHovering: Bool) {
        let content = contentsSnapshot[kind] ?? MarcoDynamicPillCardContent(title: kind.displayName, subtitle: "")
        previewTitleLabel.text = isHovering ? "松手打开 · \(kind.displayName)" : kind.displayName
        let sub = content.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        previewSubtitleLabel.text = sub.isEmpty ? "滑动或轻点选择卡片" : sub
    }

    @objc private func handleBackdropTapped() {
        MarcoHaptics.selection()
        onDismiss?()
    }

    @objc private func handleItemTapped(_ sender: MarcoArcFanCardItemView) {
        MarcoHaptics.selection()
        onSelectKind?(sender.kind)
    }
}

// MARK: - Native iOS Tactile Dynamic Pill Dock

/// Native UIKit tactile Dynamic Pill Dock delivering the refined Android `MobileDynamicPill`
/// ceramic/gemstone card deck craftsmanship in pure Core Animation, augmented with:
/// 1. 360-degree omni-directional peel-and-tuck stacked card physics (`DynamicPillDeckMath`).
/// 2. Long-press macOS Dock-style curved semi-arc fan-out showcase (`MarcoDynamicPillArcFanOverlay`).
/// 3. Scroll-down morph into a sleek centered slim `Logo + Marco Movie` capsule that springs back
///    to the full Dynamic Pill when scrolling stops.
public final class MarcoDynamicPillDockView: UIView, UIPointerInteractionDelegate, UIGestureRecognizerDelegate {
    public static let expandedHeight: CGFloat = 64.0
    public static let compactLandscapeHeight: CGFloat = 54.0
    public static let slimMinimizedHeight: CGFloat = 38.0
    public static let slimMinimizedWidth: CGFloat = 166.0
    public static let pillSpacing: CGFloat = 10.0

    // MARK: - Public Callbacks & State

    public var onTapCard: ((DynamicPillCardKind) -> Void)?
    public var onSelectSearch: (() -> Void)?
    public var onSelectSettings: (() -> Void)?
    public var onMenuAction: ((MarcoDockMenuAction) -> Void)?
    public var onRequestSwitchToClassicDock: (() -> Void)?
    public var onSelectSection: ((AppSection) -> Void)?
    public var onTapSlimBrandCard: (() -> Void)?

    public private(set) var frontCard: DynamicPillCardKind = .brand
    public private(set) var selectedSection: AppSection = .home
    public private(set) var scrollCondenseProgress: CGFloat = 0.0
    public private(set) var isScrollMinimized: Bool = false

    public var isCompactLandscape: Bool = false {
        didSet {
            guard isCompactLandscape != oldValue else { return }
            applyCompactMetrics()
        }
    }

    public var currentDockHeight: CGFloat {
        isCompactLandscape ? Self.compactLandscapeHeight : Self.expandedHeight
    }

    // MARK: - Testing Hooks

    public var outerCapsuleViewForTesting: UIView {
        capsuleShadowContainer
    }

    public var searchActionButtonForTesting: UIButton {
        searchButton
    }

    public var settingsActionButtonForTesting: UIButton {
        settingsButton
    }

    public var deckActionButtonForTesting: UIButton {
        deckTapControl
    }

    public var slimBrandButtonForTesting: UIButton {
        slimBrandButton
    }

    public var isArcFanPresentedForTesting: Bool {
        activeArcFanOverlay?.superview != nil
    }

    public var arcFanItemCountForTesting: Int {
        activeArcFanOverlay?.itemCount ?? 0
    }

    public func presentArcFanForTesting(animated: Bool = false) {
        presentArcFanOverlay(animated: animated)
    }

    public func dismissArcFanForTesting(animated: Bool = false) {
        dismissArcFanIfNeeded(animated: animated)
    }

    public func cardContentForTesting(_ kind: DynamicPillCardKind) -> MarcoDynamicPillCardContent {
        cardContents[kind] ?? MarcoDynamicPillCardContent(title: kind.displayName, subtitle: "")
    }

    /// Deterministic test helper to advance to the next card cleanly without gesture flakiness.
    public func advanceCardForTesting(animated: Bool = false) {
        if animated && !UIAccessibility.isReduceMotionEnabled {
            performPeelAndTuck(direction: CGPoint(x: 0, y: -1), startOffset: .zero)
        } else {
            frontCard = frontCard.next
            syncVisibleCards()
            triggerBrandHintIfNeeded()
        }
    }

    // MARK: - Subviews

    private let capsuleShadowContainer = UIView()
    private let capsuleClipView = UIView()
    private let capsuleBlurView = UIVisualEffectView(effect: nil)
    private let capsuleGradientLayer = CAGradientLayer()
    private let capsuleRimLayer = CAGradientLayer()
    private let capsuleRimMaskLayer = CAShapeLayer()
    private let capsuleInnerHighlightLayer = CAGradientLayer()

    // Full Dynamic Pill content row
    private let fullContentContainer = UIView()
    private let deckStageView = UIView()
    private let rearCard2View = MarcoTactilePillCardView()
    private let rearCard1View = MarcoTactilePillCardView()
    private let frontCardView = MarcoTactilePillCardView()
    private let flyingCardView = MarcoTactilePillCardView()
    private let deckTapControl = UIButton(type: .custom)

    private let dividerView = UIView()
    private let searchButton = MarcoTactileCircleButton(type: .custom)
    private let settingsButton = MarcoTactileCircleButton(type: .custom)

    // Scroll-down minimized slim Logo + Text card
    private let slimBrandButton = UIButton(type: .custom)
    private let slimLogoImageView = UIImageView()
    private let slimTitleLabel = UILabel()
    private let slimChevronView = UIImageView()

    private var heightConstraint: NSLayoutConstraint?
    private var currentDeckFrameInStage: CGRect = .zero
    private var activeArcFanOverlay: MarcoDynamicPillArcFanOverlay?
    private var deckPanGesture: UIPanGestureRecognizer?
    private var deckLongPressGesture: UILongPressGestureRecognizer?

    // MARK: - Live Data & Physics State

    private var cardContents: [DynamicPillCardKind: MarcoDynamicPillCardContent] = [
        .brand: MarcoDynamicPillCardContent(title: "Marco Movie", subtitle: "点击回到首页顶部"),
        .resume: MarcoDynamicPillCardContent(title: "继续观看", subtitle: "播放影片后自动出现在这里", badge: "续播"),
        .source: MarcoDynamicPillCardContent(title: "切换片源", subtitle: "轻点一键切换片源", badge: "换源"),
        .live: MarcoDynamicPillCardContent(title: "电视直播", subtitle: "轻点进入高清频道直播", badge: "直播"),
        .cloud: MarcoDynamicPillCardContent(title: "云盘中心", subtitle: "管理网盘账号与个人媒体库", badge: "网盘"),
        .favorites: MarcoDynamicPillCardContent(title: "追剧收藏", subtitle: "轻点查看收藏与我的片单", badge: "收藏"),
    ]

    private var hasWatchHistory: Bool = false
    private var isDraggingDeck: Bool = false
    private var isAnimatingDeck: Bool = false
    private var pendingPlaybackReturn: Bool = false
    private var brandHintDismissWorkItem: DispatchWorkItem?
    private let selectionFeedback = UISelectionFeedbackGenerator()

    // MARK: - Init & Lifecycle

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        brandHintDismissWorkItem?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    public override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: currentDockHeight)
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            if traitCollection.verticalSizeClass == .compact {
                isCompactLandscape = true
            }
            refreshMaterialsAndPalette()
            rebuildActionMenus()
            triggerBrandHintIfNeeded()
        } else {
            brandHintDismissWorkItem?.cancel()
            brandHintDismissWorkItem = nil
            dismissArcFanIfNeeded(animated: false)
        }
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            refreshMaterialsAndPalette()
            rebuildActionMenus()
        }
        if previousTraitCollection?.verticalSizeClass != traitCollection.verticalSizeClass,
           traitCollection.verticalSizeClass != .unspecified
        {
            isCompactLandscape = (traitCollection.verticalSizeClass == .compact)
        }
    }

    // MARK: - Setup

    private func setupHierarchy() {
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = false
        accessibilityIdentifier = "marco.dynamic_pill.container"

        let hC = heightAnchor.constraint(equalToConstant: currentDockHeight)
        heightConstraint = hC
        hC.isActive = true

        // 1. Sculpted outer frosted-capsule shell (shadow container + clipped blur/gradient surface)
        capsuleShadowContainer.backgroundColor = .clear
        capsuleShadowContainer.clipsToBounds = false
        capsuleShadowContainer.accessibilityIdentifier = "marco.dynamic_pill.shell"
        addSubview(capsuleShadowContainer)

        capsuleClipView.backgroundColor = .clear
        capsuleClipView.layer.cornerCurve = .continuous
        capsuleClipView.clipsToBounds = true
        capsuleShadowContainer.addSubview(capsuleClipView)

        capsuleBlurView.isUserInteractionEnabled = false
        capsuleClipView.addSubview(capsuleBlurView)

        capsuleGradientLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        capsuleGradientLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        capsuleClipView.layer.addSublayer(capsuleGradientLayer)

        capsuleRimLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        capsuleRimLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        capsuleRimMaskLayer.fillColor = UIColor.clear.cgColor
        capsuleRimMaskLayer.strokeColor = UIColor.black.cgColor
        capsuleRimLayer.mask = capsuleRimMaskLayer
        capsuleClipView.layer.addSublayer(capsuleRimLayer)

        capsuleInnerHighlightLayer.startPoint = CGPoint(x: 0.06, y: 0.5)
        capsuleInnerHighlightLayer.endPoint = CGPoint(x: 0.94, y: 0.5)
        capsuleInnerHighlightLayer.locations = [0.0, 0.25, 0.75, 1.0]
        capsuleClipView.layer.addSublayer(capsuleInnerHighlightLayer)

        // 2. Full Dynamic Pill content row (unclipped so cards peel & fly freely in 360°)
        fullContentContainer.backgroundColor = .clear
        fullContentContainer.clipsToBounds = false
        capsuleShadowContainer.addSubview(fullContentContainer)

        deckStageView.backgroundColor = .clear
        deckStageView.clipsToBounds = false
        deckStageView.accessibilityIdentifier = "marco.dynamic_pill.deck"
        fullContentContainer.addSubview(deckStageView)

        rearCard2View.layer.zPosition = 1
        rearCard1View.layer.zPosition = 2
        frontCardView.layer.zPosition = 3
        flyingCardView.layer.zPosition = 20
        flyingCardView.isHidden = true
        flyingCardView.alpha = 0

        deckStageView.addSubview(rearCard2View)
        deckStageView.addSubview(rearCard1View)
        deckStageView.addSubview(frontCardView)
        deckStageView.addSubview(flyingCardView)

        deckTapControl.backgroundColor = .clear
        deckTapControl.isExclusiveTouch = true
        deckTapControl.layer.zPosition = 30
        deckTapControl.accessibilityIdentifier = "marco.dynamic_pill.deck_button"
        deckTapControl.accessibilityHint = "轻点打开，任意方向轻滑切换卡片，长按展开半弧形快捷卡片"
        deckTapControl.addTarget(self, action: #selector(handleDeckTouchDown), for: .touchDown)
        deckTapControl.addTarget(self, action: #selector(handleDeckTouchCancel), for: [.touchDragExit, .touchCancel])
        deckTapControl.addTarget(self, action: #selector(handleDeckTapped), for: .touchUpInside)
        deckTapControl.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "下一张卡片") { [weak self] _ in
                guard let self = self, !self.isAnimatingDeck else { return false }
                self.performPeelAndTuck(direction: CGPoint(x: 0, y: -1), startOffset: .zero)
                return true
            },
            UIAccessibilityCustomAction(name: "展开半弧形快捷卡片") { [weak self] _ in
                self?.presentArcFanOverlay(animated: true)
                return true
            },
        ]
        deckStageView.addSubview(deckTapControl)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleDeckPan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.cancelsTouchesInView = true
        pan.delegate = self
        deckTapControl.addGestureRecognizer(pan)
        deckPanGesture = pan

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleDeckLongPress(_:)))
        longPress.minimumPressDuration = 0.34
        longPress.allowableMovement = 14.0
        longPress.delegate = self
        deckTapControl.addGestureRecognizer(longPress)
        deckLongPressGesture = longPress

        dividerView.isUserInteractionEnabled = false
        fullContentContainer.addSubview(dividerView)

        configureActionButton(
            searchButton,
            identifier: "marco.dynamic_pill.search",
            label: "搜索",
            action: #selector(handleSearchTapped)
        )
        configureActionButton(
            settingsButton,
            identifier: "marco.dynamic_pill.settings",
            label: "设置",
            action: #selector(handleSettingsTapped)
        )
        fullContentContainer.addSubview(searchButton)
        fullContentContainer.addSubview(settingsButton)

        // 3. Minimized slim Logo + Text card (shown while scrolling downward)
        slimBrandButton.backgroundColor = .clear
        slimBrandButton.alpha = 0
        slimBrandButton.isHidden = true
        slimBrandButton.accessibilityIdentifier = "marco.dynamic_pill.slim_brand"
        slimBrandButton.accessibilityLabel = "Marco Movie，轻点回到首页顶部"
        slimBrandButton.addTarget(self, action: #selector(handleSlimBrandTapped), for: .touchUpInside)
        capsuleShadowContainer.addSubview(slimBrandButton)

        slimLogoImageView.contentMode = .scaleAspectFit
        slimLogoImageView.layer.cornerCurve = .continuous
        slimLogoImageView.layer.cornerRadius = 5.5
        slimLogoImageView.clipsToBounds = true
        slimLogoImageView.isUserInteractionEnabled = false
        slimBrandButton.addSubview(slimLogoImageView)

        slimTitleLabel.text = "Marco Movie"
        slimTitleLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .bold)
        slimTitleLabel.lineBreakMode = .byTruncatingTail
        slimTitleLabel.isUserInteractionEnabled = false
        slimBrandButton.addSubview(slimTitleLabel)

        slimChevronView.contentMode = .scaleAspectFit
        slimChevronView.isUserInteractionEnabled = false
        slimBrandButton.addSubview(slimChevronView)

        accessibilityElements = [deckTapControl, searchButton, settingsButton, slimBrandButton]

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleReduceTransparencyChanged),
            name: UIAccessibility.reduceTransparencyStatusDidChangeNotification,
            object: nil
        )

        refreshMaterialsAndPalette()
        syncVisibleCards()
        rebuildActionMenus()
    }

    private func configureActionButton(
        _ button: MarcoTactileCircleButton,
        identifier: String,
        label: String,
        action: Selector
    ) {
        button.accessibilityIdentifier = identifier
        button.accessibilityLabel = label
        button.isExclusiveTouch = true
        if #available(iOS 17.0, *) {
            button.isSymbolAnimationEnabled = true
        }
        button.addTarget(self, action: action, for: .touchUpInside)
        button.addInteraction(UIPointerInteraction(delegate: self))
    }

    // MARK: - Public Data & State API

    public func updateCard(_ kind: DynamicPillCardKind, content: MarcoDynamicPillCardContent) {
        let previous = cardContents[kind]
        cardContents[kind] = content
        if kind == .resume {
            hasWatchHistory = (content.progress != nil) || (content.poster != nil) || (content.title != "继续观看")
        }
        if previous != content && !isDraggingDeck && !isAnimatingDeck {
            syncVisibleCards()
        } else if previous != content, kind == frontCard {
            frontCardView.configure(kind: kind, content: content, shadowStrength: 1.0)
            updateDeckAccessibility()
        }
    }

    public func setHasWatchHistory(_ hasHistory: Bool) {
        hasWatchHistory = hasHistory
    }

    /// Strict playback-return Resume activation: smoothly brings `.resume` to the front when history exists.
    public func markPlaybackReturned(animated: Bool = true) {
        guard hasWatchHistory else { return }
        if isDraggingDeck || isAnimatingDeck {
            pendingPlaybackReturn = true
            return
        }
        let target = DynamicPillDeckMath.resolveCardOnPlaybackReturn(
            current: frontCard,
            hasWatchHistory: hasWatchHistory
        )
        guard target != frontCard else {
            syncVisibleCards()
            return
        }
        frontCard = target
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.transition(
                with: frontCardView,
                duration: 0.24,
                options: [.transitionCrossDissolve, .allowUserInteraction],
                animations: {
                    self.syncVisibleCards()
                }
            )
        } else {
            syncVisibleCards()
        }
    }

    public func setSelectedSection(_ section: AppSection, animated: Bool) {
        let normalized: AppSection = (section == .discover) ? .home : section
        let changed = (selectedSection != normalized)
        selectedSection = normalized
        refreshActionButtonsAppearance()
        if changed {
            rebuildActionMenus()
        }
    }

    /// Morphs between the full Dynamic Pill (`minimized = false`) and the slim centered
    /// `Logo + Marco Movie` capsule (`minimized = true`) during downward Home scroll.
    public func setScrollMinimized(_ minimized: Bool, animated: Bool) {
        guard isScrollMinimized != minimized else { return }
        if minimized && (isDraggingDeck || isAnimatingDeck || activeArcFanOverlay != nil) {
            return
        }
        isScrollMinimized = minimized
        scrollCondenseProgress = minimized ? 1.0 : 0.0

        if !minimized {
            fullContentContainer.isHidden = false
            fullContentContainer.isUserInteractionEnabled = true
        } else {
            slimBrandButton.isHidden = false
            slimBrandButton.isUserInteractionEnabled = true
        }

        let applyLayout = {
            self.layoutCapsuleAndContents()
            self.fullContentContainer.alpha = minimized ? 0.0 : 1.0
            self.fullContentContainer.transform = minimized
                ? CGAffineTransform(scaleX: 0.86, y: 0.86)
                : .identity
            self.slimBrandButton.alpha = minimized ? 1.0 : 0.0
            self.slimBrandButton.transform = minimized
                ? .identity
                : CGAffineTransform(scaleX: 0.86, y: 0.86)
        }
        let finish = {
            self.fullContentContainer.isHidden = self.isScrollMinimized
            self.fullContentContainer.isUserInteractionEnabled = !self.isScrollMinimized
            self.slimBrandButton.isHidden = !self.isScrollMinimized
            self.slimBrandButton.isUserInteractionEnabled = self.isScrollMinimized
        }

        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: minimized ? 0.30 : 0.38,
                delay: 0,
                usingSpringWithDamping: minimized ? 0.88 : 0.80,
                initialSpringVelocity: 0.25,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: applyLayout,
                completion: { _ in finish() }
            )
        } else {
            applyLayout()
            finish()
        }
    }

    /// Backwards-compatible scroll condense hook used by `RootNavigationCoordinator`.
    public func updateScrollCondenseProgress(_ progress: CGFloat) {
        let clamped = min(1.0, max(0.0, progress))
        scrollCondenseProgress = clamped
        setScrollMinimized(clamped >= 0.5, animated: true)
    }

    /// Backwards-compatible scroll settle hook used by `RootNavigationCoordinator`.
    public func settleScrollCondenseProgress(_ progress: CGFloat, animated: Bool) {
        let clamped = min(1.0, max(0.0, progress))
        scrollCondenseProgress = clamped
        setScrollMinimized(clamped >= 0.5, animated: animated)
    }

    public func dismissArcFanIfNeeded(animated: Bool = true) {
        guard let overlay = activeArcFanOverlay else { return }
        activeArcFanOverlay = nil
        overlay.dismiss(animated: animated)
    }

    // MARK: - Layout

    private func applyCompactMetrics() {
        heightConstraint?.constant = currentDockHeight
        frontCardView.setCompactMetrics(isCompactLandscape)
        rearCard1View.setCompactMetrics(isCompactLandscape)
        rearCard2View.setCompactMetrics(isCompactLandscape)
        flyingCardView.setCompactMetrics(isCompactLandscape)
        searchButton.setVisualDiameter(isCompactLandscape ? 38.0 : 42.0)
        settingsButton.setVisualDiameter(isCompactLandscape ? 38.0 : 42.0)
        refreshActionButtonsAppearance()
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        layoutCapsuleAndContents()
    }

    private func layoutCapsuleAndContents() {
        let cw = bounds.width
        let ch = bounds.height
        guard cw > 1.0, ch > 1.0 else { return }

        let fullH = min(currentDockHeight, ch)
        let targetW: CGFloat = isScrollMinimized ? min(Self.slimMinimizedWidth, cw) : cw
        let targetH: CGFloat = isScrollMinimized ? min(Self.slimMinimizedHeight, fullH) : fullH
        let shellFrame = CGRect(
            x: (cw - targetW) * 0.5,
            y: ch - targetH,
            width: targetW,
            height: targetH
        )
        let radius = targetH * 0.5
        let scale = window?.screen.scale ?? UIScreen.main.scale
        let pixel = 1.0 / max(scale, 1.0)

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        capsuleShadowContainer.frame = shellFrame
        capsuleShadowContainer.layer.shadowPath = UIBezierPath(
            roundedRect: capsuleShadowContainer.bounds,
            cornerRadius: radius
        ).cgPath

        capsuleClipView.frame = capsuleShadowContainer.bounds
        capsuleClipView.layer.cornerRadius = radius
        capsuleBlurView.frame = capsuleClipView.bounds
        capsuleGradientLayer.frame = capsuleClipView.bounds
        capsuleRimLayer.frame = capsuleClipView.bounds
        capsuleRimMaskLayer.lineWidth = pixel * 1.15
        capsuleRimMaskLayer.path = UIBezierPath(
            roundedRect: capsuleClipView.bounds.insetBy(dx: pixel * 0.6, dy: pixel * 0.6),
            cornerRadius: max(1.0, radius - pixel * 0.6)
        ).cgPath
        capsuleInnerHighlightLayer.frame = CGRect(
            x: radius * 0.55,
            y: pixel,
            width: max(0.0, targetW - radius * 1.10),
            height: pixel
        )

        // Layout full pill content using full width geometry so morph animation cross-fades cleanly
        let fullBounds = CGRect(x: 0, y: 0, width: cw, height: fullH)
        fullContentContainer.bounds = fullBounds
        fullContentContainer.center = CGPoint(x: targetW * 0.5, y: targetH * 0.5)

        let sidePad: CGFloat = 10.0
        let btnHitSide: CGFloat = 44.0
        let btnVisualSide: CGFloat = isCompactLandscape ? 38.0 : 42.0
        let btnGap: CGFloat = isCompactLandscape ? 2.0 : 4.0
        let dividerGap: CGFloat = 7.0

        searchButton.setVisualDiameter(btnVisualSide)
        settingsButton.setVisualDiameter(btnVisualSide)

        let settingsX = cw - sidePad - btnHitSide
        let searchX = settingsX - btnGap - btnHitSide
        let btnY = (fullH - btnHitSide) * 0.5
        settingsButton.frame = CGRect(x: settingsX, y: btnY, width: btnHitSide, height: btnHitSide)
        searchButton.frame = CGRect(x: searchX, y: btnY, width: btnHitSide, height: btnHitSide)

        let divH: CGFloat = isCompactLandscape ? 22.0 : 28.0
        let divX = searchX - dividerGap - pixel
        dividerView.frame = CGRect(x: divX, y: (fullH - divH) * 0.5, width: pixel, height: divH)

        let deckW = max(132.0, divX - dividerGap - sidePad)
        deckStageView.frame = CGRect(x: sidePad, y: 0, width: deckW, height: fullH)

        let cardH = max(38.0, fullH - (isCompactLandscape ? 14.0 : 16.0))
        let cardFrame = CGRect(x: 0, y: (fullH - cardH) * 0.5 - 1.5, width: deckW, height: cardH)
        currentDeckFrameInStage = cardFrame
        deckTapControl.frame = CGRect(x: 0, y: 0, width: deckW, height: fullH)

        if !isDraggingDeck && !isAnimatingDeck {
            let cardCenter = CGPoint(x: cardFrame.midX, y: cardFrame.midY)
            for card in [rearCard2View, rearCard1View, frontCardView, flyingCardView] {
                card.bounds = CGRect(origin: .zero, size: cardFrame.size)
                card.center = cardCenter
            }
            applyRestingStackTransforms()
        }

        // Layout slim Logo + Text card inside shell bounds
        slimBrandButton.frame = capsuleShadowContainer.bounds
        let slimW = slimBrandButton.bounds.width
        let slimH = slimBrandButton.bounds.height
        let logoSide: CGFloat = 20.0
        let chevronW: CGFloat = 10.0
        let titleW = min(slimW - logoSide - chevronW - 34.0, ceil(slimTitleLabel.intrinsicContentSize.width) + 2.0)
        let totalSlimContentW = logoSide + 7.0 + titleW + 5.0 + chevronW
        let startX = max(12.0, (slimW - totalSlimContentW) * 0.5)
        slimLogoImageView.frame = CGRect(
            x: startX,
            y: (slimH - logoSide) * 0.5,
            width: logoSide,
            height: logoSide
        )
        slimTitleLabel.frame = CGRect(
            x: slimLogoImageView.frame.maxX + 7.0,
            y: (slimH - 18.0) * 0.5,
            width: titleW,
            height: 18.0
        )
        slimChevronView.frame = CGRect(
            x: slimTitleLabel.frame.maxX + 5.0,
            y: (slimH - 10.0) * 0.5,
            width: chevronW,
            height: 10.0
        )

        CATransaction.commit()
    }

    private func applyRestingStackTransforms() {
        frontCardView.alpha = 1.0
        frontCardView.transform = .identity

        rearCard1View.alpha = 0.86
        rearCard1View.transform = CGAffineTransform(translationX: 0, y: 3.4).scaledBy(x: 0.94, y: 0.94)

        rearCard2View.alpha = 0.62
        rearCard2View.transform = CGAffineTransform(translationX: 0, y: 6.4).scaledBy(x: 0.88, y: 0.88)
    }

    /// Pass transparent gutter touches cleanly to content underneath (critical when minimized to slim card!).
    public override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled else { return nil }
        let ptInShell = convert(point, to: capsuleShadowContainer)
        guard capsuleShadowContainer.bounds.contains(ptInShell) else { return nil }
        guard let hit = super.hitTest(point, with: event) else { return nil }
        if hit === self || hit === capsuleShadowContainer || hit === capsuleClipView || hit === fullContentContainer || hit === deckStageView {
            return nil
        }
        return hit
    }

    // MARK: - Materials & Appearance

    @objc private func handleReduceTransparencyChanged() {
        refreshMaterialsAndPalette()
        setNeedsLayout()
    }

    private func refreshMaterialsAndPalette() {
        let dark = (traitCollection.userInterfaceStyle == .dark)
        let reduceTrans = UIAccessibility.isReduceTransparencyEnabled

        if reduceTrans {
            capsuleBlurView.effect = nil
            capsuleGradientLayer.colors = dark
                ? [MarcoDynamicPillPalette.hex(0xFF171B26).cgColor, MarcoDynamicPillPalette.hex(0xFF0A0D15).cgColor]
                : [MarcoDynamicPillPalette.hex(0xFFEAEFF7).cgColor, MarcoDynamicPillPalette.hex(0xFFD8E0EE).cgColor]
        } else {
            capsuleBlurView.effect = UIBlurEffect(style: dark ? .systemChromeMaterialDark : .systemChromeMaterialLight)
            capsuleGradientLayer.colors = dark
                ? [MarcoDynamicPillPalette.hex(0xDA171B26).cgColor, MarcoDynamicPillPalette.hex(0xE80A0D15).cgColor]
                : [MarcoDynamicPillPalette.hex(0xD8EAEFF7).cgColor, MarcoDynamicPillPalette.hex(0xE2D8E0EE).cgColor]
        }

        capsuleRimLayer.colors = dark
            ? [UIColor.white.withAlphaComponent(0.26).cgColor, UIColor.white.withAlphaComponent(0.08).cgColor]
            : [UIColor.white.withAlphaComponent(0.96).cgColor, MarcoDynamicPillPalette.hex(0x260F172A).cgColor]

        capsuleInnerHighlightLayer.colors = [
            UIColor.clear.cgColor,
            UIColor.white.withAlphaComponent(dark ? 0.16 : 0.72).cgColor,
            UIColor.white.withAlphaComponent(dark ? 0.10 : 0.45).cgColor,
            UIColor.clear.cgColor,
        ]

        capsuleShadowContainer.layer.shadowColor = UIColor.black.cgColor
        capsuleShadowContainer.layer.shadowOpacity = dark ? 0.36 : 0.15
        capsuleShadowContainer.layer.shadowRadius = dark ? 18.0 : 14.0
        capsuleShadowContainer.layer.shadowOffset = CGSize(width: 0, height: dark ? 9.0 : 7.0)

        dividerView.backgroundColor = (dark ? UIColor.white : MarcoDynamicPillPalette.hex(0xFF0F172A))
            .withAlphaComponent(dark ? 0.16 : 0.11)

        // Slim Logo + Text card visuals
        if let mark = UIImage(named: "BrandLogoMark")?.withRenderingMode(.alwaysOriginal) {
            slimLogoImageView.image = mark
        } else {
            slimLogoImageView.image = MarcoSymbols.image(
                "film",
                pointSize: 16.0,
                weight: .semibold,
                hierarchicalColor: MarcoColors.accentTint.resolvedColor(with: traitCollection)
            )
        }
        slimTitleLabel.textColor = MarcoDynamicPillPalette.titleInk(dark: dark)
        slimChevronView.image = MarcoSymbols.image(
            "chevron.up",
            pointSize: 9.5,
            weight: .bold,
            hierarchicalColor: MarcoDynamicPillPalette.titleInk(dark: dark).withAlphaComponent(0.45)
        )

        frontCardView.refreshPalette(shadowStrength: 1.0)
        rearCard1View.refreshPalette(shadowStrength: 0.4)
        rearCard2View.refreshPalette(shadowStrength: 0.2)
        flyingCardView.refreshPalette(shadowStrength: 1.25)
        refreshActionButtonsAppearance()
    }

    private func refreshActionButtonsAppearance() {
        let dark = (traitCollection.userInterfaceStyle == .dark)
        let pointSize: CGFloat = isCompactLandscape ? 16.0 : 18.0
        let inactiveInk = MarcoDynamicPillPalette.titleInk(dark: dark)
        let accent = MarcoColors.accentTint.resolvedColor(with: traitCollection)
        let settingsActive = (selectedSection == .settings)

        searchButton.applyStyle(dark: dark, active: false, accentColor: accent)
        settingsButton.applyStyle(dark: dark, active: settingsActive, accentColor: accent)

        let searchImage = MarcoSymbols.image(
            "magnifyingglass",
            pointSize: pointSize,
            weight: .semibold,
            hierarchicalColor: inactiveInk
        )
        let settingsImage = MarcoSymbols.image(
            settingsActive ? "gearshape.fill" : "gearshape",
            pointSize: pointSize,
            weight: .semibold,
            hierarchicalColor: settingsActive ? .white : inactiveInk
        )

        searchButton.setImage(searchImage, for: .normal)
        searchButton.tintColor = inactiveInk

        settingsButton.setImage(settingsImage, for: .normal)
        settingsButton.tintColor = settingsActive ? .white : inactiveInk
    }

    // MARK: - Card Stack Sync & Brand Micro-Caption

    private func syncVisibleCards() {
        let k0 = frontCard
        let k1 = k0.next
        let k2 = k1.next

        let c0 = cardContents[k0] ?? MarcoDynamicPillCardContent(title: k0.displayName, subtitle: "")
        let c1 = cardContents[k1] ?? MarcoDynamicPillCardContent(title: k1.displayName, subtitle: "")
        let c2 = cardContents[k2] ?? MarcoDynamicPillCardContent(title: k2.displayName, subtitle: "")

        frontCardView.configure(kind: k0, content: c0, shadowStrength: 1.0)
        rearCard1View.configure(kind: k1, content: c1, shadowStrength: 0.4)
        rearCard2View.configure(kind: k2, content: c2, shadowStrength: 0.2)
        applyRestingStackTransforms()
        updateDeckAccessibility()
    }

    private func updateDeckAccessibility() {
        deckTapControl.accessibilityLabel = frontCardView.accessibilitySummary()
        deckTapControl.accessibilityValue = "\(frontCard.rawValue + 1) / \(DynamicPillCardKind.allCases.count)"
    }

    private func triggerBrandHintIfNeeded() {
        brandHintDismissWorkItem?.cancel()
        brandHintDismissWorkItem = nil
        guard frontCard == .brand else { return }

        if UIAccessibility.isReduceMotionEnabled {
            frontCardView.applyBrandHintVisual(alpha: 0.0)
            return
        }

        frontCardView.applyBrandHintVisual(alpha: 0.0)
        UIView.animate(
            withDuration: 0.28,
            delay: 0.04,
            options: [.curveEaseOut, .allowUserInteraction, .beginFromCurrentState],
            animations: {
                self.frontCardView.applyBrandHintVisual(
                    alpha: CGFloat(DynamicPillDeckMath.brandHintAlpha(elapsedSeconds: 0.5))
                )
            }
        )

        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.frontCard == .brand, !self.isDraggingDeck else { return }
            UIView.animate(
                withDuration: 0.95,
                delay: 0,
                options: [.curveEaseInOut, .allowUserInteraction, .beginFromCurrentState],
                animations: {
                    self.frontCardView.applyBrandHintVisual(alpha: 0.0)
                }
            )
        }
        brandHintDismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.10, execute: work)
    }

    // MARK: - Long-Press macOS-Style Curved Semi-Arc Fan Showcase

    @objc private func handleDeckLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard !isScrollMinimized, !isAnimatingDeck else { return }
        switch gesture.state {
        case .began:
            isDraggingDeck = false
            brandHintDismissWorkItem?.cancel()
            frontCardView.transform = .identity
            MarcoHaptics.medium()
            presentArcFanOverlay(animated: true)

        case .changed:
            if let overlay = activeArcFanOverlay {
                let pt = gesture.location(in: overlay)
                overlay.updateDragLocation(inOverlay: pt)
            }

        case .ended:
            if let overlay = activeArcFanOverlay, let chosen = overlay.commitHoveredSelectionIfAny() {
                selectCardFromArcFan(chosen)
            }

        case .cancelled, .failed:
            dismissArcFanIfNeeded(animated: true)

        default:
            break
        }
    }

    private func presentArcFanOverlay(animated: Bool) {
        dismissArcFanIfNeeded(animated: false)
        guard let hostView = window ?? superview else { return }
        let anchorInStage = CGPoint(
            x: currentDeckFrameInStage.width > 1 ? currentDeckFrameInStage.midX : deckStageView.bounds.midX,
            y: currentDeckFrameInStage.width > 1 ? currentDeckFrameInStage.minY : 0
        )
        let anchorInHost = deckStageView.convert(anchorInStage, to: hostView)

        let overlay = MarcoDynamicPillArcFanOverlay(frame: hostView.bounds)
        overlay.onSelectKind = { [weak self] kind in
            self?.selectCardFromArcFan(kind)
        }
        overlay.onDismiss = { [weak self] in
            self?.dismissArcFanIfNeeded(animated: true)
        }
        activeArcFanOverlay = overlay
        overlay.present(
            in: hostView,
            anchorPointInHost: anchorInHost,
            contents: cardContents,
            currentKind: frontCard,
            animated: animated
        )
    }

    private func selectCardFromArcFan(_ kind: DynamicPillCardKind) {
        dismissArcFanIfNeeded(animated: true)
        if frontCard != kind {
            frontCard = kind
            syncVisibleCards()
            triggerBrandHintIfNeeded()
        }
        MarcoHaptics.selection()
        onTapCard?(kind)
    }

    // MARK: - 360-Degree Omni-Directional Card Peel & Tuck

    @objc private func handleDeckTouchDown() {
        guard !isDraggingDeck, !isAnimatingDeck, activeArcFanOverlay == nil, !UIAccessibility.isReduceMotionEnabled else { return }
        UIView.animate(
            withDuration: 0.14,
            delay: 0,
            options: [.allowUserInteraction, .beginFromCurrentState],
            animations: {
                self.frontCardView.transform = CGAffineTransform(scaleX: 0.972, y: 0.972)
            }
        )
    }

    @objc private func handleDeckTouchCancel() {
        guard !isDraggingDeck else { return }
        UIView.animate(
            withDuration: 0.22,
            delay: 0,
            usingSpringWithDamping: 0.80,
            initialSpringVelocity: 0.2,
            options: [.allowUserInteraction, .beginFromCurrentState],
            animations: {
                self.frontCardView.transform = .identity
            }
        )
    }

    @objc private func handleDeckTapped() {
        handleDeckTouchCancel()
        guard !isDraggingDeck, !isAnimatingDeck, activeArcFanOverlay == nil else { return }
        MarcoHaptics.selection()
        onTapCard?(frontCard)
    }

    @objc private func handleSlimBrandTapped() {
        MarcoHaptics.selection()
        setScrollMinimized(false, animated: true)
        if let onTapSlimBrandCard {
            onTapSlimBrandCard()
        } else {
            onMenuAction?(.scrollToTop)
        }
    }

    @objc private func handleDeckPan(_ pan: UIPanGestureRecognizer) {
        guard !isAnimatingDeck, activeArcFanOverlay == nil, !isScrollMinimized else { return }
        let translation = pan.translation(in: deckStageView)
        let velocity = pan.velocity(in: deckStageView)
        let cardW = max(120.0, currentDeckFrameInStage.width > 1 ? currentDeckFrameInStage.width : frontCardView.bounds.width)
        let cardH = max(38.0, currentDeckFrameInStage.height > 1 ? currentDeckFrameInStage.height : frontCardView.bounds.height)

        switch pan.state {
        case .began:
            isDraggingDeck = true
            brandHintDismissWorkItem?.cancel()
            selectionFeedback.prepare()
            frontCardView.transform = .identity
            beginFloatingCardDrag()

        case .changed:
            guard !UIAccessibility.isReduceMotionEnabled else { return }
            let sample = DynamicPillDeckMath.dragFollowSample(
                dx: Double(translation.x),
                dy: Double(translation.y),
                cardWidth: Double(cardW),
                cardHeight: Double(cardH)
            )
            let p = CGFloat(sample.revealProgress)

            flyingCardView.transform = CGAffineTransform(
                translationX: CGFloat(sample.offsetX),
                y: CGFloat(sample.offsetY)
            ).rotated(by: CGFloat(sample.tiltRadians))

            let r1Scale = 0.94 + 0.06 * p
            let r1Y = 3.4 * (1.0 - p)
            rearCard1View.alpha = 0.86 + 0.14 * p
            rearCard1View.transform = CGAffineTransform(translationX: 0, y: r1Y)
                .scaledBy(x: r1Scale, y: r1Scale)

            let r2Scale = 0.88 + 0.06 * p
            let r2Y = 6.4 - 3.0 * p
            rearCard2View.alpha = 0.62 + 0.24 * p
            rearCard2View.transform = CGAffineTransform(translationX: 0, y: r2Y)
                .scaledBy(x: r2Scale, y: r2Scale)

        case .ended:
            isDraggingDeck = false
            let shouldCommit = DynamicPillDeckMath.shouldCommitOmniSwipe(
                dx: Double(translation.x),
                dy: Double(translation.y),
                velocityX: Double(velocity.x),
                velocityY: Double(velocity.y),
                cardWidth: Double(cardW),
                cardHeight: Double(cardH)
            )
            if shouldCommit {
                let sample = DynamicPillDeckMath.dragFollowSample(
                    dx: Double(translation.x),
                    dy: Double(translation.y),
                    cardWidth: Double(cardW),
                    cardHeight: Double(cardH)
                )
                performPeelAndTuck(
                    direction: translation,
                    startOffset: CGPoint(x: sample.offsetX, y: sample.offsetY)
                )
            } else {
                cancelFloatingCardDrag()
            }

        case .cancelled, .failed:
            isDraggingDeck = false
            cancelFloatingCardDrag()

        default:
            break
        }
    }

    private func beginFloatingCardDrag() {
        let frontContent = cardContents[frontCard]
            ?? MarcoDynamicPillCardContent(title: frontCard.displayName, subtitle: "")
        flyingCardView.configure(kind: frontCard, content: frontContent, shadowStrength: 1.35)
        if frontCard == .brand {
            flyingCardView.applyBrandHintVisual(alpha: 0.0)
        }
        let targetFrame = currentDeckFrameInStage.width > 1 ? currentDeckFrameInStage : frontCardView.frame
        flyingCardView.bounds = CGRect(origin: .zero, size: targetFrame.size)
        flyingCardView.center = CGPoint(x: targetFrame.midX, y: targetFrame.midY)
        flyingCardView.layer.zPosition = 20
        flyingCardView.transform = .identity
        flyingCardView.alpha = 1.0
        flyingCardView.isHidden = false

        frontCardView.alpha = 0.0
    }

    private func cancelFloatingCardDrag() {
        let settle = {
            self.flyingCardView.transform = .identity
            self.applyRestingStackTransforms()
            self.frontCardView.alpha = 0.0
        }
        let finish = {
            self.flyingCardView.isHidden = true
            self.flyingCardView.alpha = 0.0
            self.frontCardView.alpha = 1.0
        }
        if UIAccessibility.isReduceMotionEnabled {
            settle()
            finish()
            return
        }
        UIView.animate(
            withDuration: 0.28,
            delay: 0,
            usingSpringWithDamping: 0.80,
            initialSpringVelocity: 0.25,
            options: [.allowUserInteraction, .beginFromCurrentState],
            animations: settle,
            completion: { _ in finish() }
        )
    }

    private func performPeelAndTuck(direction: CGPoint, startOffset: CGPoint) {
        let outgoing = frontCard
        let nextKind = outgoing.next

        if UIAccessibility.isReduceMotionEnabled {
            flyingCardView.isHidden = true
            flyingCardView.alpha = 0
            frontCard = nextKind
            syncVisibleCards()
            selectionFeedback.selectionChanged()
            UIAccessibility.post(notification: .announcement, argument: deckTapControl.accessibilityLabel)
            return
        }

        if flyingCardView.isHidden {
            beginFloatingCardDrag()
            flyingCardView.transform = CGAffineTransform(translationX: startOffset.x, y: startOffset.y)
        }

        isAnimatingDeck = true
        selectionFeedback.selectionChanged()

        let cardW = max(120.0, currentDeckFrameInStage.width > 1 ? currentDeckFrameInStage.width : frontCardView.bounds.width)
        let cardH = max(38.0, currentDeckFrameInStage.height > 1 ? currentDeckFrameInStage.height : frontCardView.bounds.height)
        let apex = DynamicPillDeckMath.peelApexOffset(
            dx: Double(direction.x),
            dy: Double(direction.y),
            cardWidth: Double(cardW),
            cardHeight: Double(cardH)
        )

        // Stage 1: Peel active tactile card outward while next stacked card rises to full foreground scale
        UIView.animate(
            withDuration: 0.145,
            delay: 0,
            options: [.beginFromCurrentState, .curveEaseOut],
            animations: {
                self.flyingCardView.transform = CGAffineTransform(
                    translationX: CGFloat(apex.x),
                    y: CGFloat(apex.y)
                )
                .rotated(by: CGFloat(apex.tiltRadians))
                .scaledBy(x: 0.92, y: 0.92)
                self.flyingCardView.alpha = 0.94

                self.rearCard1View.alpha = 1.0
                self.rearCard1View.transform = .identity
                self.rearCard2View.alpha = 0.86
                self.rearCard2View.transform = CGAffineTransform(translationX: 0, y: 3.4).scaledBy(x: 0.94, y: 0.94)
            },
            completion: { _ in
                // Stage 2: Drop card cleanly behind the deck onto the rear of the stack
                self.frontCard = nextKind
                self.flyingCardView.layer.zPosition = 0
                UIView.animate(
                    withDuration: 0.23,
                    delay: 0,
                    usingSpringWithDamping: 0.86,
                    initialSpringVelocity: 0.2,
                    options: [.beginFromCurrentState],
                    animations: {
                        self.flyingCardView.transform = CGAffineTransform(translationX: 0, y: 8.5)
                            .scaledBy(x: 0.86, y: 0.86)
                        self.flyingCardView.alpha = 0.0
                    },
                    completion: { _ in
                        self.flyingCardView.isHidden = true
                        self.flyingCardView.transform = .identity
                        self.flyingCardView.layer.zPosition = 20
                        self.isAnimatingDeck = false
                        if self.pendingPlaybackReturn && self.hasWatchHistory {
                            self.frontCard = .resume
                        }
                        self.pendingPlaybackReturn = false
                        self.syncVisibleCards()
                        self.triggerBrandHintIfNeeded()
                        UIAccessibility.post(notification: .announcement, argument: self.deckTapControl.accessibilityLabel)
                    }
                )
            }
        )
    }

    // MARK: - Right Action Handlers & Native Menus

    @objc private func handleSearchTapped() {
        MarcoHaptics.selection()
        onSelectSearch?()
    }

    @objc private func handleSettingsTapped() {
        MarcoHaptics.selection()
        onSelectSettings?()
    }

    private func rebuildActionMenus() {
        searchButton.menu = UIMenu(
            title: "搜索快捷操作",
            children: [
                UIAction(title: "全源聚合搜索", image: UIImage(systemName: "magnifyingglass")) { [weak self] _ in
                    self?.onMenuAction?(.searchAggregate)
                },
                UIAction(title: "快速切换片源", image: UIImage(systemName: "arrow.triangle.2.circlepath")) { [weak self] _ in
                    self?.onMenuAction?(.searchSwitchSource)
                },
                UIAction(
                    title: "清空搜索历史",
                    image: UIImage(systemName: "trash"),
                    attributes: .destructive
                ) { [weak self] _ in
                    self?.onMenuAction?(.searchClearHistory)
                },
            ]
        )

        let navMenu = UIMenu(
            title: "",
            options: .displayInline,
            children: AppSection.compactTabs.map { section in
                UIAction(
                    title: section.title,
                    image: UIImage(systemName: section.symbolName),
                    state: section == selectedSection ? .on : .off
                ) { [weak self] _ in
                    self?.onSelectSection?(section)
                }
            }
        )

        let quickMenu = UIMenu(
            title: "",
            options: .displayInline,
            children: [
                UIAction(title: "配置中心", image: UIImage(systemName: "slider.horizontal.3")) { [weak self] _ in
                    self?.onMenuAction?(.openConfigCenter)
                },
                UIAction(title: "网盘账号", image: UIImage(systemName: "icloud")) { [weak self] _ in
                    self?.onMenuAction?(.settingsNetdisk)
                },
                UIAction(title: "AI 观影实验室", image: UIImage(systemName: "sparkles")) { [weak self] _ in
                    self?.onMenuAction?(.settingsAiLab)
                },
                UIAction(title: "切换为经典四键 Dock", image: UIImage(systemName: "dock.rectangle")) { [weak self] _ in
                    self?.onRequestSwitchToClassicDock?()
                },
            ]
        )

        settingsButton.menu = UIMenu(title: "", children: [navMenu, quickMenu])
        if #available(iOS 16.0, *) {
            searchButton.preferredMenuElementOrder = .fixed
            settingsButton.preferredMenuElementOrder = .fixed
        }
    }

    // MARK: - UIGestureRecognizerDelegate

    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        false
    }

    public override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === deckPanGesture {
            return activeArcFanOverlay == nil && !isScrollMinimized
        }
        if gestureRecognizer === deckLongPressGesture {
            return !isDraggingDeck && !isAnimatingDeck && !isScrollMinimized
        }
        return true
    }

    // MARK: - UIPointerInteractionDelegate

    public func pointerInteraction(
        _ interaction: UIPointerInteraction,
        styleFor region: UIPointerRegion
    ) -> UIPointerStyle? {
        guard let view = interaction.view else { return nil }
        return UIPointerStyle(effect: .highlight(UITargetedPreview(view: view)))
    }
}

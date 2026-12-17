// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Native iOS 26/27 Liquid Glass Dynamic Pill Dock
// Unified UIGlassContainerEffect Pair (Refractive 6-Card Deck Capsule + Twin Search/Settings Capsule)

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

// MARK: - Optical Material Helpers

private enum MarcoDynamicPillPalette {
    /// Whisper-sheer adaptive tint for iOS 26/27 `UIGlassEffect(style: .regular)`:
    /// stays harmonized with dark obsidian cinema surfaces in Dark Mode and airy crystal-pearl in Light Mode
    /// while preserving full hardware optical refraction and specular rim lensing.
    static func glassTintColor(for style: UIUserInterfaceStyle) -> UIColor {
        if style == .dark {
            return UIColor(red: 0.060, green: 0.070, blue: 0.110, alpha: 0.24)
        }
        return UIColor(red: 0.975, green: 0.982, blue: 1.000, alpha: 0.16)
    }

    /// Subtle semantic accent per card (calibrated for Apple editorial restraint, never neon).
    static func accentColor(for kind: DynamicPillCardKind, dark: Bool) -> UIColor {
        switch kind {
        case .brand:
            return dark
                ? UIColor(red: 0.620, green: 0.720, blue: 0.980, alpha: 1.0)
                : UIColor(red: 0.220, green: 0.360, blue: 0.780, alpha: 1.0)
        case .resume:
            return dark
                ? UIColor(red: 1.000, green: 0.455, blue: 0.560, alpha: 1.0)
                : UIColor(red: 0.855, green: 0.180, blue: 0.340, alpha: 1.0)
        case .source:
            return dark
                ? UIColor(red: 0.380, green: 0.720, blue: 1.000, alpha: 1.0)
                : UIColor(red: 0.000, green: 0.443, blue: 0.890, alpha: 1.0)
        case .live:
            return dark
                ? UIColor(red: 0.250, green: 0.855, blue: 0.545, alpha: 1.0)
                : UIColor(red: 0.095, green: 0.605, blue: 0.340, alpha: 1.0)
        case .cloud:
            return dark
                ? UIColor(red: 0.330, green: 0.825, blue: 0.870, alpha: 1.0)
                : UIColor(red: 0.040, green: 0.545, blue: 0.635, alpha: 1.0)
        case .favorites:
            return dark
                ? UIColor(red: 0.985, green: 0.755, blue: 0.295, alpha: 1.0)
                : UIColor(red: 0.805, green: 0.495, blue: 0.030, alpha: 1.0)
        }
    }

    static func symbolName(for kind: DynamicPillCardKind) -> String {
        switch kind {
        case .brand: return "sparkles"
        case .resume: return "play.fill"
        case .source: return "globe"
        case .live: return "tv.fill"
        case .cloud: return "icloud.fill"
        case .favorites: return "heart.fill"
        }
    }

    static func primaryInk(dark: Bool) -> UIColor {
        dark
            ? UIColor(red: 0.980, green: 0.984, blue: 0.996, alpha: 0.97)
            : UIColor(red: 0.070, green: 0.075, blue: 0.100, alpha: 0.94)
    }

    static func secondaryInk(dark: Bool) -> UIColor {
        dark
            ? UIColor(red: 0.900, green: 0.920, blue: 0.965, alpha: 0.68)
            : UIColor(red: 0.110, green: 0.120, blue: 0.160, alpha: 0.62)
    }

    static func fallbackMaterialStyle(dark: Bool) -> UIBlurEffect.Style {
        dark ? .systemChromeMaterialDark : .systemChromeMaterialLight
    }

    static func fallbackBorderColor(dark: Bool) -> UIColor {
        dark
            ? UIColor.white.withAlphaComponent(0.18)
            : UIColor.black.withAlphaComponent(0.09)
    }

    static func makeGlassEffect(style: UIUserInterfaceStyle, isInteractive: Bool) -> UIVisualEffect? {
        if UIAccessibility.isReduceTransparencyEnabled {
            return nil
        }
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let glass = UIGlassEffect(style: .regular)
            glass.tintColor = glassTintColor(for: style)
            glass.isInteractive = isInteractive
            return glass
        }
        #endif
        return UIBlurEffect(style: fallbackMaterialStyle(dark: style == .dark))
    }

    static var usesNativeGlass26: Bool {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            return !UIAccessibility.isReduceTransparencyEnabled
        }
        #endif
        return false
    }
}

// MARK: - Translucent Card Content Face (Floats Directly on Native Liquid Glass)

/// Transparent content layer mounted directly inside a native Liquid Glass capsule so optical
/// refraction remains uninterrupted edge-to-edge (zero opaque Android-style card fills).
private final class MarcoDynamicPillCardContentView: UIView {
    private let ambientSheenLayer = CAGradientLayer()
    private let brandWordmarkView = UIImageView()
    private let brandFallbackLabel = UILabel()
    private let brandHintLabel = UILabel()
    private let brandHintMaskLayer = CAGradientLayer()

    private let medallionContainer = UIView()
    private let symbolImageView = UIImageView()
    private let posterImageView = UIImageView()
    private let livePulseDot = UIView()

    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let badgeContainer = UIView()
    private let badgeLabel = UILabel()
    private let progressTrackView = UIView()
    private let progressFillView = UIView()

    private(set) var kind: DynamicPillCardKind = .brand
    private var content = MarcoDynamicPillCardContent(title: "Marco Movie", subtitle: "滑卡切换 · 轻点回顶")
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
        clipsToBounds = true

        // Ultra-sheer radial atmospheric tint behind the leading emblem (never blocks glass refraction).
        ambientSheenLayer.type = .radial
        ambientSheenLayer.startPoint = CGPoint(x: 0.14, y: 0.50)
        ambientSheenLayer.endPoint = CGPoint(x: 0.78, y: 1.35)
        layer.addSublayer(ambientSheenLayer)

        brandWordmarkView.contentMode = .scaleAspectFit
        brandWordmarkView.isUserInteractionEnabled = false
        addSubview(brandWordmarkView)

        brandFallbackLabel.font = UIFont.systemFont(ofSize: 16, weight: .bold)
        brandFallbackLabel.textAlignment = .center
        brandFallbackLabel.text = "Marco Movie"
        brandFallbackLabel.isHidden = true
        addSubview(brandFallbackLabel)

        brandHintLabel.font = UIFont.systemFont(ofSize: 9.8, weight: .medium)
        brandHintLabel.textAlignment = .center
        brandHintLabel.lineBreakMode = .byTruncatingTail
        brandHintLabel.alpha = 0
        addSubview(brandHintLabel)

        brandHintMaskLayer.startPoint = CGPoint(x: 0.0, y: 0.5)
        brandHintMaskLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
        brandHintMaskLayer.colors = [
            UIColor.black.withAlphaComponent(0.35).cgColor,
            UIColor.black.cgColor,
            UIColor.black.cgColor,
            UIColor.black.withAlphaComponent(0.35).cgColor,
        ]
        brandHintMaskLayer.locations = [0.0, 0.16, 0.84, 1.0]
        brandHintLabel.layer.mask = brandHintMaskLayer

        medallionContainer.layer.cornerCurve = .continuous
        medallionContainer.clipsToBounds = true
        addSubview(medallionContainer)

        symbolImageView.contentMode = .scaleAspectFit
        medallionContainer.addSubview(symbolImageView)

        posterImageView.contentMode = .scaleAspectFill
        posterImageView.layer.cornerCurve = .continuous
        posterImageView.clipsToBounds = true
        posterImageView.isHidden = true
        addSubview(posterImageView)

        livePulseDot.layer.cornerRadius = 3.25
        livePulseDot.isHidden = true
        addSubview(livePulseDot)

        titleLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail
        addSubview(titleLabel)

        subtitleLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 10.8, weight: .medium)
        subtitleLabel.lineBreakMode = .byTruncatingTail
        addSubview(subtitleLabel)

        badgeContainer.layer.cornerCurve = .continuous
        badgeContainer.clipsToBounds = true
        addSubview(badgeContainer)

        badgeLabel.font = UIFont.systemFont(ofSize: 10.2, weight: .semibold)
        badgeLabel.textAlignment = .center
        badgeContainer.addSubview(badgeLabel)

        progressTrackView.layer.cornerCurve = .continuous
        progressTrackView.clipsToBounds = true
        progressTrackView.isHidden = true
        addSubview(progressTrackView)

        progressFillView.layer.cornerCurve = .continuous
        progressFillView.clipsToBounds = true
        progressTrackView.addSubview(progressFillView)

        refreshPalette()
    }

    func setCompactMetrics(_ compact: Bool) {
        guard isCompactMetrics != compact else { return }
        isCompactMetrics = compact
        titleLabel.font = UIFont.systemFont(ofSize: compact ? 12.5 : 13.5, weight: .semibold)
        subtitleLabel.font = UIFont.monospacedDigitSystemFont(ofSize: compact ? 10.0 : 10.8, weight: .medium)
        setNeedsLayout()
    }

    func configure(kind: DynamicPillCardKind, content: MarcoDynamicPillCardContent) {
        self.kind = kind
        self.content = content

        let isBrand = (kind == .brand)
        brandWordmarkView.isHidden = !isBrand
        brandHintLabel.isHidden = !isBrand
        medallionContainer.isHidden = isBrand
        posterImageView.isHidden = isBrand || content.poster == nil
        titleLabel.isHidden = isBrand
        subtitleLabel.isHidden = isBrand
        badgeContainer.isHidden = isBrand || content.badge.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        progressTrackView.isHidden = isBrand || content.progress == nil
        livePulseDot.isHidden = !(kind == .live && content.isLiveIndicatorVisible)

        if isBrand {
            brandHintLabel.text = content.subtitle.isEmpty ? "滑卡切换 · 轻点回顶" : content.subtitle
        } else {
            titleLabel.text = content.title
            subtitleLabel.text = content.subtitle
            badgeLabel.text = content.badge
            if let poster = content.poster {
                posterImageView.image = poster
                medallionContainer.isHidden = true
                posterImageView.isHidden = false
            } else {
                posterImageView.image = nil
                posterImageView.isHidden = true
                medallionContainer.isHidden = false
            }
        }

        refreshPalette()
        setNeedsLayout()
    }

    func applyBrandHintVisual(alpha: CGFloat) {
        let clamped = min(1.0, max(0.0, alpha))
        let presence = min(1.0, clamped / 0.84)
        brandHintPresence = presence
        brandHintLabel.alpha = clamped
        let yShift = -5.0 * presence
        let scale = 1.03 - 0.08 * presence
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

    func refreshPalette() {
        let dark = traitCollection.userInterfaceStyle == .dark
        let accent = MarcoDynamicPillPalette.accentColor(for: kind, dark: dark)
        let primary = MarcoDynamicPillPalette.primaryInk(dark: dark)
        let secondary = MarcoDynamicPillPalette.secondaryInk(dark: dark)
        let scale = window?.screen.scale ?? UIScreen.main.scale
        let pixel = 1.0 / max(scale, 1.0)

        let sheenAlpha: CGFloat = (kind == .brand) ? (dark ? 0.09 : 0.05) : (dark ? 0.14 : 0.08)
        ambientSheenLayer.colors = [
            accent.withAlphaComponent(sheenAlpha).cgColor,
            accent.withAlphaComponent(sheenAlpha * 0.25).cgColor,
            UIColor.clear.cgColor,
        ]
        ambientSheenLayer.locations = [0.0, 0.55, 1.0]

        if kind == .brand {
            let assetName = dark ? "BrandHorizontalDark" : "BrandHorizontalLight"
            let wordmark = UIImage(named: assetName)?.withRenderingMode(.alwaysOriginal)
            brandWordmarkView.image = wordmark
            brandWordmarkView.isHidden = (wordmark == nil)
            brandFallbackLabel.isHidden = (wordmark != nil)
            brandFallbackLabel.textColor = primary
            brandHintLabel.textColor = secondary
        } else {
            brandFallbackLabel.isHidden = true
            let symbolSize: CGFloat = isCompactMetrics ? 14.5 : 16.0
            let symbolName = MarcoDynamicPillPalette.symbolName(for: kind)
            symbolImageView.image = MarcoSymbols.image(
                symbolName,
                pointSize: symbolSize,
                weight: .semibold,
                hierarchicalColor: accent
            )
            medallionContainer.backgroundColor = accent.withAlphaComponent(dark ? 0.17 : 0.12)
            medallionContainer.layer.borderWidth = pixel
            medallionContainer.layer.borderColor = accent.withAlphaComponent(dark ? 0.28 : 0.20).cgColor

            posterImageView.layer.borderWidth = pixel
            posterImageView.layer.borderColor = (dark ? UIColor.white : UIColor.black)
                .withAlphaComponent(dark ? 0.22 : 0.10).cgColor

            livePulseDot.backgroundColor = MarcoDynamicPillPalette.accentColor(for: .live, dark: dark)

            titleLabel.textColor = primary
            subtitleLabel.textColor = secondary

            badgeContainer.backgroundColor = accent.withAlphaComponent(dark ? 0.18 : 0.12)
            badgeContainer.layer.borderWidth = pixel
            badgeContainer.layer.borderColor = accent.withAlphaComponent(dark ? 0.28 : 0.18).cgColor
            badgeLabel.textColor = dark ? accent.withAlphaComponent(0.98) : accent

            progressTrackView.backgroundColor = (dark ? UIColor.white : UIColor.black)
                .withAlphaComponent(dark ? 0.16 : 0.10)
            progressFillView.backgroundColor = accent
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        let h = bounds.height
        guard w > 1.0, h > 1.0 else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ambientSheenLayer.frame = bounds
        CATransaction.commit()

        if kind == .brand {
            let wordmarkH: CGFloat = isCompactMetrics ? 22.0 : 25.0
            let wordmarkW = max(80.0, w - 34.0)
            brandWordmarkView.bounds = CGRect(x: 0, y: 0, width: wordmarkW, height: wordmarkH)
            brandWordmarkView.center = CGPoint(x: w * 0.5, y: h * 0.5)

            brandFallbackLabel.bounds = CGRect(x: 0, y: 0, width: wordmarkW, height: wordmarkH)
            brandFallbackLabel.center = CGPoint(x: w * 0.5, y: h * 0.5)

            let hintH: CGFloat = 13.0
            brandHintLabel.frame = CGRect(
                x: 16.0,
                y: h - hintH - (isCompactMetrics ? 5.0 : 7.5),
                width: max(0.0, w - 32.0),
                height: hintH
            )
            brandHintMaskLayer.frame = brandHintLabel.bounds
            applyBrandHintVisual(alpha: brandHintPresence * 0.84)
            return
        }

        let leadingPad: CGFloat = isCompactMetrics ? 10.0 : 12.0
        let trailingPad: CGFloat = isCompactMetrics ? 10.0 : 12.0
        let leadingVisualMaxX: CGFloat

        if !posterImageView.isHidden {
            let posterH: CGFloat = isCompactMetrics ? 36.0 : 42.0
            let posterW: CGFloat = isCompactMetrics ? 26.0 : 30.0
            posterImageView.frame = CGRect(
                x: leadingPad,
                y: (h - posterH) * 0.5,
                width: posterW,
                height: posterH
            )
            posterImageView.layer.cornerRadius = 7.0
            leadingVisualMaxX = posterImageView.frame.maxX
        } else {
            let medallionSize: CGFloat = isCompactMetrics ? 32.0 : 36.0
            medallionContainer.frame = CGRect(
                x: leadingPad,
                y: (h - medallionSize) * 0.5,
                width: medallionSize,
                height: medallionSize
            )
            medallionContainer.layer.cornerRadius = medallionSize * 0.5
            let symSize: CGFloat = isCompactMetrics ? 16.0 : 18.0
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
                x: medallionContainer.frame.maxX - 7.5,
                y: medallionContainer.frame.minY + 1.0,
                width: 6.5,
                height: 6.5
            )
        }

        let showBadge = !badgeContainer.isHidden && w >= 178.0
        let badgeW: CGFloat
        if showBadge {
            let textW = badgeLabel.intrinsicContentSize.width
            badgeW = min(64.0, max(38.0, ceil(textW) + 16.0))
            let badgeH: CGFloat = isCompactMetrics ? 20.0 : 22.0
            badgeContainer.frame = CGRect(
                x: w - trailingPad - badgeW,
                y: (h - badgeH) * 0.5,
                width: badgeW,
                height: badgeH
            )
            badgeContainer.layer.cornerRadius = badgeH * 0.5
            badgeLabel.frame = badgeContainer.bounds.insetBy(dx: 6.0, dy: 0.0)
        } else {
            badgeW = 0.0
            badgeContainer.frame = .zero
        }

        let textX = leadingVisualMaxX + 10.0
        let textRight = showBadge ? (badgeContainer.frame.minX - 8.0) : (w - trailingPad)
        let textW = max(0.0, textRight - textX)

        let hasProgress = !progressTrackView.isHidden
        if hasProgress {
            let titleH: CGFloat = isCompactMetrics ? 16.0 : 17.5
            let subH: CGFloat = isCompactMetrics ? 13.0 : 14.0
            let trackH: CGFloat = 2.5
            let totalH = titleH + 2.0 + subH + 5.0 + trackH
            let startY = (h - totalH) * 0.5
            titleLabel.frame = CGRect(x: textX, y: startY, width: textW, height: titleH)
            subtitleLabel.frame = CGRect(x: textX, y: titleLabel.frame.maxY + 2.0, width: textW, height: subH)
            progressTrackView.frame = CGRect(x: textX, y: subtitleLabel.frame.maxY + 5.0, width: textW, height: trackH)
            progressTrackView.layer.cornerRadius = trackH * 0.5
            let ratio = CGFloat(min(1.0, max(0.06, content.progress ?? 0.06)))
            progressFillView.frame = CGRect(x: 0, y: 0, width: max(trackH, textW * ratio), height: trackH)
            progressFillView.layer.cornerRadius = trackH * 0.5
        } else {
            let titleH: CGFloat = isCompactMetrics ? 16.5 : 18.0
            let subH: CGFloat = isCompactMetrics ? 13.5 : 14.5
            let totalH = titleH + 2.0 + subH
            let startY = (h - totalH) * 0.5
            titleLabel.frame = CGRect(x: textX, y: startY, width: textW, height: titleH)
            subtitleLabel.frame = CGRect(x: textX, y: titleLabel.frame.maxY + 2.0, width: textW, height: subH)
        }
    }
}

// MARK: - Native iOS 26/27 Liquid Glass Dynamic Pill Dock

/// Authentic iOS 26/27 Liquid Glass Dynamic Pill Dock built on `MarcoGlassContainerView`
/// (`UIGlassContainerEffect(spacing: 10pt)`) with 2 direct optically-paired glass capsules:
///
/// 1. **Left Dynamic Pill Deck (`deckGlassView`)**: A pure interactive `UIGlassEffect(style: .regular)`
///    capsule hosting 6 live translucent cards (`brand`, `resume`, `source`, `live`, `cloud`, `favorites`)
///    with subtle frosted depth ribs beneath the stack, 360-degree omni-directional peel-and-tuck Liquid Glass
///    flight physics (`flyingGlassView`), strict playback-return Resume activation, and native long-press `UIMenu` navigation.
/// 2. **Right Twin-Action Glass Capsule (`actionGlassView`)**: Paired `搜索` + `设置` interactive
///    Liquid Glass pill with single-layer concentric active highlight, iOS 17+ SF Symbol bounce, and
///    native long-press quick menus.
public final class MarcoDynamicPillDockView: UIView, UIPointerInteractionDelegate, UIContextMenuInteractionDelegate {
    public static let expandedHeight: CGFloat = 62.0
    public static let compactLandscapeHeight: CGFloat = 52.0
    public static let pillSpacing: CGFloat = 10.0
    public static let actionCapsuleWidth: CGFloat = 100.0
    public static let compactActionCapsuleWidth: CGFloat = 90.0

    // MARK: - Public Callbacks & State

    public var onTapCard: ((DynamicPillCardKind) -> Void)?
    public var onSelectSearch: (() -> Void)?
    public var onSelectSettings: (() -> Void)?
    public var onMenuAction: ((MarcoDockMenuAction) -> Void)?
    public var onRequestSwitchToClassicDock: (() -> Void)?
    public var onSelectSection: ((AppSection) -> Void)?

    public private(set) var frontCard: DynamicPillCardKind = .brand
    public private(set) var selectedSection: AppSection = .home
    public private(set) var scrollCondenseProgress: CGFloat = 0.0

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

    public var glassContainerDirectSubviewsForTesting: [UIView] {
        glassContainer.contentView.subviews
    }

    public var deckBaseVisualEffectViewForTesting: UIVisualEffectView {
        deckGlassView
    }

    public var actionVisualEffectViewForTesting: UIVisualEffectView {
        actionGlassView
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

    public func cardContentForTesting(_ kind: DynamicPillCardKind) -> MarcoDynamicPillCardContent {
        cardContents[kind] ?? MarcoDynamicPillCardContent(title: kind.displayName, subtitle: "")
    }

    /// Deterministic test helper to advance to the next card cleanly without gesture flakiness.
    public func advanceCardForTesting(animated: Bool = false) {
        if animated && !UIAccessibility.isReduceMotionEnabled {
            performPeelAndTuck(direction: CGPoint(x: 0, y: -1), startOffset: .zero)
        } else {
            frontCard = frontCard.next
            syncVisibleFaces()
            triggerBrandHintIfNeeded()
        }
    }

    // MARK: - Subviews

    private let glassContainer = MarcoGlassContainerView(spacing: MarcoDynamicPillDockView.pillSpacing)

    // Subtle depth ribs tucked behind the glass deck (zPosition -2 / -1 inside glassContainer.contentView)
    private let rearDepthRib2 = UIView()
    private let rearDepthRib1 = UIView()

    // Direct Sibling 1 inside UIGlassContainerEffect.contentView: Left Dynamic Pill Liquid Glass Capsule
    private let deckGlassView = UIVisualEffectView(effect: nil)
    private let incomingFaceView = MarcoDynamicPillCardContentView()
    private let activeFaceView = MarcoDynamicPillCardContentView()
    private let deckTapControl = UIButton(type: .custom)

    // Direct Sibling 2 inside UIGlassContainerEffect.contentView: Unclipped Floating Liquid Glass Flight Lens
    // (hidden at rest; optically separates from & merges back into deckGlassView during 360-degree swipe!)
    private let flyingGlassView = UIVisualEffectView(effect: nil)
    private let flyingFaceView = MarcoDynamicPillCardContentView()

    // Direct Sibling 3 inside UIGlassContainerEffect.contentView: Right Twin-Action Liquid Glass Pill ([ Search | Settings ])
    private let actionGlassView = UIVisualEffectView(effect: nil)
    private let actionSelectionPill = UIView()
    private let actionDividerView = UIView()
    private let searchButton = UIButton(type: .system)
    private let settingsButton = UIButton(type: .system)

    private var glassContainerHeightConstraint: NSLayoutConstraint?
    private var currentDeckFrame: CGRect = .zero

    // MARK: - Live Data & Physics State

    private var cardContents: [DynamicPillCardKind: MarcoDynamicPillCardContent] = [
        .brand: MarcoDynamicPillCardContent(title: "Marco Movie", subtitle: "滑卡切换 · 轻点回顶"),
        .resume: MarcoDynamicPillCardContent(title: "继续观看", subtitle: "播放影片后自动出现在这里", badge: ""),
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

        glassContainer.translatesAutoresizingMaskIntoConstraints = false
        glassContainer.clipsToBounds = false
        glassContainer.subviews.forEach { $0.clipsToBounds = false }
        glassContainer.contentView.clipsToBounds = false
        addSubview(glassContainer)

        let heightC = glassContainer.heightAnchor.constraint(equalToConstant: currentDockHeight)
        glassContainerHeightConstraint = heightC
        NSLayoutConstraint.activate([
            glassContainer.topAnchor.constraint(equalTo: topAnchor),
            glassContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
            glassContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
            glassContainer.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightC,
        ])

        // Mount all UIGlassEffect capsules directly inside UIGlassContainerEffect.contentView
        // (ZERO intermediate UIView wrapper so iOS 26/27 hardware optical glass merging & separation stay active).
        let contentParent = glassContainer.contentView

        // Subtle optical depth ribs peeking delicately beneath the deck capsule
        for rib in [rearDepthRib2, rearDepthRib1] {
            rib.isUserInteractionEnabled = false
            rib.layer.cornerCurve = .continuous
            rib.layer.shadowOpacity = 0
            rib.clipsToBounds = true
            contentParent.addSubview(rib)
        }
        rearDepthRib2.layer.zPosition = -2
        rearDepthRib1.layer.zPosition = -1

        // Sibling 1: Left Dynamic Pill Liquid Glass Capsule
        deckGlassView.isUserInteractionEnabled = false
        deckGlassView.layer.shadowOpacity = 0
        deckGlassView.layer.zPosition = 1
        deckGlassView.accessibilityIdentifier = "marco.dynamic_pill.deck"
        contentParent.addSubview(deckGlassView)

        incomingFaceView.alpha = 0
        deckGlassView.contentView.addSubview(incomingFaceView)
        deckGlassView.contentView.addSubview(activeFaceView)

        // Sibling 2: Floating refractive glass lens for 360-degree drag & peel-tuck flight (hidden at rest)
        flyingGlassView.isUserInteractionEnabled = false
        flyingGlassView.layer.shadowOpacity = 0
        flyingGlassView.isHidden = true
        flyingGlassView.alpha = 0
        flyingGlassView.layer.zPosition = 12
        contentParent.addSubview(flyingGlassView)
        flyingGlassView.contentView.addSubview(flyingFaceView)

        deckTapControl.backgroundColor = .clear
        deckTapControl.isExclusiveTouch = true
        deckTapControl.layer.shadowOpacity = 0
        deckTapControl.layer.zPosition = 20
        deckTapControl.accessibilityIdentifier = "marco.dynamic_pill.deck_button"
        deckTapControl.accessibilityHint = "轻点打开，任意方向轻滑切换卡片，长按打开快捷导航"
        deckTapControl.addTarget(self, action: #selector(handleDeckTouchDown), for: .touchDown)
        deckTapControl.addTarget(self, action: #selector(handleDeckTouchCancel), for: [.touchDragExit, .touchCancel])
        deckTapControl.addTarget(self, action: #selector(handleDeckTapped), for: .touchUpInside)
        deckTapControl.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "下一张卡片") { [weak self] _ in
                guard let self = self, !self.isAnimatingDeck else { return false }
                self.performPeelAndTuck(direction: CGPoint(x: 0, y: -1), startOffset: .zero)
                return true
            },
        ]
        contentParent.addSubview(deckTapControl)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleDeckPan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.cancelsTouchesInView = true
        deckTapControl.addGestureRecognizer(pan)

        let contextMenu = UIContextMenuInteraction(delegate: self)
        deckTapControl.addInteraction(contextMenu)

        // Sibling 3: Right Twin-Action Liquid Glass Pill ([ Search | Settings ])
        actionGlassView.isUserInteractionEnabled = true
        actionGlassView.layer.shadowOpacity = 0
        actionGlassView.layer.zPosition = 2
        actionGlassView.accessibilityIdentifier = "marco.dynamic_pill.actions"
        contentParent.addSubview(actionGlassView)

        actionSelectionPill.isUserInteractionEnabled = false
        actionSelectionPill.layer.cornerCurve = .continuous
        actionSelectionPill.clipsToBounds = true
        actionSelectionPill.alpha = 0
        actionGlassView.contentView.addSubview(actionSelectionPill)

        actionDividerView.isUserInteractionEnabled = false
        actionGlassView.contentView.addSubview(actionDividerView)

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

        actionGlassView.contentView.addSubview(searchButton)
        actionGlassView.contentView.addSubview(settingsButton)

        accessibilityElements = [deckTapControl, searchButton, settingsButton]

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleReduceTransparencyChanged),
            name: UIAccessibility.reduceTransparencyStatusDidChangeNotification,
            object: nil
        )

        refreshMaterialsAndPalette()
        syncVisibleFaces()
        rebuildActionMenus()
    }

    private func configureActionButton(
        _ button: UIButton,
        identifier: String,
        label: String,
        action: Selector
    ) {
        button.accessibilityIdentifier = identifier
        button.accessibilityLabel = label
        button.isExclusiveTouch = true
        button.backgroundColor = .clear
        button.layer.shadowOpacity = 0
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
            syncVisibleFaces()
        } else if previous != content, kind == frontCard {
            activeFaceView.configure(kind: kind, content: content)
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
            syncVisibleFaces()
            return
        }
        frontCard = target
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.transition(
                with: activeFaceView,
                duration: 0.24,
                options: [.transitionCrossDissolve, .allowUserInteraction],
                animations: {
                    self.syncVisibleFaces()
                }
            )
        } else {
            syncVisibleFaces()
        }
    }

    public func setSelectedSection(_ section: AppSection, animated: Bool) {
        let normalized: AppSection = (section == .discover) ? .home : section
        let changed = (selectedSection != normalized)
        selectedSection = normalized
        updateActionSelectionAppearance(animated: animated && changed)
        if changed {
            rebuildActionMenus()
        }
    }

    /// Subtle zero-allocation GPU scroll condensation on Home scroll (keeps Dynamic Pill 100% swipeable).
    public func updateScrollCondenseProgress(_ progress: CGFloat) {
        let clamped = min(1.0, max(0.0, progress))
        scrollCondenseProgress = clamped
        guard !isDraggingDeck && !isAnimatingDeck else { return }
        let scale = 1.0 - 0.028 * clamped
        let offsetY = 2.0 * clamped
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glassContainer.transform = CGAffineTransform(translationX: 0, y: offsetY).scaledBy(x: scale, y: scale)
        CATransaction.commit()
    }

    public func settleScrollCondenseProgress(_ progress: CGFloat, animated: Bool) {
        let clamped = min(1.0, max(0.0, progress))
        scrollCondenseProgress = clamped
        let apply = {
            let scale = 1.0 - 0.028 * clamped
            let offsetY = 2.0 * clamped
            self.glassContainer.transform = CGAffineTransform(translationX: 0, y: offsetY).scaledBy(x: scale, y: scale)
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.26,
                delay: 0,
                usingSpringWithDamping: 0.88,
                initialSpringVelocity: 0.15,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: apply
            )
        } else {
            apply()
        }
    }

    // MARK: - Layout

    private func applyCompactMetrics() {
        glassContainerHeightConstraint?.constant = currentDockHeight
        activeFaceView.setCompactMetrics(isCompactLandscape)
        incomingFaceView.setCompactMetrics(isCompactLandscape)
        flyingFaceView.setCompactMetrics(isCompactLandscape)
        refreshActionIcons()
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        let cw = bounds.width
        let ch = bounds.height
        guard cw > 1.0, ch > 1.0 else { return }

        let h = min(currentDockHeight, ch)
        let gap = Self.pillSpacing
        let actionW = isCompactLandscape ? Self.compactActionCapsuleWidth : Self.actionCapsuleWidth
        let deckW = max(148.0, cw - actionW - gap)
        let centerY = ch * 0.5
        let deckFrame = CGRect(x: 0, y: centerY - h * 0.5, width: deckW, height: h)
        currentDeckFrame = deckFrame

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        deckGlassView.bounds = CGRect(x: 0, y: 0, width: deckW, height: h)
        deckGlassView.center = CGPoint(x: deckFrame.midX, y: deckFrame.midY)
        deckTapControl.frame = deckFrame

        if !MarcoDynamicPillPalette.usesNativeGlass26 {
            let radius = h * 0.5
            deckGlassView.layer.cornerRadius = radius
            deckGlassView.layer.cornerCurve = .continuous
            deckGlassView.clipsToBounds = true
            flyingGlassView.layer.cornerRadius = radius
            flyingGlassView.layer.cornerCurve = .continuous
            flyingGlassView.clipsToBounds = true
        }

        // Subtle optical depth ribs tucked beneath the deck capsule bottom curve
        let rib1W = deckW * 0.90
        let rib1H = h * 0.72
        rearDepthRib1.bounds = CGRect(x: 0, y: 0, width: rib1W, height: rib1H)
        rearDepthRib1.center = CGPoint(x: deckFrame.midX, y: deckFrame.maxY - rib1H * 0.5 + 3.8)
        rearDepthRib1.layer.cornerRadius = rib1H * 0.5

        let rib2W = deckW * 0.80
        let rib2H = h * 0.62
        rearDepthRib2.bounds = CGRect(x: 0, y: 0, width: rib2W, height: rib2H)
        rearDepthRib2.center = CGPoint(x: deckFrame.midX, y: deckFrame.maxY - rib2H * 0.5 + 7.2)
        rearDepthRib2.layer.cornerRadius = rib2H * 0.5

        if !isDraggingDeck && !isAnimatingDeck {
            activeFaceView.bounds = deckGlassView.contentView.bounds
            activeFaceView.center = CGPoint(x: deckW * 0.5, y: h * 0.5)

            incomingFaceView.bounds = deckGlassView.contentView.bounds
            incomingFaceView.center = CGPoint(x: deckW * 0.5, y: h * 0.5)

            flyingGlassView.bounds = CGRect(x: 0, y: 0, width: deckW, height: h)
            flyingGlassView.center = CGPoint(x: deckFrame.midX, y: deckFrame.midY)
            flyingFaceView.frame = flyingGlassView.contentView.bounds
        }

        // Right twin-action capsule
        actionGlassView.frame = CGRect(x: cw - actionW, y: centerY - h * 0.5, width: actionW, height: h)
        if !MarcoDynamicPillPalette.usesNativeGlass26 {
            actionGlassView.layer.cornerRadius = h * 0.5
            actionGlassView.layer.cornerCurve = .continuous
            actionGlassView.clipsToBounds = true
        }

        let halfW = actionW * 0.5
        searchButton.frame = CGRect(x: 0, y: 0, width: halfW, height: h)
        settingsButton.frame = CGRect(x: halfW, y: 0, width: halfW, height: h)

        let scale = window?.screen.scale ?? UIScreen.main.scale
        let pixel = 1.0 / max(scale, 1.0)
        let divH: CGFloat = isCompactLandscape ? 18.0 : 20.0
        actionDividerView.frame = CGRect(
            x: halfW - pixel * 0.5,
            y: (h - divH) * 0.5,
            width: pixel,
            height: divH
        )

        layoutActionSelectionPill()
        CATransaction.commit()
    }

    private func layoutActionSelectionPill() {
        let h = actionGlassView.bounds.height
        let halfW = actionGlassView.bounds.width * 0.5
        guard h > 8.0, halfW > 8.0 else { return }
        let inset: CGFloat = isCompactLandscape ? 4.0 : 5.0
        let targetButton = (selectedSection == .settings) ? settingsButton : searchButton
        let pillFrame = targetButton.frame.insetBy(dx: inset, dy: inset)
        actionSelectionPill.frame = pillFrame
        actionSelectionPill.layer.cornerRadius = min(pillFrame.width, pillFrame.height) * 0.5
    }

    /// Pass transparent gutter touches cleanly to content underneath.
    public override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled else { return nil }
        guard let hit = super.hitTest(point, with: event) else { return nil }
        if hit === self || hit === glassContainer || hit === glassContainer.contentView {
            return nil
        }
        return hit
    }

    // MARK: - Materials & Appearance

    @objc private func handleReduceTransparencyChanged() {
        refreshMaterialsAndPalette()
        setNeedsLayout()
    }

    private func applyGlassSurface(_ effectView: UIVisualEffectView, interactive: Bool) {
        let style = traitCollection.userInterfaceStyle
        let dark = (style == .dark)
        let scale = window?.screen.scale ?? UIScreen.main.scale
        let pixel = 1.0 / max(scale, 1.0)

        effectView.effect = MarcoDynamicPillPalette.makeGlassEffect(style: style, isInteractive: interactive)
        if UIAccessibility.isReduceTransparencyEnabled {
            effectView.backgroundColor = MarcoColors.elevatedSurface
            effectView.layer.borderWidth = pixel
            effectView.layer.borderColor = MarcoColors.elevatedHairline.resolvedColor(with: traitCollection).cgColor
            effectView.clipsToBounds = true
            return
        }

        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            effectView.backgroundColor = .clear
            effectView.contentView.backgroundColor = .clear
            effectView.layer.borderWidth = 0
            effectView.layer.borderColor = nil
            effectView.cornerConfiguration = .capsule()
            effectView.clipsToBounds = true
            return
        }
        #endif

        effectView.backgroundColor = dark
            ? UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 0.28)
            : UIColor.white.withAlphaComponent(0.32)
        effectView.contentView.backgroundColor = .clear
        effectView.layer.borderWidth = pixel
        effectView.layer.borderColor = MarcoDynamicPillPalette.fallbackBorderColor(dark: dark).cgColor
        effectView.clipsToBounds = true
    }

    private func refreshMaterialsAndPalette() {
        let dark = (traitCollection.userInterfaceStyle == .dark)
        let scale = window?.screen.scale ?? UIScreen.main.scale
        let pixel = 1.0 / max(scale, 1.0)

        applyGlassSurface(deckGlassView, interactive: true)
        applyGlassSurface(actionGlassView, interactive: true)
        applyGlassSurface(flyingGlassView, interactive: false)

        // Delicate frosted depth ribs behind the main capsule (airier in Light Mode, smoky in Dark Mode)
        rearDepthRib1.backgroundColor = dark
            ? UIColor.white.withAlphaComponent(0.07)
            : UIColor.black.withAlphaComponent(0.045)
        rearDepthRib1.layer.borderWidth = pixel
        rearDepthRib1.layer.borderColor = dark
            ? UIColor.white.withAlphaComponent(0.16).cgColor
            : UIColor.black.withAlphaComponent(0.08).cgColor

        rearDepthRib2.backgroundColor = dark
            ? UIColor.white.withAlphaComponent(0.04)
            : UIColor.black.withAlphaComponent(0.025)
        rearDepthRib2.layer.borderWidth = pixel
        rearDepthRib2.layer.borderColor = dark
            ? UIColor.white.withAlphaComponent(0.10).cgColor
            : UIColor.black.withAlphaComponent(0.05).cgColor

        actionDividerView.backgroundColor = (dark ? UIColor.white : UIColor.black)
            .withAlphaComponent(dark ? 0.16 : 0.11)

        activeFaceView.refreshPalette()
        incomingFaceView.refreshPalette()
        flyingFaceView.refreshPalette()
        refreshActionIcons()
        updateActionSelectionAppearance(animated: false)
    }

    private func refreshActionIcons() {
        let dark = (traitCollection.userInterfaceStyle == .dark)
        let pointSize: CGFloat = isCompactLandscape ? 16.5 : 18.5
        let inactiveInk = MarcoDynamicPillPalette.primaryInk(dark: dark)
        let activeInk = MarcoColors.accentTint.resolvedColor(with: traitCollection)
        let settingsActive = (selectedSection == .settings)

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
            hierarchicalColor: settingsActive ? activeInk : inactiveInk
        )

        searchButton.setImage(searchImage, for: .normal)
        searchButton.tintColor = inactiveInk

        settingsButton.setImage(settingsImage, for: .normal)
        settingsButton.tintColor = settingsActive ? activeInk : inactiveInk
    }

    private func updateActionSelectionAppearance(animated: Bool) {
        let dark = (traitCollection.userInterfaceStyle == .dark)
        let settingsActive = (selectedSection == .settings)
        let accent = MarcoColors.accentTint.resolvedColor(with: traitCollection)

        actionSelectionPill.backgroundColor = dark
            ? accent.withAlphaComponent(0.22)
            : accent.withAlphaComponent(0.14)
        refreshActionIcons()

        let apply = {
            self.layoutActionSelectionPill()
            self.actionSelectionPill.alpha = settingsActive ? 1.0 : 0.0
            self.actionDividerView.alpha = settingsActive ? 0.45 : 1.0
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.24,
                delay: 0,
                usingSpringWithDamping: 0.86,
                initialSpringVelocity: 0.2,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: apply
            )
        } else {
            apply()
        }
    }

    // MARK: - Card Face Sync & Brand Micro-Caption

    private func syncVisibleFaces() {
        let frontContent = cardContents[frontCard]
            ?? MarcoDynamicPillCardContent(title: frontCard.displayName, subtitle: "")
        let nextKind = frontCard.next
        let nextContent = cardContents[nextKind]
            ?? MarcoDynamicPillCardContent(title: nextKind.displayName, subtitle: "")

        activeFaceView.configure(kind: frontCard, content: frontContent)
        activeFaceView.alpha = 1.0
        activeFaceView.transform = .identity

        incomingFaceView.configure(kind: nextKind, content: nextContent)
        incomingFaceView.alpha = 0.0
        incomingFaceView.transform = CGAffineTransform(translationX: 0, y: 6.0).scaledBy(x: 0.93, y: 0.93)

        updateDeckAccessibility()
    }

    private func updateDeckAccessibility() {
        deckTapControl.accessibilityLabel = activeFaceView.accessibilitySummary()
        deckTapControl.accessibilityValue = "\(frontCard.rawValue + 1) / \(DynamicPillCardKind.allCases.count)"
    }

    private func triggerBrandHintIfNeeded() {
        brandHintDismissWorkItem?.cancel()
        brandHintDismissWorkItem = nil
        guard frontCard == .brand else { return }

        if UIAccessibility.isReduceMotionEnabled {
            activeFaceView.applyBrandHintVisual(alpha: 0.0)
            return
        }

        activeFaceView.applyBrandHintVisual(alpha: 0.0)
        UIView.animate(
            withDuration: 0.28,
            delay: 0.04,
            options: [.curveEaseOut, .allowUserInteraction, .beginFromCurrentState],
            animations: {
                self.activeFaceView.applyBrandHintVisual(alpha: CGFloat(DynamicPillDeckMath.brandHintAlpha(elapsedSeconds: 0.5)))
            }
        )

        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.frontCard == .brand, !self.isDraggingDeck else { return }
            UIView.animate(
                withDuration: 0.95,
                delay: 0,
                options: [.curveEaseInOut, .allowUserInteraction, .beginFromCurrentState],
                animations: {
                    self.activeFaceView.applyBrandHintVisual(alpha: 0.0)
                }
            )
        }
        brandHintDismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.10, execute: work)
    }

    // MARK: - 360-Degree Omni-Directional Liquid Glass Card Peel & Tuck

    @objc private func handleDeckTouchDown() {
        guard !isDraggingDeck, !isAnimatingDeck, !UIAccessibility.isReduceMotionEnabled else { return }
        UIView.animate(
            withDuration: 0.14,
            delay: 0,
            options: [.allowUserInteraction, .beginFromCurrentState],
            animations: {
                self.deckGlassView.transform = CGAffineTransform(scaleX: 0.975, y: 0.975)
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
                self.deckGlassView.transform = .identity
            }
        )
    }

    @objc private func handleDeckTapped() {
        handleDeckTouchCancel()
        guard !isDraggingDeck, !isAnimatingDeck else { return }
        MarcoHaptics.selection()
        onTapCard?(frontCard)
    }

    @objc private func handleDeckPan(_ pan: UIPanGestureRecognizer) {
        guard !isAnimatingDeck else { return }
        let translation = pan.translation(in: glassContainer.contentView)
        let velocity = pan.velocity(in: glassContainer.contentView)
        let cardW = max(120.0, currentDeckFrame.width > 1 ? currentDeckFrame.width : deckGlassView.bounds.width)
        let cardH = max(44.0, currentDeckFrame.height > 1 ? currentDeckFrame.height : deckGlassView.bounds.height)

        switch pan.state {
        case .began:
            isDraggingDeck = true
            brandHintDismissWorkItem?.cancel()
            selectionFeedback.prepare()
            deckGlassView.transform = .identity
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

            flyingGlassView.transform = CGAffineTransform(
                translationX: CGFloat(sample.offsetX),
                y: CGFloat(sample.offsetY)
            ).rotated(by: CGFloat(sample.tiltRadians))

            let incomingScale = 0.93 + 0.07 * p
            let incomingY = 6.0 * (1.0 - p)
            incomingFaceView.alpha = max(0.18, p)
            incomingFaceView.transform = CGAffineTransform(translationX: 0, y: incomingY)
                .scaledBy(x: incomingScale, y: incomingScale)

            rearDepthRib1.transform = CGAffineTransform(translationX: 0, y: -1.8 * p)
            rearDepthRib2.transform = CGAffineTransform(translationX: 0, y: -2.4 * p)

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
        flyingFaceView.configure(kind: frontCard, content: frontContent)
        if frontCard == .brand {
            flyingFaceView.applyBrandHintVisual(alpha: 0.0)
        }
        let targetFrame = currentDeckFrame.width > 1 ? currentDeckFrame : deckGlassView.frame
        flyingGlassView.bounds = CGRect(x: 0, y: 0, width: targetFrame.width, height: targetFrame.height)
        flyingGlassView.center = CGPoint(x: targetFrame.midX, y: targetFrame.midY)
        flyingFaceView.frame = flyingGlassView.contentView.bounds
        flyingGlassView.layer.zPosition = 12
        flyingGlassView.transform = .identity
        flyingGlassView.alpha = 1.0
        flyingGlassView.isHidden = false

        activeFaceView.alpha = 0.0
        incomingFaceView.alpha = 0.18
        incomingFaceView.transform = CGAffineTransform(translationX: 0, y: 6.0).scaledBy(x: 0.93, y: 0.93)
    }

    private func cancelFloatingCardDrag() {
        let settle = {
            self.flyingGlassView.transform = .identity
            self.incomingFaceView.alpha = 0.0
            self.incomingFaceView.transform = CGAffineTransform(translationX: 0, y: 6.0).scaledBy(x: 0.93, y: 0.93)
            self.rearDepthRib1.transform = .identity
            self.rearDepthRib2.transform = .identity
        }
        let finish = {
            self.flyingGlassView.isHidden = true
            self.flyingGlassView.alpha = 0.0
            self.activeFaceView.alpha = 1.0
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
            flyingGlassView.isHidden = true
            flyingGlassView.alpha = 0
            frontCard = nextKind
            syncVisibleFaces()
            selectionFeedback.selectionChanged()
            UIAccessibility.post(notification: .announcement, argument: deckTapControl.accessibilityLabel)
            return
        }

        if flyingGlassView.isHidden {
            beginFloatingCardDrag()
            flyingGlassView.transform = CGAffineTransform(translationX: startOffset.x, y: startOffset.y)
        }

        isAnimatingDeck = true
        selectionFeedback.selectionChanged()

        let cardW = max(120.0, currentDeckFrame.width > 1 ? currentDeckFrame.width : deckGlassView.bounds.width)
        let cardH = max(44.0, currentDeckFrame.height > 1 ? currentDeckFrame.height : deckGlassView.bounds.height)
        let apex = DynamicPillDeckMath.peelApexOffset(
            dx: Double(direction.x),
            dy: Double(direction.y),
            cardWidth: Double(cardW),
            cardHeight: Double(cardH)
        )

        // Stage 1: Peel floating Liquid Glass card outward to apex while next card rises to full scale.
        UIView.animate(
            withDuration: 0.145,
            delay: 0,
            options: [.beginFromCurrentState, .curveEaseOut],
            animations: {
                self.flyingGlassView.transform = CGAffineTransform(
                    translationX: CGFloat(apex.x),
                    y: CGFloat(apex.y)
                )
                .rotated(by: CGFloat(apex.tiltRadians))
                .scaledBy(x: 0.92, y: 0.92)
                self.flyingGlassView.alpha = 0.92

                self.incomingFaceView.alpha = 1.0
                self.incomingFaceView.transform = .identity
                self.rearDepthRib1.transform = CGAffineTransform(translationX: 0, y: -2.5)
                self.rearDepthRib2.transform = CGAffineTransform(translationX: 0, y: -3.2)
            },
            completion: { _ in
                // Stage 2: Drop GPU zPosition behind base capsule and tuck smoothly onto rear of stack.
                self.frontCard = nextKind
                self.flyingGlassView.layer.zPosition = -3
                UIView.animate(
                    withDuration: 0.23,
                    delay: 0,
                    usingSpringWithDamping: 0.86,
                    initialSpringVelocity: 0.2,
                    options: [.beginFromCurrentState],
                    animations: {
                        self.flyingGlassView.transform = CGAffineTransform(translationX: 0, y: 9.0)
                            .scaledBy(x: 0.86, y: 0.86)
                        self.flyingGlassView.alpha = 0.0
                        self.rearDepthRib1.transform = .identity
                        self.rearDepthRib2.transform = .identity
                    },
                    completion: { _ in
                        self.flyingGlassView.isHidden = true
                        self.flyingGlassView.transform = .identity
                        self.flyingGlassView.layer.zPosition = 12
                        self.isAnimatingDeck = false
                        if self.pendingPlaybackReturn && self.hasWatchHistory {
                            self.frontCard = .resume
                        }
                        self.pendingPlaybackReturn = false
                        self.syncVisibleFaces()
                        self.triggerBrandHintIfNeeded()
                        UIAccessibility.post(notification: .announcement, argument: self.deckTapControl.accessibilityLabel)
                    }
                )
            }
        )
    }

    // MARK: - Right Twin-Action Handlers & Native Menus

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

    private func makeDeckContextMenu() -> UIMenu {
        let navSection = UIMenu(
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

        let cardActions: [UIAction]
        switch frontCard {
        case .brand:
            cardActions = [
                UIAction(title: "回到首页顶部", image: UIImage(systemName: "arrow.up.to.line")) { [weak self] _ in
                    self?.onMenuAction?(.scrollToTop)
                },
                UIAction(title: "刷新首页推荐", image: UIImage(systemName: "arrow.clockwise")) { [weak self] _ in
                    self?.onMenuAction?(.refreshHome)
                },
                UIAction(title: "切换多仓订阅", image: UIImage(systemName: "shippingbox")) { [weak self] _ in
                    self?.onMenuAction?(.switchDepot)
                },
            ]
        case .resume:
            cardActions = [
                UIAction(title: "查看全部观看历史", image: UIImage(systemName: "clock.arrow.circlepath")) { [weak self] _ in
                    self?.onMenuAction?(.libraryHistory)
                },
                UIAction(title: "查看离线下载", image: UIImage(systemName: "arrow.down.circle")) { [weak self] _ in
                    self?.onMenuAction?(.libraryDownloads)
                },
            ]
        case .source:
            cardActions = [
                UIAction(title: "切换片源", image: UIImage(systemName: "arrow.triangle.2.circlepath")) { [weak self] _ in
                    self?.onMenuAction?(.switchSource)
                },
                UIAction(title: "切换多仓订阅", image: UIImage(systemName: "shippingbox")) { [weak self] _ in
                    self?.onMenuAction?(.switchDepot)
                },
                UIAction(title: "配置中心", image: UIImage(systemName: "slider.horizontal.3")) { [weak self] _ in
                    self?.onMenuAction?(.openConfigCenter)
                },
            ]
        case .live:
            cardActions = [
                UIAction(title: "刷新直播源", image: UIImage(systemName: "arrow.clockwise")) { [weak self] _ in
                    self?.onMenuAction?(.refreshLive)
                },
                UIAction(title: "导入直播源", image: UIImage(systemName: "plus.circle")) { [weak self] _ in
                    self?.onMenuAction?(.importLive)
                },
                UIAction(title: "管理直播源", image: UIImage(systemName: "tv")) { [weak self] _ in
                    self?.onMenuAction?(.manageLive)
                },
            ]
        case .cloud:
            cardActions = [
                UIAction(title: "打开配置中心", image: UIImage(systemName: "slider.horizontal.3")) { [weak self] _ in
                    self?.onMenuAction?(.openConfigCenter)
                },
                UIAction(title: "网盘账号管理", image: UIImage(systemName: "icloud")) { [weak self] _ in
                    self?.onMenuAction?(.settingsNetdisk)
                },
                UIAction(title: "我的个人媒体库", image: UIImage(systemName: "externaldrive.connected.to.line.below")) { [weak self] _ in
                    self?.onMenuAction?(.libraryPersonal)
                },
            ]
        case .favorites:
            cardActions = [
                UIAction(title: "追剧收藏", image: UIImage(systemName: "heart")) { [weak self] _ in
                    self?.onMenuAction?(.libraryFavorites)
                },
                UIAction(title: "观看历史", image: UIImage(systemName: "clock.arrow.circlepath")) { [weak self] _ in
                    self?.onMenuAction?(.libraryHistory)
                },
                UIAction(title: "离线下载", image: UIImage(systemName: "arrow.down.circle")) { [weak self] _ in
                    self?.onMenuAction?(.libraryDownloads)
                },
            ]
        }

        let contextSection = UIMenu(title: "", options: .displayInline, children: cardActions)
        let styleSection = UIMenu(
            title: "",
            options: .displayInline,
            children: [
                UIAction(title: "切换为经典四键 Dock", image: UIImage(systemName: "dock.rectangle")) { [weak self] _ in
                    self?.onRequestSwitchToClassicDock?()
                },
            ]
        )

        return UIMenu(title: "", children: [contextSection, navSection, styleSection])
    }

    // MARK: - UIContextMenuInteractionDelegate

    public func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard !isDraggingDeck, !isAnimatingDeck else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            self?.makeDeckContextMenu()
        }
    }

    // MARK: - UIPointerInteractionDelegate

    public func pointerInteraction(
        _ interaction: UIPointerInteraction,
        styleFor region: UIPointerRegion
    ) -> UIPointerStyle? {
        guard let target = interaction.view else { return nil }
        return UIPointerStyle(effect: .highlight(UITargetedPreview(view: target)))
    }
}

// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — 2.5D Multi-Plane Cinema Depth Title (Clearlogo + Bespoke Metallic Typography + Gyro & Scroll Parallax)

import MarcoIOSCore
import UIKit

/// Renders a floating 2.5D cinema title above Hero and Detail artwork:
/// - **Tier 1–3**: Validated transparent PNG clearlogo resolved via `StylizedTitleLogoService.shared`,
///   cross-dissolving smoothly in `0.22s` over a volumetric midground drop-shadow replica.
/// - **Tier 4**: Bespoke cinema wordmark rendered with genre-matched editorial typography
///   (`.serifDrama` warm champagne-ivory metallic gradient vs `.geometricSciFiAction` cool platinum-silver sheen).
/// - **2.5D Spatial Separation**: Midground volumetric shadow plane sits behind the foreground plane
///   at `(0, +10pt)` with inverse hardware gyroscope motion (`∓4pt` vs `±6pt`) and differential vertical
///   scroll parallax (`-0.06x` vs `-0.14x`) so the title visibly floats ~16pt above the poster.
public final class CinemaDepthTitleView: UIView {
    public enum TypographyArchetype: Equatable {
        case serifDrama
        case geometricSciFiAction
    }

    private static let serifDramaKeywords: [String] = [
        "古装", "历史", "剧情", "传记", "文艺", "武侠", "爱情", "战争",
        "年代", "纪录", "家庭", "伦理", "民国", "仙侠", "宫廷",
    ]

    private static let geometricSciFiActionKeywords: [String] = [
        "科幻", "动作", "犯罪", "悬疑", "惊悚", "冒险", "奇幻", "机甲",
        "赛博", "动画", "谍战", "灾难", "枪战",
    ]

    // MARK: - 2.5D Planes

    private let midgroundShadowContainer = UIView()
    private let shadowImageView = UIImageView()

    private let foregroundContainer = UIView()
    private let logoImageView = UIImageView()
    private let wordmarkContainer = UIView()
    private let wordmarkImageView = UIImageView()

    // MARK: - State

    public private(set) var currentDisplayTitle: String = ""
    public private(set) var isShowingClearLogo: Bool = false
    public private(set) var currentArchetype: TypographyArchetype = .geometricSciFiAction

    private var configuredMaxWidth: CGFloat = 320
    private var configuredMaxHeight: CGFloat = 78
    private var configuredAlignment: NSTextAlignment = .center
    private var fittedHeight: CGFloat = 52
    private var lastRenderedLayoutWidth: CGFloat = 0

    private var resolveTask: Task<Void, Never>?
    private var activeRequestToken: UInt64 = 0
    private var isGyroInstalled: Bool = false

    // MARK: - Lifecycle

    public override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        setupHierarchy()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupHierarchy()
    }

    deinit {
        resolveTask?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Setup

    private func setupHierarchy() {
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = false
        isAccessibilityElement = true
        accessibilityTraits = .header
        accessibilityIdentifier = "marco.cinema.depth_title"

        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .vertical)

        // Midground volumetric drop-shadow plane (sits behind foreground at (0, +10pt))
        midgroundShadowContainer.backgroundColor = .clear
        midgroundShadowContainer.isOpaque = false
        midgroundShadowContainer.clipsToBounds = false
        midgroundShadowContainer.isUserInteractionEnabled = false
        addSubview(midgroundShadowContainer)

        shadowImageView.contentMode = .scaleAspectFit
        shadowImageView.clipsToBounds = false
        shadowImageView.tintColor = UIColor.black.withAlphaComponent(0.56)
        shadowImageView.alpha = 0.78
        shadowImageView.layer.shadowColor = UIColor.black.cgColor
        shadowImageView.layer.shadowRadius = 14
        shadowImageView.layer.shadowOpacity = 0.62
        shadowImageView.layer.shadowOffset = CGSize(width: 0, height: 10)
        midgroundShadowContainer.addSubview(shadowImageView)

        // Foreground active display plane
        foregroundContainer.backgroundColor = .clear
        foregroundContainer.isOpaque = false
        foregroundContainer.clipsToBounds = false
        foregroundContainer.isUserInteractionEnabled = false
        foregroundContainer.layer.shadowColor = UIColor.black.cgColor
        foregroundContainer.layer.shadowRadius = 8
        foregroundContainer.layer.shadowOpacity = 0.42
        foregroundContainer.layer.shadowOffset = CGSize(width: 0, height: 3)
        addSubview(foregroundContainer)

        logoImageView.contentMode = .scaleAspectFit
        logoImageView.clipsToBounds = false
        logoImageView.isHidden = true
        foregroundContainer.addSubview(logoImageView)

        wordmarkContainer.backgroundColor = .clear
        wordmarkContainer.isOpaque = false
        wordmarkContainer.clipsToBounds = false
        foregroundContainer.addSubview(wordmarkContainer)

        wordmarkImageView.contentMode = .scaleAspectFit
        wordmarkImageView.clipsToBounds = false
        wordmarkContainer.addSubview(wordmarkImageView)

        syncGyroMotionEffects()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleReduceMotionChanged),
            name: UIAccessibility.reduceMotionStatusDidChangeNotification,
            object: nil
        )
    }

    @objc private func handleReduceMotionChanged() {
        syncGyroMotionEffects()
        if UIAccessibility.isReduceMotionEnabled {
            applyVerticalParallax(0)
        }
    }

    private func syncGyroMotionEffects() {
        if UIAccessibility.isReduceMotionEnabled {
            if isGyroInstalled {
                foregroundContainer.motionEffects = []
                midgroundShadowContainer.motionEffects = []
                isGyroInstalled = false
            }
            return
        }

        guard !isGyroInstalled else { return }

        let fgX = UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongHorizontalAxis)
        fgX.minimumRelativeValue = -6.0
        fgX.maximumRelativeValue = 6.0

        let fgY = UIInterpolatingMotionEffect(keyPath: "center.y", type: .tiltAlongVerticalAxis)
        fgY.minimumRelativeValue = -6.0
        fgY.maximumRelativeValue = 6.0

        let fgGroup = UIMotionEffectGroup()
        fgGroup.motionEffects = [fgX, fgY]
        foregroundContainer.motionEffects = [fgGroup]

        let bgX = UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongHorizontalAxis)
        bgX.minimumRelativeValue = 4.0
        bgX.maximumRelativeValue = -4.0

        let bgY = UIInterpolatingMotionEffect(keyPath: "center.y", type: .tiltAlongVerticalAxis)
        bgY.minimumRelativeValue = 4.0
        bgY.maximumRelativeValue = -4.0

        let bgGroup = UIMotionEffectGroup()
        bgGroup.motionEffects = [bgX, bgY]
        midgroundShadowContainer.motionEffects = [bgGroup]

        isGyroInstalled = true
    }

    // MARK: - Sizing & Layout

    public override var intrinsicContentSize: CGSize {
        let clampedHeight = min(configuredMaxHeight, max(44.0, fittedHeight))
        return CGSize(width: UIView.noIntrinsicMetric, height: clampedHeight)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()

        let currentBounds = bounds
        guard currentBounds.width > 1, currentBounds.height > 1 else { return }

        let effectiveWidth = min(currentBounds.width, configuredMaxWidth)
        if !isShowingClearLogo,
           !currentDisplayTitle.isEmpty,
           abs(effectiveWidth - lastRenderedLayoutWidth) > 2.0
        {
            renderTier4Wordmark(title: currentDisplayTitle, availableWidth: effectiveWidth)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let savedFgTransform = foregroundContainer.layer.transform
        let savedBgTransform = midgroundShadowContainer.layer.transform
        foregroundContainer.layer.transform = CATransform3DIdentity
        midgroundShadowContainer.layer.transform = CATransform3DIdentity

        foregroundContainer.frame = currentBounds
        midgroundShadowContainer.frame = CGRect(
            x: currentBounds.minX,
            y: currentBounds.minY + 10.0,
            width: currentBounds.width,
            height: currentBounds.height
        )

        wordmarkContainer.frame = foregroundContainer.bounds
        layoutAlignedContentFrame(in: currentBounds)

        foregroundContainer.layer.transform = savedFgTransform
        midgroundShadowContainer.layer.transform = savedBgTransform

        CATransaction.commit()
    }

    private func layoutAlignedContentFrame(in containerBounds: CGRect) {
        let activeImage: UIImage? = isShowingClearLogo ? logoImageView.image : wordmarkImageView.image
        let maxW = min(containerBounds.width, configuredMaxWidth)
        let maxH = min(containerBounds.height, configuredMaxHeight)

        let fittedSize: CGSize
        if let img = activeImage, img.size.width > 0, img.size.height > 0 {
            if isShowingClearLogo {
                let aspect = img.size.width / img.size.height
                var w = min(maxW, maxH * aspect)
                var h = w / max(aspect, 0.01)
                if h > maxH {
                    h = maxH
                    w = h * aspect
                }
                fittedSize = CGSize(width: min(w, containerBounds.width), height: min(h, containerBounds.height))
            } else {
                let scale = min(1.0, min(maxW / img.size.width, maxH / img.size.height))
                fittedSize = CGSize(width: img.size.width * scale, height: img.size.height * scale)
            }
        } else {
            fittedSize = CGSize(width: maxW, height: maxH)
        }

        let originX: CGFloat
        switch configuredAlignment {
        case .center:
            originX = floor((containerBounds.width - fittedSize.width) * 0.5)
        case .right:
            originX = max(0, containerBounds.width - fittedSize.width)
        default:
            originX = 0
        }
        let originY = floor((containerBounds.height - fittedSize.height) * 0.5)
        let contentFrame = CGRect(origin: CGPoint(x: originX, y: originY), size: fittedSize)

        logoImageView.frame = contentFrame
        wordmarkImageView.frame = contentFrame
        shadowImageView.frame = contentFrame
    }

    // MARK: - Public API

    public func configure(
        video: CmsVideo,
        override: SeriesScrapeOverride? = nil,
        headers: [String: String] = [:],
        tmdbApiKey: String = "",
        isPrivate: Bool = false,
        maxWidth: CGFloat = 320,
        maxHeight: CGFloat = 78,
        alignment: NSTextAlignment = .center
    ) {
        resolveTask?.cancel()
        resolveTask = nil
        activeRequestToken &+= 1
        let expectedToken = activeRequestToken

        configuredMaxWidth = max(140, maxWidth)
        configuredMaxHeight = max(44, maxHeight)
        configuredAlignment = alignment

        let overrideTitle = override?.matchedTitle.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let resolvedTitle = !overrideTitle.isEmpty ? overrideTitle : video.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayTitle = resolvedTitle.isEmpty ? video.title : resolvedTitle

        currentDisplayTitle = displayTitle
        currentArchetype = Self.classifyArchetype(for: video)
        accessibilityLabel = displayTitle

        let renderWidth = bounds.width > 40 ? min(bounds.width, configuredMaxWidth) : configuredMaxWidth

        // Fast-path synchronous memory/disk hit from StylizedTitleLogoService (zero flicker on scroll)
        if let cached = StylizedTitleLogoService.shared.cachedLogo(
            for: video,
            override: override,
            isPrivate: isPrivate
        ), let clearLogo = Self.decodeLogoImage(from: cached.imageData) {
            applyClearLogoImage(clearLogo, animated: false)
            return
        }

        // Immediate Tier 4 Bespoke Cinema Wordmark (never displays an empty placeholder)
        isShowingClearLogo = false
        logoImageView.image = nil
        logoImageView.isHidden = true
        wordmarkContainer.isHidden = false
        wordmarkContainer.alpha = 1.0
        renderTier4Wordmark(title: displayTitle, availableWidth: renderWidth)

        // Asynchronous Tier 1–3 clearlogo resolution with strict token & cancellation hygiene
        resolveTask = Task { @MainActor [weak self] in
            let resolved = await StylizedTitleLogoService.shared.resolveLogo(
                for: video,
                override: override,
                headers: headers,
                tmdbApiKey: tmdbApiKey,
                isPrivate: isPrivate
            )
            guard !Task.isCancelled,
                  let self = self,
                  self.activeRequestToken == expectedToken,
                  let resolved = resolved,
                  let clearLogo = Self.decodeLogoImage(from: resolved.imageData)
            else {
                return
            }
            self.applyClearLogoImage(clearLogo, animated: true)
        }
    }

    public func applyVerticalParallax(_ offsetY: CGFloat) {
        if UIAccessibility.isReduceMotionEnabled {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            foregroundContainer.layer.transform = CATransform3DIdentity
            midgroundShadowContainer.layer.transform = CATransform3DIdentity
            CATransaction.commit()
            return
        }

        let clamped = min(max(offsetY, -120.0), 220.0)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        foregroundContainer.layer.transform = CATransform3DMakeTranslation(0, -clamped * 0.14, 0)
        midgroundShadowContainer.layer.transform = CATransform3DMakeTranslation(0, -clamped * 0.06, 0)
        CATransaction.commit()
    }

    public func prepareForReuse() {
        resolveTask?.cancel()
        resolveTask = nil
        activeRequestToken &+= 1
        currentDisplayTitle = ""
        isShowingClearLogo = false
        currentArchetype = .geometricSciFiAction
        lastRenderedLayoutWidth = 0
        logoImageView.image = nil
        logoImageView.isHidden = true
        wordmarkImageView.image = nil
        wordmarkContainer.isHidden = false
        wordmarkContainer.alpha = 1.0
        shadowImageView.image = nil
        accessibilityLabel = nil
        applyVerticalParallax(0)
    }

    // MARK: - Clearlogo Application

    private static func decodeLogoImage(from data: Data) -> UIImage? {
        guard !data.isEmpty else { return nil }
        let scale = UIScreen.main.scale
        return UIImage(data: data, scale: scale)
    }

    private func applyClearLogoImage(_ image: UIImage, animated: Bool) {
        isShowingClearLogo = true

        // Compute optimal fitted height within configuredMaxHeight so logo floats proportionally
        let aspect = max(image.size.width / max(image.size.height, 1.0), 0.5)
        let targetWidth = min(bounds.width > 40 ? bounds.width : configuredMaxWidth, configuredMaxWidth)
        let naturalHeight = targetWidth / aspect
        let nextHeight = min(configuredMaxHeight, max(44.0, ceil(naturalHeight)))
        updateFittedHeightIfNeeded(nextHeight)

        let silhouette = image.withRenderingMode(.alwaysTemplate)

        let commitImages = {
            self.logoImageView.image = image
            self.logoImageView.isHidden = false
            self.logoImageView.alpha = 1.0
            self.wordmarkContainer.isHidden = true
            self.wordmarkContainer.alpha = 0.0
            self.shadowImageView.image = silhouette
            self.setNeedsLayout()
            self.layoutIfNeeded()
        }

        if animated && !UIAccessibility.isReduceMotionEnabled {
            logoImageView.image = image
            logoImageView.alpha = 0.0
            logoImageView.isHidden = false
            setNeedsLayout()
            layoutIfNeeded()

            UIView.transition(
                with: shadowImageView,
                duration: 0.22,
                options: [.transitionCrossDissolve, .allowUserInteraction],
                animations: {
                    self.shadowImageView.image = silhouette
                }
            )
            UIView.animate(
                withDuration: 0.22,
                delay: 0,
                options: [.curveEaseInOut, .allowUserInteraction],
                animations: {
                    self.logoImageView.alpha = 1.0
                    self.wordmarkContainer.alpha = 0.0
                },
                completion: { finished in
                    guard finished, self.isShowingClearLogo else { return }
                    self.wordmarkContainer.isHidden = true
                }
            )
        } else {
            commitImages()
        }
    }

    // MARK: - Tier 4 Bespoke Cinema Wordmark Rendering

    private static func classifyArchetype(for video: CmsVideo) -> TypographyArchetype {
        let corpus = "\(video.tag) \(video.remarks) \(video.description)"
        guard !corpus.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .geometricSciFiAction
        }

        var serifHits = 0
        for kw in serifDramaKeywords where corpus.contains(kw) {
            serifHits += 1
        }
        var sciFiHits = 0
        for kw in geometricSciFiActionKeywords where corpus.contains(kw) {
            sciFiHits += 1
        }

        if serifHits > sciFiHits {
            return .serifDrama
        }
        if sciFiHits > serifHits {
            return .geometricSciFiAction
        }
        if serifHits > 0 {
            // Tie-breaker: inspect primary genre tag first
            let tagText = "\(video.tag) \(video.remarks)"
            for kw in geometricSciFiActionKeywords where tagText.contains(kw) {
                return .geometricSciFiAction
            }
            return .serifDrama
        }
        return .geometricSciFiAction
    }

    private static func bespokeFont(for archetype: TypographyArchetype, size: CGFloat) -> UIFont {
        switch archetype {
        case .serifDrama:
            if let songtiBold = UIFont(name: "STSongti-SC-Bold", size: size) {
                return songtiBold
            }
            if let songtiBlack = UIFont(name: "STSongti-SC-Black", size: size) {
                return songtiBlack
            }
            if let songti = UIFont(name: "Songti SC", size: size) {
                return songti
            }
            let base = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .largeTitle)
            if let serif = base.withDesign(.serif) {
                let boldSerif = serif.withSymbolicTraits(.traitBold) ?? serif
                return UIFont(descriptor: boldSerif, size: size)
            }
            return UIFont.boldSystemFont(ofSize: size)

        case .geometricSciFiAction:
            return UIFont.systemFont(ofSize: size, weight: .black)
        }
    }

    private func renderTier4Wordmark(title: String, availableWidth: CGFloat) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else {
            wordmarkImageView.image = nil
            shadowImageView.image = nil
            updateFittedHeightIfNeeded(44.0)
            return
        }

        let maxW = max(140.0, availableWidth)
        let maxH = max(44.0, configuredMaxHeight)
        lastRenderedLayoutWidth = maxW

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = configuredAlignment
        paragraph.lineBreakMode = .byTruncatingTail
        paragraph.lineSpacing = 2.0

        let kern: CGFloat = (currentArchetype == .serifDrama) ? 1.4 : 0.6

        // Dynamically fit display font size within 22...34pt across up to 2 lines
        var chosenFont = Self.bespokeFont(for: currentArchetype, size: 22.0)
        var chosenBounds = CGRect(x: 0, y: 0, width: maxW, height: 44.0)
        var chosenAttributed = NSAttributedString(string: cleanTitle)

        for pt in stride(from: 34.0, through: 22.0, by: -1.0) {
            let candidateFont = Self.bespokeFont(for: currentArchetype, size: CGFloat(pt))
            let attrs: [NSAttributedString.Key: Any] = [
                .font: candidateFont,
                .kern: kern,
                .foregroundColor: UIColor.white,
                .paragraphStyle: paragraph,
            ]
            let attrStr = NSAttributedString(string: cleanTitle, attributes: attrs)
            let measured = attrStr.boundingRect(
                with: CGSize(width: maxW, height: CGFloat.greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
            let twoLineCap = candidateFont.lineHeight * 2.18 + paragraph.lineSpacing + 2.0
            chosenFont = candidateFont
            chosenBounds = measured
            chosenAttributed = attrStr
            if measured.height <= min(maxH, twoLineCap) && measured.width <= maxW + 1.0 {
                break
            }
        }

        let drawW = min(maxW, ceil(chosenBounds.width) + 6.0)
        let maxTwoLineHeight = chosenFont.lineHeight * 2.18 + paragraph.lineSpacing + 4.0
        let drawH = min(maxH, max(ceil(chosenFont.lineHeight) + 4.0, min(ceil(chosenBounds.height) + 4.0, maxTwoLineHeight)))

        let canvasSize = CGSize(width: max(drawW, 40.0), height: max(drawH, 32.0))
        let drawRect = CGRect(x: 2.0, y: 2.0, width: canvasSize.width - 4.0, height: canvasSize.height - 4.0)

        let gradientColors: [CGColor]
        switch currentArchetype {
        case .serifDrama:
            gradientColors = [
                UIColor(red: 1.000, green: 0.992, blue: 0.969, alpha: 1.0).cgColor, // #FFFDF7
                UIColor(red: 0.953, green: 0.906, blue: 0.800, alpha: 1.0).cgColor, // #F3E7CC
                UIColor(red: 0.851, green: 0.773, blue: 0.608, alpha: 1.0).cgColor, // #D9C59B
            ]
        case .geometricSciFiAction:
            gradientColors = [
                UIColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 1.0).cgColor, // #FFFFFF
                UIColor(red: 0.902, green: 0.933, blue: 0.980, alpha: 1.0).cgColor, // #E6EEFA
                UIColor(red: 0.725, green: 0.788, blue: 0.890, alpha: 1.0).cgColor, // #B9C9E3
            ]
        }

        let rendererFormat = UIGraphicsImageRendererFormat()
        rendererFormat.scale = UIScreen.main.scale
        rendererFormat.opaque = false

        let renderedWordmark = UIGraphicsImageRenderer(size: canvasSize, format: rendererFormat).image { rendererContext in
            let cg = rendererContext.cgContext
            cg.setAllowsAntialiasing(true)
            cg.setShouldAntialias(true)
            cg.setAllowsFontSmoothing(true)

            // 1. Render crisp alpha silhouette in pure white
            chosenAttributed.draw(
                with: drawRect,
                options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine],
                context: nil
            )

            // 2. Paint vertical metallic sheen strictly inside the rendered glyph alpha via .sourceIn
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: gradientColors as CFArray,
                locations: [0.0, 0.52, 1.0]
            ) {
                cg.saveGState()
                cg.setBlendMode(.sourceIn)
                cg.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: drawRect.minY),
                    end: CGPoint(x: 0, y: drawRect.maxY),
                    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                )
                cg.restoreGState()
            }
        }

        wordmarkImageView.image = renderedWordmark
        shadowImageView.image = renderedWordmark.withRenderingMode(.alwaysTemplate)

        let targetHeight = min(configuredMaxHeight, max(44.0, ceil(canvasSize.height) + 4.0))
        updateFittedHeightIfNeeded(targetHeight)
        setNeedsLayout()
    }

    private func updateFittedHeightIfNeeded(_ newHeight: CGFloat) {
        if abs(fittedHeight - newHeight) > 0.5 {
            fittedHeight = newHeight
            invalidateIntrinsicContentSize()
        }
    }
}

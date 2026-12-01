// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Single-Plane Crisp Cinema Title (Official Transparent Clearlogo + Pure White Bold Fallback + Optical Shadow)

import MarcoIOSCore
import UIKit

/// Renders a crisp, single-layer floating cinema title above Hero and Detail artwork:
/// - **Clearlogo**: Validated official transparent PNG clearlogo resolved via `StylizedTitleLogoService.shared`,
///   cross-dissolving smoothly in `0.22s`.
/// - **Fallback**: Crisp single-layer pure white bold display typography (`28–32pt`, scaling smoothly for long titles)
///   with zero duplicated/ghosted midground layers.
/// - **Optical Depth**: Single soft optical drop shadow (`shadowRadius = 12`, `shadowOpacity = 0.52`, `shadowOffset = (0, 4)`)
///   paired with subtle scroll/swipe parallax (poster at `0.86x`, title foreground at `1.0x`).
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

    // MARK: - Single Foreground Plane

    private let foregroundContainer = UIView()
    private let logoImageView = UIImageView()
    private let titleLabel = UILabel()

    // MARK: - State

    public private(set) var currentDisplayTitle: String = ""
    public private(set) var isShowingClearLogo: Bool = false
    public private(set) var currentArchetype: TypographyArchetype = .geometricSciFiAction

    private var configuredMaxWidth: CGFloat = 320
    private var configuredMaxHeight: CGFloat = 78
    private var configuredAlignment: NSTextAlignment = .center
    private var fittedHeight: CGFloat = 46
    private var lastMeasuredWidth: CGFloat = 0

    private var resolveTask: Task<Void, Never>?
    private var activeRequestToken: UInt64 = 0
    private var verticalParallaxOffset: CGFloat = 0
    private var horizontalParallaxOffset: CGFloat = 0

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

        // Single foreground plane with ambient soft optical glow (paired with crisp NSShadow contact on titleLabel)
        foregroundContainer.backgroundColor = .clear
        foregroundContainer.isOpaque = false
        foregroundContainer.clipsToBounds = false
        foregroundContainer.isUserInteractionEnabled = false
        foregroundContainer.layer.shadowColor = UIColor.black.cgColor
        foregroundContainer.layer.shadowRadius = 14
        foregroundContainer.layer.shadowOpacity = 0.58
        foregroundContainer.layer.shadowOffset = CGSize(width: 0, height: 5)
        addSubview(foregroundContainer)

        logoImageView.contentMode = .scaleAspectFit
        logoImageView.clipsToBounds = false
        logoImageView.isHidden = true
        foregroundContainer.addSubview(logoImageView)

        titleLabel.backgroundColor = .clear
        titleLabel.isOpaque = false
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.72
        titleLabel.font = UIFont.systemFont(ofSize: 30, weight: .bold)
        titleLabel.textAlignment = .center
        foregroundContainer.addSubview(titleLabel)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleReduceMotionChanged),
            name: UIAccessibility.reduceMotionStatusDidChangeNotification,
            object: nil
        )
    }

    @objc private func handleReduceMotionChanged() {
        if UIAccessibility.isReduceMotionEnabled {
            verticalParallaxOffset = 0
            horizontalParallaxOffset = 0
            applyParallaxTransform()
        }
    }

    // MARK: - Sizing & Layout

    public override var intrinsicContentSize: CGSize {
        let clampedHeight = min(configuredMaxHeight, max(40.0, fittedHeight))
        return CGSize(width: UIView.noIntrinsicMetric, height: clampedHeight)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()

        let currentBounds = bounds
        guard currentBounds.width > 1, currentBounds.height > 1 else { return }

        let effectiveWidth = min(currentBounds.width, configuredMaxWidth)
        if !isShowingClearLogo,
           !currentDisplayTitle.isEmpty,
           abs(effectiveWidth - lastMeasuredWidth) > 2.0
        {
            updateFallbackTitleLayout(title: currentDisplayTitle, availableWidth: effectiveWidth)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let savedTransform = foregroundContainer.layer.transform
        foregroundContainer.layer.transform = CATransform3DIdentity
        foregroundContainer.frame = currentBounds
        layoutAlignedContentFrame(in: currentBounds)
        foregroundContainer.layer.transform = savedTransform

        CATransaction.commit()
    }

    private func layoutAlignedContentFrame(in containerBounds: CGRect) {
        let maxW = min(containerBounds.width, configuredMaxWidth)
        let maxH = min(containerBounds.height, configuredMaxHeight)

        if isShowingClearLogo, let img = logoImageView.image, img.size.width > 0, img.size.height > 0 {
            let aspect = img.size.width / img.size.height
            var w = min(maxW, maxH * aspect)
            var h = w / max(aspect, 0.01)
            if h > maxH {
                h = maxH
                w = h * aspect
            }
            let fittedSize = CGSize(width: min(w, containerBounds.width), height: min(h, containerBounds.height))
            let originX = alignedOriginX(contentWidth: fittedSize.width, containerWidth: containerBounds.width)
            let originY = floor((containerBounds.height - fittedSize.height) * 0.5)
            logoImageView.frame = CGRect(origin: CGPoint(x: originX, y: originY), size: fittedSize)
            titleLabel.frame = logoImageView.frame
        } else {
            let labelSize = titleLabel.sizeThatFits(CGSize(width: maxW, height: maxH))
            let fittedW = min(maxW, max(ceil(labelSize.width), min(maxW, 40)))
            let fittedH = min(maxH, max(ceil(labelSize.height), 34))
            let originX = alignedOriginX(contentWidth: fittedW, containerWidth: containerBounds.width)
            let originY = floor((containerBounds.height - fittedH) * 0.5)
            let contentFrame = CGRect(x: originX, y: originY, width: fittedW, height: fittedH)
            titleLabel.frame = contentFrame
            logoImageView.frame = contentFrame
        }
    }

    private func alignedOriginX(contentWidth: CGFloat, containerWidth: CGFloat) -> CGFloat {
        switch configuredAlignment {
        case .center:
            return floor((containerWidth - contentWidth) * 0.5)
        case .right:
            return max(0, containerWidth - contentWidth)
        default:
            return 0
        }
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

        // Immediate single-layer pure white bold title fallback (28-32pt)
        isShowingClearLogo = false
        logoImageView.image = nil
        logoImageView.isHidden = true
        titleLabel.isHidden = false
        titleLabel.alpha = 1.0
        updateFallbackTitleLayout(title: displayTitle, availableWidth: renderWidth)

        // Asynchronous clearlogo resolution with strict token & cancellation hygiene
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
            verticalParallaxOffset = 0
            applyParallaxTransform()
            return
        }
        // Subtle foreground parallax complementing poster background moving at 0.86x
        let clamped = min(max(offsetY, -120.0), 220.0)
        verticalParallaxOffset = -clamped * 0.08
        applyParallaxTransform()
    }

    public func applyHorizontalParallax(_ deltaX: CGFloat) {
        if UIAccessibility.isReduceMotionEnabled {
            horizontalParallaxOffset = 0
            applyParallaxTransform()
            return
        }
        horizontalParallaxOffset = min(max(deltaX, -48.0), 48.0)
        applyParallaxTransform()
    }

    private func applyParallaxTransform() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if abs(verticalParallaxOffset) < 0.01 && abs(horizontalParallaxOffset) < 0.01 {
            foregroundContainer.layer.transform = CATransform3DIdentity
        } else {
            foregroundContainer.layer.transform = CATransform3DMakeTranslation(
                horizontalParallaxOffset,
                verticalParallaxOffset,
                0
            )
        }
        CATransaction.commit()
    }

    public func prepareForReuse() {
        resolveTask?.cancel()
        resolveTask = nil
        activeRequestToken &+= 1
        currentDisplayTitle = ""
        isShowingClearLogo = false
        currentArchetype = .geometricSciFiAction
        lastMeasuredWidth = 0
        logoImageView.image = nil
        logoImageView.isHidden = true
        titleLabel.attributedText = nil
        titleLabel.text = nil
        titleLabel.isHidden = false
        titleLabel.alpha = 1.0
        accessibilityLabel = nil
        verticalParallaxOffset = 0
        horizontalParallaxOffset = 0
        applyParallaxTransform()
    }

    // MARK: - Clearlogo Application

    private static func decodeLogoImage(from data: Data) -> UIImage? {
        guard !data.isEmpty else { return nil }
        let scale = UIScreen.main.scale
        return UIImage(data: data, scale: scale)
    }

    private func applyClearLogoImage(_ image: UIImage, animated: Bool) {
        isShowingClearLogo = true

        let aspect = max(image.size.width / max(image.size.height, 1.0), 0.5)
        let targetWidth = min(bounds.width > 40 ? bounds.width : configuredMaxWidth, configuredMaxWidth)
        let naturalHeight = targetWidth / aspect
        let nextHeight = min(configuredMaxHeight, max(44.0, ceil(naturalHeight)))
        updateFittedHeightIfNeeded(nextHeight)

        let commitImages = {
            self.logoImageView.image = image
            self.logoImageView.isHidden = false
            self.logoImageView.alpha = 1.0
            self.titleLabel.isHidden = true
            self.titleLabel.alpha = 0.0
            self.setNeedsLayout()
            self.layoutIfNeeded()
        }

        if animated && !UIAccessibility.isReduceMotionEnabled {
            logoImageView.image = image
            logoImageView.alpha = 0.0
            logoImageView.isHidden = false
            setNeedsLayout()
            layoutIfNeeded()

            UIView.animate(
                withDuration: 0.22,
                delay: 0,
                options: [.curveEaseInOut, .allowUserInteraction],
                animations: {
                    self.logoImageView.alpha = 1.0
                    self.titleLabel.alpha = 0.0
                },
                completion: { finished in
                    guard finished, self.isShowingClearLogo else { return }
                    self.titleLabel.isHidden = true
                }
            )
        } else {
            commitImages()
        }
    }

    // MARK: - Single-Layer Pure White Bold Fallback Title (28–32pt)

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
        return .geometricSciFiAction
    }

    private static func makeFallbackFont(
        pointSize: CGFloat,
        archetype: TypographyArchetype
    ) -> UIFont {
        switch archetype {
        case .serifDrama:
            let base = UIFont.systemFont(ofSize: pointSize, weight: .bold)
            if let serifDescriptor = base.fontDescriptor.withDesign(.serif) {
                return UIFont(descriptor: serifDescriptor, size: pointSize)
            }
            return base
        case .geometricSciFiAction:
            return UIFont.systemFont(ofSize: pointSize, weight: .heavy)
        }
    }

    private func updateFallbackTitleLayout(title: String, availableWidth: CGFloat) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else {
            titleLabel.text = nil
            updateFittedHeightIfNeeded(40.0)
            return
        }

        let maxW = max(140.0, availableWidth)
        let maxH = max(44.0, configuredMaxHeight)
        lastMeasuredWidth = maxW

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = configuredAlignment
        paragraph.lineBreakMode = .byTruncatingTail
        paragraph.lineSpacing = (currentArchetype == .serifDrama) ? 2.5 : 2.0

        // Crisp close-range contact shadow complementing foregroundContainer's broader ambient optical glow.
        let contactShadow = NSShadow()
        contactShadow.shadowColor = UIColor.black.withAlphaComponent(0.72)
        contactShadow.shadowOffset = CGSize(width: 0, height: 1.5)
        contactShadow.shadowBlurRadius = 3.0

        let tracking: CGFloat = (currentArchetype == .serifDrama) ? 0.55 : 0.20

        // Pick archetype-styled display title 32pt -> 28pt (or down to 24pt only if ultra-long title exceeds maxHeight)
        var chosenFont = Self.makeFallbackFont(pointSize: 28, archetype: currentArchetype)
        var chosenMeasured = CGRect(x: 0, y: 0, width: maxW, height: 42)
        var chosenAttr = NSAttributedString(string: cleanTitle)

        let preferredSizes: [CGFloat] = [32, 30, 29, 28, 26, 24]
        for pt in preferredSizes {
            let font = Self.makeFallbackFont(pointSize: pt, archetype: currentArchetype)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: UIColor.white,
                .paragraphStyle: paragraph,
                .kern: tracking,
                .shadow: contactShadow,
            ]
            let attr = NSAttributedString(string: cleanTitle, attributes: attrs)
            let measured = attr.boundingRect(
                with: CGSize(width: maxW, height: CGFloat.greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
            let twoLineCap = font.lineHeight * 2.15 + paragraph.lineSpacing + 2.0
            chosenFont = font
            chosenMeasured = measured
            chosenAttr = attr
            if measured.height <= min(maxH, twoLineCap) {
                break
            }
        }

        titleLabel.font = chosenFont
        titleLabel.textAlignment = configuredAlignment
        titleLabel.attributedText = chosenAttr

        let targetHeight = min(maxH, max(40.0, ceil(chosenMeasured.height) + 4.0))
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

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
    private var lastHorizontalRelativeOffset: CGFloat = 0
    private var lastContainerWidth: CGFloat = 0
    private var lastVerticalScrollOffset: CGFloat = 0
    private var lastTiltOffset: CGPoint = .zero
    private var lastTiltShadowOffset: CGPoint = .zero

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
        foregroundContainer.layer.shadowRadius = 12.0
        foregroundContainer.layer.shadowOpacity = 0.54
        foregroundContainer.layer.shadowOffset = CGSize(width: 0, height: 4.0)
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
            resetPlane2MotionStateAndLayer()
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

    // MARK: - Plane 2 Pure-GPU Motion (Horizontal Lead-Glide, Vertical Detach-Float & Gyroscope Micro-Parallax)

    public var currentPlane2TransformForTesting: CATransform3D {
        foregroundContainer.layer.transform
    }

    public var currentShadowRadiusForTesting: CGFloat {
        foregroundContainer.layer.shadowRadius
    }

    public func applyPlane2Motion(
        horizontalRelativeOffset clampedRel: CGFloat,
        containerWidth: CGFloat,
        verticalScrollOffset offsetY: CGFloat,
        tiltOffset: CGPoint = .zero,
        tiltShadowOffset: CGPoint = .zero
    ) {
        lastHorizontalRelativeOffset = clampedRel
        lastContainerWidth = containerWidth
        lastVerticalScrollOffset = offsetY
        lastTiltOffset = tiltOffset
        lastTiltShadowOffset = tiltShadowOffset

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        if UIAccessibility.isReduceMotionEnabled {
            foregroundContainer.layer.transform = CATransform3DIdentity
            foregroundContainer.alpha = 1.0
            foregroundContainer.layer.shadowRadius = 12.0
            foregroundContainer.layer.shadowOffset = CGSize(width: 0, height: 4.0)
            foregroundContainer.layer.shadowOpacity = 0.54
            return
        }

        // 1. Horizontal lead-glide + center bloom
        let progress: CGFloat = containerWidth > 1.0
            ? min(abs(clampedRel) / containerWidth, 1.0)
            : 0.0
        let horizTx: CGFloat = -clampedRel * 0.42
        let horizTy: CGFloat = 12.0 * progress
        let horizScale: CGFloat = 1.0 - 0.10 * progress
        let targetAlpha: CGFloat = max(0.0, min(1.0, 1.0 - 0.28 * progress))

        // 2. Vertical detach-float lift + optical shadow breathing
        let vertScale: CGFloat
        let vertTy: CGFloat
        let shadowRadius: CGFloat
        let shadowOffsetY: CGFloat
        let shadowOpacity: Float
        if offsetY < 0 {
            let pull: CGFloat = min(abs(offsetY) / 160.0, 1.0)
            vertScale = 1.0 + pull * 0.09
            vertTy = abs(offsetY) * 0.18
            shadowRadius = 12.0 + (26.0 - 12.0) * pull
            shadowOffsetY = 4.0 + (16.0 - 4.0) * pull
            shadowOpacity = Float(0.54 + (0.76 - 0.54) * pull)
        } else {
            vertScale = 1.0
            vertTy = -offsetY * 0.28
            shadowRadius = 12.0
            shadowOffsetY = 4.0
            shadowOpacity = 0.54
        }

        // 3. Gyroscope micro-parallax composition on single GPU CATransform3D
        let totalTx: CGFloat = horizTx + tiltOffset.x
        let totalTy: CGFloat = horizTy + vertTy + tiltOffset.y
        let totalScale: CGFloat = horizScale * vertScale

        var transform = CATransform3DIdentity
        transform.m34 = -1.0 / 1200.0
        transform = CATransform3DTranslate(transform, totalTx, totalTy, 0)
        transform = CATransform3DScale(transform, totalScale, totalScale, 1.0)
        foregroundContainer.layer.transform = transform
        foregroundContainer.alpha = targetAlpha
        foregroundContainer.layer.shadowRadius = shadowRadius
        foregroundContainer.layer.shadowOffset = CGSize(
            width: tiltShadowOffset.x,
            height: shadowOffsetY + tiltShadowOffset.y
        )
        foregroundContainer.layer.shadowOpacity = shadowOpacity
    }

    public func applyParallaxOffset(
        horizontalRelativeOffset clampedRel: CGFloat = 0,
        containerWidth: CGFloat = 0,
        verticalScrollOffset offsetY: CGFloat = 0
    ) {
        applyPlane2Motion(
            horizontalRelativeOffset: clampedRel,
            containerWidth: containerWidth,
            verticalScrollOffset: offsetY,
            tiltOffset: lastTiltOffset,
            tiltShadowOffset: lastTiltShadowOffset
        )
    }

    public func applyVerticalParallax(_ offsetY: CGFloat) {
        applyPlane2Motion(
            horizontalRelativeOffset: lastHorizontalRelativeOffset,
            containerWidth: lastContainerWidth,
            verticalScrollOffset: offsetY,
            tiltOffset: lastTiltOffset,
            tiltShadowOffset: lastTiltShadowOffset
        )
    }

    public func applyHorizontalParallax(_ deltaX: CGFloat) {
        let clampedDelta = min(max(deltaX, -48.0), 48.0)
        let equivalentRel: CGFloat = abs(clampedDelta) < 0.01 ? 0.0 : (-clampedDelta / 0.42)
        applyPlane2Motion(
            horizontalRelativeOffset: equivalentRel,
            containerWidth: 0.0,
            verticalScrollOffset: lastVerticalScrollOffset,
            tiltOffset: lastTiltOffset,
            tiltShadowOffset: lastTiltShadowOffset
        )
    }

    private func resetPlane2MotionStateAndLayer() {
        lastHorizontalRelativeOffset = 0
        lastContainerWidth = 0
        lastVerticalScrollOffset = 0
        lastTiltOffset = .zero
        lastTiltShadowOffset = .zero

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        foregroundContainer.layer.transform = CATransform3DIdentity
        foregroundContainer.alpha = 1.0
        foregroundContainer.layer.shadowRadius = 12.0
        foregroundContainer.layer.shadowOffset = CGSize(width: 0, height: 4.0)
        foregroundContainer.layer.shadowOpacity = 0.54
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
        resetPlane2MotionStateAndLayer()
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

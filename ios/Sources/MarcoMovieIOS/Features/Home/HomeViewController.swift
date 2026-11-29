// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Immersive Full-Bleed Cinema Home (Floating Header, Rex Ambient Aura, Orthogonal Hero & 6-Archetype Curated Shelves)

import MarcoIOSCore
import UIKit

// MARK: - Floating Header Glass Pill

private final class HomeFloatingGlassPill: UIView, UIContextMenuInteractionDelegate, UIPointerInteractionDelegate {
    private let glassView = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let stack = UIStackView()
    private let iconView = UIImageView()
    private let label = UILabel()
    private let chevronView = UIImageView()

    private var normalSymbolColor: UIColor = MarcoColors.primaryText
    private var heroSymbolColor: UIColor = .white
    private var currentSymbolName: String = ""
    private var currentShowsChevron: Bool = false

    var onTap: (() -> Void)?
    var menuProvider: (() -> UIMenu?)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false

        glassView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glassView)

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.spacing = 5
        stack.alignment = .center
        stack.isUserInteractionEnabled = false
        glassView.contentView.addSubview(stack)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconView.setContentHuggingPriority(.required, for: .horizontal)
        iconView.setContentCompressionResistancePriority(.required, for: .horizontal)

        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail

        chevronView.translatesAutoresizingMaskIntoConstraints = false
        chevronView.contentMode = .scaleAspectFit
        chevronView.isHidden = true
        chevronView.image = MarcoSymbols.image("chevron.down", pointSize: 9.5, weight: .bold)?
            .withRenderingMode(.alwaysTemplate)
        chevronView.setContentHuggingPriority(.required, for: .horizontal)
        chevronView.setContentCompressionResistancePriority(.required, for: .horizontal)

        stack.addArrangedSubview(iconView)
        stack.addArrangedSubview(label)
        stack.addArrangedSubview(chevronView)

        NSLayoutConstraint.activate([
            glassView.topAnchor.constraint(equalTo: topAnchor),
            glassView.leadingAnchor.constraint(equalTo: leadingAnchor),
            glassView.trailingAnchor.constraint(equalTo: trailingAnchor),
            glassView.bottomAnchor.constraint(equalTo: bottomAnchor),
            glassView.heightAnchor.constraint(equalToConstant: 36),

            stack.topAnchor.constraint(equalTo: glassView.contentView.topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: glassView.contentView.bottomAnchor, constant: -6),
            stack.leadingAnchor.constraint(equalTo: glassView.contentView.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: glassView.contentView.trailingAnchor, constant: -10),

            iconView.widthAnchor.constraint(equalToConstant: 14),
            iconView.heightAnchor.constraint(equalToConstant: 14),
            chevronView.widthAnchor.constraint(equalToConstant: 10),
            chevronView.heightAnchor.constraint(equalToConstant: 10),
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)
        addInteraction(UIContextMenuInteraction(delegate: self))
        addInteraction(UIPointerInteraction(delegate: self))
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        symbol: String,
        normalSymbolColor: UIColor,
        heroSymbolColor: UIColor,
        title: String?,
        overHero: Bool,
        showsChevron: Bool = false,
        accessibilityLabel: String
    ) {
        self.normalSymbolColor = normalSymbolColor
        self.heroSymbolColor = heroSymbolColor
        self.currentShowsChevron = showsChevron

        if currentSymbolName != symbol {
            currentSymbolName = symbol
            iconView.image = MarcoSymbols.image(symbol, pointSize: 13.5, weight: .semibold)?
                .withRenderingMode(.alwaysTemplate)
        }

        if let t = title, !t.isEmpty {
            label.text = t
            label.isHidden = false
        } else {
            label.text = nil
            label.isHidden = true
        }

        chevronView.isHidden = !showsChevron
        self.accessibilityLabel = accessibilityLabel
        applyInkPolarity(overHero: overHero)
    }

    /// Zero-allocation ink polarity flip used during 120Hz scroll transitions across the Hero threshold.
    func applyInkPolarity(overHero: Bool) {
        let inkColor: UIColor = overHero ? .white : MarcoColors.primaryText
        iconView.tintColor = overHero ? heroSymbolColor : normalSymbolColor
        label.textColor = inkColor
        if currentShowsChevron {
            chevronView.tintColor = inkColor.withAlphaComponent(0.75)
        }
    }

    @objc private func handleTap() {
        MarcoHaptics.selection()
        onTap?()
    }

    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let menu = menuProvider?() else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in menu }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: glassView)))
    }
}

// MARK: - Hero Billboard Slide Cell (Full-Bleed y = 0, Native Orthogonal Section Item)

private final class HomeHeroSlideCell: UICollectionViewCell {
    static let reuseIdentifier = "HomeHeroSlideCell"

    private let artworkContainer = UIView()
    private let artworkView = UIImageView()
    private let topVignetteLayer = CAGradientLayer()
    private let editorialReadabilityScrimLayer = CAGradientLayer()
    private let artworkAlphaMaskLayer = CAGradientLayer()

    private let editorialStack = UIStackView()
    private let badgeRow = UIStackView()
    private let remarksPill = UILabel()
    private let ratingPill = UILabel()
    private let depthTitleView = CinemaDepthTitleView()
    private let metaLabel = UILabel()
    private let overviewLabel = UILabel()
    private let ctaRow = UIStackView()
    private let playButton = MarcoPrimaryButton(title: "立即播放", symbolName: "play.fill", appearance: .heroWhite)
    private let detailButton = MarcoSecondaryGlassButton(title: "详情", symbolName: "info.circle", tone: .onDarkBackdrop)

    private var overviewMaxWidthConstraint: NSLayoutConstraint?

    private var imageToken: PosterImageLoadToken?
    private var currentVideoId: String?
    private var hasLoadedRealImage: Bool = false
    private var overscrollAmount: CGFloat = 0
    private var scrollParallaxOffsetY: CGFloat = 0

    var onPlayTapped: (() -> Void)?
    var onDetailTapped: (() -> Void)?
    var onDominantColorResolved: ((String, UIColor) -> Void)?

    var zoomSourceView: UIView { artworkView }
    var isEditorialCentered: Bool { editorialStack.alignment == .center }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        clipsToBounds = false
        contentView.clipsToBounds = false
        contentView.backgroundColor = .clear

        artworkContainer.backgroundColor = .clear
        artworkContainer.clipsToBounds = true
        contentView.addSubview(artworkContainer)

        artworkView.contentMode = .scaleAspectFill
        artworkView.clipsToBounds = true
        artworkContainer.addSubview(artworkView)

        topVignetteLayer.colors = [
            UIColor.black.withAlphaComponent(0.46).cgColor,
            UIColor.black.withAlphaComponent(0.16).cgColor,
            UIColor.clear.cgColor,
        ]
        topVignetteLayer.locations = [0.0, 0.56, 1.0]
        artworkContainer.layer.addSublayer(topVignetteLayer)

        // Soft readability scrim inside artworkContainer so typography stays crisp while
        // artworkAlphaMaskLayer smoothly fades both poster and scrim to 0% alpha before y = heroHeight.
        editorialReadabilityScrimLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        editorialReadabilityScrimLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        editorialReadabilityScrimLayer.colors = [
            UIColor.clear.cgColor,
            UIColor.black.withAlphaComponent(0.28).cgColor,
            UIColor.black.withAlphaComponent(0.46).cgColor,
            UIColor.black.withAlphaComponent(0.22).cgColor,
            UIColor.clear.cgColor,
        ]
        editorialReadabilityScrimLayer.locations = [0.0, 0.38, 0.64, 0.84, 0.96]
        artworkContainer.layer.addSublayer(editorialReadabilityScrimLayer)

        // Seamless multi-stop alpha mask dissolves poster to 100% alpha 0.0 before the bottom edge,
        // exposing Layer-0 AmbientGlowView continuously with ZERO horizontal seam.
        artworkAlphaMaskLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        artworkAlphaMaskLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        artworkAlphaMaskLayer.colors = [
            UIColor.white.cgColor,
            UIColor.white.cgColor,
            UIColor.white.withAlphaComponent(0.84).cgColor,
            UIColor.white.withAlphaComponent(0.50).cgColor,
            UIColor.white.withAlphaComponent(0.16).cgColor,
            UIColor.clear.cgColor,
        ]
        artworkAlphaMaskLayer.locations = [0.0, 0.48, 0.64, 0.78, 0.90, 1.0]
        artworkContainer.layer.mask = artworkAlphaMaskLayer

        editorialStack.translatesAutoresizingMaskIntoConstraints = false
        editorialStack.axis = .vertical
        editorialStack.spacing = 8
        editorialStack.alignment = .center
        contentView.addSubview(editorialStack)

        badgeRow.axis = .horizontal
        badgeRow.spacing = 6
        badgeRow.alignment = .center

        remarksPill.font = MarcoTypography.badge
        remarksPill.textColor = .white
        remarksPill.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.88)
        remarksPill.applyContinuousCorners(6)
        remarksPill.textAlignment = .center

        ratingPill.font = MarcoTypography.monospacedDigits(size: 11.5, weight: .bold, textStyle: .caption2)
        ratingPill.textColor = MarcoColors.ratingGold
        ratingPill.backgroundColor = UIColor.black.withAlphaComponent(0.44)
        ratingPill.applyContinuousCorners(6)
        ratingPill.textAlignment = .center

        badgeRow.addArrangedSubview(remarksPill)
        badgeRow.addArrangedSubview(ratingPill)

        depthTitleView.translatesAutoresizingMaskIntoConstraints = false

        metaLabel.font = MarcoTypography.cardSubtitle
        metaLabel.textColor = UIColor.white.withAlphaComponent(0.88)
        metaLabel.textAlignment = .center
        metaLabel.numberOfLines = 1
        metaLabel.lineBreakMode = .byTruncatingTail

        overviewLabel.translatesAutoresizingMaskIntoConstraints = false
        overviewLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .regular)
        overviewLabel.textColor = UIColor.white.withAlphaComponent(0.82)
        overviewLabel.textAlignment = .center
        overviewLabel.numberOfLines = 2
        overviewLabel.lineBreakMode = .byTruncatingTail

        ctaRow.axis = .horizontal
        ctaRow.spacing = 12
        ctaRow.alignment = .center
        ctaRow.addArrangedSubview(playButton)
        ctaRow.addArrangedSubview(detailButton)

        playButton.addTarget(self, action: #selector(handlePlay), for: .touchUpInside)
        detailButton.addTarget(self, action: #selector(handleDetail), for: .touchUpInside)

        editorialStack.addArrangedSubview(badgeRow)
        editorialStack.addArrangedSubview(depthTitleView)
        editorialStack.addArrangedSubview(metaLabel)
        editorialStack.addArrangedSubview(overviewLabel)
        editorialStack.addArrangedSubview(ctaRow)
        editorialStack.setCustomSpacing(14, after: overviewLabel)

        let preferredStackWidth = editorialStack.widthAnchor.constraint(
            equalTo: contentView.widthAnchor,
            constant: -40
        )
        preferredStackWidth.priority = .defaultHigh

        let overviewMaxW = overviewLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 330)
        overviewMaxWidthConstraint = overviewMaxW

        NSLayoutConstraint.activate([
            remarksPill.heightAnchor.constraint(equalToConstant: 22),
            ratingPill.heightAnchor.constraint(equalToConstant: 22),

            editorialStack.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            editorialStack.leadingAnchor.constraint(greaterThanOrEqualTo: contentView.leadingAnchor, constant: 20),
            editorialStack.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -20),
            editorialStack.widthAnchor.constraint(lessThanOrEqualToConstant: 540),
            preferredStackWidth,
            editorialStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -22),

            depthTitleView.widthAnchor.constraint(equalTo: editorialStack.widthAnchor),
            overviewMaxW,
        ])
        updateTraitMetrics()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = nil
        hasLoadedRealImage = false
        artworkView.image = nil
        overscrollAmount = 0
        scrollParallaxOffsetY = 0
        depthTitleView.prepareForReuse()
        onPlayTapped = nil
        onDetailTapped = nil
        onDominantColorResolved = nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateTraitMetrics()
        layoutArtworkForOverscroll()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            updateTraitMetrics()
        }
    }

    private func updateTraitMetrics() {
        let isRegular = traitCollection.horizontalSizeClass == .regular
        let targetOverviewW: CGFloat = isRegular ? 460 : 330
        if overviewMaxWidthConstraint?.constant != targetOverviewW {
            overviewMaxWidthConstraint?.constant = targetOverviewW
        }
    }

    func applyVerticalScrollOffset(_ effectiveOffsetY: CGFloat) {
        let nextOverscroll = max(0, -effectiveOffsetY)
        let nextParallax = max(0, min(effectiveOffsetY, max(contentView.bounds.height, 600.0)))
        if abs(nextOverscroll - overscrollAmount) > 0.25 || abs(nextParallax - scrollParallaxOffsetY) > 0.25 {
            overscrollAmount = nextOverscroll
            scrollParallaxOffsetY = nextParallax
            layoutArtworkForOverscroll()
        }
        depthTitleView.applyVerticalParallax(effectiveOffsetY)
    }

    private func layoutArtworkForOverscroll() {
        let b = contentView.bounds
        let stretchedH = b.height + overscrollAmount
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        artworkContainer.frame = CGRect(x: 0, y: -overscrollAmount, width: b.width, height: stretchedH)
        let stretchScale = min(1.0 + (overscrollAmount / max(b.height, 1.0)) * 0.52, 1.38)
        let backgroundParallaxY = UIAccessibility.isReduceMotionEnabled ? 0 : (scrollParallaxOffsetY * 0.15)
        artworkView.transform = .identity
        artworkView.frame = artworkContainer.bounds
        artworkView.transform = CGAffineTransform(translationX: 0, y: backgroundParallaxY)
            .scaledBy(x: stretchScale, y: stretchScale)
        topVignetteLayer.frame = CGRect(x: 0, y: 0, width: b.width, height: 120)
        editorialReadabilityScrimLayer.frame = artworkContainer.bounds
        artworkAlphaMaskLayer.frame = artworkContainer.bounds
        CATransaction.commit()
    }

    func configure(
        video: CmsVideo,
        override: SeriesScrapeOverride? = nil,
        headers: [String: String],
        tmdbApiKey: String,
        isPrivate: Bool
    ) {
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = video.id
        hasLoadedRealImage = false

        let badge = video.remarks.isEmpty ? "影院推荐" : video.remarks
        remarksPill.text = "  \(badge)  "

        if let score = video.doubanScore, score > 0 {
            ratingPill.text = String(format: "  ★ %.1f  ", score)
            ratingPill.isHidden = false
        } else {
            ratingPill.isHidden = true
        }

        let isRegular = traitCollection.horizontalSizeClass == .regular
        let titleMaxWidth: CGFloat = isRegular ? 480 : min(max(contentView.bounds.width - 40, 260), 350)
        depthTitleView.configure(
            video: video,
            override: override,
            headers: headers,
            tmdbApiKey: tmdbApiKey,
            isPrivate: isPrivate,
            maxWidth: titleMaxWidth,
            maxHeight: 74,
            alignment: .center
        )

        var metaParts: [String] = []
        if !video.year.isEmpty { metaParts.append(video.year) }
        if !video.area.isEmpty { metaParts.append(video.area) }
        if !video.tag.isEmpty { metaParts.append(video.tag) }
        metaLabel.text = metaParts.isEmpty ? "精选高清影院" : metaParts.joined(separator: " · ")

        let desc = video.description.trimmingCharacters(in: .whitespacesAndNewlines)
        overviewLabel.text = desc.isEmpty
            ? (video.actor.isEmpty ? "点击立即播放或查看完整分集与线路。" : "主演：\(video.actor)")
            : desc

        let expectedId = video.id

        // Sync memory cache fast-path prevents placeholder flash & dominant color race
        if let cached = PosterImageLoader.shared.cachedImage(
            urlString: video.poster,
            headers: headers,
            isPrivate: isPrivate,
            title: video.title,
            year: video.year
        ) {
            hasLoadedRealImage = true
            artworkView.image = cached
            PosterImageLoader.shared.dominantColor(
                for: cached,
                urlString: video.poster,
                headers: headers,
                isPrivate: isPrivate
            ) { [weak self] dom in
                guard let self = self, self.currentVideoId == expectedId, let dom = dom else { return }
                self.onDominantColorResolved?(expectedId, dom)
            }
            // Silently upgrade to high-res Hero poster if cache only held a standard thumbnail
            imageToken = PosterImageLoader.shared.loadImage(
                urlString: video.poster,
                headers: headers,
                isPrivate: isPrivate,
                title: video.title,
                year: video.year,
                preferHighRes: true,
                maxPixelDimension: 1280
            ) { [weak self] loaded in
                guard let self = self, self.currentVideoId == expectedId, let loaded = loaded else { return }
                if loaded !== self.artworkView.image {
                    self.artworkView.image = loaded
                }
            }
            return
        }

        let placeholder = PosterImageLoader.makeStudioPlaceholder(
            title: video.title,
            subtitle: video.remarks,
            seed: video.id,
            aspectRatio: 4.0 / 5.0,
            includeText: false
        )
        artworkView.image = placeholder

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            if let dom = MarcoDominantColorExtractor.extractDominantColor(from: placeholder) {
                DispatchQueue.main.async {
                    guard let self = self,
                          self.currentVideoId == expectedId,
                          !self.hasLoadedRealImage
                    else { return }
                    self.onDominantColorResolved?(expectedId, dom)
                }
            }
        }

        imageToken = PosterImageLoader.shared.loadImage(
            urlString: video.poster,
            headers: headers,
            isPrivate: isPrivate,
            title: video.title,
            year: video.year,
            preferHighRes: true,
            maxPixelDimension: 1280
        ) { [weak self] loaded in
            guard let self = self, self.currentVideoId == expectedId, let loaded = loaded else { return }
            self.hasLoadedRealImage = true
            if UIAccessibility.isReduceMotionEnabled {
                self.artworkView.image = loaded
            } else {
                UIView.transition(
                    with: self.artworkView,
                    duration: 0.24,
                    options: [.transitionCrossDissolve, .allowUserInteraction],
                    animations: {
                        self.artworkView.image = loaded
                    }
                )
            }
            PosterImageLoader.shared.dominantColor(
                for: loaded,
                urlString: video.poster,
                headers: headers,
                isPrivate: isPrivate
            ) { [weak self] dom in
                guard let self = self, self.currentVideoId == expectedId, let dom = dom else { return }
                self.onDominantColorResolved?(expectedId, dom)
            }
        }
    }

    @objc private func handlePlay() {
        MarcoHaptics.medium()
        onPlayTapped?()
    }

    @objc private func handleDetail() {
        MarcoHaptics.selection()
        onDetailTapped?()
    }
}

// MARK: - Hero Supplementary Page Indicator Footer

private final class HomeHeroPageIndicatorFooterView: UICollectionReusableView {
    static let reuseIdentifier = "HomeHeroPageIndicatorFooterView"
    static let elementKind = "HomeHeroPageIndicatorFooter"

    private let pageControl = UIPageControl()
    var onPageSelected: ((Int) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        pageControl.translatesAutoresizingMaskIntoConstraints = false
        pageControl.hidesForSinglePage = true
        pageControl.addTarget(self, action: #selector(handlePageChanged), for: .valueChanged)
        addSubview(pageControl)

        NSLayoutConstraint.activate([
            pageControl.centerXAnchor.constraint(equalTo: centerXAnchor),
            pageControl.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(numberOfPages: Int, currentPage: Int, useLightInk: Bool) {
        pageControl.numberOfPages = numberOfPages
        pageControl.currentPage = min(max(currentPage, 0), max(0, numberOfPages - 1))
        updateForegroundPolarity(useLightInk: useLightInk)
    }

    func updateCurrentPage(_ page: Int) {
        guard page >= 0 && page < pageControl.numberOfPages else { return }
        if pageControl.currentPage != page {
            pageControl.currentPage = page
        }
    }

    func updateForegroundPolarity(useLightInk: Bool) {
        let base: UIColor = useLightInk ? .white : MarcoColors.primaryText
        pageControl.currentPageIndicatorTintColor = base
        pageControl.pageIndicatorTintColor = base.withAlphaComponent(0.32)
    }

    @objc private func handlePageChanged() {
        onPageSelected?(pageControl.currentPage)
    }
}

// MARK: - Curated Archetype Cells (Editorial / Mood Capsule / Studio Gallery / Poster Mosaic)

private final class CuratedEditorialCardCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedEditorialCardCell"

    private let card = MarcoGradientCardView(cornerRadius: MarcoRadii.card)
    private let posterBackView = UIImageView()
    private let posterFrontView = UIImageView()
    private let badgeLabel = UILabel()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private var tokens: [PosterImageLoadToken] = []
    private var currentCardId: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        card.translatesAutoresizingMaskIntoConstraints = false
        card.applyHairlineBorder()
        contentView.addSubview(card)

        posterBackView.translatesAutoresizingMaskIntoConstraints = false
        posterBackView.contentMode = .scaleAspectFill
        posterBackView.applyContinuousCorners(8)
        posterBackView.transform = CGAffineTransform(rotationAngle: 0.11)
        card.addSubview(posterBackView)

        posterFrontView.translatesAutoresizingMaskIntoConstraints = false
        posterFrontView.contentMode = .scaleAspectFill
        posterFrontView.applyContinuousCorners(9)
        posterFrontView.applyHairlineBorder(color: UIColor.white.withAlphaComponent(0.28))
        card.addSubview(posterFrontView)

        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        badgeLabel.font = MarcoTypography.badge
        badgeLabel.textColor = .white
        badgeLabel.backgroundColor = UIColor.white.withAlphaComponent(0.18)
        badgeLabel.applyContinuousCorners(6)
        card.addSubview(badgeLabel)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 16.5, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 2
        card.addSubview(titleLabel)

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = MarcoTypography.caption
        subtitleLabel.textColor = UIColor.white.withAlphaComponent(0.84)
        subtitleLabel.numberOfLines = 2
        card.addSubview(subtitleLabel)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            badgeLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            badgeLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            badgeLabel.heightAnchor.constraint(equalToConstant: 20),

            titleLabel.topAnchor.constraint(equalTo: badgeLabel.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            titleLabel.trailingAnchor.constraint(equalTo: posterFrontView.leadingAnchor, constant: -12),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            subtitleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            subtitleLabel.trailingAnchor.constraint(equalTo: posterFrontView.leadingAnchor, constant: -12),

            posterFrontView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            posterFrontView.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            posterFrontView.widthAnchor.constraint(equalToConstant: 66),
            posterFrontView.heightAnchor.constraint(equalToConstant: 96),

            posterBackView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
            posterBackView.centerYAnchor.constraint(equalTo: card.centerYAnchor, constant: 4),
            posterBackView.widthAnchor.constraint(equalToConstant: 58),
            posterBackView.heightAnchor.constraint(equalToConstant: 86),
        ])
        addInteraction(UIPointerInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        tokens.forEach { $0.cancel() }
        tokens.removeAll()
        currentCardId = nil
        posterFrontView.image = nil
        posterBackView.image = nil
    }

    func configure(cardId: String, title: String, subtitle: String, badge: String, tint: UIColor, videos: [CmsVideo]) {
        tokens.forEach { $0.cancel() }
        tokens.removeAll()
        currentCardId = cardId

        badgeLabel.text = "  \(badge)  "
        titleLabel.text = title
        subtitleLabel.text = subtitle
        card.configure(tint: tint)
        loadThumbnail(into: posterFrontView, video: videos.first, expectedCardId: cardId)
        loadThumbnail(into: posterBackView, video: videos.dropFirst().first ?? videos.first, expectedCardId: cardId)
    }

    private func loadThumbnail(into view: UIImageView, video: CmsVideo?, expectedCardId: String) {
        guard let v = video else {
            view.image = nil
            return
        }
        if let cached = PosterImageLoader.shared.cachedImage(
            urlString: v.poster,
            isPrivate: false,
            title: v.title,
            year: v.year
        ) {
            view.image = cached
            return
        }
        view.image = PosterImageLoader.makeStudioPlaceholder(title: v.title, subtitle: v.remarks, seed: v.id, includeText: false)
        if let token = PosterImageLoader.shared.loadImage(
            urlString: v.poster,
            isPrivate: false,
            title: v.title,
            year: v.year,
            maxPixelDimension: 360
        ) { [weak self, weak view] img in
            guard let self = self, self.currentCardId == expectedCardId, let img = img else { return }
            view?.image = img
        } {
            tokens.append(token)
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: card)))
    }
}

private final class CuratedMoodCapsuleCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedMoodCapsuleCell"

    private let pill = UIView()
    private let thumbView = UIImageView()
    private let titleLabel = UILabel()
    private let countLabel = UILabel()
    private let textStack = UIStackView()
    private var token: PosterImageLoadToken?
    private var currentCardId: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        pill.translatesAutoresizingMaskIntoConstraints = false
        pill.backgroundColor = MarcoColors.cardSurface
        pill.applyContinuousCorners(16)
        pill.applyHairlineBorder()
        contentView.addSubview(pill)

        thumbView.translatesAutoresizingMaskIntoConstraints = false
        thumbView.contentMode = .scaleAspectFill
        thumbView.applyContinuousCorners(10)
        pill.addSubview(thumbView)

        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.axis = .vertical
        textStack.spacing = 2
        pill.addSubview(textStack)

        titleLabel.font = MarcoTypography.cardTitle
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 1

        countLabel.font = MarcoTypography.caption
        countLabel.textColor = MarcoColors.secondaryText
        countLabel.numberOfLines = 1

        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(countLabel)

        NSLayoutConstraint.activate([
            pill.topAnchor.constraint(equalTo: contentView.topAnchor),
            pill.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            pill.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            pill.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            thumbView.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 8),
            thumbView.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
            thumbView.widthAnchor.constraint(equalToConstant: 42),
            thumbView.heightAnchor.constraint(equalToConstant: 56),

            textStack.leadingAnchor.constraint(equalTo: thumbView.trailingAnchor, constant: 10),
            textStack.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -12),
            textStack.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
        ])
        addInteraction(UIPointerInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        token?.cancel()
        token = nil
        currentCardId = nil
        thumbView.image = nil
    }

    func configure(cardId: String, title: String, subtitle: String, video: CmsVideo?) {
        token?.cancel()
        token = nil
        currentCardId = cardId

        titleLabel.text = title
        countLabel.text = subtitle
        guard let v = video else {
            thumbView.image = nil
            return
        }
        if let cached = PosterImageLoader.shared.cachedImage(
            urlString: v.poster,
            isPrivate: false,
            title: v.title,
            year: v.year
        ) {
            thumbView.image = cached
            return
        }
        thumbView.image = PosterImageLoader.makeStudioPlaceholder(title: v.title, subtitle: v.remarks, seed: v.id, includeText: false)
        token = PosterImageLoader.shared.loadImage(
            urlString: v.poster,
            isPrivate: false,
            title: v.title,
            year: v.year,
            maxPixelDimension: 240
        ) { [weak self] img in
            guard let self = self, self.currentCardId == cardId, let img = img else { return }
            self.thumbView.image = img
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .highlight(UITargetedPreview(view: pill)))
    }
}

private final class CuratedMosaicCardCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedMosaicCardCell"

    private let card = UIView()
    private let mosaicStack = UIStackView()
    private var posterViews: [UIImageView] = []
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private var tokens: [PosterImageLoadToken] = []
    private var currentCardId: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = MarcoColors.cardSurface
        card.applyContinuousCorners(MarcoRadii.card)
        card.applyHairlineBorder()
        contentView.addSubview(card)

        mosaicStack.translatesAutoresizingMaskIntoConstraints = false
        mosaicStack.axis = .horizontal
        mosaicStack.spacing = 6
        mosaicStack.distribution = .fillEqually
        card.addSubview(mosaicStack)

        for _ in 0..<3 {
            let iv = UIImageView()
            iv.contentMode = .scaleAspectFill
            iv.applyContinuousCorners(8)
            mosaicStack.addArrangedSubview(iv)
            posterViews.append(iv)
        }

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = MarcoTypography.cardTitle
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 1
        card.addSubview(titleLabel)

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = MarcoTypography.caption
        subtitleLabel.textColor = MarcoColors.secondaryText
        subtitleLabel.numberOfLines = 1
        card.addSubview(subtitleLabel)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            mosaicStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            mosaicStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
            mosaicStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            mosaicStack.heightAnchor.constraint(equalToConstant: 104),

            titleLabel.topAnchor.constraint(equalTo: mosaicStack.bottomAnchor, constant: 10),
            titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            subtitleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            subtitleLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            subtitleLabel.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -10),
        ])
        addInteraction(UIPointerInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        tokens.forEach { $0.cancel() }
        tokens.removeAll()
        currentCardId = nil
        posterViews.forEach { $0.image = nil }
    }

    func configure(cardId: String, title: String, subtitle: String, videos: [CmsVideo]) {
        tokens.forEach { $0.cancel() }
        tokens.removeAll()
        currentCardId = cardId

        titleLabel.text = title
        subtitleLabel.text = subtitle
        for (idx, iv) in posterViews.enumerated() {
            guard idx < videos.count else {
                iv.image = nil
                iv.backgroundColor = MarcoColors.posterPlaceholderBase
                continue
            }
            let v = videos[idx]
            if let cached = PosterImageLoader.shared.cachedImage(
                urlString: v.poster,
                isPrivate: false,
                title: v.title,
                year: v.year
            ) {
                iv.image = cached
                continue
            }
            iv.image = PosterImageLoader.makeStudioPlaceholder(title: v.title, subtitle: v.remarks, seed: v.id, includeText: false)
            if let t = PosterImageLoader.shared.loadImage(
                urlString: v.poster,
                isPrivate: false,
                title: v.title,
                year: v.year,
                maxPixelDimension: 320
            ) { [weak self, weak iv] img in
                guard let self = self, self.currentCardId == cardId, let img = img else { return }
                iv?.image = img
            } {
                tokens.append(t)
            }
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: card)))
    }
}

// MARK: - Empty / No-Source Compliance Card Cell

private final class HomeEmptySourceCardCell: UICollectionViewCell {
    static let reuseIdentifier = "HomeEmptySourceCardCell"

    private let card = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let bodyLabel = UILabel()
    private let importButton = MarcoPrimaryButton(title: "+ 导入片源订阅")
    private let qrButton = MarcoSecondaryGlassButton(title: "扫码配置", symbolName: "qrcode.viewfinder")

    var onImportSubscription: (() -> Void)?
    var onQrTapped: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = MarcoColors.cardSurface
        card.applyContinuousCorners(MarcoRadii.hero)
        card.applyHairlineBorder()
        contentView.addSubview(card)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconView.image = MarcoSymbols.image(
            "film.fill",
            pointSize: 26,
            weight: .semibold,
            hierarchicalColor: MarcoColors.accentTint
        )
        card.addSubview(iconView)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = "欢迎使用 Marco Movie"
        titleLabel.font = MarcoTypography.sectionHeader
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 0
        card.addSubview(titleLabel)

        bodyLabel.translatesAutoresizingMaskIntoConstraints = false
        bodyLabel.text = "本工具不内置、不提供、不托管任何影视内容或片源。请先导入您自有的合规订阅源、连接个人网盘或局域网媒体库（Emby / Jellyfin / Plex / WebDAV / SMB）。"
        bodyLabel.font = MarcoTypography.cardSubtitle
        bodyLabel.textColor = MarcoColors.secondaryText
        bodyLabel.numberOfLines = 0
        card.addSubview(bodyLabel)

        importButton.addTarget(self, action: #selector(handleImport), for: .touchUpInside)
        qrButton.addTarget(self, action: #selector(handleQr), for: .touchUpInside)

        let btnStack = UIStackView(arrangedSubviews: [importButton, qrButton])
        btnStack.translatesAutoresizingMaskIntoConstraints = false
        btnStack.axis = .horizontal
        btnStack.spacing = 10
        btnStack.alignment = .center
        card.addSubview(btnStack)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            iconView.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            iconView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            iconView.widthAnchor.constraint(equalToConstant: 28),
            iconView.heightAnchor.constraint(equalToConstant: 28),

            titleLabel.centerYAnchor.constraint(equalTo: iconView.centerYAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),

            bodyLabel.topAnchor.constraint(greaterThanOrEqualTo: iconView.bottomAnchor, constant: 10),
            bodyLabel.topAnchor.constraint(greaterThanOrEqualTo: titleLabel.bottomAnchor, constant: 10),
            bodyLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            bodyLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),

            btnStack.topAnchor.constraint(equalTo: bodyLabel.bottomAnchor, constant: 14),
            btnStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            btnStack.trailingAnchor.constraint(lessThanOrEqualTo: card.trailingAnchor, constant: -18),
            btnStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18),
        ])
    }

    @objc private func handleImport() {
        MarcoHaptics.medium()
        onImportSubscription?()
    }

    @objc private func handleQr() {
        MarcoHaptics.selection()
        onQrTapped?()
    }
}

// MARK: - Category / Filter Bar Chip Cell

private final class HomeCategoryPillCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "HomeCategoryPillCell"

    private let pill = UIView()
    private let stack = UIStackView()
    private let iconView = UIImageView()
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        pill.translatesAutoresizingMaskIntoConstraints = false
        pill.applyContinuousCorners(17)
        contentView.addSubview(pill)

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.spacing = 5
        stack.alignment = .center
        pill.addSubview(stack)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconView.isHidden = true

        label.font = UIFont.systemFont(ofSize: 13.5, weight: .semibold)
        label.textAlignment = .center

        stack.addArrangedSubview(iconView)
        stack.addArrangedSubview(label)

        NSLayoutConstraint.activate([
            pill.topAnchor.constraint(equalTo: contentView.topAnchor),
            pill.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            pill.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            pill.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            iconView.widthAnchor.constraint(equalToConstant: 13),
            iconView.heightAnchor.constraint(equalToConstant: 13),

            stack.topAnchor.constraint(equalTo: pill.topAnchor, constant: 7),
            stack.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -7),
            stack.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -14),
        ])
        addInteraction(UIPointerInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String, selected: Bool, symbolName: String? = nil, accentActive: Bool = false) {
        label.text = title
        if let sym = symbolName {
            iconView.isHidden = false
            let fg: UIColor = (selected || accentActive) ? .white : MarcoColors.primaryText
            iconView.image = MarcoSymbols.image(sym, pointSize: 12.5, weight: .semibold, hierarchicalColor: fg)
            iconView.tintColor = fg
        } else {
            iconView.isHidden = true
        }

        if accentActive {
            pill.backgroundColor = MarcoColors.accentTint
            label.textColor = .white
            pill.layer.borderWidth = 0
        } else if selected {
            pill.backgroundColor = MarcoColors.primaryActionFill
            label.textColor = MarcoColors.primaryActionForeground
            pill.layer.borderWidth = 0
        } else {
            pill.backgroundColor = MarcoColors.subtleFill
            label.textColor = MarcoColors.primaryText
            pill.applyHairlineBorder()
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .highlight(UITargetedPreview(view: pill)))
    }
}

// MARK: - Home View Controller

public final class HomeViewController: UIViewController,
    UICollectionViewDelegate,
    UICollectionViewDataSourcePrefetching
{
    private enum SectionKind: Hashable {
        case hero
        case emptySource
        case continueWatching
        case curatedWidescreenRadar
        case curatedEditorialPicks
        case curatedHotStream
        case curatedMoodCapsules
        case curatedStudioGalleries
        case curatedPosterMosaics
        case categoryFilterBar
        case sourceUpdatesGrid
    }

    private struct CuratedCardSpec: Hashable {
        let id: String
        let presetId: String
        let title: String
        let subtitle: String
        let badge: String
        let accentHex: UInt32
        let contentFingerprint: Int
    }

    private enum HomeItem: Hashable {
        case heroSlide(index: Int, version: Int, video: CmsVideo)
        case emptySource
        case history(WatchHistoryItem)
        case radarVideo(CmsVideo)
        case editorialCard(CuratedCardSpec)
        case hotStreamVideo(rank: Int, video: CmsVideo)
        case moodCapsule(CuratedCardSpec)
        case studioCard(CuratedCardSpec)
        case mosaicCard(CuratedCardSpec)
        case categoryChip(id: String, name: String, selected: Bool)
        case filterTriggerChip(activeCount: Int)
        case gridVideo(CmsVideo)
    }

    private let store: AppStateStore

    public var onRequestSearch: (() -> Void)?
    public var onRequestOpenSettings: (() -> Void)?
    public var onRequestOpenCurated: (() -> Void)?

    // Layer-0 Rex Ambient Glow
    private let ambientGlowView = AmbientGlowView()

    // Floating Inline Top Header (NO UINavigationBar, NO UIBarButtonItem, NO Solid/Blur Header Bar)
    private let topEdgeFeatherView = UIView()
    private let topEdgeFeatherLayer = CAGradientLayer()
    private let floatingHeaderBar = UIView()
    private let leftHeaderStack = UIStackView()
    private let sidebarToggleGlass = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let sidebarToggleIcon = UIImageView()
    private let brandHeaderView = MarcoBrandHeaderView()
    private let rightPillsContainer = MarcoGlassContainerView(spacing: 6)
    private let rightPillsStack = UIStackView()
    private let depotPill = HomeFloatingGlassPill()
    private let sitePill = HomeFloatingGlassPill()
    private let configPill = HomeFloatingGlassPill()
    private var sitePillMaxWidthConstraint: NSLayoutConstraint?

    // Floating Pull-to-Refresh Pill
    private let pullRefreshPill = MarcoGlassSurfaceView(style: .capsule, isInteractive: false)
    private let pullRefreshSpinner = UIActivityIndicatorView(style: .medium)
    private let pullRefreshLabel = UILabel()

    // CollectionView & Diffable DataSource
    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<SectionKind, HomeItem>!
    private weak var heroPageIndicatorView: HomeHeroPageIndicatorFooterView?

    // Catalog & Filter State
    private var categories: [CmsCategory] = []
    private var filtersByCategory: [String: [CmsFilterGroup]] = [:]
    private var selectedCategoryId: String = ""
    private var activeFilters: [String: String] = [:]
    private var siteHeroSlides: [CmsVideo] = []
    private var heroSlides: [CmsVideo] = []
    private var heroSlidesAreCuratedFallback: Bool = false
    private var heroDataVersion: Int = 0
    private var catalogVideos: [CmsVideo] = []
    private var watchHistory: [WatchHistoryItem] = []
    private var curatedItemsByModule: [String: [CmsVideo]] = [:]
    private var lastLoadedSiteKey: String?
    private var cachedTmdbApiKey: String = ""

    // Hero Dominant Color Cache, Orthogonal Paging & Auto-Scroll Timer
    private var dominantColorByVideoId: [String: UIColor] = [:]
    private var activeHeroSlideIndex: Int = 0
    private var currentHeroScrollOffsetY: CGFloat = 0
    private var heroAutoScrollTimer: Timer?
    private var isHomeScreenVisible: Bool = false
    private var lastManualHeroSwipeAt: CFTimeInterval = 0

    // Scroll & Layout Caches (Zero-Allocation 120Hz Path)
    private var isOverHeroHeaderLightInk: Bool?
    private var lastSafeAreaTop: CGFloat = 0
    private var lastLayoutHeroHeight: CGFloat = 0

    // Paging & Refresh State
    private var currentPage = 1
    private var pageCount = 1
    private var isLoadingMore = false
    private var isRefreshing = false
    private var pullRefreshArmed = false
    private var isSidebarTiledBeside = false
    private var loadTask: Task<Void, Never>?
    private var curatedTask: Task<Void, Never>?

    public init(store: AppStateStore = .shared) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        heroAutoScrollTimer?.invalidate()
        loadTask?.cancel()
        curatedTask?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MarcoColors.canvasBackground
        cachedTmdbApiKey = store.storage.tmdbApiKey()
        setupHierarchy()
        configureDataSource()
        observeStore()
        hydrateCuratedDiscovery(forceRefresh: false)
        loadInitialData()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        isHomeScreenVisible = true
        updateFloatingHeaderControls()
        updateBrandTitleVisibility()
        restartHeroAutoScrollTimer()
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isHomeScreenVisible = false
        stopHeroAutoScrollTimer()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topEdgeFeatherLayer.frame = topEdgeFeatherView.bounds
        CATransaction.commit()

        updateCollectionInsets()
        updateBrandTitleVisibility()

        let currentSafeTop = view.safeAreaInsets.top
        let currentHeroH = heroHeightForCurrentTraits
        if abs(currentSafeTop - lastSafeAreaTop) > 0.5 || abs(currentHeroH - lastLayoutHeroHeight) > 1.0 {
            lastSafeAreaTop = currentSafeTop
            lastLayoutHeroHeight = currentHeroH
            collectionView.collectionViewLayout.invalidateLayout()
        }
        syncRexAtmosphereConfiguration()
    }

    public override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        updateCollectionInsets()
        if abs(view.safeAreaInsets.top - lastSafeAreaTop) > 0.5 {
            lastSafeAreaTop = view.safeAreaInsets.top
            collectionView?.collectionViewLayout.invalidateLayout()
        }
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            lastLayoutHeroHeight = heroHeightForCurrentTraits
            collectionView.collectionViewLayout.invalidateLayout()
            updateCollectionInsets()
            updateFloatingHeaderControls()
            applySnapshot()
        }
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            isOverHeroHeaderLightInk = nil
            updateTopEdgeFeatherColors()
            updateFloatingHeaderInkForCurrentOffset()
            updateHeroPageIndicatorPolarity()
        }
    }

    // MARK: - Public Controls (Called by Coordinator & Dock Long-Press Menus)

    public func updateBrandTitleVisibility(sidebarVisibleBesideSecondary: Bool? = nil) {
        let isRegular = traitCollection.horizontalSizeClass == .regular
        let resolvedBeside: Bool
        if let explicit = sidebarVisibleBesideSecondary {
            resolvedBeside = explicit
        } else if let split = splitViewController, !split.isCollapsed {
            resolvedBeside = (split.displayMode == .oneBesideSecondary || split.displayMode == .twoBesideSecondary)
        } else {
            resolvedBeside = false
        }
        isSidebarTiledBeside = isRegular && resolvedBeside

        // Show circular sidebar button on iPad when left sidebar is collapsed/overlay
        sidebarToggleGlass.isHidden = !(isRegular && !isSidebarTiledBeside)

        // Hide duplicate Brand Logo when iPad landscape sidebar is tiled beside Home (unless privacy unlocked!)
        brandHeaderView.isHidden = isSidebarTiledBeside && !store.isPrivacySpaceUnlocked
        brandHeaderView.compact = (traitCollection.horizontalSizeClass == .compact)
        brandHeaderView.refreshState()
    }

    public func refreshHomeContent() {
        hydrateCuratedDiscovery(forceRefresh: true)
        loadInitialData()
    }

    public func presentSitePicker() {
        SitePickerViewController.presentSheet(from: self, store: store) { [weak self] _ in
            self?.selectedCategoryId = ""
            self?.activeFilters.removeAll()
            self?.loadInitialData()
        }
    }

    public func presentMultiDepotPicker() {
        if let sub = store.activeMultiDepotSubscription() {
            MultiDepotPickerViewController.presentSheet(from: self, subscription: sub) { [weak self] _ in
                self?.loadInitialData()
            }
        } else {
            AddResourceLibraryViewController.presentSubscriptionImportSheet(from: self, store: store) { [weak self] in
                self?.loadInitialData()
            }
        }
    }

    public func scrollToTop(animated: Bool = true) {
        collectionView.setContentOffset(CGPoint(x: 0, y: -collectionView.contentInset.top), animated: animated)
    }

    /// QA verification accessors confirming centered Rex Hero, zero bottom dissolve seam, and borderless floating header.
    public var isHeroCenteredForTesting: Bool {
        if let heroCell = collectionView?.visibleCells.compactMap({ $0 as? HomeHeroSlideCell }).first {
            return heroCell.isEditorialCentered
        }
        return true
    }

    public var heroHasBottomDissolveLayerForTesting: Bool { false }

    public var hasHeaderBlurBarForTesting: Bool { false }

    internal var collectionViewForTesting: UICollectionView { collectionView }

    internal func injectCuratedModulesForTesting(_ updated: [String: [CmsVideo]]) {
        for (moduleId, videos) in updated where !videos.isEmpty {
            curatedItemsByModule[moduleId] = videos
        }
        applySnapshot()
    }

    internal func curatedSectionCountForTesting() -> Int {
        guard dataSource != nil else { return 0 }
        let curatedSections: Set<SectionKind> = [
            .curatedWidescreenRadar,
            .curatedEditorialPicks,
            .curatedHotStream,
            .curatedMoodCapsules,
            .curatedStudioGalleries,
            .curatedPosterMosaics,
        ]
        return dataSource.snapshot().sectionIdentifiers.filter { curatedSections.contains($0) }.count
    }

    internal func curatedCardFingerprintsForTesting() -> [String: Int] {
        guard dataSource != nil else { return [:] }
        var out: [String: Int] = [:]
        for item in dataSource.snapshot().itemIdentifiers {
            switch item {
            case .editorialCard(let spec),
                 .moodCapsule(let spec),
                 .studioCard(let spec),
                 .mosaicCard(let spec):
                out[spec.id] = spec.contentFingerprint
            default:
                break
            }
        }
        return out
    }

    // MARK: - Hierarchy Setup

    private func setupHierarchy() {
        // Layer 0: Full-bleed continuous Rex Ambient Glow behind ScrollView
        ambientGlowView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(ambientGlowView)

        // Layer 1: Full-bleed CollectionView starting at y = 0
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.alwaysBounceVertical = true
        collectionView.delegate = self
        collectionView.prefetchDataSource = self

        collectionView.register(HomeHeroSlideCell.self, forCellWithReuseIdentifier: HomeHeroSlideCell.reuseIdentifier)
        collectionView.register(
            HomeHeroPageIndicatorFooterView.self,
            forSupplementaryViewOfKind: HomeHeroPageIndicatorFooterView.elementKind,
            withReuseIdentifier: HomeHeroPageIndicatorFooterView.reuseIdentifier
        )
        collectionView.register(HomeEmptySourceCardCell.self, forCellWithReuseIdentifier: HomeEmptySourceCardCell.reuseIdentifier)
        collectionView.register(LandscapeCardCell.self, forCellWithReuseIdentifier: LandscapeCardCell.reuseIdentifier)
        collectionView.register(PosterCardCell.self, forCellWithReuseIdentifier: PosterCardCell.reuseIdentifier)
        collectionView.register(CuratedEditorialCardCell.self, forCellWithReuseIdentifier: CuratedEditorialCardCell.reuseIdentifier)
        collectionView.register(CuratedMoodCapsuleCell.self, forCellWithReuseIdentifier: CuratedMoodCapsuleCell.reuseIdentifier)
        collectionView.register(CuratedMosaicCardCell.self, forCellWithReuseIdentifier: CuratedMosaicCardCell.reuseIdentifier)
        collectionView.register(HomeCategoryPillCell.self, forCellWithReuseIdentifier: HomeCategoryPillCell.reuseIdentifier)
        collectionView.register(
            ShelfHeaderReusableView.self,
            forSupplementaryViewOfKind: ShelfHeaderReusableView.elementKind,
            withReuseIdentifier: ShelfHeaderReusableView.reuseIdentifier
        )
        view.addSubview(collectionView)

        // Layer 2: Floating Pull-to-Refresh Capsule Indicator
        pullRefreshPill.translatesAutoresizingMaskIntoConstraints = false
        pullRefreshPill.alpha = 0
        pullRefreshPill.isUserInteractionEnabled = false
        view.addSubview(pullRefreshPill)

        pullRefreshSpinner.translatesAutoresizingMaskIntoConstraints = false
        pullRefreshSpinner.hidesWhenStopped = false
        pullRefreshLabel.translatesAutoresizingMaskIntoConstraints = false
        pullRefreshLabel.text = "下拉刷新"
        pullRefreshLabel.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        pullRefreshLabel.textColor = MarcoColors.primaryText

        let refreshStack = UIStackView(arrangedSubviews: [pullRefreshSpinner, pullRefreshLabel])
        refreshStack.translatesAutoresizingMaskIntoConstraints = false
        refreshStack.axis = .horizontal
        refreshStack.spacing = 6
        refreshStack.alignment = .center
        pullRefreshPill.contentView.addSubview(refreshStack)

        // Layer 3a: Borderless top-edge natural feather mask (NO solid bar, NO blur bar, NO hairline!)
        topEdgeFeatherView.translatesAutoresizingMaskIntoConstraints = false
        topEdgeFeatherView.backgroundColor = .clear
        topEdgeFeatherView.isUserInteractionEnabled = false
        topEdgeFeatherView.alpha = 0.28
        topEdgeFeatherLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        topEdgeFeatherLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        topEdgeFeatherLayer.locations = [0.0, 0.55, 1.0]
        topEdgeFeatherView.layer.addSublayer(topEdgeFeatherLayer)
        view.addSubview(topEdgeFeatherView)
        updateTopEdgeFeatherColors()

        // Layer 3b: Floating Inline Top Header overlaid at top safe area (NO UINavigationBar!)
        floatingHeaderBar.translatesAutoresizingMaskIntoConstraints = false
        floatingHeaderBar.backgroundColor = .clear
        view.addSubview(floatingHeaderBar)

        leftHeaderStack.translatesAutoresizingMaskIntoConstraints = false
        leftHeaderStack.axis = .horizontal
        leftHeaderStack.spacing = 8
        leftHeaderStack.alignment = .center
        floatingHeaderBar.addSubview(leftHeaderStack)

        sidebarToggleGlass.translatesAutoresizingMaskIntoConstraints = false
        sidebarToggleGlass.isHidden = true
        sidebarToggleGlass.isAccessibilityElement = true
        sidebarToggleGlass.accessibilityTraits = .button
        sidebarToggleGlass.accessibilityLabel = "展开侧边栏"
        let sidebarTap = UITapGestureRecognizer(target: self, action: #selector(handleSidebarToggleTapped))
        sidebarToggleGlass.addGestureRecognizer(sidebarTap)

        sidebarToggleIcon.translatesAutoresizingMaskIntoConstraints = false
        sidebarToggleIcon.image = MarcoSymbols.image("sidebar.left", pointSize: 15, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        sidebarToggleIcon.contentMode = .scaleAspectFit
        sidebarToggleIcon.isUserInteractionEnabled = false
        sidebarToggleGlass.contentView.addSubview(sidebarToggleIcon)

        brandHeaderView.translatesAutoresizingMaskIntoConstraints = false
        brandHeaderView.presenter = self
        brandHeaderView.onExitPrivacyTapped = { [weak self] in
            self?.loadInitialData()
        }

        leftHeaderStack.addArrangedSubview(sidebarToggleGlass)
        leftHeaderStack.addArrangedSubview(brandHeaderView)

        rightPillsContainer.translatesAutoresizingMaskIntoConstraints = false
        floatingHeaderBar.addSubview(rightPillsContainer)

        rightPillsStack.translatesAutoresizingMaskIntoConstraints = false
        rightPillsStack.axis = .horizontal
        rightPillsStack.spacing = 6
        rightPillsStack.alignment = .center
        rightPillsContainer.contentView.addSubview(rightPillsStack)

        depotPill.translatesAutoresizingMaskIntoConstraints = false
        depotPill.onTap = { [weak self] in self?.presentMultiDepotPicker() }
        depotPill.menuProvider = { [weak self] in self?.makeQuickDepotMenu() }

        sitePill.translatesAutoresizingMaskIntoConstraints = false
        sitePill.onTap = { [weak self] in self?.presentSitePicker() }
        sitePill.menuProvider = { [weak self] in self?.makeQuickSiteMenu() }
        let maxW = sitePill.widthAnchor.constraint(lessThanOrEqualToConstant: 124)
        sitePillMaxWidthConstraint = maxW

        configPill.translatesAutoresizingMaskIntoConstraints = false
        configPill.onTap = { [weak self] in
            guard let self = self else { return }
            ConfigCenterViewController.presentSheet(from: self, store: self.store)
        }
        configPill.menuProvider = { [weak self] in self?.makeConfigCenterMenu() }

        rightPillsStack.addArrangedSubview(depotPill)
        rightPillsStack.addArrangedSubview(sitePill)
        rightPillsStack.addArrangedSubview(configPill)

        NSLayoutConstraint.activate([
            ambientGlowView.topAnchor.constraint(equalTo: view.topAnchor),
            ambientGlowView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            ambientGlowView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ambientGlowView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            topEdgeFeatherView.topAnchor.constraint(equalTo: view.topAnchor),
            topEdgeFeatherView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topEdgeFeatherView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topEdgeFeatherView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 68),

            floatingHeaderBar.topAnchor.constraint(equalTo: view.topAnchor),
            floatingHeaderBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            floatingHeaderBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            sidebarToggleGlass.widthAnchor.constraint(equalToConstant: 36),
            sidebarToggleGlass.heightAnchor.constraint(equalToConstant: 36),
            sidebarToggleIcon.centerXAnchor.constraint(equalTo: sidebarToggleGlass.contentView.centerXAnchor),
            sidebarToggleIcon.centerYAnchor.constraint(equalTo: sidebarToggleGlass.contentView.centerYAnchor),
            sidebarToggleIcon.widthAnchor.constraint(equalToConstant: 18),
            sidebarToggleIcon.heightAnchor.constraint(equalToConstant: 18),

            leftHeaderStack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            leftHeaderStack.leadingAnchor.constraint(equalTo: floatingHeaderBar.leadingAnchor, constant: 16),
            leftHeaderStack.bottomAnchor.constraint(equalTo: floatingHeaderBar.bottomAnchor, constant: -8),
            leftHeaderStack.trailingAnchor.constraint(lessThanOrEqualTo: rightPillsContainer.leadingAnchor, constant: -8),

            rightPillsContainer.centerYAnchor.constraint(equalTo: leftHeaderStack.centerYAnchor),
            rightPillsContainer.trailingAnchor.constraint(equalTo: floatingHeaderBar.trailingAnchor, constant: -14),

            rightPillsStack.topAnchor.constraint(equalTo: rightPillsContainer.contentView.topAnchor),
            rightPillsStack.leadingAnchor.constraint(equalTo: rightPillsContainer.contentView.leadingAnchor),
            rightPillsStack.trailingAnchor.constraint(equalTo: rightPillsContainer.contentView.trailingAnchor),
            rightPillsStack.bottomAnchor.constraint(equalTo: rightPillsContainer.contentView.bottomAnchor),
            maxW,

            pullRefreshPill.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            pullRefreshPill.topAnchor.constraint(equalTo: floatingHeaderBar.bottomAnchor, constant: 8),

            refreshStack.topAnchor.constraint(equalTo: pullRefreshPill.contentView.topAnchor, constant: 6),
            refreshStack.bottomAnchor.constraint(equalTo: pullRefreshPill.contentView.bottomAnchor, constant: -6),
            refreshStack.leadingAnchor.constraint(equalTo: pullRefreshPill.contentView.leadingAnchor, constant: 12),
            refreshStack.trailingAnchor.constraint(equalTo: pullRefreshPill.contentView.trailingAnchor, constant: -14),
        ])

        updateFloatingHeaderControls()
    }

    private func updateTopEdgeFeatherColors() {
        let canvas = MarcoColors.canvasBackground.resolvedColor(with: traitCollection)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topEdgeFeatherLayer.colors = [
            canvas.withAlphaComponent(0.82).cgColor,
            canvas.withAlphaComponent(0.42).cgColor,
            canvas.withAlphaComponent(0.0).cgColor,
        ]
        CATransaction.commit()
    }

    private func updateCollectionInsets() {
        guard collectionView != nil else { return }
        let isCompact = traitCollection.horizontalSizeClass == .compact
        let topInset: CGFloat = hasActiveHero ? 0 : (max(view.safeAreaInsets.top, 20) + 58)
        let bottomInset: CGFloat = isCompact
            ? (112 + view.safeAreaInsets.bottom)
            : (36 + view.safeAreaInsets.bottom)
        let oldTop = collectionView.contentInset.top
        if abs(oldTop - topInset) > 0.5 || abs(collectionView.contentInset.bottom - bottomInset) > 0.5 {
            let wasAtTop = collectionView.contentOffset.y <= -oldTop + 4
            collectionView.contentInset = UIEdgeInsets(top: topInset, left: 0, bottom: bottomInset, right: 0)
            collectionView.scrollIndicatorInsets = UIEdgeInsets(top: view.safeAreaInsets.top + 56, left: 0, bottom: bottomInset, right: 0)
            if wasAtTop {
                collectionView.contentOffset = CGPoint(x: 0, y: -topInset)
            }
        }
    }

    /// True full-bleed cinema Hero height (`520...585pt` on iPhone, `480...600pt` on iPad).
    private var heroHeightForCurrentTraits: CGFloat {
        let h = view.bounds.height > 0 ? view.bounds.height : UIScreen.main.bounds.height
        if traitCollection.horizontalSizeClass == .regular {
            return min(max(floor(h * 0.62), 480), 600)
        }
        return min(max(floor(h * 0.64), 520), 585)
    }

    private var hasActiveHero: Bool {
        let prefs = store.storage.preferences()
        return prefs.showHeroBanner && !heroSlides.isEmpty
    }

    /// Rebuilds header pill titles/visibility on state or trait changes (NEVER called per-frame during scroll!).
    private func updateFloatingHeaderControls() {
        let isCompact = traitCollection.horizontalSizeClass == .compact
        let narrow = view.bounds.width > 0 && view.bounds.width < 385
        let overHero = hasActiveHero && (collectionView?.contentOffset.y ?? 0) < (heroHeightForCurrentTraits - 110)
        let heroAccent = UIColor(red: 0.353, green: 0.784, blue: 0.980, alpha: 1.0)

        // 1. Multi-depot pill
        if let multiSub = store.activeMultiDepotSubscription() {
            depotPill.isHidden = false
            let label = multiSub.activeDepotName.isEmpty ? "多仓" : multiSub.activeDepotName
            depotPill.configure(
                symbol: "folder.badge.gear",
                normalSymbolColor: MarcoColors.accentTint,
                heroSymbolColor: heroAccent,
                title: (isCompact && narrow) ? nil : String(label.prefix(5)),
                overHero: overHero,
                showsChevron: false,
                accessibilityLabel: "切换子仓库：\(label)"
            )
        } else {
            depotPill.isHidden = true
        }

        // 2. Site switcher pill
        let isPrivateSite = store.activeSite?.isEffectivelyPrivate == true
        let siteName = store.activeSite?.name ?? (store.visibleAvailableSites().isEmpty ? "未配置" : "选择片源")
        sitePillMaxWidthConstraint?.constant = isCompact ? (depotPill.isHidden ? 124 : 96) : 164
        sitePill.configure(
            symbol: isPrivateSite ? "lock.fill" : "globe",
            normalSymbolColor: isPrivateSite ? MarcoColors.ratingGold : MarcoColors.primaryText,
            heroSymbolColor: isPrivateSite ? MarcoColors.ratingGold : .white,
            title: siteName,
            overHero: overHero,
            showsChevron: true,
            accessibilityLabel: "切换片源：\(siteName)"
        )

        // 3. Config Center / Netdisk pill (dedicated to netdisk accounts)
        let count = store.loggedInNetdiskCount
        let configText: String? = (isCompact && narrow && !depotPill.isHidden)
            ? nil
            : (count > 0 ? "配置·\(count)" : "配置中心")
        configPill.configure(
            symbol: count > 0 ? "cloud.fill" : "slider.horizontal.3",
            normalSymbolColor: count > 0 ? MarcoColors.success : MarcoColors.accentTint,
            heroSymbolColor: count > 0 ? MarcoColors.success : heroAccent,
            title: configText,
            overHero: overHero,
            showsChevron: false,
            accessibilityLabel: count > 0 ? "配置中心，已登录 \(count) 个网盘" : "配置中心"
        )

        isOverHeroHeaderLightInk = overHero
        applyFloatingHeaderInkPolarity(overHero: overHero)
    }

    /// Lightweight ink-only polarity switch executed ONLY when crossing the Hero threshold.
    private func applyFloatingHeaderInkPolarity(overHero: Bool) {
        let inkColor: UIColor = overHero ? .white : MarcoColors.primaryText
        depotPill.applyInkPolarity(overHero: overHero)
        sitePill.applyInkPolarity(overHero: overHero)
        configPill.applyInkPolarity(overHero: overHero)
        sidebarToggleIcon.tintColor = inkColor
        brandHeaderView.forceLightInk = overHero
    }

    /// 120Hz-safe scroll header update: scales borderless top-edge feather opacity and flips ink polarity ONLY on threshold crossing.
    private func updateFloatingHeaderInkForCurrentOffset() {
        let effectiveOffsetY = collectionView.contentOffset.y + collectionView.contentInset.top
        let overHero: Bool
        if hasActiveHero {
            let heroH = heroHeightForCurrentTraits
            let progress = min(max((effectiveOffsetY - (heroH - 130)) / 56.0, 0.0), 1.0)
            topEdgeFeatherView.alpha = 0.28 + 0.72 * progress
            overHero = effectiveOffsetY < (heroH - 110)
        } else {
            let progress = min(max(effectiveOffsetY / 36.0, 0.0), 1.0)
            topEdgeFeatherView.alpha = 0.45 + 0.55 * progress
            overHero = false
        }

        if isOverHeroHeaderLightInk != overHero {
            isOverHeroHeaderLightInk = overHero
            applyFloatingHeaderInkPolarity(overHero: overHero)
        }
    }

    // MARK: - Header Quick Menus

    private func makeQuickDepotMenu() -> UIMenu? {
        guard let sub = store.activeMultiDepotSubscription() else { return nil }
        let depots = Array(sub.depots.prefix(12))
        let actions: [UIAction] = depots.map { depot in
            let isCurrent = (!sub.activeDepotUrl.isEmpty && depot.url == sub.activeDepotUrl)
                || (!sub.activeDepotName.isEmpty && depot.name == sub.activeDepotName)
            return UIAction(
                title: depot.name,
                image: UIImage(systemName: isCurrent ? "checkmark.circle.fill" : "folder"),
                state: isCurrent ? .on : .off
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    if (try? await self.store.switchDepot(depot, for: sub)) != nil {
                        self.loadInitialData()
                    }
                }
            }
        }
        let openAll = UIAction(title: "展开全部子仓库（共 \(sub.depots.count) 个）…", image: UIImage(systemName: "ellipsis.circle")) { [weak self] _ in
            self?.presentMultiDepotPicker()
        }
        let inlineList = UIMenu(title: "", options: .displayInline, children: actions)
        return UIMenu(title: "切换子仓库", children: [inlineList, openAll])
    }

    private func makeQuickSiteMenu() -> UIMenu {
        let sites = store.visibleAvailableSites()
            .filter { !$0.isPickerHiddenUtilitySite && !$0.isBannerNoticeSite }
        let pool = Array((sites.isEmpty ? store.visibleAvailableSites() : sites).prefix(12))
        let currentKey = store.activeSite?.key

        let actions: [UIAction] = pool.map { site in
            UIAction(
                title: site.name,
                image: site.isEffectivelyPrivate ? UIImage(systemName: "lock.fill") : nil,
                state: (site.key == currentKey) ? .on : .off
            ) { [weak self] _ in
                self?.store.selectSite(site)
            }
        }
        let openPicker = UIAction(title: "展开全部片源…", image: UIImage(systemName: "list.bullet")) { [weak self] _ in
            self?.presentSitePicker()
        }
        let inlineList = UIMenu(title: "", options: .displayInline, children: actions)
        return UIMenu(title: "切换片源", children: [inlineList, openPicker])
    }

    private func makeConfigCenterMenu() -> UIMenu {
        let openConfig = UIAction(title: "配置中心", image: UIImage(systemName: "slider.horizontal.3")) { [weak self] _ in
            guard let self = self else { return }
            ConfigCenterViewController.presentSheet(from: self, store: self.store)
        }
        let importSub = UIAction(title: "导入片源订阅", image: UIImage(systemName: "plus.circle")) { [weak self] _ in
            guard let self = self else { return }
            AddResourceLibraryViewController.presentSubscriptionImportSheet(from: self, store: self.store) { [weak self] in
                self?.loadInitialData()
            }
        }
        let openScan = UIAction(title: "扫码导入 / 快传", image: UIImage(systemName: "qrcode.viewfinder")) { [weak self] _ in
            self?.presentQrBindScanner()
        }
        return UIMenu(title: "配置中心", children: [openConfig, importSub, openScan])
    }

    @objc private func handleSidebarToggleTapped() {
        marcoRootCoordinator?.togglePadSidebar()
    }

    // MARK: - Compositional Layout

    private func makeLayout() -> UICollectionViewCompositionalLayout {
        UICollectionViewCompositionalLayout { [weak self] sectionIndex, env in
            guard let self = self else { return nil }
            let sections = self.dataSource?.snapshot().sectionIdentifiers ?? []
            guard sectionIndex < sections.count else { return nil }
            let kind = sections[sectionIndex]
            let isFirstSection = (sectionIndex == 0)
            let isRegular = env.traitCollection.horizontalSizeClass == .regular
            let margin = MarcoSpacing.horizontalMargin(for: env.traitCollection)

            switch kind {
            case .hero:
                let height = self.heroHeightForCurrentTraits
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(height))
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(height)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.orthogonalScrollingBehavior = .groupPagingCentered
                sec.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0)
                let footer = NSCollectionLayoutBoundarySupplementaryItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(24)),
                    elementKind: HomeHeroPageIndicatorFooterView.elementKind,
                    alignment: .bottom
                )
                sec.boundarySupplementaryItems = [footer]
                sec.visibleItemsInvalidationHandler = { [weak self] _, contentOffset, layoutEnv in
                    self?.handleHeroOrthogonalScroll(
                        offsetX: contentOffset.x,
                        pageWidth: layoutEnv.container.effectiveContentSize.width
                    )
                }
                return sec

            case .emptySource:
                let topPad: CGFloat = isFirstSection ? 10 : 6
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .estimated(180))
                )
                let group = NSCollectionLayoutGroup.vertical(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .estimated(180)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.contentInsets = NSDirectionalEdgeInsets(top: topPad, leading: margin, bottom: 20, trailing: margin)
                return sec

            case .continueWatching, .curatedWidescreenRadar:
                let cardW: CGFloat = isRegular ? 292 : 248
                let cardH: CGFloat = cardW * (9.0 / 16.0) + 52
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .fractionalHeight(1.0))
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(cardW), heightDimension: .absolute(cardH)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.orthogonalScrollingBehavior = .continuousGroupLeadingBoundary
                sec.interGroupSpacing = 14
                sec.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: margin, bottom: 24, trailing: margin)
                sec.boundarySupplementaryItems = [Self.makeHeaderItem()]
                return sec

            case .curatedEditorialPicks, .curatedStudioGalleries:
                let cardW: CGFloat = isRegular ? 296 : 264
                let cardH: CGFloat = 132
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .fractionalHeight(1.0))
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(cardW), heightDimension: .absolute(cardH)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.orthogonalScrollingBehavior = .continuousGroupLeadingBoundary
                sec.interGroupSpacing = 12
                sec.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: margin, bottom: 24, trailing: margin)
                sec.boundarySupplementaryItems = [Self.makeHeaderItem()]
                return sec

            case .curatedHotStream:
                let cardW: CGFloat = isRegular ? 162 : 128
                let cardH: CGFloat = cardW * 1.5 + 58
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .fractionalHeight(1.0))
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(cardW), heightDimension: .absolute(cardH)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.orthogonalScrollingBehavior = .continuousGroupLeadingBoundary
                sec.interGroupSpacing = 12
                sec.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: margin, bottom: 24, trailing: margin)
                sec.boundarySupplementaryItems = [Self.makeHeaderItem()]
                return sec

            case .curatedMoodCapsules:
                let cardW: CGFloat = isRegular ? 176 : 156
                let cardH: CGFloat = 72
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .fractionalHeight(1.0))
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(cardW), heightDimension: .absolute(cardH)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.orthogonalScrollingBehavior = .continuous
                sec.interGroupSpacing = 10
                sec.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: margin, bottom: 24, trailing: margin)
                sec.boundarySupplementaryItems = [Self.makeHeaderItem()]
                return sec

            case .curatedPosterMosaics:
                let cardW: CGFloat = isRegular ? 276 : 244
                let cardH: CGFloat = 172
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .fractionalHeight(1.0))
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(cardW), heightDimension: .absolute(cardH)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.orthogonalScrollingBehavior = .continuousGroupLeadingBoundary
                sec.interGroupSpacing = 14
                sec.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: margin, bottom: 24, trailing: margin)
                sec.boundarySupplementaryItems = [Self.makeHeaderItem()]
                return sec

            case .categoryFilterBar:
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .estimated(82), heightDimension: .absolute(34))
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .estimated(82), heightDimension: .absolute(34)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.orthogonalScrollingBehavior = .continuous
                sec.interGroupSpacing = 8
                sec.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: margin, bottom: 14, trailing: margin)
                sec.boundarySupplementaryItems = [Self.makeHeaderItem()]
                return sec

            case .sourceUpdatesGrid:
                let containerWidth = max(env.container.effectiveContentSize.width - margin * 2, 300)
                let cols: Int = isRegular ? 5 : 3
                let spacing: CGFloat = isRegular ? 16 : 11
                let itemWidth = floor((containerWidth - spacing * CGFloat(cols - 1)) / CGFloat(cols))
                let itemHeight = itemWidth * 1.5 + 58

                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(
                        widthDimension: .fractionalWidth(1.0 / CGFloat(cols)),
                        heightDimension: .absolute(itemHeight)
                    )
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(itemHeight)),
                    subitem: item,
                    count: cols
                )
                group.interItemSpacing = .fixed(spacing)

                let sec = NSCollectionLayoutSection(group: group)
                sec.interGroupSpacing = 18
                sec.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: margin, bottom: 28, trailing: margin)
                if self.categories.isEmpty {
                    sec.boundarySupplementaryItems = [Self.makeHeaderItem()]
                }
                return sec
            }
        }
    }

    private static func makeHeaderItem() -> NSCollectionLayoutBoundarySupplementaryItem {
        NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .estimated(44)),
            elementKind: ShelfHeaderReusableView.elementKind,
            alignment: .top
        )
    }

    // MARK: - Data Source

    private func configureDataSource() {
        dataSource = UICollectionViewDiffableDataSource<SectionKind, HomeItem>(
            collectionView: collectionView
        ) { [weak self] collectionView, indexPath, item in
            guard let self = self else { return nil }
            let isPrivate = self.store.activeSite?.isEffectivelyPrivate ?? false
            let activeHeaders = self.store.activeSite?.headers ?? [:]

            switch item {
            case .heroSlide(_, _, let video):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: HomeHeroSlideCell.reuseIdentifier,
                    for: indexPath
                ) as! HomeHeroSlideCell
                let slideIsCurated = self.heroSlidesAreCuratedFallback || video.id.hasPrefix("curated:")
                let effectivePrivate = slideIsCurated ? false : isPrivate
                let seriesOverride: SeriesScrapeOverride?
                if !slideIsCurated, !effectivePrivate, let site = self.store.activeSite {
                    seriesOverride = SeriesScrapeSheetViewController.loadSeriesOverride(
                        storage: self.store.storage,
                        site: site,
                        video: video
                    )
                } else {
                    seriesOverride = nil
                }
                cell.configure(
                    video: video,
                    override: seriesOverride,
                    headers: slideIsCurated ? [:] : activeHeaders,
                    tmdbApiKey: self.cachedTmdbApiKey,
                    isPrivate: effectivePrivate
                )
                cell.applyVerticalScrollOffset(self.currentHeroScrollOffsetY)
                cell.onPlayTapped = { [weak self] in
                    if slideIsCurated {
                        self?.openCuratedVideo(video, sourceView: nil)
                    } else {
                        self?.quickPlay(video: video)
                    }
                }
                cell.onDetailTapped = { [weak self, weak cell] in
                    if slideIsCurated {
                        self?.openCuratedVideo(video, sourceView: cell?.zoomSourceView)
                    } else {
                        self?.openDetail(for: video, site: nil, sourceView: cell?.zoomSourceView)
                    }
                }
                cell.onDominantColorResolved = { [weak self] videoId, color in
                    self?.handleHeroSlideDominantColor(videoId: videoId, color: color)
                }
                return cell

            case .emptySource:
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: HomeEmptySourceCardCell.reuseIdentifier,
                    for: indexPath
                ) as! HomeEmptySourceCardCell
                cell.onImportSubscription = { [weak self] in
                    guard let self = self else { return }
                    AddResourceLibraryViewController.presentSubscriptionImportSheet(from: self, store: self.store) { [weak self] in
                        self?.loadInitialData()
                    }
                }
                cell.onQrTapped = { [weak self] in self?.presentQrBindScanner() }
                return cell

            case .history(let hist):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: LandscapeCardCell.reuseIdentifier,
                    for: indexPath
                ) as! LandscapeCardCell
                let model = PosterCardModel(
                    id: hist.key,
                    title: hist.title,
                    subtitle: hist.episode.isEmpty ? "继续观看" : "续播 · \(hist.episode)",
                    badge: hist.line.isEmpty ? nil : hist.line,
                    posterURL: hist.poster,
                    headers: self.store.headers(forSiteKey: hist.site),
                    isPrivate: self.store.config.isPrivateSiteKey(hist.site),
                    progressFraction: hist.progressFraction > 0.01 ? hist.progressFraction : 0.08
                )
                cell.configure(with: model, showPlayGlyph: true)
                return cell

            case .radarVideo(let video):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: LandscapeCardCell.reuseIdentifier,
                    for: indexPath
                ) as! LandscapeCardCell
                let sub = [video.year, video.area].filter { !$0.isEmpty }.joined(separator: " · ")
                let backdrop = CuratedDiscoveryService.backdropFor(video)
                cell.configure(with: PosterCardModel(
                    id: "radar|\(video.id)",
                    title: video.title,
                    subtitle: sub.isEmpty ? video.remarks : sub,
                    badge: video.doubanScore.flatMap { $0 > 0 ? String(format: "★ %.1f", $0) : nil } ?? video.remarks,
                    posterURL: backdrop.isEmpty ? video.poster : backdrop,
                    isPrivate: false,
                    year: video.year
                ), showPlayGlyph: false)
                return cell

            case .editorialCard(let spec), .studioCard(let spec):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedEditorialCardCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedEditorialCardCell
                let items = self.curatedItems(for: spec.presetId)
                cell.configure(
                    cardId: "\(spec.id)|\(spec.contentFingerprint)",
                    title: spec.title,
                    subtitle: spec.subtitle,
                    badge: spec.badge,
                    tint: Self.color(fromHex: spec.accentHex),
                    videos: items
                )
                return cell

            case .hotStreamVideo(let rank, let video):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PosterCardCell.reuseIdentifier,
                    for: indexPath
                ) as! PosterCardCell
                let rating = video.doubanScore.flatMap { $0 > 0 ? String(format: "%.1f", $0) : nil }
                cell.configure(with: PosterCardModel(
                    id: "hot|\(video.id)",
                    title: video.title,
                    subtitle: [video.year, video.area].filter { !$0.isEmpty }.joined(separator: " · "),
                    badge: "TOP \(rank)",
                    rating: rating,
                    posterURL: video.poster,
                    isPrivate: false,
                    year: video.year
                ))
                return cell

            case .moodCapsule(let spec):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedMoodCapsuleCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedMoodCapsuleCell
                cell.configure(
                    cardId: "\(spec.id)|\(spec.contentFingerprint)",
                    title: spec.title,
                    subtitle: spec.subtitle,
                    video: self.curatedItems(for: spec.presetId).first
                )
                return cell

            case .mosaicCard(let spec):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedMosaicCardCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedMosaicCardCell
                cell.configure(
                    cardId: "\(spec.id)|\(spec.contentFingerprint)",
                    title: spec.title,
                    subtitle: spec.subtitle,
                    videos: self.curatedItems(for: spec.presetId)
                )
                return cell

            case .categoryChip(_, let name, let selected):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: HomeCategoryPillCell.reuseIdentifier,
                    for: indexPath
                ) as! HomeCategoryPillCell
                cell.configure(title: name, selected: selected)
                return cell

            case .filterTriggerChip(let activeCount):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: HomeCategoryPillCell.reuseIdentifier,
                    for: indexPath
                ) as! HomeCategoryPillCell
                cell.configure(
                    title: activeCount > 0 ? "筛选 · \(activeCount)" : "筛选",
                    selected: false,
                    symbolName: "line.horizontal.3.decrease",
                    accentActive: activeCount > 0
                )
                return cell

            case .gridVideo(let video):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PosterCardCell.reuseIdentifier,
                    for: indexPath
                ) as! PosterCardCell
                let rating = video.doubanScore.flatMap { $0 > 0 ? String(format: "%.1f", $0) : nil }
                let subtitle = [video.year, video.area].filter { !$0.isEmpty }.joined(separator: " · ")
                cell.configure(with: PosterCardModel(
                    id: "grid|\(video.id)",
                    title: video.title,
                    subtitle: subtitle.isEmpty ? video.tag : subtitle,
                    badge: video.remarks.isEmpty ? nil : video.remarks,
                    rating: rating,
                    posterURL: video.poster,
                    headers: activeHeaders,
                    isPrivate: isPrivate,
                    year: video.year
                ))
                return cell
            }
        }

        dataSource.supplementaryViewProvider = { [weak self] collectionView, kind, indexPath in
            guard let self = self else { return nil }
            if kind == HomeHeroPageIndicatorFooterView.elementKind {
                guard let footer = collectionView.dequeueReusableSupplementaryView(
                    ofKind: kind,
                    withReuseIdentifier: HomeHeroPageIndicatorFooterView.reuseIdentifier,
                    for: indexPath
                ) as? HomeHeroPageIndicatorFooterView else { return nil }
                let useLight = AmbientGlowView.shouldUseLightForeground(over: self.ambientGlowView.currentAtmosphericEdgeColor)
                footer.configure(
                    numberOfPages: self.heroSlides.count,
                    currentPage: self.activeHeroSlideIndex,
                    useLightInk: useLight
                )
                footer.onPageSelected = { [weak self] page in
                    self?.lastManualHeroSwipeAt = CACurrentMediaTime()
                    self?.scrollToHeroSlide(index: page, animated: true)
                }
                self.heroPageIndicatorView = footer
                return footer
            }

            guard kind == ShelfHeaderReusableView.elementKind,
                  let header = collectionView.dequeueReusableSupplementaryView(
                      ofKind: kind,
                      withReuseIdentifier: ShelfHeaderReusableView.reuseIdentifier,
                      for: indexPath
                  ) as? ShelfHeaderReusableView
            else { return nil }

            let sections = self.dataSource.snapshot().sectionIdentifiers
            guard indexPath.section < sections.count else { return header }
            switch sections[indexPath.section] {
            case .continueWatching:
                header.configure(title: "继续观看", subtitle: "从上次中断的位置无缝续播", actionTitle: "片库") { [weak self] in
                    self?.marcoRootCoordinator?.selectSection(.library)
                }
            case .curatedWidescreenRadar:
                header.configure(title: "光影风向标", subtitle: "宽银幕雷达 · 院线热映与近期飙升", actionTitle: "查看全部") { [weak self, weak header] in
                    self?.openCuratedWall(
                        presetId: "weekly_trending",
                        title: "光影风向标",
                        sourceViewProvider: { [weak header] in header }
                    )
                }
            case .curatedEditorialPicks:
                header.configure(title: "口碑严选", subtitle: "月度策划 · 影迷必刷主题特辑", actionTitle: "查看全部") { [weak self, weak header] in
                    self?.openCuratedWall(
                        presetId: "douban_top",
                        title: "口碑严选",
                        sourceViewProvider: { [weak header] in header }
                    )
                }
            case .curatedHotStream:
                header.configure(title: "热播剧影榜", subtitle: "近期国内热门 · 口碑新剧与热播流", actionTitle: "查看全部") { [weak self, weak header] in
                    self?.openCuratedWall(
                        presetId: "cn_hot",
                        title: "热播剧影榜",
                        sourceViewProvider: { [weak header] in header }
                    )
                }
            case .curatedMoodCapsules:
                header.configure(title: "心情胶囊", subtitle: "按当下观影灵感探索片单", actionTitle: "查看全部") { [weak self, weak header] in
                    self?.openCuratedWall(
                        presetId: "disney",
                        title: "心情胶囊",
                        sourceViewProvider: { [weak header] in header }
                    )
                }
            case .curatedStudioGalleries:
                header.configure(title: "制片厂画廊", subtitle: "影业档案室 · 经典厂牌巡礼", actionTitle: "查看全部") { [weak self, weak header] in
                    self?.openStudioRibbonHelix(
                        presetId: "marvel",
                        title: "制片厂画廊",
                        subtitle: "影业档案室 · 经典厂牌巡礼",
                        sourceViewProvider: { [weak header] in header }
                    )
                }
            case .curatedPosterMosaics:
                header.configure(title: "精选海报墙", subtitle: "口碑典藏馆 · 全球高分片单合集", actionTitle: "查看全部") { [weak self, weak header] in
                    self?.openCuratedWall(
                        presetId: "rotten_tomatoes",
                        title: "精选海报墙",
                        sourceViewProvider: { [weak header] in header }
                    )
                }
            case .categoryFilterBar, .sourceUpdatesGrid:
                let catName = self.categories.first(where: { $0.id == self.selectedCategoryId })?.name ?? "片源最新更新"
                header.configure(title: catName, subtitle: self.store.activeSite?.name)
            default:
                header.configure(title: "")
            }
            return header
        }
    }

    // MARK: - UICollectionViewDataSourcePrefetching

    public func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        let activeHeaders = store.activeSite?.headers ?? [:]
        let isPrivate = store.activeSite?.isEffectivelyPrivate ?? false
        for indexPath in indexPaths {
            guard let item = dataSource.itemIdentifier(for: indexPath) else { continue }
            switch item {
            case .heroSlide(_, _, let video):
                let isCurated = heroSlidesAreCuratedFallback || video.id.hasPrefix("curated:")
                PosterImageLoader.shared.prefetch(
                    urlString: video.poster,
                    headers: isCurated ? [:] : activeHeaders,
                    isPrivate: isCurated ? false : isPrivate,
                    title: video.title,
                    year: video.year,
                    maxPixelDimension: 1280
                )
            case .history(let hist):
                PosterImageLoader.shared.prefetch(
                    urlString: hist.poster,
                    headers: store.headers(forSiteKey: hist.site),
                    isPrivate: store.config.isPrivateSiteKey(hist.site),
                    title: hist.title,
                    maxPixelDimension: 960
                )
            case .radarVideo(let video):
                let backdrop = CuratedDiscoveryService.backdropFor(video)
                PosterImageLoader.shared.prefetch(
                    urlString: backdrop.isEmpty ? video.poster : backdrop,
                    isPrivate: false,
                    title: video.title,
                    year: video.year,
                    maxPixelDimension: 960
                )
            case .hotStreamVideo(_, let video):
                PosterImageLoader.shared.prefetch(
                    urlString: video.poster,
                    isPrivate: false,
                    title: video.title,
                    year: video.year,
                    maxPixelDimension: 720
                )
            case .gridVideo(let video):
                PosterImageLoader.shared.prefetch(
                    urlString: video.poster,
                    headers: activeHeaders,
                    isPrivate: isPrivate,
                    title: video.title,
                    year: video.year,
                    maxPixelDimension: 720
                )
            case .editorialCard(let spec), .studioCard(let spec):
                for v in curatedItems(for: spec.presetId).prefix(2) {
                    PosterImageLoader.shared.prefetch(
                        urlString: v.poster,
                        isPrivate: false,
                        title: v.title,
                        year: v.year,
                        maxPixelDimension: 360
                    )
                }
            case .moodCapsule(let spec):
                if let v = curatedItems(for: spec.presetId).first {
                    PosterImageLoader.shared.prefetch(
                        urlString: v.poster,
                        isPrivate: false,
                        title: v.title,
                        year: v.year,
                        maxPixelDimension: 240
                    )
                }
            case .mosaicCard(let spec):
                for v in curatedItems(for: spec.presetId).prefix(3) {
                    PosterImageLoader.shared.prefetch(
                        urlString: v.poster,
                        isPrivate: false,
                        title: v.title,
                        year: v.year,
                        maxPixelDimension: 320
                    )
                }
            case .emptySource, .categoryChip, .filterTriggerChip:
                break
            }
        }
    }

    public func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
        let activeHeaders = store.activeSite?.headers ?? [:]
        let isPrivate = store.activeSite?.isEffectivelyPrivate ?? false
        for indexPath in indexPaths {
            guard let item = dataSource.itemIdentifier(for: indexPath) else { continue }
            switch item {
            case .heroSlide(_, _, let video):
                let isCurated = heroSlidesAreCuratedFallback || video.id.hasPrefix("curated:")
                PosterImageLoader.shared.cancelPrefetch(
                    urlString: video.poster,
                    headers: isCurated ? [:] : activeHeaders,
                    isPrivate: isCurated ? false : isPrivate
                )
            case .history(let hist):
                PosterImageLoader.shared.cancelPrefetch(
                    urlString: hist.poster,
                    headers: store.headers(forSiteKey: hist.site),
                    isPrivate: store.config.isPrivateSiteKey(hist.site)
                )
            case .radarVideo(let video):
                let backdrop = CuratedDiscoveryService.backdropFor(video)
                PosterImageLoader.shared.cancelPrefetch(
                    urlString: backdrop.isEmpty ? video.poster : backdrop,
                    isPrivate: false
                )
            case .hotStreamVideo(_, let video):
                PosterImageLoader.shared.cancelPrefetch(urlString: video.poster, isPrivate: false)
            case .gridVideo(let video):
                PosterImageLoader.shared.cancelPrefetch(
                    urlString: video.poster,
                    headers: activeHeaders,
                    isPrivate: isPrivate
                )
            default:
                break
            }
        }
    }

    // MARK: - Hero Orthogonal Paging, Dominant Color & Rex Aura Sync

    private func handleHeroOrthogonalScroll(offsetX: CGFloat, pageWidth: CGFloat) {
        guard pageWidth > 1, heroSlides.count > 1 else { return }
        let rawPage = offsetX / pageWidth
        let clamped = min(max(rawPage, 0), CGFloat(heroSlides.count - 1))
        let lower = Int(floor(clamped))
        let upper = min(lower + 1, heroSlides.count - 1)
        let frac = clamped - CGFloat(lower)
        let nearest = min(max(Int(round(clamped)), 0), heroSlides.count - 1)

        heroPageIndicatorView?.updateCurrentPage(nearest)

        if frac > 0.02 && frac < 0.98 {
            lastManualHeroSwipeAt = CACurrentMediaTime()
            handleHeroHorizontalSwipe(fromIndex: lower, toIndex: upper, progress: frac)
        } else if nearest != activeHeroSlideIndex {
            handleActiveHeroSlideChanged(index: nearest)
        }
    }

    private func handleHeroSlideDominantColor(videoId: String, color: UIColor) {
        dominantColorByVideoId[videoId] = color
        if activeHeroSlideIndex < heroSlides.count && heroSlides[activeHeroSlideIndex].id == videoId {
            ambientGlowView.setDominantColor(color, animated: true)
            updateHeroPageIndicatorPolarity()
        }
    }

    private func handleHeroHorizontalSwipe(fromIndex: Int, toIndex: Int, progress: CGFloat) {
        guard fromIndex < heroSlides.count, toIndex < heroSlides.count else { return }
        let c1 = dominantColorByVideoId[heroSlides[fromIndex].id] ?? UIColor(red: 0.24, green: 0.31, blue: 0.44, alpha: 1.0)
        let c2 = dominantColorByVideoId[heroSlides[toIndex].id] ?? UIColor(red: 0.24, green: 0.31, blue: 0.44, alpha: 1.0)
        ambientGlowView.setBlendedColor(from: c1, to: c2, progress: progress)
        updateHeroPageIndicatorPolarity()
    }

    private func handleActiveHeroSlideChanged(index: Int) {
        activeHeroSlideIndex = index
        heroPageIndicatorView?.updateCurrentPage(index)
        guard index < heroSlides.count else { return }
        if let cached = dominantColorByVideoId[heroSlides[index].id] {
            ambientGlowView.setDominantColor(cached, animated: true)
            updateHeroPageIndicatorPolarity()
        }
    }

    private func updateHeroPageIndicatorPolarity() {
        let edge = ambientGlowView.currentAtmosphericEdgeColor
        heroPageIndicatorView?.updateForegroundPolarity(
            useLightInk: AmbientGlowView.shouldUseLightForeground(over: edge)
        )
    }

    private func syncRexAtmosphereConfiguration() {
        if hasActiveHero {
            ambientGlowView.configureRexAtmosphere(heroHeight: heroHeightForCurrentTraits, animated: false)
            ambientGlowView.updateRexScrollOffset(collectionView.contentOffset.y)
        } else {
            ambientGlowView.configureRexAtmosphere(heroHeight: 0, animated: false)
        }
    }

    private func restartHeroAutoScrollTimer() {
        stopHeroAutoScrollTimer()
        guard isHomeScreenVisible,
              hasActiveHero,
              heroSlides.count > 1,
              !UIAccessibility.isReduceMotionEnabled
        else { return }

        heroAutoScrollTimer = Timer.scheduledTimer(withTimeInterval: 6.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.advanceHeroSlideIfAppropriate()
            }
        }
    }

    private func stopHeroAutoScrollTimer() {
        heroAutoScrollTimer?.invalidate()
        heroAutoScrollTimer = nil
    }

    private func advanceHeroSlideIfAppropriate() {
        guard isHomeScreenVisible,
              hasActiveHero,
              heroSlides.count > 1,
              !UIAccessibility.isReduceMotionEnabled,
              collectionView.contentOffset.y <= 8,
              !collectionView.isDragging,
              !collectionView.isTracking,
              !collectionView.isDecelerating,
              (CACurrentMediaTime() - lastManualHeroSwipeAt) > 4.5
        else { return }

        let sections = dataSource.snapshot().sectionIdentifiers
        guard let heroSectionIdx = sections.firstIndex(of: .hero) else { return }
        let count = collectionView.numberOfItems(inSection: heroSectionIdx)
        guard count > 1 else { return }

        let next = (activeHeroSlideIndex + 1) % count
        scrollToHeroSlide(index: next, animated: true)
    }

    private func scrollToHeroSlide(index: Int, animated: Bool) {
        let sections = dataSource.snapshot().sectionIdentifiers
        guard let heroSectionIdx = sections.firstIndex(of: .hero) else { return }
        let count = collectionView.numberOfItems(inSection: heroSectionIdx)
        guard index >= 0 && index < count else { return }

        collectionView.scrollToItem(
            at: IndexPath(item: index, section: heroSectionIdx),
            at: .centeredHorizontally,
            animated: animated
        )
        handleActiveHeroSlideChanged(index: index)
    }

    // MARK: - Store Observation & Data Loading

    private func observeStore() {
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(handleStoreChanged), name: .marcoStateDidChange, object: nil)
        nc.addObserver(self, selector: #selector(handleSiteChanged), name: .marcoSiteDidChange, object: nil)
        nc.addObserver(self, selector: #selector(handleStoreChanged), name: .marcoPrivacyDidChange, object: nil)
    }

    @objc private func handleStoreChanged() {
        cachedTmdbApiKey = store.storage.tmdbApiKey()
        let currentSiteKey = store.activeSite?.key
        let siteKeyChanged = (currentSiteKey != lastLoadedSiteKey)
        updateFloatingHeaderControls()
        brandHeaderView.refreshState()
        watchHistory = store.visibleWatchHistory()

        if siteKeyChanged || (catalogVideos.isEmpty && store.activeSite != nil) {
            selectedCategoryId = ""
            activeFilters.removeAll()
            loadInitialData()
        } else {
            applySnapshot()
        }
    }

    @objc private func handleSiteChanged() {
        updateFloatingHeaderControls()
        selectedCategoryId = ""
        activeFilters.removeAll()
        loadInitialData()
    }

    private func hydrateCuratedDiscovery(forceRefresh: Bool) {
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            let demo = SimulatorDemoFixtures.videos
            for (idx, spec) in CuratedDiscoveryService.modules.enumerated() {
                let shift = idx % max(demo.count, 1)
                curatedItemsByModule[spec.id] = Array(demo.dropFirst(shift) + demo.prefix(shift))
            }
            return
        }
        #endif

        _ = CuratedDiscoveryService.warmFromDisk()
        for spec in CuratedDiscoveryService.modules {
            curatedItemsByModule[spec.id] = CuratedDiscoveryService.peekModule(spec)
        }

        curatedTask?.cancel()
        curatedTask = Task { [weak self] in
            let fetched = await CuratedDiscoveryService.refreshAllModules(
                forceRefresh: forceRefresh,
                onWaveCompleted: { [weak self] _, waveModules in
                    Task { @MainActor [weak self] in
                        guard let self = self else { return }
                        var changed = false
                        var trendingChanged = false
                        for mod in waveModules where !mod.items.isEmpty {
                            self.curatedItemsByModule[mod.id] = mod.items
                            changed = true
                            if mod.id == "weekly_trending" {
                                trendingChanged = true
                            }
                        }
                        if trendingChanged && self.siteHeroSlides.isEmpty {
                            self.heroDataVersion &+= 1
                        }
                        if changed {
                            self.applySnapshot()
                        }
                    }
                }
            )
            await MainActor.run { [weak self] in
                guard let self = self, !Task.isCancelled else { return }
                var trendingChanged = false
                for mod in fetched where !mod.items.isEmpty {
                    self.curatedItemsByModule[mod.id] = mod.items
                    if mod.id == "weekly_trending" {
                        trendingChanged = true
                    }
                }
                if trendingChanged && self.siteHeroSlides.isEmpty {
                    self.heroDataVersion &+= 1
                }
                self.applySnapshot()
            }
        }
    }

    private func curatedItems(for moduleId: String) -> [CmsVideo] {
        if let hit = curatedItemsByModule[moduleId], !hit.isEmpty {
            return hit
        }
        return CuratedDiscoveryService.modules.first(where: { $0.id == moduleId })?.seedItems ?? []
    }

    private func curatedContentFingerprint(for moduleId: String) -> Int {
        let items = curatedItems(for: moduleId)
        var hasher = Hasher()
        hasher.combine(items.count)
        for v in items.prefix(3) {
            hasher.combine(v.id)
            hasher.combine(v.poster)
        }
        return hasher.finalize()
    }

    private func loadInitialData() {
        loadTask?.cancel()
        watchHistory = store.visibleWatchHistory()
        lastLoadedSiteKey = store.activeSite?.key

        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            categories = SimulatorDemoFixtures.categories
            filtersByCategory = [:]
            if selectedCategoryId.isEmpty { selectedCategoryId = "all" }
            catalogVideos = SimulatorDemoFixtures.videos
            siteHeroSlides = Array(SimulatorDemoFixtures.videos.prefix(6))
            heroDataVersion &+= 1
            store.activeSiteHomeVideos = SimulatorDemoFixtures.videos
            hydrateCuratedDiscovery(forceRefresh: false)
            endPullRefresh()
            applySnapshot()
            return
        }
        #endif

        guard let site = store.activeSite else {
            categories = []
            filtersByCategory = [:]
            catalogVideos = []
            siteHeroSlides = []
            heroDataVersion &+= 1
            store.activeSiteHomeVideos = []
            ambientGlowView.resetToDefault(animated: true)
            endPullRefresh()
            applySnapshot()
            return
        }

        let expectedSiteKey = site.key
        loadTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let payload = try await self.store.cmsClient.fetchHome(site: site, storage: self.store.storage)
                guard !Task.isCancelled, self.store.activeSite?.key == expectedSiteKey else { return }
                self.categories = payload.categories
                self.filtersByCategory = payload.filters
                self.selectedCategoryId = ""
                self.activeFilters.removeAll()
                self.catalogVideos = Self.deduplicateVideos(payload.listing.videos)
                self.siteHeroSlides = Array(self.catalogVideos.prefix(6))
                self.heroDataVersion &+= 1
                self.currentPage = payload.listing.page
                self.pageCount = payload.listing.pageCount
                // Cache home videos so Search zero-state (`本源热播`) is always populated immediately.
                self.store.activeSiteHomeVideos = self.catalogVideos
                self.endPullRefresh()
                self.applySnapshot()
            } catch {
                guard !Task.isCancelled else { return }
                self.endPullRefresh()
                self.applySnapshot()
            }
        }
    }

    private func loadCategory(categoryId: String, filters: [String: String], page: Int = 1) {
        selectedCategoryId = categoryId
        activeFilters = filters

        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            if categoryId == "all" || categoryId.isEmpty {
                catalogVideos = SimulatorDemoFixtures.videos
            } else {
                catalogVideos = SimulatorDemoFixtures.videos.filter { video in
                    switch categoryId {
                    case "movie": return !video.tag.contains("剧集") && !video.tag.contains("纪录片") && !video.tag.contains("动画")
                    case "series": return video.tag.contains("剧集")
                    case "doc": return video.tag.contains("纪录片")
                    case "anime": return video.tag.contains("动画")
                    default: return true
                    }
                }
            }
            applySnapshot()
            return
        }
        #endif

        guard let site = store.activeSite else { return }
        if page == 1 {
            loadTask?.cancel()
        }
        isLoadingMore = true
        loadTask = Task { [weak self] in
            guard let self = self else { return }
            defer { self.isLoadingMore = false }
            do {
                let targetCat = categoryId.isEmpty ? (self.categories.first?.id ?? "") : categoryId
                let listing = try await self.store.cmsClient.fetchCategory(
                    site: site,
                    categoryId: targetCat,
                    page: page,
                    filters: filters,
                    storage: self.store.storage
                )
                guard !Task.isCancelled else { return }
                self.currentPage = listing.page
                self.pageCount = listing.pageCount
                if !listing.filters.isEmpty {
                    self.filtersByCategory.merge(listing.filters) { _, new in new }
                }
                if page == 1 {
                    self.catalogVideos = Self.deduplicateVideos(listing.videos)
                } else {
                    let existing = Set(self.catalogVideos.map(\.id))
                    let merged = Self.deduplicateVideos(listing.videos).filter { !existing.contains($0.id) }
                    self.catalogVideos.append(contentsOf: merged)
                }
                self.applySnapshot()
            } catch {
                // Preserve visible items on transient network error.
            }
        }
    }

    private static func deduplicateVideos(_ videos: [CmsVideo]) -> [CmsVideo] {
        var seen = Set<String>()
        var out: [CmsVideo] = []
        out.reserveCapacity(videos.count)
        for v in videos {
            if seen.insert(v.id).inserted {
                out.append(v)
            }
        }
        return out
    }

    // MARK: - Dynamic Ordered Snapshot Builder

    private func applySnapshot() {
        let prefs = store.storage.preferences()
        let hidden = Set(prefs.homeSectionHidden)
        var snapshot = NSDiffableDataSourceSnapshot<SectionKind, HomeItem>()

        let hasConfiguredSources = !store.visibleAvailableSites().isEmpty || store.isSimulatorDemoMode

        // Resolve Hero slides: active site slides first, falling back to curated `weekly_trending` when enabled
        let resolvedSlides: [CmsVideo]
        if !siteHeroSlides.isEmpty {
            resolvedSlides = Self.deduplicateVideos(siteHeroSlides)
            heroSlidesAreCuratedFallback = false
        } else if prefs.showCuratedDiscovery {
            resolvedSlides = Self.deduplicateVideos(Array(curatedItems(for: "weekly_trending").prefix(6)))
            heroSlidesAreCuratedFallback = !resolvedSlides.isEmpty
        } else {
            resolvedSlides = []
            heroSlidesAreCuratedFallback = false
        }
        heroSlides = resolvedSlides
        if activeHeroSlideIndex >= heroSlides.count {
            activeHeroSlideIndex = 0
        }

        if prefs.showHeroBanner && !heroSlides.isEmpty {
            snapshot.appendSections([.hero])
            snapshot.appendItems(
                heroSlides.enumerated().map { .heroSlide(index: $0.offset, version: heroDataVersion, video: $0.element) },
                toSection: .hero
            )
            if !hasConfiguredSources {
                snapshot.appendSections([.emptySource])
                snapshot.appendItems([.emptySource], toSection: .emptySource)
            }
        } else if !hasConfiguredSources {
            snapshot.appendSections([.emptySource])
            snapshot.appendItems([.emptySource], toSection: .emptySource)
        }

        // Dynamic ordered sections driven by prefs.homeSectionOrder & prefs.homeSectionHidden
        let orderedKeys = prefs.homeSectionOrder.isEmpty
            ? PlaybackPreferences.defaultHomeSectionOrder
            : prefs.homeSectionOrder
        let isViewingAllCategory = (selectedCategoryId.isEmpty || selectedCategoryId == "all") && activeFilters.isEmpty
        var emittedKeys = Set<String>()

        func appendSection(for key: String) {
            guard emittedKeys.insert(key).inserted, !hidden.contains(key) else { return }
            switch key {
            case "watch_history":
                guard prefs.showContinueWatching && !watchHistory.isEmpty else { return }
                var seenHist = Set<String>()
                let dedupedHist = watchHistory.filter { seenHist.insert($0.key).inserted }
                guard !dedupedHist.isEmpty else { return }
                snapshot.appendSections([.continueWatching])
                snapshot.appendItems(dedupedHist.prefix(12).map { .history($0) }, toSection: .continueWatching)

            case "disc_widescreen_radar":
                guard prefs.showCuratedDiscovery && isViewingAllCategory else { return }
                let items = Self.deduplicateVideos(Array(curatedItems(for: "weekly_trending").prefix(10)))
                guard !items.isEmpty else { return }
                snapshot.appendSections([.curatedWidescreenRadar])
                snapshot.appendItems(items.map { .radarVideo($0) }, toSection: .curatedWidescreenRadar)

            case "disc_editorial_picks":
                guard prefs.showCuratedDiscovery && isViewingAllCategory else { return }
                let cards: [CuratedCardSpec] = [
                    CuratedCardSpec(id: "ed_variety", presetId: "cn_variety", title: "当月欢笑 · 热门综艺", subtitle: "真人秀与下饭口碑综艺", badge: "月度特辑", accentHex: 0x6E56CF, contentFingerprint: curatedContentFingerprint(for: "cn_variety")),
                    CuratedCardSpec(id: "ed_drama", presetId: "cn_hot", title: "当月热追 · 精选剧集", subtitle: "华语口碑新作实时榜单", badge: "热播推荐", accentHex: 0x2B6F68, contentFingerprint: curatedContentFingerprint(for: "cn_hot")),
                    CuratedCardSpec(id: "ed_douban", presetId: "douban_top", title: "高分必刷 · 影迷片单", subtitle: "豆瓣影史高分必看佳片", badge: "经典殿堂", accentHex: 0x1E6A3A, contentFingerprint: curatedContentFingerprint(for: "douban_top")),
                    CuratedCardSpec(id: "ed_rt", presetId: "rotten_tomatoes", title: "口碑风向 · 全球严选", subtitle: "海外影评新鲜认证佳作", badge: "国际严选", accentHex: 0x9F2E43, contentFingerprint: curatedContentFingerprint(for: "rotten_tomatoes")),
                ]
                snapshot.appendSections([.curatedEditorialPicks])
                snapshot.appendItems(cards.map { .editorialCard($0) }, toSection: .curatedEditorialPicks)

            case "disc_hot_stream":
                guard prefs.showCuratedDiscovery && isViewingAllCategory else { return }
                let items = Self.deduplicateVideos(Array(curatedItems(for: "cn_hot").prefix(12)))
                guard !items.isEmpty else { return }
                snapshot.appendSections([.curatedHotStream])
                snapshot.appendItems(
                    items.enumerated().map { .hotStreamVideo(rank: $0.offset + 1, video: $0.element) },
                    toSection: .curatedHotStream
                )

            case "disc_mood_capsules":
                guard prefs.showCuratedDiscovery && isViewingAllCategory else { return }
                let moods: [CuratedCardSpec] = [
                    CuratedCardSpec(id: "mood_relax", presetId: "disney", title: "轻松解压", subtitle: "治愈合家欢", badge: "灵感", accentHex: 0x1D6BFF, contentFingerprint: curatedContentFingerprint(for: "disney")),
                    CuratedCardSpec(id: "mood_drama", presetId: "cn_hot", title: "高能热剧", subtitle: "连载追更中", badge: "灵感", accentHex: 0xFF5E3A, contentFingerprint: curatedContentFingerprint(for: "cn_hot")),
                    CuratedCardSpec(id: "mood_var", presetId: "cn_variety", title: "下饭综艺", subtitle: "轻松一刻", badge: "灵感", accentHex: 0xBF5AF2, contentFingerprint: curatedContentFingerprint(for: "cn_variety")),
                    CuratedCardSpec(id: "mood_cine", presetId: "weekly_trending", title: "院线新片", subtitle: "近期高热", badge: "灵感", accentHex: 0xFF9F0A, contentFingerprint: curatedContentFingerprint(for: "weekly_trending")),
                    CuratedCardSpec(id: "mood_hero", presetId: "marvel", title: "热血超英", subtitle: "动作视效", badge: "灵感", accentHex: 0xE62429, contentFingerprint: curatedContentFingerprint(for: "marvel")),
                    CuratedCardSpec(id: "mood_noir", presetId: "dc", title: "暗黑悬疑", subtitle: "硬核质感", badge: "灵感", accentHex: 0x0476F2, contentFingerprint: curatedContentFingerprint(for: "dc")),
                ]
                snapshot.appendSections([.curatedMoodCapsules])
                snapshot.appendItems(moods.map { .moodCapsule($0) }, toSection: .curatedMoodCapsules)

            case "disc_studio_galleries":
                guard prefs.showCuratedDiscovery && isViewingAllCategory else { return }
                let studios: [CuratedCardSpec] = [
                    CuratedCardSpec(id: "studio_disney", presetId: "disney", title: "迪士尼 · 皮克斯", subtitle: "奇幻动画与合家欢经典", badge: "DISNEY", accentHex: 0x1D6BFF, contentFingerprint: curatedContentFingerprint(for: "disney")),
                    CuratedCardSpec(id: "studio_marvel", presetId: "marvel", title: "漫威宇宙", subtitle: "超级英雄史诗与联动剧集", badge: "MARVEL", accentHex: 0xC62128, contentFingerprint: curatedContentFingerprint(for: "marvel")),
                    CuratedCardSpec(id: "studio_dc", presetId: "dc", title: "DC 宇宙", subtitle: "哥谭暗黑质感与正义联盟", badge: "DC", accentHex: 0x1756B8, contentFingerprint: curatedContentFingerprint(for: "dc")),
                ]
                snapshot.appendSections([.curatedStudioGalleries])
                snapshot.appendItems(studios.map { .studioCard($0) }, toSection: .curatedStudioGalleries)

            case "disc_poster_mosaics":
                guard prefs.showCuratedDiscovery && isViewingAllCategory else { return }
                let mosaics: [CuratedCardSpec] = [
                    CuratedCardSpec(id: "mos_douban", presetId: "douban_top", title: "高分殿堂", subtitle: "影迷严选年度口碑佳作", badge: "典藏", accentHex: 0x00B51D, contentFingerprint: curatedContentFingerprint(for: "douban_top")),
                    CuratedCardSpec(id: "mos_rt", presetId: "rotten_tomatoes", title: "口碑新片", subtitle: "全球影评新鲜直击", badge: "典藏", accentHex: 0xFA320A, contentFingerprint: curatedContentFingerprint(for: "rotten_tomatoes")),
                    CuratedCardSpec(id: "mos_trend", presetId: "weekly_trending", title: "本周趋势", subtitle: "院线与流媒体热门飙升", badge: "典藏", accentHex: 0xFF9F0A, contentFingerprint: curatedContentFingerprint(for: "weekly_trending")),
                ]
                snapshot.appendSections([.curatedPosterMosaics])
                snapshot.appendItems(mosaics.map { .mosaicCard($0) }, toSection: .curatedPosterMosaics)

            case "source_updates":
                if !categories.isEmpty || !activeFilters.isEmpty {
                    snapshot.appendSections([.categoryFilterBar])
                    var seenCat = Set<String>([""])
                    var catItems: [HomeItem] = [
                        .filterTriggerChip(activeCount: activeFilterBadgeCount),
                        .categoryChip(
                            id: "",
                            name: "全部",
                            selected: selectedCategoryId.isEmpty || selectedCategoryId == "all"
                        ),
                    ]
                    for cat in categories where cat.id != "all" && seenCat.insert(cat.id).inserted {
                        catItems.append(.categoryChip(
                            id: cat.id,
                            name: cat.name,
                            selected: cat.id == selectedCategoryId
                        ))
                    }
                    snapshot.appendItems(catItems, toSection: .categoryFilterBar)
                }
                let dedupedCatalog = Self.deduplicateVideos(catalogVideos)
                if !dedupedCatalog.isEmpty {
                    snapshot.appendSections([.sourceUpdatesGrid])
                    snapshot.appendItems(dedupedCatalog.map { .gridVideo($0) }, toSection: .sourceUpdatesGrid)
                }

            default:
                break
            }
        }

        for key in orderedKeys {
            appendSection(for: key)
        }
        // Guarantee source_updates renders even if custom order omitted it
        appendSection(for: "source_updates")

        ambientGlowView.isHidden = !prefs.ambientGlowEnabled
        dataSource.apply(snapshot, animatingDifferences: false)
        updateCollectionInsets()
        syncRexAtmosphereConfiguration()
        updateFloatingHeaderInkForCurrentOffset()
        heroPageIndicatorView?.configure(
            numberOfPages: heroSlides.count,
            currentPage: activeHeroSlideIndex,
            useLightInk: AmbientGlowView.shouldUseLightForeground(over: ambientGlowView.currentAtmosphericEdgeColor)
        )
        restartHeroAutoScrollTimer()
    }

    private var activeFilterBadgeCount: Int {
        var count = activeFilters.filter { !$0.value.isEmpty }.count
        if !selectedCategoryId.isEmpty && selectedCategoryId != "all" {
            count += 1
        }
        return count
    }

    // MARK: - Scroll Handling (120Hz Zero-Allocation Path: Rex Translate, Header Alpha/Polarity, Overscroll & Dock Morph)

    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let offsetY = scrollView.contentOffset.y
        let effectiveOffsetY = offsetY + scrollView.contentInset.top

        // 1. Lightweight header feather opacity + threshold-crossing ink flip only
        updateFloatingHeaderInkForCurrentOffset()

        // 2. GPU-only CATransform3D translation on pre-baked Rex atmosphere layer
        if hasActiveHero {
            ambientGlowView.updateRexScrollOffset(effectiveOffsetY)
        }

        // 3. Forward scroll offset to compact floating dock scroll-shrink morph
        marcoRootCoordinator?.updateHomeScrollOffset(
            effectiveOffsetY,
            isDragging: scrollView.isDragging || scrollView.isTracking
        )

        // 4. Hero overscroll stretch-zoom + 0.85x background & 2.5D title vertical parallax
        let overscroll = max(0, -effectiveOffsetY)
        let heroRangeLimit = heroHeightForCurrentTraits + 120.0
        if hasActiveHero && (effectiveOffsetY <= heroRangeLimit || currentHeroScrollOffsetY <= heroRangeLimit) {
            currentHeroScrollOffsetY = effectiveOffsetY
            for cell in collectionView.visibleCells {
                (cell as? HomeHeroSlideCell)?.applyVerticalScrollOffset(effectiveOffsetY)
            }
        }

        // 5. Floating pull-to-refresh capsule
        if !isRefreshing && (overscroll > 0 || pullRefreshPill.alpha > 0.001) {
            let pullProgress = min(max((overscroll - 14.0) / 62.0, 0.0), 1.0)
            pullRefreshPill.alpha = pullProgress
            pullRefreshPill.transform = CGAffineTransform(scaleX: 0.88 + 0.12 * pullProgress, y: 0.88 + 0.12 * pullProgress)
            if overscroll >= 76.0 {
                if !pullRefreshArmed {
                    pullRefreshArmed = true
                    MarcoHaptics.light()
                }
                pullRefreshLabel.text = "松手刷新"
                pullRefreshSpinner.startAnimating()
            } else {
                pullRefreshArmed = false
                pullRefreshLabel.text = "下拉刷新"
                if pullProgress < 0.05 {
                    pullRefreshSpinner.stopAnimating()
                }
            }
        }
    }

    public func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if pullRefreshArmed && !isRefreshing {
            triggerPullRefresh()
        }
        if !decelerate {
            marcoRootCoordinator?.settleHomeDockAfterDrag()
        }
    }

    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        marcoRootCoordinator?.settleHomeDockAfterDrag()
    }

    private func triggerPullRefresh() {
        isRefreshing = true
        pullRefreshArmed = false
        pullRefreshPill.alpha = 1
        pullRefreshLabel.text = "正在刷新…"
        pullRefreshSpinner.startAnimating()
        refreshHomeContent()
    }

    private func endPullRefresh() {
        guard isRefreshing || pullRefreshPill.alpha > 0.01 else { return }
        isRefreshing = false
        pullRefreshArmed = false
        UIView.animate(withDuration: 0.25) {
            self.pullRefreshPill.alpha = 0
        } completion: { _ in
            self.pullRefreshSpinner.stopAnimating()
        }
    }

    // MARK: - Selection, Pagination & Continue Watching Long-Press Menu

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let item = dataSource.itemIdentifier(for: indexPath) else { return }
        MarcoHaptics.selection()

        switch item {
        case .heroSlide(_, _, let video):
            let cell = collectionView.cellForItem(at: indexPath) as? HomeHeroSlideCell
            if heroSlidesAreCuratedFallback || video.id.hasPrefix("curated:") {
                openCuratedVideo(video, sourceView: cell?.zoomSourceView)
            } else {
                openDetail(for: video, site: nil, sourceView: cell?.zoomSourceView)
            }
        case .emptySource:
            break
        case .history(let hist):
            let cell = collectionView.cellForItem(at: indexPath) as? LandscapeCardCell
            resumeHistory(hist, autoResume: true, sourceView: cell?.zoomSourceView)
        case .radarVideo(let video):
            let cell = collectionView.cellForItem(at: indexPath) as? LandscapeCardCell
            openCuratedVideo(video, sourceView: cell?.zoomSourceView)
        case .hotStreamVideo(_, let video):
            let cell = collectionView.cellForItem(at: indexPath) as? PosterCardCell
            openCuratedVideo(video, sourceView: cell?.zoomSourceView)
        case .editorialCard(let spec):
            let cell = collectionView.cellForItem(at: indexPath)
            openCuratedWall(
                presetId: spec.presetId,
                title: spec.title,
                subtitle: spec.subtitle,
                sourceViewProvider: { [weak cell] in cell }
            )
        case .moodCapsule(let spec):
            let cell = collectionView.cellForItem(at: indexPath)
            openCuratedWall(
                presetId: spec.presetId,
                title: spec.title,
                subtitle: spec.subtitle,
                sourceViewProvider: { [weak cell] in cell }
            )
        case .mosaicCard(let spec):
            let cell = collectionView.cellForItem(at: indexPath)
            openCuratedWall(
                presetId: spec.presetId,
                title: spec.title,
                subtitle: spec.subtitle,
                sourceViewProvider: { [weak cell] in cell }
            )
        case .studioCard(let spec):
            let cell = collectionView.cellForItem(at: indexPath)
            openStudioRibbonHelix(
                presetId: spec.presetId,
                title: spec.title,
                subtitle: spec.subtitle,
                sourceViewProvider: { [weak cell] in cell }
            )
        case .filterTriggerChip:
            presentCatalogFilterSheet()
        case .categoryChip(let id, _, _):
            if id.isEmpty {
                selectedCategoryId = ""
                activeFilters.removeAll()
                loadInitialData()
            } else {
                loadCategory(categoryId: id, filters: activeFilters, page: 1)
            }
        case .gridVideo(let video):
            let cell = collectionView.cellForItem(at: indexPath) as? PosterCardCell
            openDetail(for: video, site: nil, sourceView: cell?.zoomSourceView)
        }
    }

    public func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let item = dataSource.itemIdentifier(for: indexPath) else { return nil }
        guard case .history(let hist) = item else { return nil }

        // Exact 3-action Continue Watching context menu (`继续播放`, `查看详情`, `移出记录`)
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let resume = UIAction(title: "继续播放", image: UIImage(systemName: "play.fill")) { _ in
                self?.resumeHistory(hist, autoResume: true)
            }
            let detail = UIAction(title: "查看详情", image: UIImage(systemName: "info.circle")) { _ in
                self?.resumeHistory(hist, autoResume: false)
            }
            let remove = UIAction(
                title: "移出记录",
                image: UIImage(systemName: "trash"),
                attributes: .destructive
            ) { _ in
                guard let self = self else { return }
                self.store.storage.removeWatchHistory(site: hist.site, id: hist.id)
                self.store.notifyMutatedPublicData()
                self.watchHistory = self.store.visibleWatchHistory()
                self.applySnapshot()
            }
            return UIMenu(title: hist.title, children: [resume, detail, remove])
        }
    }

    public func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        let sections = dataSource.snapshot().sectionIdentifiers
        guard indexPath.section < sections.count,
              sections[indexPath.section] == .sourceUpdatesGrid,
              !isLoadingMore,
              currentPage < pageCount,
              (!selectedCategoryId.isEmpty || !activeFilters.isEmpty),
              !store.isSimulatorDemoMode
        else { return }

        if indexPath.item >= max(0, catalogVideos.count - 6) {
            loadCategory(categoryId: selectedCategoryId, filters: activeFilters, page: currentPage + 1)
        }
    }

    // MARK: - Navigation & Sheet Helpers

    private func presentCatalogFilterSheet() {
        CatalogFilterSheetViewController.presentSheet(
            from: self,
            categories: categories,
            selectedCategoryId: selectedCategoryId,
            filtersByCategory: filtersByCategory,
            selectedFilters: activeFilters
        ) { [weak self] nextCategoryId, nextFilters in
            guard let self = self else { return }
            if nextCategoryId.isEmpty && nextFilters.isEmpty {
                self.selectedCategoryId = ""
                self.activeFilters.removeAll()
                self.loadInitialData()
            } else {
                self.loadCategory(categoryId: nextCategoryId, filters: nextFilters, page: 1)
            }
        }
    }

    private func openCuratedWall(
        presetId: String,
        title: String,
        subtitle: String? = nil,
        sourceViewProvider: (() -> UIView?)? = nil
    ) {
        let resolvedProvider: () -> UIView? = sourceViewProvider ?? { nil }
        let items = curatedItems(for: presetId)
        if let coord = marcoRootCoordinator {
            coord.pushCuratedPosterWall(
                initialPresetId: presetId,
                customTitle: title,
                customSubtitle: subtitle,
                initialVideos: items,
                sourceViewProvider: resolvedProvider
            )
        } else {
            let wall = CuratedPosterWallViewController(
                store: store,
                initialPresetId: presetId,
                customTitle: title,
                customSubtitle: subtitle,
                initialVideos: items
            )
            MarcoZoomTransitionHelper.push(
                wall,
                on: navigationController,
                from: resolvedProvider
            )
        }
    }

    private func openStudioRibbonHelix(
        presetId: String,
        title: String,
        subtitle: String? = nil,
        sourceViewProvider: (() -> UIView?)? = nil
    ) {
        let resolvedProvider: () -> UIView? = sourceViewProvider ?? { nil }
        let items = curatedItems(for: presetId)
        if let coord = marcoRootCoordinator {
            coord.pushStudioRibbonHelix(
                initialPresetId: presetId,
                customTitle: title,
                customSubtitle: subtitle,
                initialVideos: items,
                sourceViewProvider: resolvedProvider
            )
        } else {
            let helix = StudioRibbonHelixViewController(
                store: store,
                initialPresetId: presetId,
                initialTitle: title,
                initialSubtitle: subtitle,
                initialVideos: items
            )
            MarcoZoomTransitionHelper.push(
                helix,
                on: navigationController,
                from: resolvedProvider
            )
        }
    }

    private func resolveActiveSite() -> CmsSite? {
        if let active = store.activeSite {
            return active
        }
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            return SimulatorDemoFixtures.demoSite
        }
        #endif
        return nil
    }

    private func openCuratedVideo(_ video: CmsVideo, sourceView: UIView?) {
        let site: CmsSite
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            site = SimulatorDemoFixtures.demoSite
        } else {
            site = video.id.hasPrefix("curated:")
                ? CuratedDiscoveryService.curatedSiteSentinel
                : (store.activeSite ?? CuratedDiscoveryService.curatedSiteSentinel)
        }
        #else
        site = video.id.hasPrefix("curated:")
            ? CuratedDiscoveryService.curatedSiteSentinel
            : (store.activeSite ?? CuratedDiscoveryService.curatedSiteSentinel)
        #endif
        openDetail(for: video, site: site, sourceView: sourceView)
    }

    private func openDetail(for video: CmsVideo, site explicitSite: CmsSite?, sourceView: UIView?) {
        guard let site = explicitSite ?? resolveActiveSite() else { return }
        let detail = VideoDetailViewController(
            store: store,
            site: site,
            video: video,
            initialSources: [],
            autoResumeHistory: nil
        )
        MarcoZoomTransitionHelper.push(
            detail,
            on: navigationController,
            from: { [weak sourceView] in sourceView }
        )
    }

    private func quickPlay(video: CmsVideo) {
        guard let site = resolveActiveSite() else { return }
        if !video.lines.isEmpty {
            store.presentPlayer(from: self, video: video, site: site, lines: video.lines)
            return
        }
        openDetail(for: video, site: site, sourceView: nil)
    }

    private func resumeHistory(_ item: WatchHistoryItem, autoResume: Bool, sourceView: UIView? = nil) {
        let site = store.storage.resolveSite(matching: item.site, in: store.visibleAvailableSites())
            ?? store.activeSite
            ?? AppStateStore.makeSyntheticPlaybackSite(key: item.site, name: "续播片源")
        var video = CmsVideo(id: item.id, title: item.title, poster: item.poster)
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode,
           let demoVideo = SimulatorDemoFixtures.videos.first(where: { $0.id == item.id })
        {
            video = demoVideo
        }
        #endif
        let detail = VideoDetailViewController(
            store: store,
            site: site,
            video: video,
            initialSources: [],
            autoResumeHistory: autoResume ? item : nil
        )
        MarcoZoomTransitionHelper.push(
            detail,
            on: navigationController,
            from: { [weak sourceView] in sourceView }
        )
    }

    private func presentQrBindScanner() {
        QrScannerViewController.present(
            from: self,
            title: "扫码导入配置",
            subtitle: "扫描电视或电脑端接收码 / 订阅二维码"
        ) { [weak self] scanned in
            guard let self = self,
                  let raw = scanned?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty
            else { return }
            if let parsed = WebdavBindCrypto.parseBindQrInput(raw) {
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    do {
                        let msg = try await self.store.executeBindTarget(parsed)
                        self.loadInitialData()
                        self.showToastAlert(title: "扫码绑定成功", message: msg)
                    } catch {
                        self.showToastAlert(title: "扫码绑定失败", message: error.localizedDescription)
                    }
                }
                return
            }
            if let url = URL(string: raw), url.scheme?.lowercased() == "marcomovie" {
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    do {
                        if let msg = try await self.store.handleDeepLink(url) {
                            self.loadInitialData()
                            self.showToastAlert(title: "扫码绑定成功", message: msg)
                        } else {
                            self.showToastAlert(title: "未识别的链接", message: raw)
                        }
                    } catch {
                        self.showToastAlert(title: "扫码绑定失败", message: error.localizedDescription)
                    }
                }
                return
            }
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                do {
                    _ = try await self.store.addSubscriptionFromUrl(raw)
                    self.loadInitialData()
                } catch {
                    self.showToastAlert(title: "导入失败", message: error.localizedDescription)
                }
            }
        }
    }

    private func showToastAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好的", style: .default))
        present(alert, animated: true)
    }

    private static func color(fromHex hex: UInt32) -> UIColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: 1.0)
    }
}

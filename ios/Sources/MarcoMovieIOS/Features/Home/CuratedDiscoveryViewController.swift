// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — V4 Differentiated Curated Discovery Showcase
// (Immersive Floating Glass Buttons + Scrollable Editorial Header + 4 Differentiated Native Layouts + One-Tap 3D Helix)

import MarcoIOSCore
import UIKit

/// Backwards-compatible alias preserved for existing routes and simulator verification tests.
public typealias CuratedDiscoveryViewController = CuratedPosterWallViewController

// MARK: - Zoom Source Protocol for Custom Curated Cells

private protocol CuratedZoomableCell: AnyObject {
    var zoomSourceView: UIView { get }
}

// MARK: - Scrollable Editorial Header Cell (Replaces Fixed Top Header Bar)

private final class CuratedScrollableHeaderCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedScrollableHeaderCell"

    private let eyebrowContainer = UIView()
    private let eyebrowDot = UIView()
    private let eyebrowLabel = UILabel()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let actionRow = UIStackView()
    private let helixPill = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let helixStack = UIStackView()
    private let helixIconView = UIImageView()
    private let helixLabel = UILabel()
    private let helixChevronView = UIImageView()
    private let countLabel = UILabel()

    var onLaunchHelix: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        contentView.backgroundColor = .clear

        // Centered subtle category pill aligned with the 40x40 floating left/right buttons (safe >= 60pt side clearance)
        eyebrowContainer.translatesAutoresizingMaskIntoConstraints = false
        eyebrowContainer.backgroundColor = MarcoColors.subtleFill
        eyebrowContainer.applyContinuousCorners(13)
        eyebrowContainer.applyHairlineBorder()
        contentView.addSubview(eyebrowContainer)

        eyebrowDot.translatesAutoresizingMaskIntoConstraints = false
        eyebrowDot.layer.cornerRadius = 3.5
        eyebrowDot.clipsToBounds = true
        eyebrowContainer.addSubview(eyebrowDot)

        eyebrowLabel.translatesAutoresizingMaskIntoConstraints = false
        eyebrowLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .semibold)
        eyebrowLabel.textColor = MarcoColors.secondaryText
        eyebrowLabel.numberOfLines = 1
        eyebrowContainer.addSubview(eyebrowLabel)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 28, weight: .bold)
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        contentView.addSubview(titleLabel)

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = MarcoTypography.cardSubtitle
        subtitleLabel.textColor = MarcoColors.secondaryText
        subtitleLabel.numberOfLines = 2
        subtitleLabel.lineBreakMode = .byTruncatingTail
        contentView.addSubview(subtitleLabel)

        actionRow.translatesAutoresizingMaskIntoConstraints = false
        actionRow.axis = .horizontal
        actionRow.alignment = .center
        actionRow.spacing = 12
        contentView.addSubview(actionRow)

        helixPill.translatesAutoresizingMaskIntoConstraints = false
        helixPill.isAccessibilityElement = true
        helixPill.accessibilityTraits = .button
        helixPill.accessibilityLabel = "进入 3D 螺旋画廊"
        helixPill.accessibilityIdentifier = "marco.curated.helix_entry"
        let helixTap = UITapGestureRecognizer(target: self, action: #selector(handleHelixTap))
        helixPill.addGestureRecognizer(helixTap)
        helixPill.addInteraction(UIPointerInteraction(delegate: self))

        helixStack.translatesAutoresizingMaskIntoConstraints = false
        helixStack.axis = .horizontal
        helixStack.alignment = .center
        helixStack.spacing = 6
        helixStack.isUserInteractionEnabled = false
        helixPill.contentView.addSubview(helixStack)

        helixIconView.translatesAutoresizingMaskIntoConstraints = false
        helixIconView.image = MarcoSymbols.image("sparkles", pointSize: 12.5, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        helixIconView.contentMode = .scaleAspectFit

        helixLabel.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        helixLabel.textColor = MarcoColors.primaryText
        helixLabel.text = "3D 螺旋画廊"
        helixLabel.numberOfLines = 1
        helixLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        helixChevronView.translatesAutoresizingMaskIntoConstraints = false
        helixChevronView.image = MarcoSymbols.image("chevron.right", pointSize: 11, weight: .bold)?
            .withRenderingMode(.alwaysTemplate)
        helixChevronView.tintColor = MarcoColors.secondaryText
        helixChevronView.contentMode = .scaleAspectFit

        helixStack.addArrangedSubview(helixIconView)
        helixStack.addArrangedSubview(helixLabel)
        helixStack.addArrangedSubview(helixChevronView)

        countLabel.font = MarcoTypography.monospacedDigits(size: 12.5, weight: .medium, textStyle: .footnote)
        countLabel.textColor = MarcoColors.tertiaryText
        countLabel.numberOfLines = 1

        actionRow.addArrangedSubview(helixPill)
        actionRow.addArrangedSubview(countLabel)

        NSLayoutConstraint.activate([
            eyebrowContainer.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            eyebrowContainer.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 7),
            eyebrowContainer.heightAnchor.constraint(equalToConstant: 26),
            eyebrowContainer.leadingAnchor.constraint(greaterThanOrEqualTo: contentView.leadingAnchor, constant: 56),
            eyebrowContainer.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -56),

            eyebrowDot.leadingAnchor.constraint(equalTo: eyebrowContainer.leadingAnchor, constant: 10),
            eyebrowDot.centerYAnchor.constraint(equalTo: eyebrowContainer.centerYAnchor),
            eyebrowDot.widthAnchor.constraint(equalToConstant: 7),
            eyebrowDot.heightAnchor.constraint(equalToConstant: 7),

            eyebrowLabel.leadingAnchor.constraint(equalTo: eyebrowDot.trailingAnchor, constant: 6),
            eyebrowLabel.trailingAnchor.constraint(equalTo: eyebrowContainer.trailingAnchor, constant: -11),
            eyebrowLabel.centerYAnchor.constraint(equalTo: eyebrowContainer.centerYAnchor),

            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 52),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),

            actionRow.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 12),
            actionRow.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            actionRow.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor),
            actionRow.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),

            helixPill.heightAnchor.constraint(equalToConstant: 34),
            helixIconView.widthAnchor.constraint(equalToConstant: 14),
            helixIconView.heightAnchor.constraint(equalToConstant: 14),
            helixChevronView.widthAnchor.constraint(equalToConstant: 10),
            helixChevronView.heightAnchor.constraint(equalToConstant: 12),

            helixStack.topAnchor.constraint(equalTo: helixPill.contentView.topAnchor, constant: 6),
            helixStack.bottomAnchor.constraint(equalTo: helixPill.contentView.bottomAnchor, constant: -6),
            helixStack.leadingAnchor.constraint(equalTo: helixPill.contentView.leadingAnchor, constant: 12),
            helixStack.trailingAnchor.constraint(equalTo: helixPill.contentView.trailingAnchor, constant: -11),
        ])
    }

    func configure(
        badge: String,
        title: String,
        subtitle: String,
        accentColor: UIColor,
        itemCount: Int,
        isStudio: Bool,
        onLaunchHelix: @escaping () -> Void
    ) {
        eyebrowDot.backgroundColor = accentColor
        eyebrowLabel.text = badge
        titleLabel.text = title
        subtitleLabel.text = subtitle
        helixIconView.tintColor = accentColor
        helixLabel.text = isStudio ? "进入 3D 螺旋画廊" : "3D 螺旋画廊"
        countLabel.text = itemCount > 0 ? "共 \(itemCount) 部精选" : ""
        self.onLaunchHelix = onLaunchHelix
    }

    @objc private func handleHelixTap() {
        MarcoHaptics.selection()
        onLaunchHelix?()
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: helixPill)))
    }
}

// MARK: - Curated Preset Filter Chip Cell

private final class CuratedPresetChipCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedPresetChipCell"

    private let pill = UIView()
    private let dot = UIView()
    private let studioIcon = UIImageView()
    private let label = UILabel()
    private let stack = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        pill.translatesAutoresizingMaskIntoConstraints = false
        pill.applyContinuousCorners(17)
        contentView.addSubview(pill)

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.spacing = 6
        stack.alignment = .center
        pill.addSubview(stack)

        dot.translatesAutoresizingMaskIntoConstraints = false
        dot.layer.cornerRadius = 3.5
        dot.clipsToBounds = true

        studioIcon.translatesAutoresizingMaskIntoConstraints = false
        studioIcon.image = MarcoSymbols.image("sparkles", pointSize: 10.5, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        studioIcon.contentMode = .scaleAspectFit
        studioIcon.isHidden = true

        label.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        label.numberOfLines = 1

        stack.addArrangedSubview(dot)
        stack.addArrangedSubview(label)
        stack.addArrangedSubview(studioIcon)

        NSLayoutConstraint.activate([
            pill.topAnchor.constraint(equalTo: contentView.topAnchor),
            pill.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            pill.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            pill.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            dot.widthAnchor.constraint(equalToConstant: 7),
            dot.heightAnchor.constraint(equalToConstant: 7),

            studioIcon.widthAnchor.constraint(equalToConstant: 12),
            studioIcon.heightAnchor.constraint(equalToConstant: 12),

            stack.topAnchor.constraint(equalTo: pill.topAnchor, constant: 7),
            stack.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -7),
            stack.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -12),
        ])

        addInteraction(UIPointerInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String, accentColor: UIColor, selected: Bool, isStudio: Bool) {
        label.text = title
        studioIcon.isHidden = !isStudio
        if selected {
            pill.backgroundColor = MarcoColors.primaryActionFill
            label.textColor = MarcoColors.primaryActionForeground
            dot.backgroundColor = accentColor
            studioIcon.tintColor = MarcoColors.primaryActionForeground
            pill.layer.borderWidth = 0
        } else {
            pill.backgroundColor = MarcoColors.subtleFill
            label.textColor = MarcoColors.primaryText
            dot.backgroundColor = accentColor
            studioIcon.tintColor = accentColor
            pill.applyHairlineBorder()
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .highlight(UITargetedPreview(view: pill)))
    }
}

// MARK: - Studio 3D Helix Banner Card Cell

private final class CuratedStudioHelixBannerCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedStudioHelixBannerCell"

    private let gradientCard = MarcoGradientCardView(cornerRadius: 18)
    private let iconBadge = UIView()
    private let iconView = UIImageView()
    private let textStack = UIStackView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let ctaPill = UIView()
    private let ctaLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
        addInteraction(UIPointerInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        gradientCard.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(gradientCard)

        iconBadge.translatesAutoresizingMaskIntoConstraints = false
        iconBadge.backgroundColor = UIColor.white.withAlphaComponent(0.18)
        iconBadge.applyContinuousCorners(14)
        gradientCard.addSubview(iconBadge)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.image = MarcoSymbols.image("sparkles", pointSize: 20, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        iconView.tintColor = .white
        iconView.contentMode = .scaleAspectFit
        iconBadge.addSubview(iconView)

        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.axis = .vertical
        textStack.spacing = 3
        gradientCard.addSubview(textStack)

        titleLabel.font = UIFont.systemFont(ofSize: 16.5, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 1

        subtitleLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .medium)
        subtitleLabel.textColor = UIColor.white.withAlphaComponent(0.84)
        subtitleLabel.numberOfLines = 1

        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(subtitleLabel)

        ctaPill.translatesAutoresizingMaskIntoConstraints = false
        ctaPill.backgroundColor = UIColor.white.withAlphaComponent(0.22)
        ctaPill.applyContinuousCorners(15)
        ctaPill.layer.borderWidth = 0.5
        ctaPill.layer.borderColor = UIColor.white.withAlphaComponent(0.32).cgColor
        gradientCard.addSubview(ctaPill)

        ctaLabel.translatesAutoresizingMaskIntoConstraints = false
        ctaLabel.text = "进入 3D"
        ctaLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .bold)
        ctaLabel.textColor = .white
        ctaLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        ctaPill.addSubview(ctaLabel)

        NSLayoutConstraint.activate([
            gradientCard.topAnchor.constraint(equalTo: contentView.topAnchor),
            gradientCard.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            gradientCard.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            gradientCard.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            iconBadge.leadingAnchor.constraint(equalTo: gradientCard.leadingAnchor, constant: 14),
            iconBadge.centerYAnchor.constraint(equalTo: gradientCard.centerYAnchor),
            iconBadge.widthAnchor.constraint(equalToConstant: 48),
            iconBadge.heightAnchor.constraint(equalToConstant: 48),

            iconView.centerXAnchor.constraint(equalTo: iconBadge.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBadge.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 22),
            iconView.heightAnchor.constraint(equalToConstant: 22),

            textStack.leadingAnchor.constraint(equalTo: iconBadge.trailingAnchor, constant: 12),
            textStack.centerYAnchor.constraint(equalTo: gradientCard.centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: ctaPill.leadingAnchor, constant: -10),

            ctaPill.trailingAnchor.constraint(equalTo: gradientCard.trailingAnchor, constant: -14),
            ctaPill.centerYAnchor.constraint(equalTo: gradientCard.centerYAnchor),
            ctaPill.heightAnchor.constraint(equalToConstant: 30),

            ctaLabel.leadingAnchor.constraint(equalTo: ctaPill.leadingAnchor, constant: 12),
            ctaLabel.trailingAnchor.constraint(equalTo: ctaPill.trailingAnchor, constant: -12),
            ctaLabel.centerYAnchor.constraint(equalTo: ctaPill.centerYAnchor),
        ])
    }

    func configure(title: String, subtitle: String, accentColor: UIColor) {
        gradientCard.configure(tint: accentColor)
        titleLabel.text = "\(title) · 3D 螺旋画廊"
        subtitleLabel.text = subtitle
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: gradientCard)))
    }
}

// MARK: - Layout 1A: Giant 16:9 Spotlight Hero Card Cell (#1 Weekly Trending / Spotlight)

private final class CuratedSpotlightHeroCell: UICollectionViewCell, CuratedZoomableCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedSpotlightHeroCell"

    private let shadowContainer = UIView()
    private let cardContainer = UIView()
    private let artworkImageView = UIImageView()
    private let scrimView = MarcoScrimOverlayView(
        colors: [
            UIColor.black.withAlphaComponent(0.10),
            UIColor.black.withAlphaComponent(0.28),
            UIColor.black.withAlphaComponent(0.86),
        ],
        locations: [0.0, 0.45, 1.0]
    )

    private let crownBadge = UIView()
    private let crownIcon = UIImageView()
    private let crownLabel = UILabel()

    private let titleLabel = UILabel()
    private let metaStack = UIStackView()
    private let ratingPill = UIView()
    private let ratingStar = UIImageView()
    private let ratingLabel = UILabel()
    private let metaLabel = UILabel()

    private let ctaPill = UIView()
    private let ctaIcon = UIImageView()
    private let ctaLabel = UILabel()

    private var imageToken: PosterImageLoadToken?
    private var currentVideoId: String?
    private var lastShadowBounds: CGRect = .zero

    var zoomSourceView: UIView { cardContainer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
        addInteraction(UIPointerInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        contentView.backgroundColor = .clear
        clipsToBounds = false
        contentView.clipsToBounds = false

        shadowContainer.translatesAutoresizingMaskIntoConstraints = false
        shadowContainer.backgroundColor = .clear
        shadowContainer.layer.shadowColor = UIColor.black.cgColor
        shadowContainer.layer.shadowOffset = CGSize(width: 0, height: 10)
        shadowContainer.layer.shadowRadius = 20
        contentView.addSubview(shadowContainer)

        cardContainer.translatesAutoresizingMaskIntoConstraints = false
        cardContainer.backgroundColor = MarcoColors.posterPlaceholderBase
        cardContainer.applyContinuousCorners(MarcoRadii.hero)
        shadowContainer.addSubview(cardContainer)

        artworkImageView.translatesAutoresizingMaskIntoConstraints = false
        artworkImageView.contentMode = .scaleAspectFill
        artworkImageView.clipsToBounds = true
        cardContainer.addSubview(artworkImageView)

        scrimView.translatesAutoresizingMaskIntoConstraints = false
        cardContainer.addSubview(scrimView)

        // #1 Golden Crown Badge
        crownBadge.translatesAutoresizingMaskIntoConstraints = false
        crownBadge.backgroundColor = UIColor(red: 0.94, green: 0.67, blue: 0.12, alpha: 0.94)
        crownBadge.applyContinuousCorners(12)
        cardContainer.addSubview(crownBadge)

        crownIcon.translatesAutoresizingMaskIntoConstraints = false
        crownIcon.image = MarcoSymbols.image("crown.fill", pointSize: 11.5, weight: .bold)?
            .withRenderingMode(.alwaysTemplate)
        crownIcon.tintColor = UIColor(red: 0.12, green: 0.08, blue: 0.02, alpha: 1.0)
        crownIcon.contentMode = .scaleAspectFit
        crownBadge.addSubview(crownIcon)

        crownLabel.translatesAutoresizingMaskIntoConstraints = false
        crownLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .bold)
        crownLabel.textColor = UIColor(red: 0.12, green: 0.08, blue: 0.02, alpha: 1.0)
        crownBadge.addSubview(crownLabel)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 23, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        cardContainer.addSubview(titleLabel)

        metaStack.translatesAutoresizingMaskIntoConstraints = false
        metaStack.axis = .horizontal
        metaStack.alignment = .center
        metaStack.spacing = 8
        cardContainer.addSubview(metaStack)

        ratingPill.translatesAutoresizingMaskIntoConstraints = false
        ratingPill.backgroundColor = UIColor.white.withAlphaComponent(0.18)
        ratingPill.applyContinuousCorners(8)
        ratingPill.layer.borderWidth = 0.5
        ratingPill.layer.borderColor = UIColor.white.withAlphaComponent(0.24).cgColor

        ratingStar.translatesAutoresizingMaskIntoConstraints = false
        ratingStar.image = MarcoSymbols.image("star.fill", pointSize: 10, weight: .semibold, hierarchicalColor: UIColor(red: 1.0, green: 0.80, blue: 0.25, alpha: 1.0))
        ratingStar.contentMode = .scaleAspectFit
        ratingPill.addSubview(ratingStar)

        ratingLabel.translatesAutoresizingMaskIntoConstraints = false
        ratingLabel.font = MarcoTypography.monospacedDigits(size: 11.5, weight: .bold, textStyle: .caption1)
        ratingLabel.textColor = .white
        ratingPill.addSubview(ratingLabel)

        metaLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .medium)
        metaLabel.textColor = UIColor.white.withAlphaComponent(0.86)
        metaLabel.numberOfLines = 1
        metaLabel.lineBreakMode = .byTruncatingTail

        metaStack.addArrangedSubview(ratingPill)
        metaStack.addArrangedSubview(metaLabel)

        // Play / Detail CTA capsule
        ctaPill.translatesAutoresizingMaskIntoConstraints = false
        ctaPill.backgroundColor = .white
        ctaPill.applyContinuousCorners(16)
        cardContainer.addSubview(ctaPill)

        ctaIcon.translatesAutoresizingMaskIntoConstraints = false
        ctaIcon.image = MarcoSymbols.image("play.fill", pointSize: 10.5, weight: .bold)?
            .withRenderingMode(.alwaysTemplate)
        ctaIcon.tintColor = UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1.0)
        ctaIcon.contentMode = .scaleAspectFit
        ctaPill.addSubview(ctaIcon)

        ctaLabel.translatesAutoresizingMaskIntoConstraints = false
        ctaLabel.text = "查看详情"
        ctaLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .bold)
        ctaLabel.textColor = UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1.0)
        ctaLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        ctaPill.addSubview(ctaLabel)

        NSLayoutConstraint.activate([
            shadowContainer.topAnchor.constraint(equalTo: contentView.topAnchor),
            shadowContainer.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            shadowContainer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            shadowContainer.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            cardContainer.topAnchor.constraint(equalTo: shadowContainer.topAnchor),
            cardContainer.leadingAnchor.constraint(equalTo: shadowContainer.leadingAnchor),
            cardContainer.trailingAnchor.constraint(equalTo: shadowContainer.trailingAnchor),
            cardContainer.bottomAnchor.constraint(equalTo: shadowContainer.bottomAnchor),

            artworkImageView.topAnchor.constraint(equalTo: cardContainer.topAnchor),
            artworkImageView.leadingAnchor.constraint(equalTo: cardContainer.leadingAnchor),
            artworkImageView.trailingAnchor.constraint(equalTo: cardContainer.trailingAnchor),
            artworkImageView.bottomAnchor.constraint(equalTo: cardContainer.bottomAnchor),

            scrimView.topAnchor.constraint(equalTo: cardContainer.topAnchor),
            scrimView.leadingAnchor.constraint(equalTo: cardContainer.leadingAnchor),
            scrimView.trailingAnchor.constraint(equalTo: cardContainer.trailingAnchor),
            scrimView.bottomAnchor.constraint(equalTo: cardContainer.bottomAnchor),

            crownBadge.topAnchor.constraint(equalTo: cardContainer.topAnchor, constant: 14),
            crownBadge.leadingAnchor.constraint(equalTo: cardContainer.leadingAnchor, constant: 14),
            crownBadge.heightAnchor.constraint(equalToConstant: 24),

            crownIcon.leadingAnchor.constraint(equalTo: crownBadge.leadingAnchor, constant: 9),
            crownIcon.centerYAnchor.constraint(equalTo: crownBadge.centerYAnchor),
            crownIcon.widthAnchor.constraint(equalToConstant: 13),
            crownIcon.heightAnchor.constraint(equalToConstant: 13),

            crownLabel.leadingAnchor.constraint(equalTo: crownIcon.trailingAnchor, constant: 5),
            crownLabel.trailingAnchor.constraint(equalTo: crownBadge.trailingAnchor, constant: -10),
            crownLabel.centerYAnchor.constraint(equalTo: crownBadge.centerYAnchor),

            ctaPill.trailingAnchor.constraint(equalTo: cardContainer.trailingAnchor, constant: -16),
            ctaPill.bottomAnchor.constraint(equalTo: cardContainer.bottomAnchor, constant: -16),
            ctaPill.heightAnchor.constraint(equalToConstant: 32),

            ctaIcon.leadingAnchor.constraint(equalTo: ctaPill.leadingAnchor, constant: 12),
            ctaIcon.centerYAnchor.constraint(equalTo: ctaPill.centerYAnchor),
            ctaIcon.widthAnchor.constraint(equalToConstant: 11),
            ctaIcon.heightAnchor.constraint(equalToConstant: 11),

            ctaLabel.leadingAnchor.constraint(equalTo: ctaIcon.trailingAnchor, constant: 5),
            ctaLabel.trailingAnchor.constraint(equalTo: ctaPill.trailingAnchor, constant: -12),
            ctaLabel.centerYAnchor.constraint(equalTo: ctaPill.centerYAnchor),

            metaStack.leadingAnchor.constraint(equalTo: cardContainer.leadingAnchor, constant: 16),
            metaStack.trailingAnchor.constraint(lessThanOrEqualTo: ctaPill.leadingAnchor, constant: -10),
            metaStack.centerYAnchor.constraint(equalTo: ctaPill.centerYAnchor),

            ratingStar.leadingAnchor.constraint(equalTo: ratingPill.leadingAnchor, constant: 6),
            ratingStar.centerYAnchor.constraint(equalTo: ratingPill.centerYAnchor),
            ratingStar.widthAnchor.constraint(equalToConstant: 11),
            ratingStar.heightAnchor.constraint(equalToConstant: 11),

            ratingLabel.leadingAnchor.constraint(equalTo: ratingStar.trailingAnchor, constant: 3),
            ratingLabel.trailingAnchor.constraint(equalTo: ratingPill.trailingAnchor, constant: -7),
            ratingLabel.topAnchor.constraint(equalTo: ratingPill.topAnchor, constant: 3.5),
            ratingLabel.bottomAnchor.constraint(equalTo: ratingPill.bottomAnchor, constant: -3.5),

            titleLabel.leadingAnchor.constraint(equalTo: cardContainer.leadingAnchor, constant: 16),
            titleLabel.trailingAnchor.constraint(equalTo: cardContainer.trailingAnchor, constant: -16),
            titleLabel.bottomAnchor.constraint(equalTo: ctaPill.topAnchor, constant: -10),
        ])

        updateSurfaceStyle()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = shadowContainer.bounds
        if b != lastShadowBounds && b.width > 0 && b.height > 0 {
            lastShadowBounds = b
            shadowContainer.layer.shadowPath = UIBezierPath(roundedRect: b, cornerRadius: MarcoRadii.hero).cgPath
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            updateSurfaceStyle()
        }
    }

    private func updateSurfaceStyle() {
        let isDark = traitCollection.userInterfaceStyle == .dark
        shadowContainer.layer.shadowOpacity = isDark ? 0.42 : 0.16
        cardContainer.applyHairlineBorder(color: UIColor.white.withAlphaComponent(isDark ? 0.14 : 0.22))
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = nil
        artworkImageView.image = nil
    }

    func configure(video: CmsVideo, rank: Int) {
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = video.id

        crownLabel.text = "TOP \(rank) · 焦点推荐"
        titleLabel.text = video.title

        if let score = video.doubanScore, score > 0 {
            ratingLabel.text = String(format: "%.1f", score)
            ratingPill.isHidden = false
        } else {
            ratingPill.isHidden = true
        }

        let metaParts = [video.year, video.area, video.remarks].filter { !$0.isEmpty }
        metaLabel.text = metaParts.isEmpty ? "热门口碑佳作" : metaParts.joined(separator: " · ")

        let artworkUrl = CuratedDiscoveryService.backdropFor(video)
        if let cached = PosterImageLoader.shared.cachedImage(
            urlString: artworkUrl,
            isPrivate: false,
            title: video.title,
            year: video.year
        ) {
            artworkImageView.image = cached
            return
        }

        artworkImageView.image = PosterImageLoader.makeStudioPlaceholder(
            title: video.title,
            subtitle: video.remarks,
            seed: video.id,
            aspectRatio: 16.0 / 9.0,
            includeText: false
        )

        let expectedId = video.id
        imageToken = PosterImageLoader.shared.loadImage(
            urlString: artworkUrl,
            isPrivate: false,
            title: video.title,
            year: video.year,
            preferHighRes: false,
            maxPixelDimension: 1200
        ) { [weak self] img in
            guard let self = self, self.currentVideoId == expectedId, let img = img else { return }
            self.artworkImageView.image = img
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: cardContainer)))
    }
}

// MARK: - Layout 2A (iPhone #1 Gold Leader): Horizontal Gold Podium Leader Cell

private final class CuratedPodiumLeaderCell: UICollectionViewCell, CuratedZoomableCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedPodiumLeaderCell"

    private let cardView = UIView()
    private let posterImageView = UIImageView()
    private let medalBadge = UIView()
    private let medalIcon = UIImageView()
    private let medalLabel = UILabel()
    private let titleLabel = UILabel()
    private let scoreRow = UIStackView()
    private let scorePill = UIView()
    private let scoreLabel = UILabel()
    private let metaLabel = UILabel()
    private let summaryLabel = UILabel()

    private var imageToken: PosterImageLoadToken?
    private var currentVideoId: String?

    var zoomSourceView: UIView { posterImageView }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
        addInteraction(UIPointerInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        contentView.backgroundColor = .clear

        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.backgroundColor = MarcoColors.cardSurface
        cardView.applyContinuousCorners(18)
        cardView.layer.borderWidth = 1.15
        cardView.layer.borderColor = UIColor(red: 0.94, green: 0.72, blue: 0.18, alpha: 0.48).cgColor
        contentView.addSubview(cardView)

        posterImageView.translatesAutoresizingMaskIntoConstraints = false
        posterImageView.contentMode = .scaleAspectFill
        posterImageView.backgroundColor = MarcoColors.posterPlaceholderBase
        posterImageView.applyContinuousCorners(12)
        posterImageView.applyHairlineBorder()
        cardView.addSubview(posterImageView)

        medalBadge.translatesAutoresizingMaskIntoConstraints = false
        medalBadge.backgroundColor = UIColor(red: 0.95, green: 0.72, blue: 0.16, alpha: 0.18)
        medalBadge.applyContinuousCorners(10)
        cardView.addSubview(medalBadge)

        medalIcon.translatesAutoresizingMaskIntoConstraints = false
        medalIcon.image = MarcoSymbols.image("crown.fill", pointSize: 11, weight: .bold)?
            .withRenderingMode(.alwaysTemplate)
        medalIcon.tintColor = MarcoColors.ratingGold
        medalIcon.contentMode = .scaleAspectFit
        medalBadge.addSubview(medalIcon)

        medalLabel.translatesAutoresizingMaskIntoConstraints = false
        medalLabel.text = "NO.1 · 冠军口碑"
        medalLabel.font = UIFont.systemFont(ofSize: 11, weight: .bold)
        medalLabel.textColor = MarcoColors.ratingGold
        medalBadge.addSubview(medalLabel)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 18, weight: .bold)
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        cardView.addSubview(titleLabel)

        scoreRow.translatesAutoresizingMaskIntoConstraints = false
        scoreRow.axis = .horizontal
        scoreRow.alignment = .center
        scoreRow.spacing = 8
        cardView.addSubview(scoreRow)

        scorePill.translatesAutoresizingMaskIntoConstraints = false
        scorePill.backgroundColor = UIColor(red: 0.0, green: 0.71, blue: 0.11, alpha: 0.16)
        scorePill.applyContinuousCorners(7)

        scoreLabel.translatesAutoresizingMaskIntoConstraints = false
        scoreLabel.font = MarcoTypography.monospacedDigits(size: 12, weight: .bold, textStyle: .caption1)
        scoreLabel.textColor = MarcoColors.success
        scorePill.addSubview(scoreLabel)

        metaLabel.font = MarcoTypography.cardSubtitle
        metaLabel.textColor = MarcoColors.secondaryText
        metaLabel.numberOfLines = 1
        metaLabel.lineBreakMode = .byTruncatingTail

        scoreRow.addArrangedSubview(scorePill)
        scoreRow.addArrangedSubview(metaLabel)

        summaryLabel.translatesAutoresizingMaskIntoConstraints = false
        summaryLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .regular)
        summaryLabel.textColor = MarcoColors.secondaryText
        summaryLabel.numberOfLines = 2
        summaryLabel.lineBreakMode = .byTruncatingTail
        cardView.addSubview(summaryLabel)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            posterImageView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 12),
            posterImageView.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 12),
            posterImageView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -12),
            posterImageView.widthAnchor.constraint(equalTo: posterImageView.heightAnchor, multiplier: 2.0 / 3.0),

            medalBadge.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 14),
            medalBadge.leadingAnchor.constraint(equalTo: posterImageView.trailingAnchor, constant: 14),
            medalBadge.heightAnchor.constraint(equalToConstant: 22),

            medalIcon.leadingAnchor.constraint(equalTo: medalBadge.leadingAnchor, constant: 8),
            medalIcon.centerYAnchor.constraint(equalTo: medalBadge.centerYAnchor),
            medalIcon.widthAnchor.constraint(equalToConstant: 12),
            medalIcon.heightAnchor.constraint(equalToConstant: 12),

            medalLabel.leadingAnchor.constraint(equalTo: medalIcon.trailingAnchor, constant: 4),
            medalLabel.trailingAnchor.constraint(equalTo: medalBadge.trailingAnchor, constant: -9),
            medalLabel.centerYAnchor.constraint(equalTo: medalBadge.centerYAnchor),

            titleLabel.topAnchor.constraint(equalTo: medalBadge.bottomAnchor, constant: 7),
            titleLabel.leadingAnchor.constraint(equalTo: posterImageView.trailingAnchor, constant: 14),
            titleLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -14),

            scoreRow.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 7),
            scoreRow.leadingAnchor.constraint(equalTo: posterImageView.trailingAnchor, constant: 14),
            scoreRow.trailingAnchor.constraint(lessThanOrEqualTo: cardView.trailingAnchor, constant: -14),

            scoreLabel.topAnchor.constraint(equalTo: scorePill.topAnchor, constant: 3),
            scoreLabel.bottomAnchor.constraint(equalTo: scorePill.bottomAnchor, constant: -3),
            scoreLabel.leadingAnchor.constraint(equalTo: scorePill.leadingAnchor, constant: 7),
            scoreLabel.trailingAnchor.constraint(equalTo: scorePill.trailingAnchor, constant: -7),

            summaryLabel.topAnchor.constraint(equalTo: scoreRow.bottomAnchor, constant: 7),
            summaryLabel.leadingAnchor.constraint(equalTo: posterImageView.trailingAnchor, constant: 14),
            summaryLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -14),
            summaryLabel.bottomAnchor.constraint(lessThanOrEqualTo: cardView.bottomAnchor, constant: -12),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = nil
        posterImageView.image = nil
    }

    func configure(video: CmsVideo, summary: String) {
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = video.id

        titleLabel.text = video.title
        if let score = video.doubanScore, score > 0 {
            scoreLabel.text = String(format: "★ %.1f", score)
            scorePill.isHidden = false
        } else {
            scorePill.isHidden = true
        }
        let metaParts = [video.year, video.area].filter { !$0.isEmpty }
        metaLabel.text = metaParts.joined(separator: " · ")
        summaryLabel.text = summary

        if let cached = PosterImageLoader.shared.cachedImage(
            urlString: video.poster,
            isPrivate: false,
            title: video.title,
            year: video.year
        ) {
            posterImageView.image = cached
            return
        }

        posterImageView.image = PosterImageLoader.makeStudioPlaceholder(
            title: video.title,
            subtitle: video.remarks,
            seed: video.id,
            aspectRatio: 2.0 / 3.0,
            includeText: false
        )

        let expectedId = video.id
        imageToken = PosterImageLoader.shared.loadImage(
            urlString: video.poster,
            isPrivate: false,
            title: video.title,
            year: video.year,
            preferHighRes: false,
            maxPixelDimension: 720
        ) { [weak self] img in
            guard let self = self, self.currentVideoId == expectedId, let img = img else { return }
            self.posterImageView.image = img
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: cardView)))
    }
}

// MARK: - Layout 2A: Podium Medal Poster Card Cell (#1 Gold / #2 Silver / #3 Bronze)

private final class CuratedPodiumCardCell: UICollectionViewCell, CuratedZoomableCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedPodiumCardCell"

    private let cardView = UIView()
    private let posterContainer = UIView()
    private let posterImageView = UIImageView()
    private let bottomScrim = MarcoScrimOverlayView(
        colors: [.clear, UIColor.black.withAlphaComponent(0.62)],
        locations: [0.45, 1.0]
    )
    private let medalBadge = UIView()
    private let medalIcon = UIImageView()
    private let medalLabel = UILabel()
    private let ratingPill = UIView()
    private let ratingLabel = UILabel()

    private let titleLabel = UILabel()
    private let metaLabel = UILabel()

    private var imageToken: PosterImageLoadToken?
    private var currentVideoId: String?

    var zoomSourceView: UIView { posterContainer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
        addInteraction(UIPointerInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        contentView.backgroundColor = .clear

        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.backgroundColor = MarcoColors.cardSurface
        cardView.applyContinuousCorners(16)
        contentView.addSubview(cardView)

        posterContainer.translatesAutoresizingMaskIntoConstraints = false
        posterContainer.backgroundColor = MarcoColors.posterPlaceholderBase
        posterContainer.applyContinuousCorners(12)
        cardView.addSubview(posterContainer)

        posterImageView.translatesAutoresizingMaskIntoConstraints = false
        posterImageView.contentMode = .scaleAspectFill
        posterImageView.clipsToBounds = true
        posterContainer.addSubview(posterImageView)

        bottomScrim.translatesAutoresizingMaskIntoConstraints = false
        posterContainer.addSubview(bottomScrim)

        medalBadge.translatesAutoresizingMaskIntoConstraints = false
        medalBadge.applyContinuousCorners(10)
        posterContainer.addSubview(medalBadge)

        medalIcon.translatesAutoresizingMaskIntoConstraints = false
        medalIcon.contentMode = .scaleAspectFit
        medalBadge.addSubview(medalIcon)

        medalLabel.translatesAutoresizingMaskIntoConstraints = false
        medalLabel.font = MarcoTypography.monospacedDigits(size: 11, weight: .bold, textStyle: .caption2)
        medalBadge.addSubview(medalLabel)

        ratingPill.translatesAutoresizingMaskIntoConstraints = false
        ratingPill.backgroundColor = UIColor(white: 0.08, alpha: 0.78)
        ratingPill.applyContinuousCorners(7)
        ratingPill.layer.borderWidth = 0.5
        ratingPill.layer.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor
        posterContainer.addSubview(ratingPill)

        ratingLabel.translatesAutoresizingMaskIntoConstraints = false
        ratingLabel.font = MarcoTypography.monospacedDigits(size: 11, weight: .bold, textStyle: .caption2)
        ratingLabel.textColor = UIColor(red: 1.0, green: 0.82, blue: 0.30, alpha: 1.0)
        ratingPill.addSubview(ratingLabel)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 14.5, weight: .bold)
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        cardView.addSubview(titleLabel)

        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        metaLabel.font = MarcoTypography.caption
        metaLabel.textColor = MarcoColors.secondaryText
        metaLabel.numberOfLines = 1
        metaLabel.lineBreakMode = .byTruncatingTail
        cardView.addSubview(metaLabel)

        let aspect = posterContainer.heightAnchor.constraint(equalTo: posterContainer.widthAnchor, multiplier: 1.38)
        aspect.priority = UILayoutPriority(999)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            posterContainer.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 8),
            posterContainer.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 8),
            posterContainer.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -8),
            aspect,

            posterImageView.topAnchor.constraint(equalTo: posterContainer.topAnchor),
            posterImageView.leadingAnchor.constraint(equalTo: posterContainer.leadingAnchor),
            posterImageView.trailingAnchor.constraint(equalTo: posterContainer.trailingAnchor),
            posterImageView.bottomAnchor.constraint(equalTo: posterContainer.bottomAnchor),

            bottomScrim.topAnchor.constraint(equalTo: posterContainer.topAnchor),
            bottomScrim.leadingAnchor.constraint(equalTo: posterContainer.leadingAnchor),
            bottomScrim.trailingAnchor.constraint(equalTo: posterContainer.trailingAnchor),
            bottomScrim.bottomAnchor.constraint(equalTo: posterContainer.bottomAnchor),

            medalBadge.topAnchor.constraint(equalTo: posterContainer.topAnchor, constant: 8),
            medalBadge.leadingAnchor.constraint(equalTo: posterContainer.leadingAnchor, constant: 8),
            medalBadge.heightAnchor.constraint(equalToConstant: 22),

            medalIcon.leadingAnchor.constraint(equalTo: medalBadge.leadingAnchor, constant: 7),
            medalIcon.centerYAnchor.constraint(equalTo: medalBadge.centerYAnchor),
            medalIcon.widthAnchor.constraint(equalToConstant: 11),
            medalIcon.heightAnchor.constraint(equalToConstant: 11),

            medalLabel.leadingAnchor.constraint(equalTo: medalIcon.trailingAnchor, constant: 4),
            medalLabel.trailingAnchor.constraint(equalTo: medalBadge.trailingAnchor, constant: -8),
            medalLabel.centerYAnchor.constraint(equalTo: medalBadge.centerYAnchor),

            ratingPill.leadingAnchor.constraint(equalTo: posterContainer.leadingAnchor, constant: 8),
            ratingPill.bottomAnchor.constraint(equalTo: posterContainer.bottomAnchor, constant: -8),

            ratingLabel.topAnchor.constraint(equalTo: ratingPill.topAnchor, constant: 3),
            ratingLabel.bottomAnchor.constraint(equalTo: ratingPill.bottomAnchor, constant: -3),
            ratingLabel.leadingAnchor.constraint(equalTo: ratingPill.leadingAnchor, constant: 6.5),
            ratingLabel.trailingAnchor.constraint(equalTo: ratingPill.trailingAnchor, constant: -6.5),

            titleLabel.topAnchor.constraint(equalTo: posterContainer.bottomAnchor, constant: 9),
            titleLabel.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -10),

            metaLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            metaLabel.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 10),
            metaLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -10),
            metaLabel.bottomAnchor.constraint(lessThanOrEqualTo: cardView.bottomAnchor, constant: -9),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = nil
        posterImageView.image = nil
    }

    func configure(video: CmsVideo, rank: Int) {
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = video.id

        let medalColor: UIColor
        let medalInk: UIColor
        let symbolName: String
        switch rank {
        case 1:
            medalColor = UIColor(red: 0.96, green: 0.73, blue: 0.18, alpha: 0.96)
            medalInk = UIColor(red: 0.12, green: 0.08, blue: 0.02, alpha: 1.0)
            symbolName = "crown.fill"
        case 2:
            medalColor = UIColor(red: 0.78, green: 0.83, blue: 0.90, alpha: 0.96)
            medalInk = UIColor(red: 0.09, green: 0.11, blue: 0.15, alpha: 1.0)
            symbolName = "rosette"
        default:
            medalColor = UIColor(red: 0.84, green: 0.56, blue: 0.34, alpha: 0.96)
            medalInk = UIColor(red: 0.14, green: 0.07, blue: 0.03, alpha: 1.0)
            symbolName = "rosette"
        }

        cardView.layer.borderWidth = 1.0
        cardView.layer.borderColor = medalColor.withAlphaComponent(0.42).cgColor
        medalBadge.backgroundColor = medalColor
        medalIcon.image = MarcoSymbols.image(symbolName, pointSize: 10.5, weight: .bold)?.withRenderingMode(.alwaysTemplate)
        medalIcon.tintColor = medalInk
        medalLabel.text = "NO.\(rank)"
        medalLabel.textColor = medalInk

        if let score = video.doubanScore, score > 0 {
            ratingLabel.text = String(format: "★ %.1f", score)
            ratingPill.isHidden = false
        } else {
            ratingPill.isHidden = true
        }

        titleLabel.text = video.title
        let subParts = [video.year, video.area].filter { !$0.isEmpty }
        metaLabel.text = subParts.isEmpty ? video.remarks : subParts.joined(separator: " · ")

        if let cached = PosterImageLoader.shared.cachedImage(
            urlString: video.poster,
            isPrivate: false,
            title: video.title,
            year: video.year
        ) {
            posterImageView.image = cached
            return
        }

        posterImageView.image = PosterImageLoader.makeStudioPlaceholder(
            title: video.title,
            subtitle: video.remarks,
            seed: video.id,
            aspectRatio: 2.0 / 3.0,
            includeText: false
        )

        let expectedId = video.id
        imageToken = PosterImageLoader.shared.loadImage(
            urlString: video.poster,
            isPrivate: false,
            title: video.title,
            year: video.year,
            preferHighRes: false,
            maxPixelDimension: 720
        ) { [weak self] img in
            guard let self = self, self.currentVideoId == expectedId, let img = img else { return }
            self.posterImageView.image = img
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: cardView)))
    }
}

// MARK: - Layout 2B: Horizontal Editorial Honor List Cell (#4+ Douban Top / CN Hot)

private final class CuratedHonorListCell: UICollectionViewCell, CuratedZoomableCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedHonorListCell"

    private let cardView = UIView()
    private let rankLabel = UILabel()
    private let posterImageView = UIImageView()
    private let titleLabel = UILabel()
    private let scorePill = UIView()
    private let scoreStar = UIImageView()
    private let scoreLabel = UILabel()
    private let metaLabel = UILabel()
    private let summaryLabel = UILabel()

    private var imageToken: PosterImageLoadToken?
    private var currentVideoId: String?

    var zoomSourceView: UIView { posterImageView }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
        addInteraction(UIPointerInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        contentView.backgroundColor = .clear

        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.backgroundColor = MarcoColors.cardSurface
        cardView.applyContinuousCorners(16)
        cardView.applyHairlineBorder()
        contentView.addSubview(cardView)

        // Oversized gilded rank numeral (04, 05, ...)
        rankLabel.translatesAutoresizingMaskIntoConstraints = false
        rankLabel.font = MarcoTypography.monospacedDigits(size: 26, weight: .heavy, textStyle: .title2)
        rankLabel.textColor = MarcoColors.ratingGold
        rankLabel.textAlignment = .center
        cardView.addSubview(rankLabel)

        posterImageView.translatesAutoresizingMaskIntoConstraints = false
        posterImageView.contentMode = .scaleAspectFill
        posterImageView.backgroundColor = MarcoColors.posterPlaceholderBase
        posterImageView.applyContinuousCorners(10)
        posterImageView.applyHairlineBorder()
        cardView.addSubview(posterImageView)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .bold)
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        cardView.addSubview(titleLabel)

        scorePill.translatesAutoresizingMaskIntoConstraints = false
        scorePill.backgroundColor = UIColor(red: 0.0, green: 0.71, blue: 0.11, alpha: 0.14)
        scorePill.applyContinuousCorners(8)
        scorePill.setContentCompressionResistancePriority(.required, for: .horizontal)
        scorePill.setContentHuggingPriority(.required, for: .horizontal)
        cardView.addSubview(scorePill)

        scoreStar.translatesAutoresizingMaskIntoConstraints = false
        scoreStar.image = MarcoSymbols.image("star.fill", pointSize: 9.5, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        scoreStar.tintColor = MarcoColors.success
        scoreStar.contentMode = .scaleAspectFit
        scorePill.addSubview(scoreStar)

        scoreLabel.translatesAutoresizingMaskIntoConstraints = false
        scoreLabel.font = MarcoTypography.monospacedDigits(size: 11.5, weight: .bold, textStyle: .caption1)
        scoreLabel.textColor = MarcoColors.success
        scoreLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        scorePill.addSubview(scoreLabel)

        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        metaLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .medium)
        metaLabel.textColor = MarcoColors.secondaryText
        metaLabel.numberOfLines = 1
        metaLabel.lineBreakMode = .byTruncatingTail
        cardView.addSubview(metaLabel)

        summaryLabel.translatesAutoresizingMaskIntoConstraints = false
        summaryLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .regular)
        summaryLabel.textColor = MarcoColors.tertiaryText
        summaryLabel.numberOfLines = 2
        summaryLabel.lineBreakMode = .byTruncatingTail
        cardView.addSubview(summaryLabel)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            rankLabel.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 10),
            rankLabel.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            rankLabel.widthAnchor.constraint(equalToConstant: 40),

            posterImageView.leadingAnchor.constraint(equalTo: rankLabel.trailingAnchor, constant: 6),
            posterImageView.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 12),
            posterImageView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -12),
            posterImageView.widthAnchor.constraint(equalTo: posterImageView.heightAnchor, multiplier: 2.0 / 3.0),

            scorePill.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 14),
            scorePill.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -14),

            scoreStar.leadingAnchor.constraint(equalTo: scorePill.leadingAnchor, constant: 6),
            scoreStar.centerYAnchor.constraint(equalTo: scorePill.centerYAnchor),
            scoreStar.widthAnchor.constraint(equalToConstant: 10),
            scoreStar.heightAnchor.constraint(equalToConstant: 10),

            scoreLabel.leadingAnchor.constraint(equalTo: scoreStar.trailingAnchor, constant: 3),
            scoreLabel.trailingAnchor.constraint(equalTo: scorePill.trailingAnchor, constant: -7),
            scoreLabel.topAnchor.constraint(equalTo: scorePill.topAnchor, constant: 3),
            scoreLabel.bottomAnchor.constraint(equalTo: scorePill.bottomAnchor, constant: -3),

            titleLabel.centerYAnchor.constraint(equalTo: scorePill.centerYAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: posterImageView.trailingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: scorePill.leadingAnchor, constant: -8),

            metaLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            metaLabel.leadingAnchor.constraint(equalTo: posterImageView.trailingAnchor, constant: 12),
            metaLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -14),

            summaryLabel.topAnchor.constraint(equalTo: metaLabel.bottomAnchor, constant: 6),
            summaryLabel.leadingAnchor.constraint(equalTo: posterImageView.trailingAnchor, constant: 12),
            summaryLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -14),
            summaryLabel.bottomAnchor.constraint(lessThanOrEqualTo: cardView.bottomAnchor, constant: -12),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = nil
        posterImageView.image = nil
    }

    func configure(video: CmsVideo, rank: Int, summary: String) {
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = video.id

        rankLabel.text = String(format: "%02d", rank)
        titleLabel.text = video.title

        if let score = video.doubanScore, score > 0 {
            scoreLabel.text = String(format: "%.1f", score)
            scorePill.isHidden = false
        } else {
            scorePill.isHidden = true
        }

        var metaParts: [String] = []
        if !video.year.isEmpty { metaParts.append(video.year) }
        if !video.area.isEmpty { metaParts.append(video.area) }
        if !video.actor.isEmpty { metaParts.append(video.actor) }
        metaLabel.text = metaParts.isEmpty ? "口碑荣誉推荐" : metaParts.joined(separator: " · ")
        summaryLabel.text = summary

        if let cached = PosterImageLoader.shared.cachedImage(
            urlString: video.poster,
            isPrivate: false,
            title: video.title,
            year: video.year
        ) {
            posterImageView.image = cached
            return
        }

        posterImageView.image = PosterImageLoader.makeStudioPlaceholder(
            title: video.title,
            subtitle: video.remarks,
            seed: video.id,
            aspectRatio: 2.0 / 3.0,
            includeText: false
        )

        let expectedId = video.id
        imageToken = PosterImageLoader.shared.loadImage(
            urlString: video.poster,
            isPrivate: false,
            title: video.title,
            year: video.year,
            preferHighRes: false,
            maxPixelDimension: 640
        ) { [weak self] img in
            guard let self = self, self.currentVideoId == expectedId, let img = img else { return }
            self.posterImageView.image = img
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: cardView)))
    }
}

// MARK: - Layout 3: Rotten Tomatoes Critic Review Card Cell (2-Col / 3-Col)

private final class CuratedCriticCardCell: UICollectionViewCell, CuratedZoomableCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedCriticCardCell"

    private let cardView = UIView()
    private let posterContainer = UIView()
    private let posterImageView = UIImageView()
    private let freshBadge = UIView()
    private let freshBadgeLabel = UILabel()

    private let comparisonPill = UIView()
    private let rtScoreLabel = UILabel()
    private let dividerLine = UIView()
    private let audienceScoreLabel = UILabel()

    private let titleLabel = UILabel()
    private let metaLabel = UILabel()
    private let criticHighlightLabel = UILabel()

    private var imageToken: PosterImageLoadToken?
    private var currentVideoId: String?

    var zoomSourceView: UIView { posterContainer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
        addInteraction(UIPointerInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        contentView.backgroundColor = .clear

        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.backgroundColor = MarcoColors.cardSurface
        cardView.applyContinuousCorners(16)
        cardView.applyHairlineBorder()
        contentView.addSubview(cardView)

        posterContainer.translatesAutoresizingMaskIntoConstraints = false
        posterContainer.backgroundColor = MarcoColors.posterPlaceholderBase
        posterContainer.applyContinuousCorners(12)
        cardView.addSubview(posterContainer)

        posterImageView.translatesAutoresizingMaskIntoConstraints = false
        posterImageView.contentMode = .scaleAspectFill
        posterImageView.clipsToBounds = true
        posterContainer.addSubview(posterImageView)

        // Prominent Tomato Freshness % Certified Badge
        freshBadge.translatesAutoresizingMaskIntoConstraints = false
        freshBadge.backgroundColor = UIColor(red: 0.98, green: 0.20, blue: 0.04, alpha: 0.94)
        freshBadge.applyContinuousCorners(11)
        posterContainer.addSubview(freshBadge)

        freshBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        freshBadgeLabel.font = MarcoTypography.monospacedDigits(size: 11, weight: .bold, textStyle: .caption2)
        freshBadgeLabel.textColor = .white
        freshBadge.addSubview(freshBadgeLabel)

        // Dual score comparison pill (RT Fresh % vs Douban/Audience score)
        comparisonPill.translatesAutoresizingMaskIntoConstraints = false
        comparisonPill.backgroundColor = MarcoColors.subtleFill
        comparisonPill.applyContinuousCorners(9)
        cardView.addSubview(comparisonPill)

        rtScoreLabel.translatesAutoresizingMaskIntoConstraints = false
        rtScoreLabel.font = MarcoTypography.monospacedDigits(size: 11.5, weight: .bold, textStyle: .caption1)
        rtScoreLabel.textColor = MarcoColors.dynamic(
            light: UIColor(red: 0.88, green: 0.18, blue: 0.04, alpha: 1.0),
            dark: UIColor(red: 1.0, green: 0.36, blue: 0.22, alpha: 1.0)
        )
        rtScoreLabel.textAlignment = .center
        comparisonPill.addSubview(rtScoreLabel)

        dividerLine.translatesAutoresizingMaskIntoConstraints = false
        dividerLine.backgroundColor = MarcoColors.separator
        comparisonPill.addSubview(dividerLine)

        audienceScoreLabel.translatesAutoresizingMaskIntoConstraints = false
        audienceScoreLabel.font = MarcoTypography.monospacedDigits(size: 11.5, weight: .bold, textStyle: .caption1)
        audienceScoreLabel.textColor = MarcoColors.ratingGold
        audienceScoreLabel.textAlignment = .center
        comparisonPill.addSubview(audienceScoreLabel)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 14.5, weight: .bold)
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        cardView.addSubview(titleLabel)

        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        metaLabel.font = MarcoTypography.caption
        metaLabel.textColor = MarcoColors.secondaryText
        metaLabel.numberOfLines = 1
        metaLabel.lineBreakMode = .byTruncatingTail
        cardView.addSubview(metaLabel)

        criticHighlightLabel.translatesAutoresizingMaskIntoConstraints = false
        criticHighlightLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .regular)
        criticHighlightLabel.textColor = MarcoColors.tertiaryText
        criticHighlightLabel.numberOfLines = 2
        criticHighlightLabel.lineBreakMode = .byTruncatingTail
        cardView.addSubview(criticHighlightLabel)

        let aspect = posterContainer.heightAnchor.constraint(equalTo: posterContainer.widthAnchor, multiplier: 1.28)
        aspect.priority = UILayoutPriority(999)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            posterContainer.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 8),
            posterContainer.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 8),
            posterContainer.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -8),
            aspect,

            posterImageView.topAnchor.constraint(equalTo: posterContainer.topAnchor),
            posterImageView.leadingAnchor.constraint(equalTo: posterContainer.leadingAnchor),
            posterImageView.trailingAnchor.constraint(equalTo: posterContainer.trailingAnchor),
            posterImageView.bottomAnchor.constraint(equalTo: posterContainer.bottomAnchor),

            freshBadge.topAnchor.constraint(equalTo: posterContainer.topAnchor, constant: 8),
            freshBadge.leadingAnchor.constraint(equalTo: posterContainer.leadingAnchor, constant: 8),
            freshBadge.trailingAnchor.constraint(lessThanOrEqualTo: posterContainer.trailingAnchor, constant: -8),
            freshBadge.heightAnchor.constraint(equalToConstant: 22),

            freshBadgeLabel.leadingAnchor.constraint(equalTo: freshBadge.leadingAnchor, constant: 8),
            freshBadgeLabel.trailingAnchor.constraint(equalTo: freshBadge.trailingAnchor, constant: -8),
            freshBadgeLabel.centerYAnchor.constraint(equalTo: freshBadge.centerYAnchor),

            comparisonPill.topAnchor.constraint(equalTo: posterContainer.bottomAnchor, constant: 9),
            comparisonPill.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 8),
            comparisonPill.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -8),
            comparisonPill.heightAnchor.constraint(equalToConstant: 26),

            dividerLine.centerXAnchor.constraint(equalTo: comparisonPill.centerXAnchor),
            dividerLine.centerYAnchor.constraint(equalTo: comparisonPill.centerYAnchor),
            dividerLine.widthAnchor.constraint(equalToConstant: 1),
            dividerLine.heightAnchor.constraint(equalToConstant: 14),

            rtScoreLabel.leadingAnchor.constraint(equalTo: comparisonPill.leadingAnchor, constant: 4),
            rtScoreLabel.trailingAnchor.constraint(equalTo: dividerLine.leadingAnchor, constant: -4),
            rtScoreLabel.centerYAnchor.constraint(equalTo: comparisonPill.centerYAnchor),

            audienceScoreLabel.leadingAnchor.constraint(equalTo: dividerLine.trailingAnchor, constant: 4),
            audienceScoreLabel.trailingAnchor.constraint(equalTo: comparisonPill.trailingAnchor, constant: -4),
            audienceScoreLabel.centerYAnchor.constraint(equalTo: comparisonPill.centerYAnchor),

            titleLabel.topAnchor.constraint(equalTo: comparisonPill.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -10),

            metaLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            metaLabel.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 10),
            metaLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -10),

            criticHighlightLabel.topAnchor.constraint(equalTo: metaLabel.bottomAnchor, constant: 4),
            criticHighlightLabel.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 10),
            criticHighlightLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -10),
            criticHighlightLabel.bottomAnchor.constraint(lessThanOrEqualTo: cardView.bottomAnchor, constant: -10),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = nil
        posterImageView.image = nil
    }

    func configure(video: CmsVideo, freshPercent: Int, highlight: String) {
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = video.id

        freshBadgeLabel.text = "🍅 \(freshPercent)% 新鲜认证"
        rtScoreLabel.text = "🍅 \(freshPercent)%"
        if let db = video.doubanScore, db > 0 {
            audienceScoreLabel.text = String(format: "★ %.1f 豆瓣", db)
        } else {
            let audiencePct = max(freshPercent - 3, 80)
            audienceScoreLabel.text = "★ \(audiencePct)% 观众"
        }

        titleLabel.text = video.title
        let genre = CuratedDiscoveryService.genreFor(video)
        let metaParts = [video.year, video.area, genre.isEmpty ? video.tag : genre].filter { !$0.isEmpty }
        metaLabel.text = metaParts.isEmpty ? "海外影评高赞" : metaParts.joined(separator: " · ")
        criticHighlightLabel.text = highlight

        if let cached = PosterImageLoader.shared.cachedImage(
            urlString: video.poster,
            isPrivate: false,
            title: video.title,
            year: video.year
        ) {
            posterImageView.image = cached
            return
        }

        posterImageView.image = PosterImageLoader.makeStudioPlaceholder(
            title: video.title,
            subtitle: video.remarks,
            seed: video.id,
            aspectRatio: 2.0 / 3.0,
            includeText: false
        )

        let expectedId = video.id
        imageToken = PosterImageLoader.shared.loadImage(
            urlString: video.poster,
            isPrivate: false,
            title: video.title,
            year: video.year,
            preferHighRes: false,
            maxPixelDimension: 720
        ) { [weak self] img in
            guard let self = self, self.currentVideoId == expectedId, let img = img else { return }
            self.posterImageView.image = img
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: cardView)))
    }
}

// MARK: - Layout 4A: 16:9 Stage / Guest Variety Card Cell (cn_variety)

private final class CuratedVarietyStageCell: UICollectionViewCell, CuratedZoomableCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedVarietyStageCell"

    private let cardView = UIView()
    private let stageContainer = UIView()
    private let stageImageView = UIImageView()
    private let stageScrim = MarcoScrimOverlayView(
        colors: [.clear, UIColor.black.withAlphaComponent(0.56)],
        locations: [0.48, 1.0]
    )

    private let remarksBadge = UIView()
    private let remarksDot = UIView()
    private let remarksLabel = UILabel()

    private let scoreBadge = UIView()
    private let scoreLabel = UILabel()

    private let titleLabel = UILabel()
    private let castIcon = UIImageView()
    private let castLabel = UILabel()
    private let footerLabel = UILabel()

    private var imageToken: PosterImageLoadToken?
    private var currentVideoId: String?

    var zoomSourceView: UIView { stageContainer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
        addInteraction(UIPointerInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        contentView.backgroundColor = .clear

        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.backgroundColor = MarcoColors.cardSurface
        cardView.applyContinuousCorners(18)
        cardView.applyHairlineBorder()
        contentView.addSubview(cardView)

        stageContainer.translatesAutoresizingMaskIntoConstraints = false
        stageContainer.backgroundColor = MarcoColors.posterPlaceholderBase
        stageContainer.clipsToBounds = true
        cardView.addSubview(stageContainer)

        stageImageView.translatesAutoresizingMaskIntoConstraints = false
        stageImageView.contentMode = .scaleAspectFill
        stageImageView.clipsToBounds = true
        stageContainer.addSubview(stageImageView)

        stageScrim.translatesAutoresizingMaskIntoConstraints = false
        stageContainer.addSubview(stageScrim)

        remarksBadge.translatesAutoresizingMaskIntoConstraints = false
        remarksBadge.backgroundColor = UIColor(white: 0.08, alpha: 0.80)
        remarksBadge.applyContinuousCorners(10)
        remarksBadge.layer.borderWidth = 0.5
        remarksBadge.layer.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor
        stageContainer.addSubview(remarksBadge)

        remarksDot.translatesAutoresizingMaskIntoConstraints = false
        remarksDot.backgroundColor = UIColor(red: 0.75, green: 0.35, blue: 0.95, alpha: 1.0)
        remarksDot.layer.cornerRadius = 3.5
        remarksDot.clipsToBounds = true
        remarksBadge.addSubview(remarksDot)

        remarksLabel.translatesAutoresizingMaskIntoConstraints = false
        remarksLabel.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        remarksLabel.textColor = .white
        remarksBadge.addSubview(remarksLabel)

        scoreBadge.translatesAutoresizingMaskIntoConstraints = false
        scoreBadge.backgroundColor = UIColor(white: 0.08, alpha: 0.80)
        scoreBadge.applyContinuousCorners(9)
        scoreBadge.layer.borderWidth = 0.5
        scoreBadge.layer.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor
        stageContainer.addSubview(scoreBadge)

        scoreLabel.translatesAutoresizingMaskIntoConstraints = false
        scoreLabel.font = MarcoTypography.monospacedDigits(size: 11, weight: .bold, textStyle: .caption2)
        scoreLabel.textColor = UIColor(red: 1.0, green: 0.82, blue: 0.30, alpha: 1.0)
        scoreBadge.addSubview(scoreLabel)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 16.5, weight: .bold)
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        cardView.addSubview(titleLabel)

        castIcon.translatesAutoresizingMaskIntoConstraints = false
        castIcon.image = MarcoSymbols.image("person.2.fill", pointSize: 12, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        castIcon.tintColor = UIColor(red: 0.75, green: 0.35, blue: 0.95, alpha: 1.0)
        castIcon.contentMode = .scaleAspectFit
        cardView.addSubview(castIcon)

        castLabel.translatesAutoresizingMaskIntoConstraints = false
        castLabel.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        castLabel.textColor = MarcoColors.secondaryText
        castLabel.numberOfLines = 1
        castLabel.lineBreakMode = .byTruncatingTail
        cardView.addSubview(castLabel)

        footerLabel.translatesAutoresizingMaskIntoConstraints = false
        footerLabel.font = MarcoTypography.caption
        footerLabel.textColor = MarcoColors.tertiaryText
        footerLabel.numberOfLines = 1
        footerLabel.lineBreakMode = .byTruncatingTail
        cardView.addSubview(footerLabel)

        let aspect = stageContainer.heightAnchor.constraint(equalTo: stageContainer.widthAnchor, multiplier: 9.0 / 16.0)
        aspect.priority = UILayoutPriority(999)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            stageContainer.topAnchor.constraint(equalTo: cardView.topAnchor),
            stageContainer.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            stageContainer.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),
            aspect,

            stageImageView.topAnchor.constraint(equalTo: stageContainer.topAnchor),
            stageImageView.leadingAnchor.constraint(equalTo: stageContainer.leadingAnchor),
            stageImageView.trailingAnchor.constraint(equalTo: stageContainer.trailingAnchor),
            stageImageView.bottomAnchor.constraint(equalTo: stageContainer.bottomAnchor),

            stageScrim.topAnchor.constraint(equalTo: stageContainer.topAnchor),
            stageScrim.leadingAnchor.constraint(equalTo: stageContainer.leadingAnchor),
            stageScrim.trailingAnchor.constraint(equalTo: stageContainer.trailingAnchor),
            stageScrim.bottomAnchor.constraint(equalTo: stageContainer.bottomAnchor),

            remarksBadge.topAnchor.constraint(equalTo: stageContainer.topAnchor, constant: 10),
            remarksBadge.leadingAnchor.constraint(equalTo: stageContainer.leadingAnchor, constant: 10),
            remarksBadge.heightAnchor.constraint(equalToConstant: 22),

            remarksDot.leadingAnchor.constraint(equalTo: remarksBadge.leadingAnchor, constant: 8),
            remarksDot.centerYAnchor.constraint(equalTo: remarksBadge.centerYAnchor),
            remarksDot.widthAnchor.constraint(equalToConstant: 7),
            remarksDot.heightAnchor.constraint(equalToConstant: 7),

            remarksLabel.leadingAnchor.constraint(equalTo: remarksDot.trailingAnchor, constant: 5),
            remarksLabel.trailingAnchor.constraint(equalTo: remarksBadge.trailingAnchor, constant: -9),
            remarksLabel.centerYAnchor.constraint(equalTo: remarksBadge.centerYAnchor),

            scoreBadge.topAnchor.constraint(equalTo: stageContainer.topAnchor, constant: 10),
            scoreBadge.trailingAnchor.constraint(equalTo: stageContainer.trailingAnchor, constant: -10),
            scoreBadge.heightAnchor.constraint(equalToConstant: 22),

            scoreLabel.leadingAnchor.constraint(equalTo: scoreBadge.leadingAnchor, constant: 8),
            scoreLabel.trailingAnchor.constraint(equalTo: scoreBadge.trailingAnchor, constant: -8),
            scoreLabel.centerYAnchor.constraint(equalTo: scoreBadge.centerYAnchor),

            titleLabel.topAnchor.constraint(equalTo: stageContainer.bottomAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 14),
            titleLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -14),

            castIcon.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            castIcon.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 14),
            castIcon.widthAnchor.constraint(equalToConstant: 15),
            castIcon.heightAnchor.constraint(equalToConstant: 14),

            castLabel.centerYAnchor.constraint(equalTo: castIcon.centerYAnchor),
            castLabel.leadingAnchor.constraint(equalTo: castIcon.trailingAnchor, constant: 6),
            castLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -14),

            footerLabel.topAnchor.constraint(equalTo: castIcon.bottomAnchor, constant: 6),
            footerLabel.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 14),
            footerLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -14),
            footerLabel.bottomAnchor.constraint(lessThanOrEqualTo: cardView.bottomAnchor, constant: -12),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = nil
        stageImageView.image = nil
    }

    func configure(video: CmsVideo) {
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = video.id

        let badgeText = video.remarks.isEmpty ? "热门综艺" : video.remarks
        remarksLabel.text = badgeText

        if let score = video.doubanScore, score > 0 {
            scoreLabel.text = String(format: "★ %.1f", score)
            scoreBadge.isHidden = false
        } else {
            scoreBadge.isHidden = true
        }

        titleLabel.text = video.title
        let castText = video.actor.isEmpty ? "人气常驻嘉宾阵容" : "嘉宾：\(video.actor)"
        castLabel.text = castText

        let footerParts = [video.year, video.area, video.remarks.isEmpty ? "热播更新" : video.remarks].filter { !$0.isEmpty }
        footerLabel.text = footerParts.joined(separator: " · ")

        let artworkUrl = CuratedDiscoveryService.backdropFor(video)
        if let cached = PosterImageLoader.shared.cachedImage(
            urlString: artworkUrl,
            isPrivate: false,
            title: video.title,
            year: video.year
        ) {
            stageImageView.image = cached
            return
        }

        stageImageView.image = PosterImageLoader.makeStudioPlaceholder(
            title: video.title,
            subtitle: video.remarks,
            seed: video.id,
            aspectRatio: 16.0 / 9.0,
            includeText: false
        )

        let expectedId = video.id
        imageToken = PosterImageLoader.shared.loadImage(
            urlString: artworkUrl,
            isPrivate: false,
            title: video.title,
            year: video.year,
            preferHighRes: false,
            maxPixelDimension: 1080
        ) { [weak self] img in
            guard let self = self, self.currentVideoId == expectedId, let img = img else { return }
            self.stageImageView.image = img
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: cardView)))
    }
}

// MARK: - Curated Poster Wall View Controller (V4 Differentiated Layouts)

/// Immersive curated discovery showcase pushed from Home's embedded Curated Discovery shelves:
/// - Independent circular floating Liquid Glass back & search buttons (zero fixed top bar or blur backdrop)
/// - Full-bleed scrollable editorial header with quick `"3D 螺旋画廊"` entry pill
/// - 4 Differentiated Native Layouts dynamically adapting to `activePresetId`:
///   1) `weekly_trending`: Giant 16:9 #1 Spotlight Hero -> 2-Col Featured Landscape (#2–#5) -> 2:3 Poster Wall (+68pt)
///   2) `douban_top` / `cn_hot`: Top-3 Gold/Silver/Bronze Podium -> Horizontal Editorial Honor List (#4+)
///   3) `rotten_tomatoes`: 2-Col / 3-Col Critic Review Cards with Tomato Fresh % & Dual Score Comparison
///   4) `cn_variety` (16:9 Stage/Guest Widescreen) & `marvel`/`dc`/`disney` (one-tap 3D Helix launch)
public final class CuratedPosterWallViewController: UIViewController,
    UICollectionViewDelegate,
    UICollectionViewDataSourcePrefetching
{
    private enum SectionKind: Int, Hashable {
        case header
        case presets
        case studioHelixBanner
        case trendingHero
        case trendingFeatured
        case podiumLeader
        case podiumRow
        case honorList
        case criticGrid
        case varietyStage
        case posterWall
    }

    private enum WallItem: Hashable {
        case header(presetId: String, badge: String, title: String, subtitle: String, accentHex: UInt32, itemCount: Int, isStudio: Bool)
        case preset(id: String, title: String, accentHex: UInt32, selected: Bool, isStudio: Bool)
        case studioHelixBanner(presetId: String, title: String, subtitle: String, accentHex: UInt32)
        case trendingHero(presetId: String, video: CmsVideo, rank: Int)
        case trendingFeatured(presetId: String, video: CmsVideo, rank: Int)
        case podiumCard(presetId: String, video: CmsVideo, rank: Int, isLeaderCard: Bool)
        case honorRow(presetId: String, video: CmsVideo, rank: Int)
        case criticCard(presetId: String, video: CmsVideo, freshPercent: Int)
        case varietyStage(presetId: String, video: CmsVideo)
        case posterWallVideo(presetId: String, video: CmsVideo)

        var videoAndLandscapeFlag: (video: CmsVideo, useBackdrop: Bool)? {
            switch self {
            case .trendingHero(_, let v, _),
                 .trendingFeatured(_, let v, _),
                 .varietyStage(_, let v):
                return (v, true)
            case .podiumCard(_, let v, _, _),
                 .honorRow(_, let v, _),
                 .criticCard(_, let v, _),
                 .posterWallVideo(_, let v):
                return (v, false)
            case .header, .preset, .studioHelixBanner:
                return nil
            }
        }
    }

    private static let allPresetsId = "__all_curated__"
    private static let studioHelixPresetIds: Set<String> = ["marvel", "dc", "disney"]

    private let store: AppStateStore
    private let initialPresetId: String?
    private let customTitle: String?
    private let customSubtitle: String?
    private let injectedVideos: [CmsVideo]?

    public var onRequestSearch: ((String) -> Void)?
    public private(set) var activePresetId: String

    private let ambientGlowView = AmbientGlowView()
    private let backGlassButton = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let backIconView = UIImageView()
    private let searchGlassButton = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let searchIconView = UIImageView()

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<SectionKind, WallItem>!
    private let refreshControl = UIRefreshControl()

    private var videosByPreset: [String: [CmsVideo]] = [:]
    private var hasAppliedInitialTopOffset = false
    private var loadTask: Task<Void, Never>?

    public init(
        store: AppStateStore = .shared,
        initialPresetId: String? = nil,
        customTitle: String? = nil,
        customSubtitle: String? = nil,
        initialVideos: [CmsVideo]? = nil
    ) {
        self.store = store
        self.initialPresetId = initialPresetId
        self.customTitle = customTitle
        self.customSubtitle = customSubtitle
        self.injectedVideos = initialVideos
        self.activePresetId = initialPresetId ?? CuratedDiscoveryService.modules.first?.id ?? Self.allPresetsId
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        loadTask?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MarcoColors.canvasBackground
        setupHierarchy()
        configureDataSource()
        hydrateImmediateData()
        applySnapshot(rebuildLayout: false)
        refreshLiveIfNeeded(force: false)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStateChanged),
            name: .marcoStateDidChange,
            object: nil
        )
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        marcoRootCoordinator?.setDockOwner(.curated, animated: animated)
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent {
            marcoRootCoordinator?.setDockOwner(.home, animated: animated)
        }
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let topInset = view.safeAreaInsets.top + 8
        let isCompact = traitCollection.horizontalSizeClass == .compact
        let bottomInset: CGFloat = (isCompact ? 76 : 36) + view.safeAreaInsets.bottom
        if abs(collectionView.contentInset.top - topInset) > 0.5
            || abs(collectionView.contentInset.bottom - bottomInset) > 0.5
        {
            collectionView.contentInset = UIEdgeInsets(top: topInset, left: 0, bottom: bottomInset, right: 0)
            collectionView.scrollIndicatorInsets = UIEdgeInsets(top: topInset, left: 0, bottom: bottomInset, right: 0)
        }
        if !hasAppliedInitialTopOffset && collectionView.bounds.height > 0 && topInset > 0 {
            hasAppliedInitialTopOffset = true
            collectionView.contentOffset = CGPoint(x: 0, y: -topInset)
        }
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            applySnapshot(rebuildLayout: true)
        }
    }

    // MARK: - Hierarchy (Immersive Floating Buttons Only — Zero Fixed Header Bar)

    private func setupHierarchy() {
        ambientGlowView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(ambientGlowView)

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.alwaysBounceVertical = true
        collectionView.delegate = self
        collectionView.prefetchDataSource = self

        refreshControl.addTarget(self, action: #selector(handlePullRefresh), for: .valueChanged)
        collectionView.refreshControl = refreshControl

        collectionView.register(CuratedScrollableHeaderCell.self, forCellWithReuseIdentifier: CuratedScrollableHeaderCell.reuseIdentifier)
        collectionView.register(CuratedPresetChipCell.self, forCellWithReuseIdentifier: CuratedPresetChipCell.reuseIdentifier)
        collectionView.register(CuratedStudioHelixBannerCell.self, forCellWithReuseIdentifier: CuratedStudioHelixBannerCell.reuseIdentifier)
        collectionView.register(CuratedSpotlightHeroCell.self, forCellWithReuseIdentifier: CuratedSpotlightHeroCell.reuseIdentifier)
        collectionView.register(LandscapeCardCell.self, forCellWithReuseIdentifier: LandscapeCardCell.reuseIdentifier)
        collectionView.register(CuratedPodiumLeaderCell.self, forCellWithReuseIdentifier: CuratedPodiumLeaderCell.reuseIdentifier)
        collectionView.register(CuratedPodiumCardCell.self, forCellWithReuseIdentifier: CuratedPodiumCardCell.reuseIdentifier)
        collectionView.register(CuratedHonorListCell.self, forCellWithReuseIdentifier: CuratedHonorListCell.reuseIdentifier)
        collectionView.register(CuratedCriticCardCell.self, forCellWithReuseIdentifier: CuratedCriticCardCell.reuseIdentifier)
        collectionView.register(CuratedVarietyStageCell.self, forCellWithReuseIdentifier: CuratedVarietyStageCell.reuseIdentifier)
        collectionView.register(PosterCardCell.self, forCellWithReuseIdentifier: PosterCardCell.reuseIdentifier)
        collectionView.register(
            ShelfHeaderReusableView.self,
            forSupplementaryViewOfKind: ShelfHeaderReusableView.elementKind,
            withReuseIdentifier: ShelfHeaderReusableView.reuseIdentifier
        )
        view.addSubview(collectionView)

        // Independent Left Circular Floating Liquid Glass Back Button (40x40)
        backGlassButton.translatesAutoresizingMaskIntoConstraints = false
        backGlassButton.isAccessibilityElement = true
        backGlassButton.accessibilityTraits = .button
        backGlassButton.accessibilityLabel = "返回"
        backGlassButton.accessibilityIdentifier = "marco.curated.back"
        let backTap = UITapGestureRecognizer(target: self, action: #selector(handleBackTapped))
        backGlassButton.addGestureRecognizer(backTap)
        view.addSubview(backGlassButton)

        backIconView.translatesAutoresizingMaskIntoConstraints = false
        backIconView.image = MarcoSymbols.image("chevron.left", pointSize: 16, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        backIconView.tintColor = MarcoColors.primaryText
        backIconView.contentMode = .scaleAspectFit
        backIconView.isUserInteractionEnabled = false
        backGlassButton.contentView.addSubview(backIconView)

        // Independent Right Circular Floating Liquid Glass Search Button (40x40)
        searchGlassButton.translatesAutoresizingMaskIntoConstraints = false
        searchGlassButton.isAccessibilityElement = true
        searchGlassButton.accessibilityTraits = .button
        searchGlassButton.accessibilityLabel = "搜索精选片单"
        searchGlassButton.accessibilityIdentifier = "marco.curated.search"
        let searchTap = UITapGestureRecognizer(target: self, action: #selector(handleSearchTapped))
        searchGlassButton.addGestureRecognizer(searchTap)
        view.addSubview(searchGlassButton)

        searchIconView.translatesAutoresizingMaskIntoConstraints = false
        searchIconView.image = MarcoSymbols.image("magnifyingglass", pointSize: 15, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        searchIconView.tintColor = MarcoColors.primaryText
        searchIconView.contentMode = .scaleAspectFit
        searchIconView.isUserInteractionEnabled = false
        searchGlassButton.contentView.addSubview(searchIconView)

        NSLayoutConstraint.activate([
            ambientGlowView.topAnchor.constraint(equalTo: view.topAnchor),
            ambientGlowView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            ambientGlowView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ambientGlowView.heightAnchor.constraint(equalToConstant: 420),

            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            // Safe-area bound independent floating circular buttons (landscape notch/Dynamic Island safe)
            backGlassButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            backGlassButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            backGlassButton.widthAnchor.constraint(equalToConstant: 40),
            backGlassButton.heightAnchor.constraint(equalToConstant: 40),

            backIconView.centerXAnchor.constraint(equalTo: backGlassButton.contentView.centerXAnchor, constant: -1),
            backIconView.centerYAnchor.constraint(equalTo: backGlassButton.contentView.centerYAnchor),
            backIconView.widthAnchor.constraint(equalToConstant: 18),
            backIconView.heightAnchor.constraint(equalToConstant: 18),

            searchGlassButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            searchGlassButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            searchGlassButton.widthAnchor.constraint(equalToConstant: 40),
            searchGlassButton.heightAnchor.constraint(equalToConstant: 40),

            searchIconView.centerXAnchor.constraint(equalTo: searchGlassButton.contentView.centerXAnchor),
            searchIconView.centerYAnchor.constraint(equalTo: searchGlassButton.contentView.centerYAnchor),
            searchIconView.widthAnchor.constraint(equalToConstant: 18),
            searchIconView.heightAnchor.constraint(equalToConstant: 18),
        ])
    }

    // MARK: - Differentiated Compositional Layout

    private func makeLayout() -> UICollectionViewCompositionalLayout {
        UICollectionViewCompositionalLayout { [weak self] sectionIndex, env in
            guard let self = self else { return nil }
            let sections = self.dataSource?.snapshot().sectionIdentifiers ?? []
            guard sectionIndex < sections.count else { return nil }
            let isRegular = env.traitCollection.horizontalSizeClass == .regular
            let margin = MarcoSpacing.horizontalMargin(for: env.traitCollection)
            let containerWidth = max(env.container.effectiveContentSize.width - margin * 2, 280)

            let sectionHeaderItem = NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .estimated(42)),
                elementKind: ShelfHeaderReusableView.elementKind,
                alignment: .top
            )

            switch sections[sectionIndex] {
            case .header:
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .estimated(154))
                )
                let group = NSCollectionLayoutGroup.vertical(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .estimated(154)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: margin, bottom: 12, trailing: margin)
                return sec

            case .presets:
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .estimated(100), heightDimension: .absolute(34))
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .estimated(100), heightDimension: .absolute(34)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.orthogonalScrollingBehavior = .continuous
                sec.interGroupSpacing = 8
                sec.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: margin, bottom: 16, trailing: margin)
                return sec

            case .studioHelixBanner:
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(84))
                )
                let group = NSCollectionLayoutGroup.vertical(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(84)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: margin, bottom: 18, trailing: margin)
                return sec

            case .trendingHero:
                let heroHeight: CGFloat = isRegular
                    ? min(round(containerWidth * 9.0 / 16.0), 380)
                    : max(round(containerWidth * 9.0 / 16.0), 214)
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(heroHeight))
                )
                let group = NSCollectionLayoutGroup.vertical(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(heroHeight)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: margin, bottom: 18, trailing: margin)
                return sec

            case .trendingFeatured:
                let cols = 2
                let spacing: CGFloat = isRegular ? 16 : 12
                let itemWidth = floor((containerWidth - spacing * CGFloat(cols - 1)) / CGFloat(cols))
                let itemHeight = round(itemWidth * (9.0 / 16.0)) + 56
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
                sec.interGroupSpacing = isRegular ? 18 : 14
                sec.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: margin, bottom: 18, trailing: margin)
                sec.boundarySupplementaryItems = [sectionHeaderItem]
                return sec

            case .podiumLeader:
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(166))
                )
                let group = NSCollectionLayoutGroup.vertical(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(166)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: margin, bottom: 12, trailing: margin)
                return sec

            case .podiumRow:
                let cols = isRegular ? 3 : 2
                let spacing: CGFloat = isRegular ? 16 : 12
                let itemWidth = floor((containerWidth - spacing * CGFloat(cols - 1)) / CGFloat(cols))
                let posterW = max(itemWidth - 16, 80)
                let itemHeight = round(posterW * 1.38) + 84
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
                sec.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: margin, bottom: 18, trailing: margin)
                return sec

            case .honorList:
                let cols = (isRegular && containerWidth >= 820) ? 2 : 1
                let spacing: CGFloat = 14
                let rowHeight: CGFloat = isRegular ? 140 : 134
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(
                        widthDimension: .fractionalWidth(1.0 / CGFloat(cols)),
                        heightDimension: .absolute(rowHeight)
                    )
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(rowHeight)),
                    subitem: item,
                    count: cols
                )
                group.interItemSpacing = .fixed(spacing)
                let sec = NSCollectionLayoutSection(group: group)
                sec.interGroupSpacing = 12
                sec.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: margin, bottom: 24, trailing: margin)
                sec.boundarySupplementaryItems = [sectionHeaderItem]
                return sec

            case .criticGrid:
                let cols = (isRegular && containerWidth >= 820) ? 3 : 2
                let spacing: CGFloat = isRegular ? 16 : 12
                let itemWidth = floor((containerWidth - spacing * CGFloat(cols - 1)) / CGFloat(cols))
                let posterW = max(itemWidth - 16, 80)
                let itemHeight = round(posterW * 1.28) + 126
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
                sec.interGroupSpacing = isRegular ? 18 : 14
                sec.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: margin, bottom: 24, trailing: margin)
                return sec

            case .varietyStage:
                let cols = isRegular ? 2 : 1
                let spacing: CGFloat = 16
                let itemWidth = floor((containerWidth - spacing * CGFloat(cols - 1)) / CGFloat(cols))
                let itemHeight = round(itemWidth * (9.0 / 16.0)) + 98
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
                sec.interGroupSpacing = 16
                sec.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: margin, bottom: 24, trailing: margin)
                return sec

            case .posterWall:
                let cols: Int
                if isRegular {
                    cols = containerWidth >= 860 ? 5 : 4
                } else {
                    cols = 3
                }
                let spacing: CGFloat = isRegular ? 16 : 11
                let itemWidth = floor((containerWidth - spacing * CGFloat(cols - 1)) / CGFloat(cols))
                // Strict +68pt text height budget for crisp 2-line title + 1-line subtitle without clipping
                let itemHeight = itemWidth * 1.5 + 68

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
                sec.interGroupSpacing = isRegular ? 20 : 16
                sec.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: margin, bottom: 24, trailing: margin)
                if sections.contains(.trendingHero) || sections.contains(.trendingFeatured) {
                    sec.boundarySupplementaryItems = [sectionHeaderItem]
                }
                return sec
            }
        }
    }

    // MARK: - Diffable Data Source

    private func configureDataSource() {
        dataSource = UICollectionViewDiffableDataSource<SectionKind, WallItem>(
            collectionView: collectionView
        ) { [weak self] collectionView, indexPath, item in
            guard let self = self else { return nil }
            switch item {
            case .header(let presetId, let badge, let title, let subtitle, let accentHex, let itemCount, let isStudio):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedScrollableHeaderCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedScrollableHeaderCell
                cell.configure(
                    badge: badge,
                    title: title,
                    subtitle: subtitle,
                    accentColor: Self.color(fromHex: accentHex),
                    itemCount: itemCount,
                    isStudio: isStudio,
                    onLaunchHelix: { [weak self] in
                        self?.launchStudioHelix(for: presetId)
                    }
                )
                return cell

            case .preset(_, let title, let accentHex, let selected, let isStudio):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedPresetChipCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedPresetChipCell
                cell.configure(
                    title: title,
                    accentColor: Self.color(fromHex: accentHex),
                    selected: selected,
                    isStudio: isStudio
                )
                return cell

            case .studioHelixBanner(_, let title, let subtitle, let accentHex):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedStudioHelixBannerCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedStudioHelixBannerCell
                cell.configure(
                    title: title,
                    subtitle: subtitle,
                    accentColor: Self.color(fromHex: accentHex)
                )
                return cell

            case .trendingHero(_, let video, let rank):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedSpotlightHeroCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedSpotlightHeroCell
                cell.configure(video: video, rank: rank)
                return cell

            case .trendingFeatured(let presetId, let video, let rank):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: LandscapeCardCell.reuseIdentifier,
                    for: indexPath
                ) as! LandscapeCardCell
                var subParts: [String] = []
                if !video.year.isEmpty { subParts.append(video.year) }
                if !video.area.isEmpty { subParts.append(video.area) }
                if let score = video.doubanScore, score > 0 {
                    subParts.append(String(format: "★ %.1f", score))
                }
                let badge = video.remarks.isEmpty ? "#\(rank)" : "#\(rank) · \(video.remarks)"
                cell.configure(
                    with: PosterCardModel(
                        id: "feat|\(presetId)|\(video.id)",
                        title: video.title,
                        subtitle: subParts.isEmpty ? nil : subParts.joined(separator: " · "),
                        badge: badge,
                        rating: nil,
                        posterURL: CuratedDiscoveryService.backdropFor(video),
                        isPrivate: false,
                        year: video.year
                    ),
                    showPlayGlyph: false
                )
                return cell

            case .podiumCard(_, let video, let rank, let isLeaderCard):
                if isLeaderCard {
                    let cell = collectionView.dequeueReusableCell(
                        withReuseIdentifier: CuratedPodiumLeaderCell.reuseIdentifier,
                        for: indexPath
                    ) as! CuratedPodiumLeaderCell
                    cell.configure(video: video, summary: Self.editorialHighlight(for: video))
                    return cell
                } else {
                    let cell = collectionView.dequeueReusableCell(
                        withReuseIdentifier: CuratedPodiumCardCell.reuseIdentifier,
                        for: indexPath
                    ) as! CuratedPodiumCardCell
                    cell.configure(video: video, rank: rank)
                    return cell
                }

            case .honorRow(_, let video, let rank):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedHonorListCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedHonorListCell
                cell.configure(video: video, rank: rank, summary: Self.editorialHighlight(for: video))
                return cell

            case .criticCard(_, let video, let freshPercent):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedCriticCardCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedCriticCardCell
                cell.configure(video: video, freshPercent: freshPercent, highlight: Self.criticHighlight(for: video))
                return cell

            case .varietyStage(_, let video):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedVarietyStageCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedVarietyStageCell
                cell.configure(video: video)
                return cell

            case .posterWallVideo(let presetId, let video):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PosterCardCell.reuseIdentifier,
                    for: indexPath
                ) as! PosterCardCell
                let rating = video.doubanScore.flatMap { $0 > 0 ? String(format: "%.1f", $0) : nil }
                let sub = [video.year, video.area].filter { !$0.isEmpty }.joined(separator: " · ")
                cell.configure(with: PosterCardModel(
                    id: "\(presetId)|\(video.id)",
                    title: video.title,
                    subtitle: sub.isEmpty ? (video.tag.isEmpty ? nil : video.tag) : sub,
                    badge: video.remarks.isEmpty ? nil : video.remarks,
                    rating: rating,
                    posterURL: video.poster,
                    isPrivate: false,
                    year: video.year
                ))
                return cell
            }
        }

        dataSource.supplementaryViewProvider = { [weak self] collectionView, kind, indexPath in
            guard kind == ShelfHeaderReusableView.elementKind,
                  let self = self
            else { return nil }
            let header = collectionView.dequeueReusableSupplementaryView(
                ofKind: kind,
                withReuseIdentifier: ShelfHeaderReusableView.reuseIdentifier,
                for: indexPath
            ) as! ShelfHeaderReusableView

            let sections = self.dataSource.snapshot().sectionIdentifiers
            guard indexPath.section < sections.count else { return header }
            switch sections[indexPath.section] {
            case .trendingFeatured:
                header.configure(title: "焦点热映", subtitle: "本周飙升 Top 2–5")
            case .honorList:
                header.configure(
                    title: self.activePresetId == "douban_top" ? "影史口碑荣誉榜" : "华语热播口碑榜",
                    subtitle: "按综合评分与热度排序"
                )
            case .posterWall:
                header.configure(
                    title: self.activePresetId == "weekly_trending" ? "更多本周趋势" : "全部精选片单",
                    subtitle: nil
                )
            default:
                header.configure(title: "", subtitle: nil)
            }
            return header
        }
    }

    // MARK: - UICollectionViewDataSourcePrefetching

    public func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        for indexPath in indexPaths {
            guard let item = dataSource.itemIdentifier(for: indexPath),
                  let pair = item.videoAndLandscapeFlag
            else { continue }
            let url = pair.useBackdrop ? CuratedDiscoveryService.backdropFor(pair.video) : pair.video.poster
            PosterImageLoader.shared.prefetch(
                urlString: url,
                isPrivate: false,
                title: pair.video.title,
                year: pair.video.year,
                maxPixelDimension: pair.useBackdrop ? 1080 : 720
            )
        }
    }

    public func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
        for indexPath in indexPaths {
            guard let item = dataSource.itemIdentifier(for: indexPath),
                  let pair = item.videoAndLandscapeFlag
            else { continue }
            let url = pair.useBackdrop ? CuratedDiscoveryService.backdropFor(pair.video) : pair.video.poster
            PosterImageLoader.shared.cancelPrefetch(
                urlString: url,
                isPrivate: false
            )
        }
    }

    // MARK: - Data Hydration & Live Refresh

    private func hydrateImmediateData() {
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            let demo = SimulatorDemoFixtures.videos
            for (idx, spec) in CuratedDiscoveryService.modules.enumerated() {
                let rotated = Array(demo.dropFirst(idx % max(demo.count, 1)) + demo.prefix(idx % max(demo.count, 1)))
                videosByPreset[spec.id] = rotated
            }
            if let initId = initialPresetId, let injected = injectedVideos, !injected.isEmpty {
                videosByPreset[initId] = injected
            }
            return
        }
        #endif

        _ = CuratedDiscoveryService.warmFromDisk()
        for spec in CuratedDiscoveryService.modules {
            videosByPreset[spec.id] = CuratedDiscoveryService.peekModule(spec)
        }
        if let initId = initialPresetId, let injected = injectedVideos, !injected.isEmpty {
            videosByPreset[initId] = injected
        }
    }

    private func refreshLiveIfNeeded(force: Bool) {
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            refreshControl.endRefreshing()
            return
        }
        #endif

        loadTask?.cancel()
        loadTask = Task { [weak self] in
            let fetched = await CuratedDiscoveryService.refreshAllModules(
                forceRefresh: force,
                onWaveCompleted: { [weak self] _, waveModules in
                    Task { @MainActor [weak self] in
                        guard let self = self else { return }
                        var changed = false
                        for mod in waveModules where !mod.items.isEmpty {
                            self.videosByPreset[mod.id] = mod.items
                            changed = true
                        }
                        if changed {
                            self.applySnapshot(rebuildLayout: false)
                        }
                    }
                }
            )
            await MainActor.run { [weak self] in
                guard let self = self, !Task.isCancelled else { return }
                for mod in fetched where !mod.items.isEmpty {
                    self.videosByPreset[mod.id] = mod.items
                }
                self.refreshControl.endRefreshing()
                self.applySnapshot(rebuildLayout: false)
            }
        }
    }

    private func currentVideosForActivePreset() -> [CmsVideo] {
        let raw: [CmsVideo]
        if activePresetId == Self.allPresetsId {
            var seenTitles = Set<String>()
            var seenIds = Set<String>()
            var combined: [CmsVideo] = []
            for spec in CuratedDiscoveryService.modules {
                for v in (videosByPreset[spec.id] ?? spec.seedItems) {
                    if seenIds.insert(v.id).inserted && seenTitles.insert(v.title).inserted {
                        combined.append(v)
                    }
                }
            }
            return combined
        } else if let hit = videosByPreset[activePresetId], !hit.isEmpty {
            raw = hit
        } else {
            raw = CuratedDiscoveryService.modules.first(where: { $0.id == activePresetId })?.seedItems ?? []
        }

        var seenIds = Set<String>()
        return raw.filter { seenIds.insert($0.id).inserted }
    }

    private func applySnapshot(rebuildLayout: Bool) {
        let prefs = store.storage.preferences()
        ambientGlowView.isHidden = !prefs.ambientGlowEnabled

        let matchedSpec = CuratedDiscoveryService.modules.first(where: { $0.id == activePresetId })
        let headerTitle: String
        let headerSubtitle: String
        let headerBadge: String
        let accentHex: UInt32
        if activePresetId == initialPresetId, let ct = customTitle, !ct.isEmpty {
            headerTitle = ct
            headerSubtitle = customSubtitle ?? matchedSpec?.subtitle ?? "精选发现片单"
            headerBadge = matchedSpec?.badgeText ?? "精选发现"
            accentHex = matchedSpec?.accentHex ?? 0x0A84FF
        } else if let spec = matchedSpec {
            headerTitle = spec.title
            headerSubtitle = spec.subtitle
            headerBadge = spec.badgeText
            accentHex = spec.accentHex
        } else {
            headerTitle = "精选发现"
            headerSubtitle = "多维精选片单 · 自动匹配自有片源"
            headerBadge = "精选专题"
            accentHex = 0x0A84FF
        }

        if let spec = matchedSpec {
            ambientGlowView.setDominantColor(Self.color(fromHex: spec.accentHex), animated: true)
        } else {
            ambientGlowView.resetToDefault(animated: true)
        }

        let videos = currentVideosForActivePreset()
        let isStudio = Self.studioHelixPresetIds.contains(activePresetId)
        let isRegular = traitCollection.horizontalSizeClass == .regular

        var snapshot = NSDiffableDataSourceSnapshot<SectionKind, WallItem>()
        snapshot.appendSections([.header, .presets])
        snapshot.appendItems([
            .header(
                presetId: activePresetId,
                badge: headerBadge,
                title: headerTitle,
                subtitle: headerSubtitle,
                accentHex: accentHex,
                itemCount: videos.count,
                isStudio: isStudio
            ),
        ], toSection: .header)

        var presetItems: [WallItem] = [
            .preset(
                id: Self.allPresetsId,
                title: "全部精选",
                accentHex: 0x0A84FF,
                selected: activePresetId == Self.allPresetsId,
                isStudio: false
            ),
        ]
        for spec in CuratedDiscoveryService.modules {
            presetItems.append(.preset(
                id: spec.id,
                title: spec.title,
                accentHex: spec.accentHex,
                selected: activePresetId == spec.id,
                isStudio: Self.studioHelixPresetIds.contains(spec.id)
            ))
        }
        snapshot.appendItems(presetItems, toSection: .presets)

        // Differentiated Native Section Composition per activePresetId
        switch activePresetId {
        case "weekly_trending":
            if let first = videos.first {
                snapshot.appendSections([.trendingHero])
                snapshot.appendItems([.trendingHero(presetId: activePresetId, video: first, rank: 1)], toSection: .trendingHero)
            }
            if videos.count >= 2 {
                let endIdx = min(5, videos.count)
                let featured = videos[1..<endIdx].enumerated().map { offset, video in
                    WallItem.trendingFeatured(presetId: activePresetId, video: video, rank: offset + 2)
                }
                snapshot.appendSections([.trendingFeatured])
                snapshot.appendItems(featured, toSection: .trendingFeatured)
            }
            if videos.count > 5 {
                snapshot.appendSections([.posterWall])
                let rest = videos[5...].map { WallItem.posterWallVideo(presetId: activePresetId, video: $0) }
                snapshot.appendItems(rest, toSection: .posterWall)
            }

        case "douban_top", "cn_hot":
            if !videos.isEmpty {
                let topCount = min(3, videos.count)
                if isRegular {
                    snapshot.appendSections([.podiumRow])
                    let podiumItems = videos[0..<topCount].enumerated().map { idx, video in
                        WallItem.podiumCard(presetId: activePresetId, video: video, rank: idx + 1, isLeaderCard: false)
                    }
                    snapshot.appendItems(podiumItems, toSection: .podiumRow)
                } else {
                    snapshot.appendSections([.podiumLeader])
                    snapshot.appendItems([
                        .podiumCard(presetId: activePresetId, video: videos[0], rank: 1, isLeaderCard: true),
                    ], toSection: .podiumLeader)
                    if topCount >= 2 {
                        snapshot.appendSections([.podiumRow])
                        let runners = videos[1..<topCount].enumerated().map { offset, video in
                            WallItem.podiumCard(presetId: activePresetId, video: video, rank: offset + 2, isLeaderCard: false)
                        }
                        snapshot.appendItems(runners, toSection: .podiumRow)
                    }
                }
            }
            if videos.count > 3 {
                snapshot.appendSections([.honorList])
                let honorItems = videos[3...].enumerated().map { offset, video in
                    WallItem.honorRow(presetId: activePresetId, video: video, rank: offset + 4)
                }
                snapshot.appendItems(honorItems, toSection: .honorList)
            }

        case "rotten_tomatoes":
            if !videos.isEmpty {
                snapshot.appendSections([.criticGrid])
                let criticItems = videos.map { video in
                    WallItem.criticCard(
                        presetId: activePresetId,
                        video: video,
                        freshPercent: Self.resolvedFreshPercent(for: video)
                    )
                }
                snapshot.appendItems(criticItems, toSection: .criticGrid)
            }

        case "cn_variety":
            if !videos.isEmpty {
                snapshot.appendSections([.varietyStage])
                let stageItems = videos.map { WallItem.varietyStage(presetId: activePresetId, video: $0) }
                snapshot.appendItems(stageItems, toSection: .varietyStage)
            }

        case "marvel", "dc", "disney":
            snapshot.appendSections([.studioHelixBanner])
            snapshot.appendItems([
                .studioHelixBanner(
                    presetId: activePresetId,
                    title: headerTitle,
                    subtitle: "双指缩放 · 竖向 3D 海报螺旋画廊",
                    accentHex: accentHex
                ),
            ], toSection: .studioHelixBanner)
            if !videos.isEmpty {
                snapshot.appendSections([.posterWall])
                snapshot.appendItems(videos.map { .posterWallVideo(presetId: activePresetId, video: $0) }, toSection: .posterWall)
            }

        default:
            if let first = videos.first {
                snapshot.appendSections([.trendingHero])
                snapshot.appendItems([.trendingHero(presetId: activePresetId, video: first, rank: 1)], toSection: .trendingHero)
            }
            if videos.count > 1 {
                snapshot.appendSections([.posterWall])
                snapshot.appendItems(videos[1...].map { .posterWallVideo(presetId: activePresetId, video: $0) }, toSection: .posterWall)
            }
        }

        dataSource.apply(snapshot, animatingDifferences: false)
        if rebuildLayout {
            collectionView.setCollectionViewLayout(makeLayout(), animated: false)
        }
    }

    // MARK: - Actions & Navigation

    @objc private func handleBackTapped() {
        MarcoHaptics.light()
        if let nav = navigationController, nav.viewControllers.count > 1 {
            nav.popViewController(animated: true)
        } else if presentingViewController != nil {
            dismiss(animated: true)
        } else {
            marcoRootCoordinator?.selectSection(.home)
        }
    }

    @objc private func handleSearchTapped() {
        MarcoHaptics.selection()
        if let onRequestSearch = onRequestSearch {
            onRequestSearch("")
        } else {
            marcoRootCoordinator?.openSearch(withQuery: nil)
        }
    }

    @objc private func handlePullRefresh() {
        refreshLiveIfNeeded(force: true)
    }

    @objc private func handleStateChanged() {
        applySnapshot(rebuildLayout: false)
    }

    private func launchStudioHelix(for presetId: String, sourceView: UIView? = nil) {
        let targetId = (presetId == Self.allPresetsId) ? "marvel" : presetId
        let spec = CuratedDiscoveryService.modules.first(where: { $0.id == targetId })
        let items = videosByPreset[targetId] ?? spec?.seedItems ?? currentVideosForActivePreset()
        let title = spec?.title ?? "制片厂画廊"
        let subtitle = spec?.subtitle ?? "3D 螺旋海报巡礼"

        if let coord = marcoRootCoordinator {
            coord.pushStudioRibbonHelix(
                initialPresetId: targetId,
                customTitle: title,
                customSubtitle: subtitle,
                initialVideos: items,
                sourceViewProvider: sourceView.map { view in { [weak view] in view } }
            )
        } else {
            let helix = StudioRibbonHelixViewController(
                store: store,
                initialPresetId: targetId,
                initialTitle: title,
                initialSubtitle: subtitle,
                initialVideos: items
            )
            if let sourceView = sourceView {
                MarcoZoomTransitionHelper.push(
                    helix,
                    on: navigationController,
                    from: { [weak sourceView] in sourceView }
                )
            } else {
                navigationController?.pushViewController(helix, animated: true)
            }
        }
    }

    // MARK: - Selection

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let item = dataSource.itemIdentifier(for: indexPath) else { return }
        switch item {
        case .header:
            return

        case .studioHelixBanner(let presetId, _, _, _):
            MarcoHaptics.selection()
            launchStudioHelix(for: presetId, sourceView: collectionView.cellForItem(at: indexPath))

        case .preset(let id, _, _, _, let isStudio):
            MarcoHaptics.selection()
            if isStudio {
                launchStudioHelix(for: id)
                return
            }
            guard id != activePresetId else { return }
            activePresetId = id
            applySnapshot(rebuildLayout: true)

        default:
            guard let pair = item.videoAndLandscapeFlag else { return }
            MarcoHaptics.selection()
            openVideoDetail(pair.video, at: indexPath)
        }
    }

    private func openVideoDetail(_ video: CmsVideo, at indexPath: IndexPath) {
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

        let detail = VideoDetailViewController(
            store: store,
            site: site,
            video: video,
            initialSources: [],
            autoResumeHistory: nil
        )
        let cell = collectionView.cellForItem(at: indexPath)
        let sourceView: UIView? = (cell as? PosterCardCell)?.zoomSourceView
            ?? (cell as? LandscapeCardCell)?.zoomSourceView
            ?? (cell as? CuratedZoomableCell)?.zoomSourceView
        MarcoZoomTransitionHelper.push(
            detail,
            on: navigationController,
            from: { [weak sourceView] in sourceView }
        )
    }

    // MARK: - Formatting & Helpers

    private static func resolvedFreshPercent(for video: CmsVideo) -> Int {
        if let rt = video.rtScore, rt > 0 {
            return min(max(rt, 50), 100)
        }
        if video.remarks.contains("%") {
            let digits = video.remarks.filter { $0.isNumber }
            if let parsed = Int(digits), parsed >= 50, parsed <= 100 {
                return parsed
            }
        }
        if let db = video.doubanScore, db > 0 {
            return min(max(Int(round(db * 10.6)), 82), 99)
        }
        return 92
    }

    private static func editorialHighlight(for video: CmsVideo) -> String {
        let desc = video.description.trimmingCharacters(in: .whitespacesAndNewlines)
        if !desc.isEmpty {
            return desc
        }
        var chunks: [String] = []
        if !video.director.isEmpty {
            chunks.append("导演：\(video.director)")
        }
        if !video.actor.isEmpty {
            chunks.append("主演：\(video.actor)")
        }
        if !video.remarks.isEmpty && !video.remarks.hasPrefix("豆瓣") {
            chunks.append(video.remarks)
        }
        if chunks.isEmpty {
            return "影迷公认高分口碑佳作，点击自动匹配自有高速片源。"
        }
        return chunks.joined(separator: " · ")
    }

    private static func criticHighlight(for video: CmsVideo) -> String {
        let desc = video.description.trimmingCharacters(in: .whitespacesAndNewlines)
        if !desc.isEmpty {
            return desc
        }
        if !video.actor.isEmpty {
            return "影评认证口碑力荐 · \(video.actor)"
        }
        if !video.remarks.isEmpty {
            return "海外权威影评认证 · \(video.remarks)"
        }
        return "烂番茄新鲜认证口碑佳作"
    }

    private static func color(fromHex hex: UInt32) -> UIColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: 1.0)
    }
}

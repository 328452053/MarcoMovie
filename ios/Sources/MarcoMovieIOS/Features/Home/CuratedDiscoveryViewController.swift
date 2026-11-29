// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Requirement 6 Differentiated Curated Discovery Showcase
// (Pure Ordinary Curated Topics + 5 Bespoke Visual Layouts + Dedicated 2-Finger Pinch & 3-Finger Creative Gestures)

import MarcoIOSCore
import UIKit

/// Backwards-compatible alias preserved for existing routes and simulator verification tests.
public typealias CuratedDiscoveryViewController = CuratedPosterWallViewController

// MARK: - Zoom Source Protocol for Custom Curated Cells

private protocol CuratedZoomableCell: AnyObject {
    var zoomSourceView: UIView { get }
}

// MARK: - Variety Genre Cluster Classifier (cn_variety)

private enum VarietyGenreCluster: Int, CaseIterable {
    case all = 0
    case realityTravel = 1
    case comedyTalk = 2
    case musicStage = 3
    case mysteryCompete = 4

    var displayTitle: String {
        switch self {
        case .all: return "全部综艺"
        case .realityTravel: return "真人秀·旅行"
        case .comedyTalk: return "喜剧·脱口秀"
        case .musicStage: return "音综·舞台"
        case .mysteryCompete: return "推理·竞技"
        }
    }

    var neonAccentColor: UIColor {
        switch self {
        case .all: return UIColor(red: 0.75, green: 0.35, blue: 0.95, alpha: 1.0)
        case .realityTravel: return UIColor(red: 0.22, green: 0.76, blue: 0.98, alpha: 1.0)
        case .comedyTalk: return UIColor(red: 1.00, green: 0.48, blue: 0.28, alpha: 1.0)
        case .musicStage: return UIColor(red: 0.86, green: 0.32, blue: 0.96, alpha: 1.0)
        case .mysteryCompete: return UIColor(red: 0.18, green: 0.86, blue: 0.62, alpha: 1.0)
        }
    }

    var badgeLabel: String {
        switch self {
        case .all: return "舞台精选"
        case .realityTravel: return "真人秀·旅行"
        case .comedyTalk: return "喜剧·脱口秀"
        case .musicStage: return "音综·舞台"
        case .mysteryCompete: return "推理·竞技"
        }
    }

    static func classify(_ video: CmsVideo) -> VarietyGenreCluster {
        let haystack = "\(video.title) \(video.remarks) \(video.tag) \(video.description)"
        let musicKeys = ["音乐", "歌手", "舞台", "声生", "乐队", "说唱", "唱"]
        if musicKeys.contains(where: { haystack.contains($0) }) {
            return .musicStage
        }
        let mysteryKeys = ["推理", "悬疑", "侦探", "密室", "竞技", "竞演", "奔跑", "探案"]
        if mysteryKeys.contains(where: { haystack.contains($0) }) {
            return .mysteryCompete
        }
        let comedyKeys = ["喜剧", "脱口秀", "喜人", "星期六", "毛雪汪", "访谈", "搞笑", "笑"]
        if comedyKeys.contains(where: { haystack.contains($0) }) {
            return .comedyTalk
        }
        let realityKeys = ["真人秀", "旅行", "出发", "花儿", "种地", "慢综", "生活", "向往"]
        if realityKeys.contains(where: { haystack.contains($0) }) {
            return .realityTravel
        }
        // Deterministic fallback bucket so demo fixtures still cluster cleanly
        let hash = abs(video.id.hashValue) % 4
        return VarietyGenreCluster(rawValue: hash + 1) ?? .realityTravel
    }
}

// MARK: - Scrollable Editorial Header Cell (Pure Topic Editorial Header, Zero 3D Gallery Entry)

private final class CuratedScrollableHeaderCell: UICollectionViewCell {
    static let reuseIdentifier = "CuratedScrollableHeaderCell"

    private let metaRow = UIStackView()
    private let eyebrowContainer = UIView()
    private let eyebrowDot = UIView()
    private let eyebrowLabel = UILabel()
    private let countLabel = UILabel()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let gestureHintLabel = UILabel()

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

        metaRow.translatesAutoresizingMaskIntoConstraints = false
        metaRow.axis = .horizontal
        metaRow.alignment = .center
        metaRow.spacing = 10
        contentView.addSubview(metaRow)

        eyebrowContainer.translatesAutoresizingMaskIntoConstraints = false
        eyebrowContainer.backgroundColor = MarcoColors.subtleFill
        eyebrowContainer.applyContinuousCorners(12)
        eyebrowContainer.applyHairlineBorder()

        eyebrowDot.translatesAutoresizingMaskIntoConstraints = false
        eyebrowDot.layer.cornerRadius = 3.5
        eyebrowDot.clipsToBounds = true
        eyebrowContainer.addSubview(eyebrowDot)

        eyebrowLabel.translatesAutoresizingMaskIntoConstraints = false
        eyebrowLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .semibold)
        eyebrowLabel.textColor = MarcoColors.secondaryText
        eyebrowLabel.numberOfLines = 1
        eyebrowContainer.addSubview(eyebrowLabel)

        countLabel.font = MarcoTypography.monospacedDigits(size: 12.5, weight: .medium, textStyle: .footnote)
        countLabel.textColor = MarcoColors.tertiaryText
        countLabel.numberOfLines = 1

        metaRow.addArrangedSubview(eyebrowContainer)
        metaRow.addArrangedSubview(countLabel)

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

        gestureHintLabel.translatesAutoresizingMaskIntoConstraints = false
        gestureHintLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .medium)
        gestureHintLabel.textColor = MarcoColors.tertiaryText
        gestureHintLabel.numberOfLines = 1
        gestureHintLabel.lineBreakMode = .byTruncatingTail
        contentView.addSubview(gestureHintLabel)

        NSLayoutConstraint.activate([
            // Leave top 52pt clear for the floating Back / Mode Pill / Search Liquid Glass controls
            metaRow.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 52),
            metaRow.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            metaRow.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor),

            eyebrowContainer.heightAnchor.constraint(equalToConstant: 24),
            eyebrowDot.leadingAnchor.constraint(equalTo: eyebrowContainer.leadingAnchor, constant: 9),
            eyebrowDot.centerYAnchor.constraint(equalTo: eyebrowContainer.centerYAnchor),
            eyebrowDot.widthAnchor.constraint(equalToConstant: 7),
            eyebrowDot.heightAnchor.constraint(equalToConstant: 7),

            eyebrowLabel.leadingAnchor.constraint(equalTo: eyebrowDot.trailingAnchor, constant: 6),
            eyebrowLabel.trailingAnchor.constraint(equalTo: eyebrowContainer.trailingAnchor, constant: -10),
            eyebrowLabel.centerYAnchor.constraint(equalTo: eyebrowContainer.centerYAnchor),

            titleLabel.topAnchor.constraint(equalTo: metaRow.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),

            gestureHintLabel.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 6),
            gestureHintLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            gestureHintLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            gestureHintLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),
        ])
    }

    func configure(
        badge: String,
        title: String,
        subtitle: String,
        gestureHint: String,
        accentColor: UIColor,
        itemCount: Int
    ) {
        eyebrowDot.backgroundColor = accentColor
        eyebrowLabel.text = badge
        countLabel.text = itemCount > 0 ? "共 \(itemCount) 部精选" : ""
        titleLabel.text = title
        subtitleLabel.text = subtitle
        gestureHintLabel.text = gestureHint
    }
}

// MARK: - Curated Preset Filter Chip Cell (Ordinary Topics Only)

private final class CuratedPresetChipCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedPresetChipCell"

    private let pill = UIView()
    private let dot = UIView()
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

        label.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        label.numberOfLines = 1

        stack.addArrangedSubview(dot)
        stack.addArrangedSubview(label)

        NSLayoutConstraint.activate([
            pill.topAnchor.constraint(equalTo: contentView.topAnchor),
            pill.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            pill.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            pill.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            dot.widthAnchor.constraint(equalToConstant: 7),
            dot.heightAnchor.constraint(equalToConstant: 7),

            stack.topAnchor.constraint(equalTo: pill.topAnchor, constant: 7),
            stack.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -7),
            stack.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -13),
        ])

        addInteraction(UIPointerInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String, accentColor: UIColor, selected: Bool) {
        label.text = title
        dot.backgroundColor = accentColor
        if selected {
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

// MARK: - Topic 1A: Giant 16:9 Spotlight Hero Card Cell (weekly_trending #1 + Spotlight X-Ray)

private final class CuratedSpotlightHeroCell: UICollectionViewCell, CuratedZoomableCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedSpotlightHeroCell"

    private let shadowContainer = UIView()
    private let cardContainer = UIView()
    private let artworkImageView = UIImageView()
    private let scrimView = MarcoScrimOverlayView(
        colors: [
            UIColor.black.withAlphaComponent(0.10),
            UIColor.black.withAlphaComponent(0.28),
            UIColor.black.withAlphaComponent(0.88),
        ],
        locations: [0.0, 0.45, 1.0]
    )

    private let crownBadge = UIView()
    private let crownIcon = UIImageView()
    private let crownLabel = UILabel()

    private let xrayCalloutPill = UIView()
    private let xrayCalloutLabel = UILabel()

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

        // Luminous amber/gold X-Ray Callout pill shown during 3-finger Spotlight X-Ray mode
        xrayCalloutPill.translatesAutoresizingMaskIntoConstraints = false
        xrayCalloutPill.backgroundColor = UIColor(red: 1.0, green: 0.78, blue: 0.22, alpha: 0.95)
        xrayCalloutPill.applyContinuousCorners(11)
        xrayCalloutPill.isHidden = true
        cardContainer.addSubview(xrayCalloutPill)

        xrayCalloutLabel.translatesAutoresizingMaskIntoConstraints = false
        xrayCalloutLabel.font = MarcoTypography.monospacedDigits(size: 11, weight: .bold, textStyle: .caption2)
        xrayCalloutLabel.textColor = UIColor(red: 0.10, green: 0.06, blue: 0.01, alpha: 1.0)
        xrayCalloutLabel.numberOfLines = 1
        xrayCalloutPill.addSubview(xrayCalloutLabel)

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

            xrayCalloutPill.topAnchor.constraint(equalTo: cardContainer.topAnchor, constant: 14),
            xrayCalloutPill.trailingAnchor.constraint(equalTo: cardContainer.trailingAnchor, constant: -14),
            xrayCalloutPill.leadingAnchor.constraint(greaterThanOrEqualTo: crownBadge.trailingAnchor, constant: 8),
            xrayCalloutPill.heightAnchor.constraint(equalToConstant: 24),

            xrayCalloutLabel.leadingAnchor.constraint(equalTo: xrayCalloutPill.leadingAnchor, constant: 9),
            xrayCalloutLabel.trailingAnchor.constraint(equalTo: xrayCalloutPill.trailingAnchor, constant: -9),
            xrayCalloutLabel.centerYAnchor.constraint(equalTo: xrayCalloutPill.centerYAnchor),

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

        updateSurfaceStyle(spotlightGem: false)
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
            updateSurfaceStyle(spotlightGem: !xrayCalloutPill.isHidden)
        }
    }

    private func updateSurfaceStyle(spotlightGem: Bool) {
        let isDark = traitCollection.userInterfaceStyle == .dark
        if spotlightGem {
            shadowContainer.layer.shadowColor = UIColor(red: 1.0, green: 0.76, blue: 0.20, alpha: 1.0).cgColor
            shadowContainer.layer.shadowOpacity = 0.56
            cardContainer.layer.borderWidth = 2.0
            cardContainer.layer.borderColor = UIColor(red: 1.0, green: 0.78, blue: 0.24, alpha: 0.96).cgColor
        } else {
            shadowContainer.layer.shadowColor = UIColor.black.cgColor
            shadowContainer.layer.shadowOpacity = isDark ? 0.42 : 0.16
            cardContainer.applyHairlineBorder(color: UIColor.white.withAlphaComponent(isDark ? 0.14 : 0.22))
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = nil
        artworkImageView.image = nil
        contentView.alpha = 1.0
        contentView.transform = .identity
        xrayCalloutPill.isHidden = true
    }

    func configure(video: CmsVideo, rank: Int, spotlightXRay: Bool) {
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = video.id

        crownLabel.text = "TOP \(rank) · 光影巨幕"
        titleLabel.text = video.title

        if let score = video.doubanScore, score > 0 {
            ratingLabel.text = String(format: "%.1f", score)
            ratingPill.isHidden = false
        } else {
            ratingPill.isHidden = true
        }

        let metaParts = [video.year, video.area, video.remarks].filter { !$0.isEmpty }
        metaLabel.text = metaParts.isEmpty ? "热门口碑佳作" : metaParts.joined(separator: " · ")

        applySpotlightXRay(enabled: spotlightXRay, video: video, rank: rank, animated: false)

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

    func applySpotlightXRay(enabled: Bool, video: CmsVideo, rank: Int, animated: Bool) {
        let isGem = (video.doubanScore ?? 0.0) >= 7.8 || rank <= 2
        let scoreStr = video.doubanScore.map { String(format: "★ %.1f", $0) } ?? "TOP \(rank)"
        let tagNote = video.remarks.isEmpty ? "高分佳作" : video.remarks
        xrayCalloutLabel.text = "X-Ray \(scoreStr) · \(tagNote)"

        let updates = {
            if enabled {
                if isGem {
                    self.contentView.alpha = 1.0
                    self.contentView.transform = .identity
                    self.xrayCalloutPill.isHidden = false
                    self.updateSurfaceStyle(spotlightGem: true)
                } else {
                    self.contentView.alpha = 0.28
                    self.contentView.transform = CGAffineTransform(scaleX: 0.96, y: 0.96)
                    self.xrayCalloutPill.isHidden = true
                    self.updateSurfaceStyle(spotlightGem: false)
                }
            } else {
                self.contentView.alpha = 1.0
                self.contentView.transform = .identity
                self.xrayCalloutPill.isHidden = true
                self.updateSurfaceStyle(spotlightGem: false)
            }
        }

        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.34,
                delay: 0,
                usingSpringWithDamping: 0.82,
                initialSpringVelocity: 0.4,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: updates
            )
        } else {
            updates()
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: cardContainer)))
    }
}

// MARK: - Topic 1B: Bento Editorial & Panoramic Wall Cell (weekly_trending Tiers 0 / 1 / 2 + X-Ray)

private final class CuratedTrendingBentoCell: UICollectionViewCell, CuratedZoomableCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedTrendingBentoCell"

    private let cardView = UIView()
    private let artworkImageView = UIImageView()
    private let scrimView = MarcoScrimOverlayView(
        colors: [
            UIColor.black.withAlphaComponent(0.08),
            UIColor.black.withAlphaComponent(0.24),
            UIColor.black.withAlphaComponent(0.86),
        ],
        locations: [0.0, 0.46, 1.0]
    )

    private let rankBadge = UIView()
    private let rankLabel = UILabel()
    private let ratingPill = UIView()
    private let ratingLabel = UILabel()

    private let bottomOverlayStack = UIStackView()
    private let xrayBadge = UIView()
    private let xrayLabel = UILabel()

    private let titleLabel = UILabel()
    private let metaLabel = UILabel()
    private let editorialCaptionLabel = UILabel()

    private var imageToken: PosterImageLoadToken?
    private var currentVideoId: String?
    private var currentTier: Int = 1

    var zoomSourceView: UIView { cardView }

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

        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.backgroundColor = MarcoColors.posterPlaceholderBase
        cardView.applyContinuousCorners(16)
        cardView.applyHairlineBorder()
        contentView.addSubview(cardView)

        artworkImageView.translatesAutoresizingMaskIntoConstraints = false
        artworkImageView.contentMode = .scaleAspectFill
        artworkImageView.clipsToBounds = true
        cardView.addSubview(artworkImageView)

        scrimView.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(scrimView)

        rankBadge.translatesAutoresizingMaskIntoConstraints = false
        rankBadge.backgroundColor = UIColor(white: 0.08, alpha: 0.78)
        rankBadge.applyContinuousCorners(8)
        rankBadge.layer.borderWidth = 0.5
        rankBadge.layer.borderColor = UIColor.white.withAlphaComponent(0.20).cgColor
        cardView.addSubview(rankBadge)

        rankLabel.translatesAutoresizingMaskIntoConstraints = false
        rankLabel.font = MarcoTypography.monospacedDigits(size: 11, weight: .heavy, textStyle: .caption2)
        rankLabel.textColor = .white
        rankBadge.addSubview(rankLabel)

        ratingPill.translatesAutoresizingMaskIntoConstraints = false
        ratingPill.backgroundColor = UIColor(white: 0.08, alpha: 0.78)
        ratingPill.applyContinuousCorners(8)
        ratingPill.layer.borderWidth = 0.5
        ratingPill.layer.borderColor = UIColor.white.withAlphaComponent(0.20).cgColor
        cardView.addSubview(ratingPill)

        ratingLabel.translatesAutoresizingMaskIntoConstraints = false
        ratingLabel.font = MarcoTypography.monospacedDigits(size: 10.5, weight: .bold, textStyle: .caption2)
        ratingLabel.textColor = UIColor(red: 1.0, green: 0.82, blue: 0.30, alpha: 1.0)
        ratingPill.addSubview(ratingLabel)

        bottomOverlayStack.translatesAutoresizingMaskIntoConstraints = false
        bottomOverlayStack.axis = .vertical
        bottomOverlayStack.alignment = .leading
        bottomOverlayStack.spacing = 3
        cardView.addSubview(bottomOverlayStack)

        xrayBadge.translatesAutoresizingMaskIntoConstraints = false
        xrayBadge.backgroundColor = UIColor(red: 1.0, green: 0.78, blue: 0.22, alpha: 0.96)
        xrayBadge.applyContinuousCorners(8)
        xrayBadge.isHidden = true

        xrayLabel.translatesAutoresizingMaskIntoConstraints = false
        xrayLabel.font = MarcoTypography.monospacedDigits(size: 10.5, weight: .bold, textStyle: .caption2)
        xrayLabel.textColor = UIColor(red: 0.10, green: 0.06, blue: 0.01, alpha: 1.0)
        xrayLabel.numberOfLines = 1
        xrayLabel.lineBreakMode = .byTruncatingTail
        xrayBadge.addSubview(xrayLabel)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail

        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        metaLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .medium)
        metaLabel.textColor = UIColor.white.withAlphaComponent(0.82)
        metaLabel.numberOfLines = 1
        metaLabel.lineBreakMode = .byTruncatingTail

        editorialCaptionLabel.translatesAutoresizingMaskIntoConstraints = false
        editorialCaptionLabel.font = UIFont.systemFont(ofSize: 12, weight: .regular)
        editorialCaptionLabel.textColor = UIColor.white.withAlphaComponent(0.76)
        editorialCaptionLabel.numberOfLines = 2
        editorialCaptionLabel.lineBreakMode = .byTruncatingTail

        bottomOverlayStack.addArrangedSubview(xrayBadge)
        bottomOverlayStack.addArrangedSubview(titleLabel)
        bottomOverlayStack.addArrangedSubview(metaLabel)
        bottomOverlayStack.addArrangedSubview(editorialCaptionLabel)
        bottomOverlayStack.setCustomSpacing(5, after: xrayBadge)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            artworkImageView.topAnchor.constraint(equalTo: cardView.topAnchor),
            artworkImageView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            artworkImageView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),
            artworkImageView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor),

            scrimView.topAnchor.constraint(equalTo: cardView.topAnchor),
            scrimView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            scrimView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),
            scrimView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor),

            rankBadge.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 8),
            rankBadge.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 8),

            rankLabel.topAnchor.constraint(equalTo: rankBadge.topAnchor, constant: 3),
            rankLabel.bottomAnchor.constraint(equalTo: rankBadge.bottomAnchor, constant: -3),
            rankLabel.leadingAnchor.constraint(equalTo: rankBadge.leadingAnchor, constant: 7),
            rankLabel.trailingAnchor.constraint(equalTo: rankBadge.trailingAnchor, constant: -7),

            ratingPill.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 8),
            ratingPill.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -8),

            ratingLabel.topAnchor.constraint(equalTo: ratingPill.topAnchor, constant: 3),
            ratingLabel.bottomAnchor.constraint(equalTo: ratingPill.bottomAnchor, constant: -3),
            ratingLabel.leadingAnchor.constraint(equalTo: ratingPill.leadingAnchor, constant: 6.5),
            ratingLabel.trailingAnchor.constraint(equalTo: ratingPill.trailingAnchor, constant: -6.5),

            xrayLabel.topAnchor.constraint(equalTo: xrayBadge.topAnchor, constant: 3),
            xrayLabel.bottomAnchor.constraint(equalTo: xrayBadge.bottomAnchor, constant: -3),
            xrayLabel.leadingAnchor.constraint(equalTo: xrayBadge.leadingAnchor, constant: 7),
            xrayLabel.trailingAnchor.constraint(equalTo: xrayBadge.trailingAnchor, constant: -7),

            bottomOverlayStack.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 10),
            bottomOverlayStack.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -10),
            bottomOverlayStack.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -9),
            titleLabel.widthAnchor.constraint(equalTo: bottomOverlayStack.widthAnchor),
            metaLabel.widthAnchor.constraint(equalTo: bottomOverlayStack.widthAnchor),
            editorialCaptionLabel.widthAnchor.constraint(equalTo: bottomOverlayStack.widthAnchor),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = nil
        artworkImageView.image = nil
        contentView.alpha = 1.0
        contentView.transform = .identity
        xrayBadge.isHidden = true
    }

    func configure(video: CmsVideo, rank: Int, tier: Int, spotlightXRay: Bool, caption: String) {
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = video.id
        currentTier = tier

        applyTierDensity(tier)

        rankLabel.text = String(format: "#%02d", rank)
        titleLabel.text = video.title

        if let score = video.doubanScore, score > 0 {
            ratingLabel.text = String(format: "★ %.1f", score)
            ratingPill.isHidden = false
        } else {
            ratingPill.isHidden = true
        }

        let metaParts = [video.year, video.area, video.remarks].filter { !$0.isEmpty }
        metaLabel.text = metaParts.isEmpty ? "本周热映飙升" : metaParts.joined(separator: " · ")
        editorialCaptionLabel.text = caption

        applySpotlightXRay(enabled: spotlightXRay, video: video, rank: rank, animated: false)

        let useBackdrop = (tier == 0)
        let artworkUrl = useBackdrop ? CuratedDiscoveryService.backdropFor(video) : video.poster
        let aspect: CGFloat = useBackdrop ? (16.0 / 9.0) : (2.0 / 3.0)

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
            aspectRatio: aspect,
            includeText: false
        )

        let expectedId = video.id
        imageToken = PosterImageLoader.shared.loadImage(
            urlString: artworkUrl,
            isPrivate: false,
            title: video.title,
            year: video.year,
            preferHighRes: false,
            maxPixelDimension: useBackdrop ? 1100 : 680
        ) { [weak self] img in
            guard let self = self, self.currentVideoId == expectedId, let img = img else { return }
            self.artworkImageView.image = img
        }
    }

    func applyTierDensity(_ tier: Int) {
        currentTier = tier
        switch tier {
        case 0:
            // Tier 0: Giant 1-column editorial magazine spread
            cardView.applyContinuousCorners(20)
            titleLabel.font = UIFont.systemFont(ofSize: 22, weight: .heavy)
            titleLabel.numberOfLines = 2
            metaLabel.isHidden = false
            editorialCaptionLabel.isHidden = false
            rankBadge.isHidden = false
        case 2:
            // Tier 2: Dense 4-column panoramic poster wall
            cardView.applyContinuousCorners(11)
            titleLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .bold)
            titleLabel.numberOfLines = 1
            metaLabel.isHidden = true
            editorialCaptionLabel.isHidden = true
            rankBadge.isHidden = true
        default:
            // Tier 1: Dual-column Bento editorial magazine cards
            cardView.applyContinuousCorners(16)
            titleLabel.font = UIFont.systemFont(ofSize: 15.5, weight: .bold)
            titleLabel.numberOfLines = 2
            metaLabel.isHidden = false
            editorialCaptionLabel.isHidden = true
            rankBadge.isHidden = false
        }
    }

    func applySpotlightXRay(enabled: Bool, video: CmsVideo, rank: Int, animated: Bool) {
        let isGem = (video.doubanScore ?? 0.0) >= 7.8 || rank <= 2
        let scoreText = video.doubanScore.map { String(format: "★ %.1f", $0) } ?? "#\(rank)"
        let coreNote = video.remarks.isEmpty ? "高分严选" : video.remarks
        xrayLabel.text = (currentTier == 2) ? scoreText : "X-Ray \(scoreText) · \(coreNote)"

        let updates = {
            if enabled {
                if isGem {
                    self.contentView.alpha = 1.0
                    self.contentView.transform = .identity
                    self.xrayBadge.isHidden = false
                    self.cardView.layer.borderWidth = 2.0
                    self.cardView.layer.borderColor = UIColor(red: 1.0, green: 0.78, blue: 0.24, alpha: 0.96).cgColor
                } else {
                    self.contentView.alpha = 0.28
                    self.contentView.transform = CGAffineTransform(scaleX: 0.96, y: 0.96)
                    self.xrayBadge.isHidden = true
                    self.cardView.applyHairlineBorder()
                }
            } else {
                self.contentView.alpha = 1.0
                self.contentView.transform = .identity
                self.xrayBadge.isHidden = true
                self.cardView.applyHairlineBorder()
            }
        }

        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.34,
                delay: 0,
                usingSpringWithDamping: 0.80,
                initialSpringVelocity: 0.45,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: updates
            )
        } else {
            updates()
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: cardView)))
    }
}

// MARK: - Topic 2: Overlapping Fan-Deck Parallax Card Cell (cn_hot)

private final class CuratedFanParallaxCell: UICollectionViewCell, CuratedZoomableCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedFanParallaxCell"

    private let shadowHost = UIView()
    private let cardView = UIView()
    private let artworkView = UIImageView()
    private let artworkScrim = MarcoScrimOverlayView(
        colors: [
            UIColor.black.withAlphaComponent(0.14),
            UIColor.black.withAlphaComponent(0.42),
            UIColor.black.withAlphaComponent(0.86),
        ],
        locations: [0.0, 0.45, 1.0]
    )

    private let modePill = UIView()
    private let modeIcon = UIImageView()
    private let modeLabel = UILabel()
    private let scoreBadge = UIView()
    private let scoreLabel = UILabel()

    private let bottomTextStack = UIStackView()
    private let titleLabel = UILabel()
    private let metaLabel = UILabel()
    private let expandedDetailBox = UIView()
    private let castLabel = UILabel()
    private let commentaryLabel = UILabel()

    private var imageToken: PosterImageLoadToken?
    private var currentVideoId: String?
    private var lastShadowBounds: CGRect = .zero

    var zoomSourceView: UIView { cardView }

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

        shadowHost.translatesAutoresizingMaskIntoConstraints = false
        shadowHost.backgroundColor = .clear
        shadowHost.layer.shadowColor = UIColor.black.cgColor
        shadowHost.layer.shadowOffset = CGSize(width: 0, height: 8)
        shadowHost.layer.shadowRadius = 16
        shadowHost.layer.shadowOpacity = 0.28
        contentView.addSubview(shadowHost)

        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.backgroundColor = MarcoColors.cardSurface
        cardView.applyContinuousCorners(18)
        cardView.applyHairlineBorder(color: UIColor(red: 1.0, green: 0.42, blue: 0.24, alpha: 0.34))
        shadowHost.addSubview(cardView)

        artworkView.translatesAutoresizingMaskIntoConstraints = false
        artworkView.contentMode = .scaleAspectFill
        artworkView.clipsToBounds = true
        cardView.addSubview(artworkView)

        artworkScrim.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(artworkScrim)

        modePill.translatesAutoresizingMaskIntoConstraints = false
        modePill.backgroundColor = UIColor(red: 1.0, green: 0.37, blue: 0.23, alpha: 0.90)
        modePill.applyContinuousCorners(10)
        cardView.addSubview(modePill)

        modeIcon.translatesAutoresizingMaskIntoConstraints = false
        modeIcon.image = MarcoSymbols.image("flame.fill", pointSize: 10.5, weight: .bold)?
            .withRenderingMode(.alwaysTemplate)
        modeIcon.tintColor = .white
        modeIcon.contentMode = .scaleAspectFit
        modePill.addSubview(modeIcon)

        modeLabel.translatesAutoresizingMaskIntoConstraints = false
        modeLabel.font = MarcoTypography.monospacedDigits(size: 11, weight: .bold, textStyle: .caption2)
        modeLabel.textColor = .white
        modePill.addSubview(modeLabel)

        scoreBadge.translatesAutoresizingMaskIntoConstraints = false
        scoreBadge.backgroundColor = UIColor(white: 0.08, alpha: 0.78)
        scoreBadge.applyContinuousCorners(9)
        scoreBadge.layer.borderWidth = 0.5
        scoreBadge.layer.borderColor = UIColor.white.withAlphaComponent(0.22).cgColor
        cardView.addSubview(scoreBadge)

        scoreLabel.translatesAutoresizingMaskIntoConstraints = false
        scoreLabel.font = MarcoTypography.monospacedDigits(size: 11.5, weight: .bold, textStyle: .caption1)
        scoreLabel.textColor = UIColor(red: 1.0, green: 0.82, blue: 0.28, alpha: 1.0)
        scoreBadge.addSubview(scoreLabel)

        bottomTextStack.translatesAutoresizingMaskIntoConstraints = false
        bottomTextStack.axis = .vertical
        bottomTextStack.alignment = .fill
        bottomTextStack.spacing = 4
        cardView.addSubview(bottomTextStack)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 18.5, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail

        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        metaLabel.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        metaLabel.textColor = UIColor.white.withAlphaComponent(0.84)
        metaLabel.numberOfLines = 1
        metaLabel.lineBreakMode = .byTruncatingTail

        expandedDetailBox.translatesAutoresizingMaskIntoConstraints = false
        expandedDetailBox.backgroundColor = UIColor.black.withAlphaComponent(0.36)
        expandedDetailBox.applyContinuousCorners(11)
        expandedDetailBox.layer.borderWidth = 0.5
        expandedDetailBox.layer.borderColor = UIColor.white.withAlphaComponent(0.14).cgColor

        castLabel.translatesAutoresizingMaskIntoConstraints = false
        castLabel.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        castLabel.textColor = UIColor.white.withAlphaComponent(0.92)
        castLabel.numberOfLines = 1
        castLabel.lineBreakMode = .byTruncatingTail
        expandedDetailBox.addSubview(castLabel)

        commentaryLabel.translatesAutoresizingMaskIntoConstraints = false
        commentaryLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .regular)
        commentaryLabel.textColor = UIColor.white.withAlphaComponent(0.78)
        commentaryLabel.numberOfLines = 2
        commentaryLabel.lineBreakMode = .byTruncatingTail
        expandedDetailBox.addSubview(commentaryLabel)

        bottomTextStack.addArrangedSubview(titleLabel)
        bottomTextStack.addArrangedSubview(metaLabel)
        bottomTextStack.addArrangedSubview(expandedDetailBox)
        bottomTextStack.setCustomSpacing(7, after: metaLabel)

        NSLayoutConstraint.activate([
            shadowHost.topAnchor.constraint(equalTo: contentView.topAnchor),
            shadowHost.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            shadowHost.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            shadowHost.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            cardView.topAnchor.constraint(equalTo: shadowHost.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: shadowHost.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: shadowHost.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: shadowHost.bottomAnchor),

            artworkView.topAnchor.constraint(equalTo: cardView.topAnchor),
            artworkView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            artworkView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),
            artworkView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor),

            artworkScrim.topAnchor.constraint(equalTo: cardView.topAnchor),
            artworkScrim.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            artworkScrim.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),
            artworkScrim.bottomAnchor.constraint(equalTo: cardView.bottomAnchor),

            modePill.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 11),
            modePill.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 12),
            modePill.heightAnchor.constraint(equalToConstant: 22),

            modeIcon.leadingAnchor.constraint(equalTo: modePill.leadingAnchor, constant: 7),
            modeIcon.centerYAnchor.constraint(equalTo: modePill.centerYAnchor),
            modeIcon.widthAnchor.constraint(equalToConstant: 11),
            modeIcon.heightAnchor.constraint(equalToConstant: 11),

            modeLabel.leadingAnchor.constraint(equalTo: modeIcon.trailingAnchor, constant: 4),
            modeLabel.trailingAnchor.constraint(equalTo: modePill.trailingAnchor, constant: -8),
            modeLabel.centerYAnchor.constraint(equalTo: modePill.centerYAnchor),

            scoreBadge.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 11),
            scoreBadge.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -12),
            scoreBadge.heightAnchor.constraint(equalToConstant: 22),

            scoreLabel.leadingAnchor.constraint(equalTo: scoreBadge.leadingAnchor, constant: 8),
            scoreLabel.trailingAnchor.constraint(equalTo: scoreBadge.trailingAnchor, constant: -8),
            scoreLabel.centerYAnchor.constraint(equalTo: scoreBadge.centerYAnchor),

            castLabel.topAnchor.constraint(equalTo: expandedDetailBox.topAnchor, constant: 6),
            castLabel.leadingAnchor.constraint(equalTo: expandedDetailBox.leadingAnchor, constant: 10),
            castLabel.trailingAnchor.constraint(equalTo: expandedDetailBox.trailingAnchor, constant: -10),

            commentaryLabel.topAnchor.constraint(equalTo: castLabel.bottomAnchor, constant: 3),
            commentaryLabel.leadingAnchor.constraint(equalTo: expandedDetailBox.leadingAnchor, constant: 10),
            commentaryLabel.trailingAnchor.constraint(equalTo: expandedDetailBox.trailingAnchor, constant: -10),
            commentaryLabel.bottomAnchor.constraint(equalTo: expandedDetailBox.bottomAnchor, constant: -6),

            bottomTextStack.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 13),
            bottomTextStack.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -13),
            bottomTextStack.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -11),
        ])
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = shadowHost.bounds
        if b != lastShadowBounds && b.width > 0 && b.height > 0 {
            lastShadowBounds = b
            shadowHost.layer.shadowPath = UIBezierPath(roundedRect: b, cornerRadius: 18).cgPath
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = nil
        artworkView.image = nil
        shadowHost.layer.transform = CATransform3DIdentity
    }

    func configure(
        video: CmsVideo,
        rank: Int,
        sortByRating: Bool,
        fanSpread: CGFloat,
        commentary: String
    ) {
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = video.id

        updateSortBadge(rank: rank, sortByRating: sortByRating)

        if let score = video.doubanScore, score > 0 {
            scoreLabel.text = String(format: "★ %.1f", score)
            scoreBadge.isHidden = false
        } else {
            scoreBadge.isHidden = true
        }

        titleLabel.text = video.title
        let metaParts = [video.year, video.area, video.remarks].filter { !$0.isEmpty }
        metaLabel.text = metaParts.isEmpty ? "华语热播口碑新作" : metaParts.joined(separator: " · ")

        castLabel.text = video.actor.isEmpty ? "人气实力派领衔主演" : "主演：\(video.actor)"
        commentaryLabel.text = commentary

        applyFanSpread(fanSpread, cardIndex: rank - 1)

        let artworkUrl = CuratedDiscoveryService.backdropFor(video)
        if let cached = PosterImageLoader.shared.cachedImage(
            urlString: artworkUrl,
            isPrivate: false,
            title: video.title,
            year: video.year
        ) {
            artworkView.image = cached
            return
        }

        artworkView.image = PosterImageLoader.makeStudioPlaceholder(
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
            maxPixelDimension: 1024
        ) { [weak self] img in
            guard let self = self, self.currentVideoId == expectedId, let img = img else { return }
            self.artworkView.image = img
        }
    }

    func updateSortBadge(rank: Int, sortByRating: Bool) {
        modePill.backgroundColor = sortByRating
            ? UIColor(red: 0.90, green: 0.64, blue: 0.12, alpha: 0.94)
            : UIColor(red: 1.00, green: 0.37, blue: 0.23, alpha: 0.92)
        modeIcon.image = MarcoSymbols.image(
            sortByRating ? "crown.fill" : "flame.fill",
            pointSize: 10.5,
            weight: .bold
        )?.withRenderingMode(.alwaysTemplate)
        modeLabel.text = sortByRating ? String(format: "口碑 #%02d", rank) : String(format: "热度 #%02d", rank)
    }

    func applyFanSpread(_ spread: CGFloat, cardIndex: Int) {
        let clamped = min(max(spread, 0.0), 1.0)
        let fold = 1.0 - clamped
        let sign: CGFloat = (cardIndex % 2 == 0) ? -1.0 : 1.0

        let angleZ: CGFloat = sign * fold * 0.058
        let pitchX: CGFloat = fold * 0.14
        let shiftX: CGFloat = sign * fold * 7.5
        let scaleXY: CGFloat = 1.0 - fold * 0.035

        var t = CATransform3DIdentity
        t.m34 = -1.0 / 900.0
        t = CATransform3DTranslate(t, shiftX, 0, -fold * 12.0)
        t = CATransform3DRotate(t, pitchX, 1, 0, 0)
        t = CATransform3DRotate(t, angleZ, 0, 0, 1)
        t = CATransform3DScale(t, scaleXY, scaleXY, 1.0)
        shadowHost.layer.transform = t

        let shouldShowDetail = clamped >= 0.40
        expandedDetailBox.isHidden = !shouldShowDetail
        commentaryLabel.numberOfLines = (clamped >= 0.72) ? 2 : 1
        let detailRaw: CGFloat = (clamped - 0.36) / 0.56
        expandedDetailBox.alpha = shouldShowDetail ? min(max(detailRaw, 0.0), 1.0) : 0.0
    }

    func playShufflePulse(orderIndex: Int) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let sign: CGFloat = (orderIndex % 2 == 0) ? 1.0 : -1.0
        let delay = Double(min(orderIndex, 6)) * 0.035
        UIView.animate(
            withDuration: 0.16,
            delay: delay,
            options: [.curveEaseOut, .allowUserInteraction],
            animations: {
                var t = CATransform3DIdentity
                t.m34 = -1.0 / 700.0
                t = CATransform3DTranslate(t, sign * 26.0, -4.0, 18.0)
                t = CATransform3DRotate(t, sign * 0.16, 0, 1, 0)
                t = CATransform3DRotate(t, sign * 0.06, 0, 0, 1)
                self.shadowHost.layer.transform = t
            },
            completion: { _ in
                UIView.animate(
                    withDuration: 0.34,
                    delay: 0,
                    usingSpringWithDamping: 0.72,
                    initialSpringVelocity: 0.5,
                    options: [.allowUserInteraction],
                    animations: {
                        self.shadowHost.layer.transform = CATransform3DIdentity
                    }
                )
            }
        )
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: cardView)))
    }
}

// MARK: - Topic 3A: Gilded Decade Era Section Header (douban_top)

private final class CuratedChronicleEraHeaderView: UICollectionReusableView {
    static let reuseIdentifier = "CuratedChronicleEraHeaderView"
    static let elementKind = "CuratedChronicleEraHeaderKind"

    private let railSegment = UIView()
    private let diamondNode = UIView()
    private let eraLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let countPill = UIView()
    private let countLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = .clear

        let gildedGold = UIColor(red: 0.90, green: 0.72, blue: 0.30, alpha: 1.0)

        railSegment.translatesAutoresizingMaskIntoConstraints = false
        railSegment.backgroundColor = gildedGold.withAlphaComponent(0.35)
        addSubview(railSegment)

        diamondNode.translatesAutoresizingMaskIntoConstraints = false
        diamondNode.backgroundColor = gildedGold
        diamondNode.layer.cornerRadius = 2.5
        diamondNode.transform = CGAffineTransform(rotationAngle: .pi * 0.25)
        addSubview(diamondNode)

        eraLabel.translatesAutoresizingMaskIntoConstraints = false
        eraLabel.font = MarcoTypography.monospacedDigits(size: 22, weight: .heavy, textStyle: .title2)
        eraLabel.textColor = MarcoColors.ratingGold
        addSubview(eraLabel)

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .medium)
        subtitleLabel.textColor = MarcoColors.secondaryText
        subtitleLabel.numberOfLines = 1
        addSubview(subtitleLabel)

        countPill.translatesAutoresizingMaskIntoConstraints = false
        countPill.backgroundColor = gildedGold.withAlphaComponent(0.15)
        countPill.applyContinuousCorners(9)
        addSubview(countPill)

        countLabel.translatesAutoresizingMaskIntoConstraints = false
        countLabel.font = MarcoTypography.monospacedDigits(size: 11, weight: .bold, textStyle: .caption2)
        countLabel.textColor = MarcoColors.ratingGold
        countPill.addSubview(countLabel)

        NSLayoutConstraint.activate([
            railSegment.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            railSegment.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            railSegment.bottomAnchor.constraint(equalTo: bottomAnchor),
            railSegment.widthAnchor.constraint(equalToConstant: 2),

            diamondNode.centerXAnchor.constraint(equalTo: railSegment.centerXAnchor),
            diamondNode.centerYAnchor.constraint(equalTo: eraLabel.centerYAnchor),
            diamondNode.widthAnchor.constraint(equalToConstant: 10),
            diamondNode.heightAnchor.constraint(equalToConstant: 10),

            eraLabel.leadingAnchor.constraint(equalTo: railSegment.trailingAnchor, constant: 14),
            eraLabel.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            eraLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),

            subtitleLabel.leadingAnchor.constraint(equalTo: eraLabel.trailingAnchor, constant: 10),
            subtitleLabel.centerYAnchor.constraint(equalTo: eraLabel.centerYAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: countPill.leadingAnchor, constant: -8),

            countPill.trailingAnchor.constraint(equalTo: trailingAnchor),
            countPill.centerYAnchor.constraint(equalTo: eraLabel.centerYAnchor),

            countLabel.topAnchor.constraint(equalTo: countPill.topAnchor, constant: 3),
            countLabel.bottomAnchor.constraint(equalTo: countPill.bottomAnchor, constant: -3),
            countLabel.leadingAnchor.constraint(equalTo: countPill.leadingAnchor, constant: 8),
            countLabel.trailingAnchor.constraint(equalTo: countPill.trailingAnchor, constant: -8),
        ])
    }

    func configure(era: String, subtitle: String, count: Int) {
        eraLabel.text = era
        subtitleLabel.text = subtitle
        countLabel.text = "\(count) 部典藏"
    }
}

// MARK: - Topic 3B: Gilded Chronological Timeline Cell (douban_top)

private final class CuratedChronicleCell: UICollectionViewCell, CuratedZoomableCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedChronicleCell"

    private let railLine = UIView()
    private let milestoneHalo = UIView()
    private let milestoneDot = UIView()

    private let cardView = UIView()
    private let rankLabel = UILabel()
    private let posterImageView = UIImageView()
    private let titleLabel = UILabel()
    private let yearPill = UIView()
    private let yearLabel = UILabel()
    private let scorePill = UIView()
    private let scoreLabel = UILabel()
    private let detailStack = UIStackView()
    private let metaLabel = UILabel()
    private let reviewLabel = UILabel()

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
        let gildedGold = UIColor(red: 0.90, green: 0.72, blue: 0.30, alpha: 1.0)

        // Vertical golden timeline rail along leading margin
        railLine.translatesAutoresizingMaskIntoConstraints = false
        railLine.backgroundColor = gildedGold.withAlphaComponent(0.35)
        contentView.addSubview(railLine)

        milestoneHalo.translatesAutoresizingMaskIntoConstraints = false
        milestoneHalo.backgroundColor = gildedGold.withAlphaComponent(0.20)
        milestoneHalo.layer.cornerRadius = 8
        contentView.addSubview(milestoneHalo)

        milestoneDot.translatesAutoresizingMaskIntoConstraints = false
        milestoneDot.backgroundColor = gildedGold
        milestoneDot.layer.cornerRadius = 4
        milestoneHalo.addSubview(milestoneDot)

        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.backgroundColor = MarcoColors.cardSurface
        cardView.applyContinuousCorners(16)
        cardView.layer.borderWidth = 0.85
        cardView.layer.borderColor = gildedGold.withAlphaComponent(0.26).cgColor
        contentView.addSubview(cardView)

        // Giant gilded-gold rank numeral (#01, #02...)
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

        yearPill.translatesAutoresizingMaskIntoConstraints = false
        yearPill.backgroundColor = gildedGold.withAlphaComponent(0.14)
        yearPill.applyContinuousCorners(6)
        yearPill.setContentCompressionResistancePriority(.required, for: .horizontal)
        cardView.addSubview(yearPill)

        yearLabel.translatesAutoresizingMaskIntoConstraints = false
        yearLabel.font = MarcoTypography.monospacedDigits(size: 10.5, weight: .bold, textStyle: .caption2)
        yearLabel.textColor = MarcoColors.ratingGold
        yearPill.addSubview(yearLabel)

        scorePill.translatesAutoresizingMaskIntoConstraints = false
        scorePill.backgroundColor = UIColor(red: 0.0, green: 0.71, blue: 0.11, alpha: 0.15)
        scorePill.applyContinuousCorners(7)
        scorePill.setContentCompressionResistancePriority(.required, for: .horizontal)
        cardView.addSubview(scorePill)

        scoreLabel.translatesAutoresizingMaskIntoConstraints = false
        scoreLabel.font = MarcoTypography.monospacedDigits(size: 11.5, weight: .bold, textStyle: .caption1)
        scoreLabel.textColor = MarcoColors.success
        scorePill.addSubview(scoreLabel)

        detailStack.translatesAutoresizingMaskIntoConstraints = false
        detailStack.axis = .vertical
        detailStack.alignment = .fill
        detailStack.spacing = 4
        cardView.addSubview(detailStack)

        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        metaLabel.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        metaLabel.textColor = MarcoColors.secondaryText
        metaLabel.numberOfLines = 1
        metaLabel.lineBreakMode = .byTruncatingTail

        reviewLabel.translatesAutoresizingMaskIntoConstraints = false
        reviewLabel.font = UIFont.systemFont(ofSize: 12, weight: .regular)
        reviewLabel.textColor = MarcoColors.tertiaryText
        reviewLabel.numberOfLines = 2
        reviewLabel.lineBreakMode = .byTruncatingTail

        detailStack.addArrangedSubview(metaLabel)
        detailStack.addArrangedSubview(reviewLabel)

        NSLayoutConstraint.activate([
            railLine.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            railLine.topAnchor.constraint(equalTo: contentView.topAnchor),
            railLine.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            railLine.widthAnchor.constraint(equalToConstant: 2),

            milestoneHalo.centerXAnchor.constraint(equalTo: railLine.centerXAnchor),
            milestoneHalo.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            milestoneHalo.widthAnchor.constraint(equalToConstant: 16),
            milestoneHalo.heightAnchor.constraint(equalToConstant: 16),

            milestoneDot.centerXAnchor.constraint(equalTo: milestoneHalo.centerXAnchor),
            milestoneDot.centerYAnchor.constraint(equalTo: milestoneHalo.centerYAnchor),
            milestoneDot.widthAnchor.constraint(equalToConstant: 8),
            milestoneDot.heightAnchor.constraint(equalToConstant: 8),

            cardView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            cardView.leadingAnchor.constraint(equalTo: railLine.trailingAnchor, constant: 14),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),

            rankLabel.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 8),
            rankLabel.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            rankLabel.widthAnchor.constraint(equalToConstant: 48),

            posterImageView.leadingAnchor.constraint(equalTo: rankLabel.trailingAnchor, constant: 4),
            posterImageView.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 10),
            posterImageView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -10),
            posterImageView.widthAnchor.constraint(equalTo: posterImageView.heightAnchor, multiplier: 2.0 / 3.0),

            scorePill.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 12),
            scorePill.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -12),

            scoreLabel.topAnchor.constraint(equalTo: scorePill.topAnchor, constant: 3),
            scoreLabel.bottomAnchor.constraint(equalTo: scorePill.bottomAnchor, constant: -3),
            scoreLabel.leadingAnchor.constraint(equalTo: scorePill.leadingAnchor, constant: 7),
            scoreLabel.trailingAnchor.constraint(equalTo: scorePill.trailingAnchor, constant: -7),

            yearPill.centerYAnchor.constraint(equalTo: scorePill.centerYAnchor),
            yearPill.trailingAnchor.constraint(equalTo: scorePill.leadingAnchor, constant: -6),

            yearLabel.topAnchor.constraint(equalTo: yearPill.topAnchor, constant: 2.5),
            yearLabel.bottomAnchor.constraint(equalTo: yearPill.bottomAnchor, constant: -2.5),
            yearLabel.leadingAnchor.constraint(equalTo: yearPill.leadingAnchor, constant: 6),
            yearLabel.trailingAnchor.constraint(equalTo: yearPill.trailingAnchor, constant: -6),

            titleLabel.centerYAnchor.constraint(equalTo: scorePill.centerYAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: posterImageView.trailingAnchor, constant: 11),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: yearPill.leadingAnchor, constant: -6),

            detailStack.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            detailStack.leadingAnchor.constraint(equalTo: posterImageView.trailingAnchor, constant: 11),
            detailStack.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -12),
            detailStack.bottomAnchor.constraint(lessThanOrEqualTo: cardView.bottomAnchor, constant: -10),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = nil
        posterImageView.image = nil
    }

    func configure(video: CmsVideo, rank: Int, densityMode: Int, review: String) {
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = video.id

        rankLabel.text = String(format: "#%02d", rank)
        titleLabel.text = video.title

        if !video.year.isEmpty {
            yearLabel.text = video.year
            yearPill.isHidden = false
        } else {
            yearPill.isHidden = true
        }

        if let score = video.doubanScore, score > 0 {
            scoreLabel.text = String(format: "★ %.1f", score)
            scorePill.isHidden = false
        } else {
            scorePill.isHidden = true
        }

        var metaParts: [String] = []
        if !video.area.isEmpty { metaParts.append(video.area) }
        if !video.director.isEmpty { metaParts.append("导演 \(video.director)") }
        if !video.actor.isEmpty { metaParts.append(video.actor) }
        metaLabel.text = metaParts.isEmpty ? "豆瓣影史必看殿堂" : metaParts.joined(separator: " · ")
        reviewLabel.text = review

        applyDensityMode(densityMode)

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

    func applyDensityMode(_ mode: Int) {
        switch mode {
        case 0:
            // Compact decade milestone row
            rankLabel.font = MarcoTypography.monospacedDigits(size: 20, weight: .heavy, textStyle: .title3)
            metaLabel.isHidden = false
            reviewLabel.isHidden = true
        case 2:
            // Expanded rich chronicle with full review lines
            rankLabel.font = MarcoTypography.monospacedDigits(size: 28, weight: .heavy, textStyle: .title2)
            metaLabel.isHidden = false
            reviewLabel.isHidden = false
            reviewLabel.numberOfLines = 4
        default:
            // Standard gilded timeline
            rankLabel.font = MarcoTypography.monospacedDigits(size: 25, weight: .heavy, textStyle: .title2)
            metaLabel.isHidden = false
            reviewLabel.isHidden = false
            reviewLabel.numberOfLines = 2
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: cardView)))
    }
}

// MARK: - Topic 4: Flippable 3D Dual-Rating Critic Spectrum Card Cell (rotten_tomatoes)

private final class CuratedCriticCardCell: UICollectionViewCell, CuratedZoomableCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedCriticCardCell"

    private let cardView = UIView()

    // Front Face (Poster + Dual Critic/Audience Spectrum Meter)
    private let frontFaceView = UIView()
    private let posterContainer = UIView()
    private let posterImageView = UIImageView()
    private let freshBadge = UIView()
    private let freshBadgeLabel = UILabel()

    private let spectrumBox = UIView()
    private let tomatoLabel = UILabel()
    private let tomatoTrack = UIView()
    private let tomatoFill = UIView()
    private var tomatoFillWidth: NSLayoutConstraint?

    private let audienceLabel = UILabel()
    private let audienceTrack = UIView()
    private let audienceFill = UIView()
    private var audienceFillWidth: NSLayoutConstraint?

    private let titleLabel = UILabel()
    private let metaLabel = UILabel()

    // Back Face (3D Flipped Critic Review Dossier & Credits)
    private let backFaceView = UIView()
    private let backTopAccent = UIView()
    private let backVerdictBadge = UIView()
    private let backVerdictLabel = UILabel()
    private let backTitleLabel = UILabel()
    private let backQuoteTitle = UILabel()
    private let backReviewLabel = UILabel()
    private let backCreditsLabel = UILabel()
    private let backFooterHint = UILabel()

    private var imageToken: PosterImageLoadToken?
    private var currentVideoId: String?
    private var isCurrentlyFlipped: Bool = false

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

        // --- Front Face ---
        frontFaceView.translatesAutoresizingMaskIntoConstraints = false
        frontFaceView.backgroundColor = .clear
        cardView.addSubview(frontFaceView)

        posterContainer.translatesAutoresizingMaskIntoConstraints = false
        posterContainer.backgroundColor = MarcoColors.posterPlaceholderBase
        posterContainer.applyContinuousCorners(12)
        frontFaceView.addSubview(posterContainer)

        posterImageView.translatesAutoresizingMaskIntoConstraints = false
        posterImageView.contentMode = .scaleAspectFill
        posterImageView.clipsToBounds = true
        posterContainer.addSubview(posterImageView)

        freshBadge.translatesAutoresizingMaskIntoConstraints = false
        freshBadge.backgroundColor = UIColor(red: 0.98, green: 0.20, blue: 0.04, alpha: 0.94)
        freshBadge.applyContinuousCorners(10)
        posterContainer.addSubview(freshBadge)

        freshBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        freshBadgeLabel.font = MarcoTypography.monospacedDigits(size: 10.5, weight: .bold, textStyle: .caption2)
        freshBadgeLabel.textColor = .white
        freshBadge.addSubview(freshBadgeLabel)

        // Dual Critic / Audience Spectrum Bar Container
        spectrumBox.translatesAutoresizingMaskIntoConstraints = false
        spectrumBox.backgroundColor = MarcoColors.subtleFill
        spectrumBox.applyContinuousCorners(10)
        frontFaceView.addSubview(spectrumBox)

        tomatoLabel.translatesAutoresizingMaskIntoConstraints = false
        tomatoLabel.font = MarcoTypography.monospacedDigits(size: 10.5, weight: .bold, textStyle: .caption2)
        tomatoLabel.textColor = MarcoColors.dynamic(
            light: UIColor(red: 0.88, green: 0.18, blue: 0.04, alpha: 1.0),
            dark: UIColor(red: 1.0, green: 0.38, blue: 0.24, alpha: 1.0)
        )
        spectrumBox.addSubview(tomatoLabel)

        tomatoTrack.translatesAutoresizingMaskIntoConstraints = false
        tomatoTrack.backgroundColor = MarcoColors.separator
        tomatoTrack.applyContinuousCorners(2.5)
        spectrumBox.addSubview(tomatoTrack)

        tomatoFill.translatesAutoresizingMaskIntoConstraints = false
        tomatoFill.backgroundColor = UIColor(red: 0.98, green: 0.24, blue: 0.08, alpha: 1.0)
        tomatoFill.applyContinuousCorners(2.5)
        tomatoTrack.addSubview(tomatoFill)

        audienceLabel.translatesAutoresizingMaskIntoConstraints = false
        audienceLabel.font = MarcoTypography.monospacedDigits(size: 10.5, weight: .bold, textStyle: .caption2)
        audienceLabel.textColor = MarcoColors.ratingGold
        spectrumBox.addSubview(audienceLabel)

        audienceTrack.translatesAutoresizingMaskIntoConstraints = false
        audienceTrack.backgroundColor = MarcoColors.separator
        audienceTrack.applyContinuousCorners(2.5)
        spectrumBox.addSubview(audienceTrack)

        audienceFill.translatesAutoresizingMaskIntoConstraints = false
        audienceFill.backgroundColor = UIColor(red: 0.97, green: 0.74, blue: 0.20, alpha: 1.0)
        audienceFill.applyContinuousCorners(2.5)
        audienceTrack.addSubview(audienceFill)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 14.5, weight: .bold)
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        frontFaceView.addSubview(titleLabel)

        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        metaLabel.font = MarcoTypography.caption
        metaLabel.textColor = MarcoColors.secondaryText
        metaLabel.numberOfLines = 1
        metaLabel.lineBreakMode = .byTruncatingTail
        frontFaceView.addSubview(metaLabel)

        // --- Back Face (3D Flipped Critic Dossier) ---
        backFaceView.translatesAutoresizingMaskIntoConstraints = false
        backFaceView.backgroundColor = MarcoColors.dynamic(
            light: UIColor(red: 0.99, green: 0.96, blue: 0.94, alpha: 1.0),
            dark: UIColor(red: 0.11, green: 0.09, blue: 0.10, alpha: 1.0)
        )
        backFaceView.isHidden = true
        cardView.addSubview(backFaceView)

        backTopAccent.translatesAutoresizingMaskIntoConstraints = false
        backTopAccent.backgroundColor = UIColor(red: 0.98, green: 0.22, blue: 0.06, alpha: 0.92)
        backFaceView.addSubview(backTopAccent)

        backVerdictBadge.translatesAutoresizingMaskIntoConstraints = false
        backVerdictBadge.backgroundColor = UIColor(red: 0.98, green: 0.22, blue: 0.06, alpha: 0.16)
        backVerdictBadge.applyContinuousCorners(9)
        backFaceView.addSubview(backVerdictBadge)

        backVerdictLabel.translatesAutoresizingMaskIntoConstraints = false
        backVerdictLabel.font = MarcoTypography.monospacedDigits(size: 11, weight: .bold, textStyle: .caption2)
        backVerdictLabel.textColor = MarcoColors.dynamic(
            light: UIColor(red: 0.86, green: 0.16, blue: 0.04, alpha: 1.0),
            dark: UIColor(red: 1.0, green: 0.42, blue: 0.28, alpha: 1.0)
        )
        backVerdictLabel.numberOfLines = 1
        backVerdictBadge.addSubview(backVerdictLabel)

        backTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        backTitleLabel.font = UIFont.systemFont(ofSize: 15.5, weight: .heavy)
        backTitleLabel.textColor = MarcoColors.primaryText
        backTitleLabel.numberOfLines = 2
        backTitleLabel.lineBreakMode = .byTruncatingTail
        backFaceView.addSubview(backTitleLabel)

        backQuoteTitle.translatesAutoresizingMaskIntoConstraints = false
        backQuoteTitle.text = "影评共识摘要"
        backQuoteTitle.font = UIFont.systemFont(ofSize: 11, weight: .bold)
        backQuoteTitle.textColor = MarcoColors.ratingGold
        backFaceView.addSubview(backQuoteTitle)

        backReviewLabel.translatesAutoresizingMaskIntoConstraints = false
        backReviewLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .regular)
        backReviewLabel.textColor = MarcoColors.primaryText
        backReviewLabel.numberOfLines = 5
        backReviewLabel.lineBreakMode = .byTruncatingTail
        backFaceView.addSubview(backReviewLabel)

        backCreditsLabel.translatesAutoresizingMaskIntoConstraints = false
        backCreditsLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .medium)
        backCreditsLabel.textColor = MarcoColors.secondaryText
        backCreditsLabel.numberOfLines = 3
        backCreditsLabel.lineBreakMode = .byTruncatingTail
        backFaceView.addSubview(backCreditsLabel)

        backFooterHint.translatesAutoresizingMaskIntoConstraints = false
        backFooterHint.text = "三指轻点翻转海报"
        backFooterHint.font = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        backFooterHint.textColor = MarcoColors.tertiaryText
        backFooterHint.textAlignment = .right
        backFaceView.addSubview(backFooterHint)

        let aspect = posterContainer.heightAnchor.constraint(equalTo: posterContainer.widthAnchor, multiplier: 1.24)
        aspect.priority = UILayoutPriority(999)

        let tWidth = tomatoFill.widthAnchor.constraint(equalTo: tomatoTrack.widthAnchor, multiplier: 0.9)
        let aWidth = audienceFill.widthAnchor.constraint(equalTo: audienceTrack.widthAnchor, multiplier: 0.85)
        tomatoFillWidth = tWidth
        audienceFillWidth = aWidth

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            frontFaceView.topAnchor.constraint(equalTo: cardView.topAnchor),
            frontFaceView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            frontFaceView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),
            frontFaceView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor),

            posterContainer.topAnchor.constraint(equalTo: frontFaceView.topAnchor, constant: 8),
            posterContainer.leadingAnchor.constraint(equalTo: frontFaceView.leadingAnchor, constant: 8),
            posterContainer.trailingAnchor.constraint(equalTo: frontFaceView.trailingAnchor, constant: -8),
            aspect,

            posterImageView.topAnchor.constraint(equalTo: posterContainer.topAnchor),
            posterImageView.leadingAnchor.constraint(equalTo: posterContainer.leadingAnchor),
            posterImageView.trailingAnchor.constraint(equalTo: posterContainer.trailingAnchor),
            posterImageView.bottomAnchor.constraint(equalTo: posterContainer.bottomAnchor),

            freshBadge.topAnchor.constraint(equalTo: posterContainer.topAnchor, constant: 8),
            freshBadge.leadingAnchor.constraint(equalTo: posterContainer.leadingAnchor, constant: 8),
            freshBadge.trailingAnchor.constraint(lessThanOrEqualTo: posterContainer.trailingAnchor, constant: -8),
            freshBadge.heightAnchor.constraint(equalToConstant: 21),

            freshBadgeLabel.leadingAnchor.constraint(equalTo: freshBadge.leadingAnchor, constant: 7),
            freshBadgeLabel.trailingAnchor.constraint(equalTo: freshBadge.trailingAnchor, constant: -7),
            freshBadgeLabel.centerYAnchor.constraint(equalTo: freshBadge.centerYAnchor),

            spectrumBox.topAnchor.constraint(equalTo: posterContainer.bottomAnchor, constant: 8),
            spectrumBox.leadingAnchor.constraint(equalTo: frontFaceView.leadingAnchor, constant: 8),
            spectrumBox.trailingAnchor.constraint(equalTo: frontFaceView.trailingAnchor, constant: -8),

            tomatoLabel.topAnchor.constraint(equalTo: spectrumBox.topAnchor, constant: 6),
            tomatoLabel.leadingAnchor.constraint(equalTo: spectrumBox.leadingAnchor, constant: 8),
            tomatoLabel.widthAnchor.constraint(equalToConstant: 52),

            tomatoTrack.centerYAnchor.constraint(equalTo: tomatoLabel.centerYAnchor),
            tomatoTrack.leadingAnchor.constraint(equalTo: tomatoLabel.trailingAnchor, constant: 6),
            tomatoTrack.trailingAnchor.constraint(equalTo: spectrumBox.trailingAnchor, constant: -8),
            tomatoTrack.heightAnchor.constraint(equalToConstant: 5),

            tomatoFill.topAnchor.constraint(equalTo: tomatoTrack.topAnchor),
            tomatoFill.leadingAnchor.constraint(equalTo: tomatoTrack.leadingAnchor),
            tomatoFill.bottomAnchor.constraint(equalTo: tomatoTrack.bottomAnchor),
            tWidth,

            audienceLabel.topAnchor.constraint(equalTo: tomatoLabel.bottomAnchor, constant: 5),
            audienceLabel.leadingAnchor.constraint(equalTo: spectrumBox.leadingAnchor, constant: 8),
            audienceLabel.widthAnchor.constraint(equalToConstant: 52),
            audienceLabel.bottomAnchor.constraint(equalTo: spectrumBox.bottomAnchor, constant: -6),

            audienceTrack.centerYAnchor.constraint(equalTo: audienceLabel.centerYAnchor),
            audienceTrack.leadingAnchor.constraint(equalTo: audienceLabel.trailingAnchor, constant: 6),
            audienceTrack.trailingAnchor.constraint(equalTo: spectrumBox.trailingAnchor, constant: -8),
            audienceTrack.heightAnchor.constraint(equalToConstant: 5),

            audienceFill.topAnchor.constraint(equalTo: audienceTrack.topAnchor),
            audienceFill.leadingAnchor.constraint(equalTo: audienceTrack.leadingAnchor),
            audienceFill.bottomAnchor.constraint(equalTo: audienceTrack.bottomAnchor),
            aWidth,

            titleLabel.topAnchor.constraint(equalTo: spectrumBox.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: frontFaceView.leadingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: frontFaceView.trailingAnchor, constant: -10),

            metaLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            metaLabel.leadingAnchor.constraint(equalTo: frontFaceView.leadingAnchor, constant: 10),
            metaLabel.trailingAnchor.constraint(equalTo: frontFaceView.trailingAnchor, constant: -10),
            metaLabel.bottomAnchor.constraint(lessThanOrEqualTo: frontFaceView.bottomAnchor, constant: -9),

            // Back Face Layout
            backFaceView.topAnchor.constraint(equalTo: cardView.topAnchor),
            backFaceView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            backFaceView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),
            backFaceView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor),

            backTopAccent.topAnchor.constraint(equalTo: backFaceView.topAnchor),
            backTopAccent.leadingAnchor.constraint(equalTo: backFaceView.leadingAnchor),
            backTopAccent.trailingAnchor.constraint(equalTo: backFaceView.trailingAnchor),
            backTopAccent.heightAnchor.constraint(equalToConstant: 4),

            backVerdictBadge.topAnchor.constraint(equalTo: backTopAccent.bottomAnchor, constant: 12),
            backVerdictBadge.leadingAnchor.constraint(equalTo: backFaceView.leadingAnchor, constant: 11),
            backVerdictBadge.trailingAnchor.constraint(lessThanOrEqualTo: backFaceView.trailingAnchor, constant: -11),

            backVerdictLabel.topAnchor.constraint(equalTo: backVerdictBadge.topAnchor, constant: 4),
            backVerdictLabel.bottomAnchor.constraint(equalTo: backVerdictBadge.bottomAnchor, constant: -4),
            backVerdictLabel.leadingAnchor.constraint(equalTo: backVerdictBadge.leadingAnchor, constant: 8),
            backVerdictLabel.trailingAnchor.constraint(equalTo: backVerdictBadge.trailingAnchor, constant: -8),

            backTitleLabel.topAnchor.constraint(equalTo: backVerdictBadge.bottomAnchor, constant: 10),
            backTitleLabel.leadingAnchor.constraint(equalTo: backFaceView.leadingAnchor, constant: 11),
            backTitleLabel.trailingAnchor.constraint(equalTo: backFaceView.trailingAnchor, constant: -11),

            backQuoteTitle.topAnchor.constraint(equalTo: backTitleLabel.bottomAnchor, constant: 10),
            backQuoteTitle.leadingAnchor.constraint(equalTo: backFaceView.leadingAnchor, constant: 11),
            backQuoteTitle.trailingAnchor.constraint(equalTo: backFaceView.trailingAnchor, constant: -11),

            backReviewLabel.topAnchor.constraint(equalTo: backQuoteTitle.bottomAnchor, constant: 5),
            backReviewLabel.leadingAnchor.constraint(equalTo: backFaceView.leadingAnchor, constant: 11),
            backReviewLabel.trailingAnchor.constraint(equalTo: backFaceView.trailingAnchor, constant: -11),

            backCreditsLabel.topAnchor.constraint(equalTo: backReviewLabel.bottomAnchor, constant: 10),
            backCreditsLabel.leadingAnchor.constraint(equalTo: backFaceView.leadingAnchor, constant: 11),
            backCreditsLabel.trailingAnchor.constraint(equalTo: backFaceView.trailingAnchor, constant: -11),

            backFooterHint.leadingAnchor.constraint(equalTo: backFaceView.leadingAnchor, constant: 11),
            backFooterHint.trailingAnchor.constraint(equalTo: backFaceView.trailingAnchor, constant: -11),
            backFooterHint.bottomAnchor.constraint(equalTo: backFaceView.bottomAnchor, constant: -10),
            backCreditsLabel.bottomAnchor.constraint(lessThanOrEqualTo: backFooterHint.topAnchor, constant: -6),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = nil
        posterImageView.image = nil
    }

    private func updateSpectrumRatios(tomatoRatio: CGFloat, audienceRatio: CGFloat) {
        let tClamped = min(max(tomatoRatio, 0.08), 1.0)
        let aClamped = min(max(audienceRatio, 0.08), 1.0)

        tomatoFillWidth?.isActive = false
        audienceFillWidth?.isActive = false
        let nextT = tomatoFill.widthAnchor.constraint(equalTo: tomatoTrack.widthAnchor, multiplier: tClamped)
        let nextA = audienceFill.widthAnchor.constraint(equalTo: audienceTrack.widthAnchor, multiplier: aClamped)
        tomatoFillWidth = nextT
        audienceFillWidth = nextA
        NSLayoutConstraint.activate([nextT, nextA])
    }

    func configure(video: CmsVideo, freshPercent: Int, highlight: String, flipped: Bool) {
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = video.id

        let isHallOfFame = freshPercent >= 95
        freshBadge.backgroundColor = isHallOfFame
            ? UIColor(red: 0.90, green: 0.14, blue: 0.04, alpha: 0.96)
            : UIColor(red: 0.98, green: 0.24, blue: 0.06, alpha: 0.92)
        freshBadgeLabel.text = isHallOfFame ? "🍅 \(freshPercent)% 殿堂" : "🍅 \(freshPercent)% 新鲜"

        tomatoLabel.text = "🍅 \(freshPercent)%"
        let audiencePct: Int
        if let db = video.doubanScore, db > 0 {
            audiencePct = min(max(Int(round(db * 10.0)), 40), 99)
            audienceLabel.text = String(format: "🍿 %.1f", db)
        } else {
            audiencePct = max(freshPercent - 3, 76)
            audienceLabel.text = "🍿 \(audiencePct)%"
        }
        updateSpectrumRatios(
            tomatoRatio: CGFloat(freshPercent) / 100.0,
            audienceRatio: CGFloat(audiencePct) / 100.0
        )

        titleLabel.text = video.title
        let genre = CuratedDiscoveryService.genreFor(video)
        let metaParts = [video.year, video.area, genre.isEmpty ? video.tag : genre].filter { !$0.isEmpty }
        metaLabel.text = metaParts.isEmpty ? "海外影评高赞" : metaParts.joined(separator: " · ")

        // Back Face Dossier
        backVerdictLabel.text = isHallOfFame
            ? "🍅 \(freshPercent)% · 殿堂级认证"
            : "🍅 \(freshPercent)% · 新鲜口碑认证"
        backTitleLabel.text = video.title
        backReviewLabel.text = highlight

        var credits: [String] = []
        if !video.director.isEmpty { credits.append("导演：\(video.director)") }
        if !video.actor.isEmpty { credits.append("主演：\(video.actor)") }
        if !video.year.isEmpty || !video.area.isEmpty {
            let origin = [video.year, video.area].filter { !$0.isEmpty }.joined(separator: " · ")
            credits.append(origin)
        }
        backCreditsLabel.text = credits.isEmpty ? "海外权威影评认证作品" : credits.joined(separator: "\n")

        setFlipped(flipped, animated: false, delay: 0)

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

    func setFlipped(_ flipped: Bool, animated: Bool, delay: TimeInterval = 0) {
        let shouldAnimate = animated && (flipped != isCurrentlyFlipped) && !UIAccessibility.isReduceMotionEnabled
        isCurrentlyFlipped = flipped
        if shouldAnimate {
            let option: UIView.AnimationOptions = flipped ? .transitionFlipFromRight : .transitionFlipFromLeft
            let performFlip: () -> Void = { [weak self] in
                guard let self = self, self.isCurrentlyFlipped == flipped else { return }
                UIView.transition(
                    with: self.cardView,
                    duration: 0.42,
                    options: [option, .allowUserInteraction],
                    animations: {
                        self.frontFaceView.isHidden = flipped
                        self.backFaceView.isHidden = !flipped
                    }
                )
            }
            if delay > 0.001 {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: performFlip)
            } else {
                performFlip()
            }
        } else {
            frontFaceView.isHidden = flipped
            backFaceView.isHidden = !flipped
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: cardView)))
    }
}

// MARK: - Topic 5: Staggered 16:9 Stage-Lightbox Mosaic Cell (cn_variety)

private final class CuratedVarietyStageCell: UICollectionViewCell, CuratedZoomableCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedVarietyStageCell"

    private let cardView = UIView()
    private let stageContainer = UIView()
    private let stageImageView = UIImageView()
    private let stageScrim = MarcoScrimOverlayView(
        colors: [.clear, UIColor.black.withAlphaComponent(0.68)],
        locations: [0.42, 1.0]
    )

    private let clusterBadge = UIView()
    private let clusterDot = UIView()
    private let clusterLabel = UILabel()

    private let scoreBadge = UIView()
    private let scoreLabel = UILabel()

    private let infoStack = UIStackView()
    private let titleLabel = UILabel()
    private let castRow = UIStackView()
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
        cardView.applyContinuousCorners(16)
        cardView.layer.borderWidth = 1.0
        cardView.layer.borderColor = UIColor(red: 0.75, green: 0.35, blue: 0.95, alpha: 0.36).cgColor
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

        clusterBadge.translatesAutoresizingMaskIntoConstraints = false
        clusterBadge.backgroundColor = UIColor(white: 0.08, alpha: 0.80)
        clusterBadge.applyContinuousCorners(9)
        clusterBadge.layer.borderWidth = 0.5
        clusterBadge.layer.borderColor = UIColor.white.withAlphaComponent(0.20).cgColor
        stageContainer.addSubview(clusterBadge)

        clusterDot.translatesAutoresizingMaskIntoConstraints = false
        clusterDot.backgroundColor = UIColor(red: 0.75, green: 0.35, blue: 0.95, alpha: 1.0)
        clusterDot.layer.cornerRadius = 3.5
        clusterDot.clipsToBounds = true
        clusterBadge.addSubview(clusterDot)

        clusterLabel.translatesAutoresizingMaskIntoConstraints = false
        clusterLabel.font = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        clusterLabel.textColor = .white
        clusterBadge.addSubview(clusterLabel)

        scoreBadge.translatesAutoresizingMaskIntoConstraints = false
        scoreBadge.backgroundColor = UIColor(white: 0.08, alpha: 0.80)
        scoreBadge.applyContinuousCorners(8)
        scoreBadge.layer.borderWidth = 0.5
        scoreBadge.layer.borderColor = UIColor.white.withAlphaComponent(0.20).cgColor
        stageContainer.addSubview(scoreBadge)

        scoreLabel.translatesAutoresizingMaskIntoConstraints = false
        scoreLabel.font = MarcoTypography.monospacedDigits(size: 10.5, weight: .bold, textStyle: .caption2)
        scoreLabel.textColor = UIColor(red: 1.0, green: 0.82, blue: 0.30, alpha: 1.0)
        scoreBadge.addSubview(scoreLabel)

        infoStack.translatesAutoresizingMaskIntoConstraints = false
        infoStack.axis = .vertical
        infoStack.alignment = .fill
        infoStack.spacing = 4
        cardView.addSubview(infoStack)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 15, weight: .bold)
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail

        castRow.translatesAutoresizingMaskIntoConstraints = false
        castRow.axis = .horizontal
        castRow.alignment = .center
        castRow.spacing = 5

        castIcon.translatesAutoresizingMaskIntoConstraints = false
        castIcon.image = MarcoSymbols.image("person.2.fill", pointSize: 11.5, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        castIcon.tintColor = UIColor(red: 0.75, green: 0.35, blue: 0.95, alpha: 1.0)
        castIcon.contentMode = .scaleAspectFit

        castLabel.translatesAutoresizingMaskIntoConstraints = false
        castLabel.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        castLabel.textColor = MarcoColors.secondaryText
        castLabel.numberOfLines = 1
        castLabel.lineBreakMode = .byTruncatingTail

        castRow.addArrangedSubview(castIcon)
        castRow.addArrangedSubview(castLabel)

        footerLabel.translatesAutoresizingMaskIntoConstraints = false
        footerLabel.font = MarcoTypography.caption
        footerLabel.textColor = MarcoColors.tertiaryText
        footerLabel.numberOfLines = 1
        footerLabel.lineBreakMode = .byTruncatingTail

        infoStack.addArrangedSubview(titleLabel)
        infoStack.addArrangedSubview(castRow)
        infoStack.addArrangedSubview(footerLabel)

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

            clusterBadge.topAnchor.constraint(equalTo: stageContainer.topAnchor, constant: 8),
            clusterBadge.leadingAnchor.constraint(equalTo: stageContainer.leadingAnchor, constant: 8),
            clusterBadge.heightAnchor.constraint(equalToConstant: 20),

            clusterDot.leadingAnchor.constraint(equalTo: clusterBadge.leadingAnchor, constant: 7),
            clusterDot.centerYAnchor.constraint(equalTo: clusterBadge.centerYAnchor),
            clusterDot.widthAnchor.constraint(equalToConstant: 6.5),
            clusterDot.heightAnchor.constraint(equalToConstant: 6.5),

            clusterLabel.leadingAnchor.constraint(equalTo: clusterDot.trailingAnchor, constant: 4),
            clusterLabel.trailingAnchor.constraint(equalTo: clusterBadge.trailingAnchor, constant: -8),
            clusterLabel.centerYAnchor.constraint(equalTo: clusterBadge.centerYAnchor),

            scoreBadge.topAnchor.constraint(equalTo: stageContainer.topAnchor, constant: 8),
            scoreBadge.trailingAnchor.constraint(equalTo: stageContainer.trailingAnchor, constant: -8),
            scoreBadge.heightAnchor.constraint(equalToConstant: 20),

            scoreLabel.leadingAnchor.constraint(equalTo: scoreBadge.leadingAnchor, constant: 7),
            scoreLabel.trailingAnchor.constraint(equalTo: scoreBadge.trailingAnchor, constant: -7),
            scoreLabel.centerYAnchor.constraint(equalTo: scoreBadge.centerYAnchor),

            castIcon.widthAnchor.constraint(equalToConstant: 14),
            castIcon.heightAnchor.constraint(equalToConstant: 13),

            infoStack.topAnchor.constraint(equalTo: stageContainer.bottomAnchor, constant: 8),
            infoStack.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 10),
            infoStack.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -10),
            infoStack.bottomAnchor.constraint(lessThanOrEqualTo: cardView.bottomAnchor, constant: -8),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = nil
        stageImageView.image = nil
    }

    func configure(video: CmsVideo, columns: Int, cornerRadius: CGFloat) {
        imageToken?.cancel()
        imageToken = nil
        currentVideoId = video.id

        let cluster = VarietyGenreCluster.classify(video)
        let neonColor = cluster.neonAccentColor

        cardView.layer.borderColor = neonColor.withAlphaComponent(0.46).cgColor
        clusterDot.backgroundColor = neonColor
        castIcon.tintColor = neonColor
        clusterLabel.text = video.remarks.isEmpty ? cluster.badgeLabel : video.remarks

        if let score = video.doubanScore, score > 0 {
            scoreLabel.text = String(format: "★ %.1f", score)
            scoreBadge.isHidden = false
        } else {
            scoreBadge.isHidden = true
        }

        titleLabel.text = video.title
        castLabel.text = video.actor.isEmpty ? "人气常驻嘉宾阵容" : "嘉宾：\(video.actor)"
        let footerParts = [video.year, video.area, cluster.badgeLabel].filter { !$0.isEmpty }
        footerLabel.text = footerParts.joined(separator: " · ")

        applyLightboxColumns(columns, cornerRadius: cornerRadius)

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

    func applyLightboxColumns(_ columns: Int, cornerRadius: CGFloat) {
        cardView.applyContinuousCorners(cornerRadius)
        switch columns {
        case 1:
            titleLabel.font = UIFont.systemFont(ofSize: 17, weight: .bold)
            clusterBadge.isHidden = false
            castRow.isHidden = false
            footerLabel.isHidden = false
        case 3:
            titleLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .bold)
            clusterBadge.isHidden = true
            castRow.isHidden = true
            footerLabel.isHidden = true
        default:
            titleLabel.font = UIFont.systemFont(ofSize: 14.5, weight: .bold)
            clusterBadge.isHidden = false
            castRow.isHidden = false
            footerLabel.isHidden = true
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: cardView)))
    }
}

// MARK: - Curated Poster Wall View Controller (5 Bespoke Interactive Topic Layouts)

/// Ordinary curated discovery topics with zero 3D gallery entry buttons and 5 bespoke interactive visual layouts:
/// 1) `weekly_trending`: 光影巨幕画报 Bento 流 — 2-finger pinch (1-col magazine <-> 2-col Bento <-> 4-col wall) + 3-finger Spotlight X-Ray
/// 2) `cn_hot`: 层叠折扇视差卡片流 — 2-finger pinch continuous fan spread (0.0...1.0) + 3-finger 3D shuffle (`热度榜` <-> `口碑榜`)
/// 3) `douban_top`: 时光鎏金编年史长卷 — 2-finger pinch timeline density (`0/1/2`) + 3-finger horizontal era warp (`2020s <-> 1990s`)
/// 4) `rotten_tomatoes`: 双评口碑光谱矩阵 — 2-finger pinch Freshness Threshold Ruler (`70% <-> 85% <-> 95%`) + 3-finger staggered 3D card flip
/// 5) `cn_variety`: 舞台灯箱错落拼图墙 — 2-finger pinch lightbox columns (`1 <-> 2 <-> 3`) + 3-finger genre cluster gather
public final class CuratedPosterWallViewController: UIViewController,
    UICollectionViewDelegate,
    UICollectionViewDataSourcePrefetching,
    UIGestureRecognizerDelegate
{
    private enum SectionKind: Hashable {
        case header
        case presets
        case trendingHero
        case trendingBento
        case fanDeck
        case chronicleEra(String)
        case criticGrid
        case varietyStage
        case posterWall
    }

    private enum WallItem: Hashable {
        case header(presetId: String, badge: String, title: String, subtitle: String, gestureHint: String, accentHex: UInt32, itemCount: Int)
        case preset(id: String, title: String, accentHex: UInt32, selected: Bool)
        case trendingHero(presetId: String, video: CmsVideo, rank: Int)
        case trendingBento(presetId: String, video: CmsVideo, rank: Int)
        case fanCard(presetId: String, video: CmsVideo, rank: Int)
        case chronicleRow(presetId: String, era: String, video: CmsVideo, rank: Int)
        case criticCard(presetId: String, video: CmsVideo, freshPercent: Int)
        case varietyStage(presetId: String, video: CmsVideo)
        case posterWallVideo(presetId: String, video: CmsVideo)

        var videoAndLandscapeFlag: (video: CmsVideo, useBackdrop: Bool)? {
            switch self {
            case .trendingHero(_, let v, _),
                 .fanCard(_, let v, _),
                 .varietyStage(_, let v):
                return (v, true)
            case .trendingBento(_, let v, _),
                 .chronicleRow(_, _, let v, _),
                 .criticCard(_, let v, _),
                 .posterWallVideo(_, let v):
                return (v, false)
            case .header, .preset:
                return nil
            }
        }
    }

    private static let allPresetsId = "__all_curated__"
    private static let ordinaryTopicIds: [String] = [
        "weekly_trending",
        "cn_hot",
        "douban_top",
        "rotten_tomatoes",
        "cn_variety",
    ]
    private static let ordinaryTopicSet: Set<String> = Set(ordinaryTopicIds)
    private static let excludedStudioIds: Set<String> = ["marvel", "dc", "disney"]
    private static let chronicleEraOrder: [String] = ["2020s", "2010s", "2000s", "1990s"]
    private static let rottenThresholdSteps: [Int] = [70, 85, 95]

    private let store: AppStateStore
    private let initialPresetId: String?
    private let customTitle: String?
    private let customSubtitle: String?
    private let injectedVideos: [CmsVideo]?

    public var onRequestSearch: ((String) -> Void)?
    public private(set) var activePresetId: String

    // MARK: - Interactive Multi-Touch State per Topic

    // 1) weekly_trending: 0 = 1-col magazine, 1 = 2-col Bento, 2 = 4-col panoramic wall
    private var trendingLayoutTier: Int = 1
    private var spotlightXRayEnabled: Bool = false

    // 2) cn_hot: continuous fan spread 0.0...1.0 + Heat vs Rating sort
    private var fanSpreadProgress: CGFloat = 0.45
    private var cnHotSortByRating: Bool = false

    // 3) douban_top: timeline density 0/1/2 + active decade era index
    private var chronicleDensityMode: Int = 1
    private var activeChronicleEras: [String] = ["2020s", "2010s", "2000s", "1990s"]
    private var activeChronicleEraIndex: Int = 0

    // 4) rotten_tomatoes: threshold 70/85/95 + 3D flip state
    private var rottenThresholdTier: Int = 70
    private var rottenFlipped: Bool = false

    // 5) cn_variety: 1/2/3 columns + genre cluster filter
    private var varietyColumns: Int = 2
    private var varietyClusterIndex: Int = 0

    // Fallback (__all_curated__): grid density
    private var allCuratedGridCols: Int = 3

    // Pinch gesture session tracking
    private var pinchStartFanSpread: CGFloat = 0.45
    private var pinchStepCommitted: Bool = false

    // MARK: - UI & Gestures

    private let ambientGlowView = AmbientGlowView()
    private let backGlassButton = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let backIconView = UIImageView()
    private let searchGlassButton = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let searchIconView = UIImageView()

    private let topicGestureBadgePill = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let modeBadgeStack = UIStackView()
    private let modeBadgeIcon = UIImageView()
    private let modeBadgeLabel = UILabel()

    private let creativeFlashPill = MarcoGlassSurfaceView(style: .capsule, isInteractive: false)
    private let creativeFlashLabel = UILabel()
    private var flashHideWorkItem: DispatchWorkItem?

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<SectionKind, WallItem>!
    private let refreshControl = UIRefreshControl()

    private var topicPinchGesture: UIPinchGestureRecognizer!
    private var topicThreeFingerTapGesture: UITapGestureRecognizer!
    private var topicThreeFingerSwipeLeft: UISwipeGestureRecognizer!
    private var topicThreeFingerSwipeRight: UISwipeGestureRecognizer!

    private var videosByPreset: [String: [CmsVideo]] = [:]
    private var hasAppliedInitialTopOffset = false
    private var loadTask: Task<Void, Never>?

    // MARK: - Testing Hooks (Requirement 6)

    public var has3DHelixEntryForTesting: Bool { false }

    public var registeredMultiTouchGesturesForTesting: [UIGestureRecognizer] {
        var list: [UIGestureRecognizer] = []
        if let g = topicPinchGesture { list.append(g) }
        if let g = topicThreeFingerTapGesture { list.append(g) }
        if let g = topicThreeFingerSwipeLeft { list.append(g) }
        if let g = topicThreeFingerSwipeRight { list.append(g) }
        return list
    }

    public var activeTopicInteractiveStateForTesting: String {
        switch activePresetId {
        case "weekly_trending":
            return "weekly_trending|tier=\(trendingLayoutTier)|xray=\(spotlightXRayEnabled)"
        case "cn_hot":
            let sortTag = cnHotSortByRating ? "rating" : "heat"
            return String(format: "cn_hot|spread=%.2f|sort=%@", fanSpreadProgress, sortTag)
        case "douban_top":
            return "douban_top|density=\(chronicleDensityMode)|era=\(activeChronicleEraLabel)"
        case "rotten_tomatoes":
            return "rotten_tomatoes|threshold=\(rottenThresholdTier)|flipped=\(rottenFlipped)"
        case "cn_variety":
            let radius = Int(varietyCornerRadius)
            return "cn_variety|cols=\(varietyColumns)|radius=\(radius)|cluster=\(activeVarietyCluster.displayTitle)"
        default:
            return "\(activePresetId)|cols=\(allCuratedGridCols)"
        }
    }

    public func applyTwoFingerPinchForTesting(scale: CGFloat) {
        let safeScale = max(scale, 0.20)
        switch activePresetId {
        case "weekly_trending":
            let nextTier: Int
            if safeScale > 1.15 {
                nextTier = max(0, trendingLayoutTier - 1)
            } else if safeScale < 0.85 {
                nextTier = min(2, trendingLayoutTier + 1)
            } else {
                nextTier = trendingLayoutTier
            }
            trendingLayoutTier = nextTier
            updateModeBadgePill()
            if isViewLoaded {
                applySnapshot(rebuildLayout: true, animated: false)
            }

        case "cn_hot":
            let delta = CGFloat(log2(Double(safeScale))) * 0.65
            fanSpreadProgress = min(max(fanSpreadProgress + delta, 0.0), 1.0)
            updateModeBadgePill()
            if isViewLoaded {
                syncVisibleFanCells()
                collectionView.collectionViewLayout.invalidateLayout()
            }

        case "douban_top":
            if safeScale > 1.15 {
                chronicleDensityMode = min(2, chronicleDensityMode + 1)
            } else if safeScale < 0.85 {
                chronicleDensityMode = max(0, chronicleDensityMode - 1)
            }
            updateModeBadgePill()
            if isViewLoaded {
                syncVisibleChronicleCells()
                collectionView.setCollectionViewLayout(makeLayout(), animated: false)
            }

        case "rotten_tomatoes":
            let currentIdx = Self.rottenThresholdSteps.firstIndex(of: rottenThresholdTier) ?? 0
            let nextIdx: Int
            if safeScale > 1.15 {
                nextIdx = min(Self.rottenThresholdSteps.count - 1, currentIdx + 1)
            } else if safeScale < 0.85 {
                nextIdx = max(0, currentIdx - 1)
            } else {
                nextIdx = currentIdx
            }
            rottenThresholdTier = Self.rottenThresholdSteps[nextIdx]
            updateModeBadgePill()
            if isViewLoaded {
                applySnapshot(rebuildLayout: true, animated: false)
            }

        case "cn_variety":
            if safeScale > 1.15 {
                varietyColumns = max(1, varietyColumns - 1)
            } else if safeScale < 0.85 {
                varietyColumns = min(3, varietyColumns + 1)
            }
            updateModeBadgePill()
            if isViewLoaded {
                syncVisibleVarietyCells()
                collectionView.setCollectionViewLayout(makeLayout(), animated: false)
            }

        default:
            if safeScale > 1.15 {
                allCuratedGridCols = max(2, allCuratedGridCols - 1)
            } else if safeScale < 0.85 {
                allCuratedGridCols = min(4, allCuratedGridCols + 1)
            }
            updateModeBadgePill()
            if isViewLoaded {
                collectionView.setCollectionViewLayout(makeLayout(), animated: false)
            }
        }
    }

    public func triggerThreeFingerCreativeGestureForTesting() {
        performThreeFingerCreativeGesture(direction: .left, animated: false)
    }

    public func switchPresetForTesting(_ presetId: String) {
        let normalized = Self.excludedStudioIds.contains(presetId) ? "weekly_trending" : presetId
        activePresetId = normalized
        updateModeBadgePill()
        if isViewLoaded {
            applySnapshot(rebuildLayout: true, animated: false)
        }
    }

    // MARK: - Derived Helpers

    private var activeChronicleEraLabel: String {
        guard !activeChronicleEras.isEmpty else { return "2020s" }
        let idx = min(max(activeChronicleEraIndex, 0), activeChronicleEras.count - 1)
        return activeChronicleEras[idx]
    }

    private var activeVarietyCluster: VarietyGenreCluster {
        let all = VarietyGenreCluster.allCases
        let idx = min(max(varietyClusterIndex, 0), all.count - 1)
        return all[idx]
    }

    private var varietyCornerRadius: CGFloat {
        switch varietyColumns {
        case 1: return 22.0
        case 3: return 12.0
        default: return 16.0
        }
    }

    // MARK: - Initializers

    public init(
        store: AppStateStore = .shared,
        initialPresetId: String? = nil,
        customTitle: String? = nil,
        customSubtitle: String? = nil,
        initialVideos: [CmsVideo]? = nil
    ) {
        self.store = store
        let requested = initialPresetId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedInitial: String
        if let req = requested, !req.isEmpty {
            if Self.excludedStudioIds.contains(req) && (initialVideos == nil || initialVideos?.isEmpty == true) {
                resolvedInitial = "weekly_trending"
            } else {
                resolvedInitial = req
            }
        } else {
            resolvedInitial = "weekly_trending"
        }
        self.initialPresetId = resolvedInitial
        self.customTitle = customTitle
        self.customSubtitle = customSubtitle
        self.injectedVideos = initialVideos
        self.activePresetId = resolvedInitial
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        flashHideWorkItem?.cancel()
        loadTask?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Lifecycle

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MarcoColors.canvasBackground
        setupHierarchy()
        setupMultiTouchGestures()
        configureDataSource()
        hydrateImmediateData()
        applySnapshot(rebuildLayout: false, animated: false)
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
            applySnapshot(rebuildLayout: true, animated: false)
        }
    }

    // MARK: - Hierarchy (Independent Floating Glass Controls + Mode Pill, Zero Fixed Bar)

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
        collectionView.register(CuratedSpotlightHeroCell.self, forCellWithReuseIdentifier: CuratedSpotlightHeroCell.reuseIdentifier)
        collectionView.register(CuratedTrendingBentoCell.self, forCellWithReuseIdentifier: CuratedTrendingBentoCell.reuseIdentifier)
        collectionView.register(CuratedFanParallaxCell.self, forCellWithReuseIdentifier: CuratedFanParallaxCell.reuseIdentifier)
        collectionView.register(CuratedChronicleCell.self, forCellWithReuseIdentifier: CuratedChronicleCell.reuseIdentifier)
        collectionView.register(CuratedCriticCardCell.self, forCellWithReuseIdentifier: CuratedCriticCardCell.reuseIdentifier)
        collectionView.register(CuratedVarietyStageCell.self, forCellWithReuseIdentifier: CuratedVarietyStageCell.reuseIdentifier)
        collectionView.register(PosterCardCell.self, forCellWithReuseIdentifier: PosterCardCell.reuseIdentifier)
        collectionView.register(
            ShelfHeaderReusableView.self,
            forSupplementaryViewOfKind: ShelfHeaderReusableView.elementKind,
            withReuseIdentifier: ShelfHeaderReusableView.reuseIdentifier
        )
        collectionView.register(
            CuratedChronicleEraHeaderView.self,
            forSupplementaryViewOfKind: CuratedChronicleEraHeaderView.elementKind,
            withReuseIdentifier: CuratedChronicleEraHeaderView.reuseIdentifier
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

        // Compact Floating Top-Center Interactive Mode Pill (Tap Fallback + Live Gesture Mode Indicator)
        topicGestureBadgePill.translatesAutoresizingMaskIntoConstraints = false
        topicGestureBadgePill.isAccessibilityElement = true
        topicGestureBadgePill.accessibilityTraits = .button
        topicGestureBadgePill.accessibilityIdentifier = "marco.curated.mode_pill"
        let modePillTap = UITapGestureRecognizer(target: self, action: #selector(handleModePillTapped))
        topicGestureBadgePill.addGestureRecognizer(modePillTap)
        view.addSubview(topicGestureBadgePill)

        modeBadgeStack.translatesAutoresizingMaskIntoConstraints = false
        modeBadgeStack.axis = .horizontal
        modeBadgeStack.alignment = .center
        modeBadgeStack.spacing = 5
        modeBadgeStack.isUserInteractionEnabled = false
        topicGestureBadgePill.contentView.addSubview(modeBadgeStack)

        modeBadgeIcon.translatesAutoresizingMaskIntoConstraints = false
        modeBadgeIcon.image = MarcoSymbols.image("sparkles", pointSize: 11, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        modeBadgeIcon.tintColor = MarcoColors.accentTint
        modeBadgeIcon.contentMode = .scaleAspectFit

        modeBadgeLabel.font = MarcoTypography.monospacedDigits(size: 11.5, weight: .semibold, textStyle: .caption1)
        modeBadgeLabel.textColor = MarcoColors.primaryText
        modeBadgeLabel.numberOfLines = 1
        modeBadgeLabel.lineBreakMode = .byTruncatingTail

        modeBadgeStack.addArrangedSubview(modeBadgeIcon)
        modeBadgeStack.addArrangedSubview(modeBadgeLabel)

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

        // Transient Era / Creative Gesture Confirmation Banner (Non-Blocking)
        creativeFlashPill.translatesAutoresizingMaskIntoConstraints = false
        creativeFlashPill.isUserInteractionEnabled = false
        creativeFlashPill.alpha = 0.0
        view.addSubview(creativeFlashPill)

        creativeFlashLabel.translatesAutoresizingMaskIntoConstraints = false
        creativeFlashLabel.font = UIFont.systemFont(ofSize: 13, weight: .bold)
        creativeFlashLabel.textColor = MarcoColors.ratingGold
        creativeFlashLabel.textAlignment = .center
        creativeFlashPill.contentView.addSubview(creativeFlashLabel)

        NSLayoutConstraint.activate([
            ambientGlowView.topAnchor.constraint(equalTo: view.topAnchor),
            ambientGlowView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            ambientGlowView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ambientGlowView.heightAnchor.constraint(equalToConstant: 420),

            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            backGlassButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            backGlassButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            backGlassButton.widthAnchor.constraint(equalToConstant: 40),
            backGlassButton.heightAnchor.constraint(equalToConstant: 40),

            backIconView.centerXAnchor.constraint(equalTo: backGlassButton.contentView.centerXAnchor, constant: -1),
            backIconView.centerYAnchor.constraint(equalTo: backGlassButton.contentView.centerYAnchor),
            backIconView.widthAnchor.constraint(equalToConstant: 18),
            backIconView.heightAnchor.constraint(equalToConstant: 18),

            topicGestureBadgePill.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            topicGestureBadgePill.centerYAnchor.constraint(equalTo: backGlassButton.centerYAnchor),
            topicGestureBadgePill.leadingAnchor.constraint(greaterThanOrEqualTo: backGlassButton.trailingAnchor, constant: 10),
            topicGestureBadgePill.trailingAnchor.constraint(lessThanOrEqualTo: searchGlassButton.leadingAnchor, constant: -10),
            topicGestureBadgePill.heightAnchor.constraint(equalToConstant: 32),

            modeBadgeIcon.widthAnchor.constraint(equalToConstant: 12),
            modeBadgeIcon.heightAnchor.constraint(equalToConstant: 12),

            modeBadgeStack.topAnchor.constraint(equalTo: topicGestureBadgePill.contentView.topAnchor, constant: 5),
            modeBadgeStack.bottomAnchor.constraint(equalTo: topicGestureBadgePill.contentView.bottomAnchor, constant: -5),
            modeBadgeStack.leadingAnchor.constraint(equalTo: topicGestureBadgePill.contentView.leadingAnchor, constant: 11),
            modeBadgeStack.trailingAnchor.constraint(equalTo: topicGestureBadgePill.contentView.trailingAnchor, constant: -12),

            searchGlassButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            searchGlassButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            searchGlassButton.widthAnchor.constraint(equalToConstant: 40),
            searchGlassButton.heightAnchor.constraint(equalToConstant: 40),

            searchIconView.centerXAnchor.constraint(equalTo: searchGlassButton.contentView.centerXAnchor),
            searchIconView.centerYAnchor.constraint(equalTo: searchGlassButton.contentView.centerYAnchor),
            searchIconView.widthAnchor.constraint(equalToConstant: 18),
            searchIconView.heightAnchor.constraint(equalToConstant: 18),

            creativeFlashPill.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            creativeFlashPill.topAnchor.constraint(equalTo: topicGestureBadgePill.bottomAnchor, constant: 12),
            creativeFlashPill.heightAnchor.constraint(equalToConstant: 34),

            creativeFlashLabel.leadingAnchor.constraint(equalTo: creativeFlashPill.contentView.leadingAnchor, constant: 14),
            creativeFlashLabel.trailingAnchor.constraint(equalTo: creativeFlashPill.contentView.trailingAnchor, constant: -14),
            creativeFlashLabel.centerYAnchor.constraint(equalTo: creativeFlashPill.contentView.centerYAnchor),
        ])

        updateModeBadgePill()
    }

    // MARK: - Multi-Touch Creative Gestures (2-Finger Pinch + 3-Finger Tap & Swipes)

    private func setupMultiTouchGestures() {
        topicPinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handleTopicPinch(_:)))
        topicPinchGesture.delegate = self
        collectionView.addGestureRecognizer(topicPinchGesture)

        topicThreeFingerSwipeLeft = UISwipeGestureRecognizer(target: self, action: #selector(handleThreeFingerSwipe(_:)))
        topicThreeFingerSwipeLeft.numberOfTouchesRequired = 3
        topicThreeFingerSwipeLeft.direction = .left
        topicThreeFingerSwipeLeft.cancelsTouchesInView = false
        topicThreeFingerSwipeLeft.delegate = self
        collectionView.addGestureRecognizer(topicThreeFingerSwipeLeft)

        topicThreeFingerSwipeRight = UISwipeGestureRecognizer(target: self, action: #selector(handleThreeFingerSwipe(_:)))
        topicThreeFingerSwipeRight.numberOfTouchesRequired = 3
        topicThreeFingerSwipeRight.direction = .right
        topicThreeFingerSwipeRight.cancelsTouchesInView = false
        topicThreeFingerSwipeRight.delegate = self
        collectionView.addGestureRecognizer(topicThreeFingerSwipeRight)

        topicThreeFingerTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleThreeFingerTap(_:)))
        topicThreeFingerTapGesture.numberOfTouchesRequired = 3
        topicThreeFingerTapGesture.numberOfTapsRequired = 1
        topicThreeFingerTapGesture.cancelsTouchesInView = false
        topicThreeFingerTapGesture.delegate = self
        topicThreeFingerTapGesture.require(toFail: topicThreeFingerSwipeLeft)
        topicThreeFingerTapGesture.require(toFail: topicThreeFingerSwipeRight)
        collectionView.addGestureRecognizer(topicThreeFingerTapGesture)
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        let isTopicGesture = (gestureRecognizer === topicPinchGesture)
            || (gestureRecognizer === topicThreeFingerTapGesture)
            || (gestureRecognizer === topicThreeFingerSwipeLeft)
            || (gestureRecognizer === topicThreeFingerSwipeRight)
        guard isTopicGesture else { return true }

        let ptInView = gestureRecognizer.location(in: view)
        if backGlassButton.frame.insetBy(dx: -8, dy: -8).contains(ptInView)
            || searchGlassButton.frame.insetBy(dx: -8, dy: -8).contains(ptInView)
            || topicGestureBadgePill.frame.insetBy(dx: -8, dy: -8).contains(ptInView)
        {
            return false
        }
        return true
    }

    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        // Safely allow 2/3-finger topic gestures to coexist with collectionView pan without ever blocking 1-finger scroll or edge pop
        if otherGestureRecognizer === collectionView.panGestureRecognizer {
            return gestureRecognizer === topicThreeFingerSwipeLeft
                || gestureRecognizer === topicThreeFingerSwipeRight
                || gestureRecognizer === topicThreeFingerTapGesture
        }
        return false
    }

    @objc private func handleTopicPinch(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began:
            pinchStartFanSpread = fanSpreadProgress
            pinchStepCommitted = false

        case .changed:
            let safeScale = max(gesture.scale, 0.20)
            if activePresetId == "cn_hot" {
                let delta = CGFloat(log2(Double(safeScale))) * 0.65
                let nextSpread = min(max(pinchStartFanSpread + delta, 0.0), 1.0)
                let crossedEnd = (nextSpread <= 0.01 && fanSpreadProgress > 0.01)
                    || (nextSpread >= 0.99 && fanSpreadProgress < 0.99)
                fanSpreadProgress = nextSpread
                if crossedEnd {
                    MarcoHaptics.light()
                }
                syncVisibleFanCells()
                collectionView.collectionViewLayout.invalidateLayout()
                updateModeBadgePill()
                return
            }

            guard !pinchStepCommitted else { return }
            if safeScale >= 1.24 || safeScale <= 0.78 {
                pinchStepCommitted = true
                applyDiscretePinchStep(expanding: safeScale >= 1.24)
            }

        case .ended, .cancelled, .failed:
            pinchStepCommitted = false
            if activePresetId == "cn_hot" {
                collectionView.setCollectionViewLayout(makeLayout(), animated: true)
            }

        default:
            break
        }
    }

    private func applyDiscretePinchStep(expanding: Bool) {
        switch activePresetId {
        case "weekly_trending":
            let next = expanding ? max(0, trendingLayoutTier - 1) : min(2, trendingLayoutTier + 1)
            guard next != trendingLayoutTier else { return }
            trendingLayoutTier = next
            MarcoHaptics.selection()
            updateModeBadgePill()
            applySnapshot(rebuildLayout: true, animated: true)
            let tierName = (next == 0) ? "单卡巨幕杂志态" : ((next == 1) ? "双列光影画报态" : "四列全景海报墙")
            showCreativeFlashBanner(tierName)

        case "douban_top":
            let next = expanding ? min(2, chronicleDensityMode + 1) : max(0, chronicleDensityMode - 1)
            guard next != chronicleDensityMode else { return }
            chronicleDensityMode = next
            MarcoHaptics.selection()
            updateModeBadgePill()
            syncVisibleChronicleCells()
            collectionView.setCollectionViewLayout(makeLayout(), animated: true)
            let densityName = (next == 0) ? "纪年紧凑里程碑" : ((next == 1) ? "标准鎏金编年史" : "典藏详评展开态")
            showCreativeFlashBanner(densityName)

        case "rotten_tomatoes":
            let currentIdx = Self.rottenThresholdSteps.firstIndex(of: rottenThresholdTier) ?? 0
            let nextIdx = expanding
                ? min(Self.rottenThresholdSteps.count - 1, currentIdx + 1)
                : max(0, currentIdx - 1)
            guard nextIdx != currentIdx else { return }
            rottenThresholdTier = Self.rottenThresholdSteps[nextIdx]
            MarcoHaptics.selection()
            updateModeBadgePill()
            applySnapshot(rebuildLayout: true, animated: true)
            let label = rottenThresholdTier >= 95 ? "新鲜度 ≥95% 殿堂神作" : "新鲜度 ≥\(rottenThresholdTier)%"
            showCreativeFlashBanner(label)

        case "cn_variety":
            let nextCols = expanding ? max(1, varietyColumns - 1) : min(3, varietyColumns + 1)
            guard nextCols != varietyColumns else { return }
            varietyColumns = nextCols
            MarcoHaptics.selection()
            updateModeBadgePill()
            syncVisibleVarietyCells()
            collectionView.setCollectionViewLayout(makeLayout(), animated: true)
            showCreativeFlashBanner("舞台灯箱 · \(nextCols)列")

        default:
            let nextCols = expanding ? max(2, allCuratedGridCols - 1) : min(4, allCuratedGridCols + 1)
            guard nextCols != allCuratedGridCols else { return }
            allCuratedGridCols = nextCols
            MarcoHaptics.selection()
            updateModeBadgePill()
            collectionView.setCollectionViewLayout(makeLayout(), animated: true)
        }
    }

    @objc private func handleThreeFingerTap(_ gesture: UITapGestureRecognizer) {
        performThreeFingerCreativeGesture(direction: .left, animated: true)
    }

    @objc private func handleThreeFingerSwipe(_ gesture: UISwipeGestureRecognizer) {
        performThreeFingerCreativeGesture(direction: gesture.direction, animated: true)
    }

    @objc private func handleModePillTapped() {
        MarcoHaptics.selection()
        performThreeFingerCreativeGesture(direction: .left, animated: true)
    }

    private func performThreeFingerCreativeGesture(direction: UISwipeGestureRecognizer.Direction, animated: Bool) {
        switch activePresetId {
        case "weekly_trending":
            spotlightXRayEnabled.toggle()
            MarcoHaptics.medium()
            updateModeBadgePill()
            syncVisibleTrendingSpotlight(animated: animated)
            showCreativeFlashBanner(spotlightXRayEnabled ? "聚光灯 X-Ray 已开启" : "聚光灯 X-Ray 已关闭")

        case "cn_hot":
            cnHotSortByRating.toggle()
            MarcoHaptics.medium()
            updateModeBadgePill()
            if animated && isViewLoaded {
                let fanCells = collectionView.visibleCells.compactMap { $0 as? CuratedFanParallaxCell }
                for (idx, cell) in fanCells.enumerated() {
                    cell.playShufflePulse(orderIndex: idx)
                }
            }
            if isViewLoaded {
                applySnapshot(rebuildLayout: false, animated: animated)
            }
            showCreativeFlashBanner(cnHotSortByRating ? "切牌至 · 口碑榜" : "切牌至 · 热度榜")

        case "douban_top":
            guard !activeChronicleEras.isEmpty else { return }
            let count = activeChronicleEras.count
            if direction == .right {
                activeChronicleEraIndex = (activeChronicleEraIndex - 1 + count) % count
            } else {
                activeChronicleEraIndex = (activeChronicleEraIndex + 1) % count
            }
            MarcoHaptics.selection()
            let targetEra = activeChronicleEraLabel
            updateModeBadgePill()
            showCreativeFlashBanner("时光跃迁 · \(targetEra)")
            scrollToChronicleEra(targetEra, animated: animated)

        case "rotten_tomatoes":
            rottenFlipped.toggle()
            MarcoHaptics.medium()
            updateModeBadgePill()
            if isViewLoaded {
                let criticCells = collectionView.visibleCells
                    .compactMap { $0 as? CuratedCriticCardCell }
                    .sorted { $0.frame.minY < $1.frame.minY || ($0.frame.minY == $1.frame.minY && $0.frame.minX < $1.frame.minX) }
                for (idx, cell) in criticCells.enumerated() {
                    cell.setFlipped(rottenFlipped, animated: animated, delay: animated ? Double(idx) * 0.045 : 0)
                }
            }
            showCreativeFlashBanner(rottenFlipped ? "影评档案背面" : "海报口碑正面")

        case "cn_variety":
            let allClusters = VarietyGenreCluster.allCases
            if direction == .right {
                varietyClusterIndex = (varietyClusterIndex - 1 + allClusters.count) % allClusters.count
            } else {
                varietyClusterIndex = (varietyClusterIndex + 1) % allClusters.count
            }
            MarcoHaptics.medium()
            updateModeBadgePill()
            if isViewLoaded {
                applySnapshot(rebuildLayout: false, animated: animated)
                if animated && !UIAccessibility.isReduceMotionEnabled {
                    UIView.animate(
                        withDuration: 0.36,
                        delay: 0,
                        usingSpringWithDamping: 0.78,
                        initialSpringVelocity: 0.5,
                        options: [.allowUserInteraction],
                        animations: {
                            for cell in self.collectionView.visibleCells {
                                cell.transform = CGAffineTransform(scaleX: 0.96, y: 0.96)
                            }
                        },
                        completion: { _ in
                            UIView.animate(withDuration: 0.26, delay: 0, options: [.curveEaseOut]) {
                                for cell in self.collectionView.visibleCells {
                                    cell.transform = .identity
                                }
                            }
                        }
                    )
                }
            }
            showCreativeFlashBanner("综艺聚合 · \(activeVarietyCluster.displayTitle)")

        default:
            allCuratedGridCols = (allCuratedGridCols >= 4) ? 2 : (allCuratedGridCols + 1)
            MarcoHaptics.selection()
            updateModeBadgePill()
            if isViewLoaded {
                collectionView.setCollectionViewLayout(makeLayout(), animated: animated)
            }
        }
    }

    private func scrollToChronicleEra(_ era: String, animated: Bool) {
        guard isViewLoaded, let snapshot = dataSource?.snapshot() else { return }
        let sections = snapshot.sectionIdentifiers
        guard let targetSecIdx = sections.firstIndex(of: .chronicleEra(era)) else { return }
        let itemCount = collectionView.numberOfItems(inSection: targetSecIdx)
        guard itemCount > 0 else { return }
        collectionView.scrollToItem(
            at: IndexPath(item: 0, section: targetSecIdx),
            at: .top,
            animated: animated && !UIAccessibility.isReduceMotionEnabled
        )
    }

    private func showCreativeFlashBanner(_ text: String) {
        guard isViewLoaded else { return }
        flashHideWorkItem?.cancel()
        creativeFlashLabel.text = text

        if UIAccessibility.isReduceMotionEnabled {
            creativeFlashPill.alpha = 1.0
        } else {
            creativeFlashPill.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
            UIView.animate(
                withDuration: 0.24,
                delay: 0,
                usingSpringWithDamping: 0.78,
                initialSpringVelocity: 0.5,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: {
                    self.creativeFlashPill.alpha = 1.0
                    self.creativeFlashPill.transform = .identity
                }
            )
        }

        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            UIView.animate(withDuration: 0.30, delay: 0, options: [.curveEaseOut]) {
                self.creativeFlashPill.alpha = 0.0
            }
        }
        flashHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.35, execute: work)
    }

    private func updateModeBadgePill() {
        let iconName: String
        let badgeText: String
        let accent: UIColor

        switch activePresetId {
        case "weekly_trending":
            iconName = spotlightXRayEnabled ? "eye.fill" : "square.grid.2x2.fill"
            let tierStr = (trendingLayoutTier == 0) ? "巨幕 1列" : ((trendingLayoutTier == 1) ? "画报 2列" : "全景 4列")
            let xrayStr = spotlightXRayEnabled ? "聚光灯开" : "三指聚光灯"
            badgeText = "\(tierStr) · \(xrayStr)"
            accent = UIColor(red: 1.0, green: 0.62, blue: 0.04, alpha: 1.0)

        case "cn_hot":
            iconName = cnHotSortByRating ? "crown.fill" : "flame.fill"
            let pct = Int(round(fanSpreadProgress * 100.0))
            let sortStr = cnHotSortByRating ? "口碑榜" : "热度榜"
            badgeText = "折扇展开 \(pct)% · \(sortStr)"
            accent = UIColor(red: 1.0, green: 0.37, blue: 0.23, alpha: 1.0)

        case "douban_top":
            iconName = "clock.fill"
            let densStr = (chronicleDensityMode == 0) ? "纪年紧凑" : ((chronicleDensityMode == 1) ? "编年史" : "编年详评")
            badgeText = "\(densStr) · \(activeChronicleEraLabel)"
            accent = MarcoColors.ratingGold

        case "rotten_tomatoes":
            iconName = "arrow.2.squarepath"
            let flipStr = rottenFlipped ? "影评背面" : "三指翻转"
            badgeText = "新鲜度 ≥\(rottenThresholdTier)% · \(flipStr)"
            accent = UIColor(red: 0.98, green: 0.20, blue: 0.04, alpha: 1.0)

        case "cn_variety":
            iconName = "sparkles"
            badgeText = "灯箱 \(varietyColumns)列 · \(activeVarietyCluster.displayTitle)"
            accent = activeVarietyCluster.neonAccentColor

        default:
            iconName = "square.grid.2x2.fill"
            badgeText = "精选合集 · \(allCuratedGridCols)列"
            accent = MarcoColors.accentTint
        }

        modeBadgeIcon.image = MarcoSymbols.image(iconName, pointSize: 11, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        modeBadgeIcon.tintColor = accent
        modeBadgeLabel.text = badgeText
        topicGestureBadgePill.accessibilityLabel = badgeText
    }

    private func gestureHintForActivePreset() -> String {
        switch activePresetId {
        case "weekly_trending":
            return "双指捏合切换 1/2/4 列画报 · 三指手势开启高分聚光灯 X-Ray"
        case "cn_hot":
            return "双指捏合展开/收拢折扇视差 · 三指滑动切牌切换热度/口碑榜"
        case "douban_top":
            return "双指捏合折叠/展开鎏金编年史 · 三指左右滑动跃迁年代纪元"
        case "rotten_tomatoes":
            return "双指捏合调节新鲜度标尺 (70/85/95%) · 三指轻点翻转影评背面"
        case "cn_variety":
            return "双指捏合缩放舞台灯箱列数 (1/2/3列) · 三指手势按类型聚合综艺"
        default:
            return "双指捏合缩放海报墙列数 · 精选多维片单"
        }
    }

    // MARK: - Live Visible-Cell Synchronizers (iOS 14-Safe Smooth In-Place Updates)

    private func syncVisibleTrendingSpotlight(animated: Bool) {
        guard isViewLoaded else { return }
        for indexPath in collectionView.indexPathsForVisibleItems {
            guard let item = dataSource.itemIdentifier(for: indexPath) else { continue }
            switch item {
            case .trendingHero(_, let video, let rank):
                if let cell = collectionView.cellForItem(at: indexPath) as? CuratedSpotlightHeroCell {
                    cell.applySpotlightXRay(enabled: spotlightXRayEnabled, video: video, rank: rank, animated: animated)
                }
            case .trendingBento(_, let video, let rank):
                if let cell = collectionView.cellForItem(at: indexPath) as? CuratedTrendingBentoCell {
                    cell.applyTierDensity(trendingLayoutTier)
                    cell.applySpotlightXRay(enabled: spotlightXRayEnabled, video: video, rank: rank, animated: animated)
                }
            default:
                break
            }
        }
    }

    private func syncVisibleFanCells() {
        guard isViewLoaded else { return }
        for indexPath in collectionView.indexPathsForVisibleItems {
            guard let item = dataSource.itemIdentifier(for: indexPath),
                  case .fanCard(_, _, let rank) = item,
                  let cell = collectionView.cellForItem(at: indexPath) as? CuratedFanParallaxCell
            else { continue }
            cell.updateSortBadge(rank: rank, sortByRating: cnHotSortByRating)
            cell.applyFanSpread(fanSpreadProgress, cardIndex: rank - 1)
        }
    }

    private func syncVisibleChronicleCells() {
        guard isViewLoaded else { return }
        for cell in collectionView.visibleCells {
            if let chronicle = cell as? CuratedChronicleCell {
                chronicle.applyDensityMode(chronicleDensityMode)
            }
        }
    }

    private func syncVisibleVarietyCells() {
        guard isViewLoaded else { return }
        let radius = varietyCornerRadius
        for cell in collectionView.visibleCells {
            if let stage = cell as? CuratedVarietyStageCell {
                stage.applyLightboxColumns(varietyColumns, cornerRadius: radius)
            }
        }
    }

    // MARK: - Differentiated Compositional Layout (5 Bespoke Visual Layouts)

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
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .estimated(168))
                )
                let group = NSCollectionLayoutGroup.vertical(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .estimated(168)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: margin, bottom: 10, trailing: margin)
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
                sec.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: margin, bottom: 16, trailing: margin)
                return sec

            case .trendingBento:
                let cols: Int
                let spacing: CGFloat
                let aspectRatio: CGFloat
                switch self.trendingLayoutTier {
                case 0:
                    // Giant 1-col magazine spread
                    cols = isRegular ? 2 : 1
                    spacing = 16
                    aspectRatio = 0.66
                case 2:
                    // 4-col panoramic poster wall
                    cols = isRegular ? 5 : 4
                    spacing = isRegular ? 12 : 8
                    aspectRatio = 1.48
                default:
                    // 2-col Bento editorial flow
                    cols = isRegular ? 3 : 2
                    spacing = isRegular ? 16 : 12
                    aspectRatio = 1.24
                }
                let itemWidth = floor((containerWidth - spacing * CGFloat(cols - 1)) / CGFloat(cols))
                let rawHeight = round(itemWidth * aspectRatio)
                let itemHeight = max(rawHeight, self.trendingLayoutTier == 2 ? 116 : 196)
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
                sec.interGroupSpacing = spacing
                sec.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: margin, bottom: 26, trailing: margin)
                if sections.contains(.trendingHero) {
                    sec.boundarySupplementaryItems = [sectionHeaderItem]
                }
                return sec

            case .fanDeck:
                // Continuous fan-deck interpolation between tightly overlapped deck (0.0) & fully expanded cards (1.0)
                let spread = min(max(self.fanSpreadProgress, 0.0), 1.0)
                let cols = (isRegular && containerWidth >= 820) ? 2 : 1
                let cardHeight: CGFloat = round(118.0 + spread * 102.0)
                let verticalSpacing: CGFloat = round(-16.0 + spread * 30.0)
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(
                        widthDimension: .fractionalWidth(1.0 / CGFloat(cols)),
                        heightDimension: .absolute(cardHeight)
                    )
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(cardHeight)),
                    subitem: item,
                    count: cols
                )
                group.interItemSpacing = .fixed(16)
                let sec = NSCollectionLayoutSection(group: group)
                sec.interGroupSpacing = verticalSpacing
                sec.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: margin, bottom: 32, trailing: margin)
                return sec

            case .chronicleEra:
                let cols = (isRegular && containerWidth >= 860) ? 2 : 1
                let rowHeight: CGFloat
                switch self.chronicleDensityMode {
                case 0: rowHeight = 88
                case 2: rowHeight = 186
                default: rowHeight = 136
                }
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
                group.interItemSpacing = .fixed(14)
                let eraHeader = NSCollectionLayoutBoundarySupplementaryItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .estimated(44)),
                    elementKind: CuratedChronicleEraHeaderView.elementKind,
                    alignment: .top
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.interGroupSpacing = 4
                sec.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: margin, bottom: 18, trailing: margin)
                sec.boundarySupplementaryItems = [eraHeader]
                return sec

            case .criticGrid:
                // Scale cards slightly larger at 95%+ Hall-of-Fame threshold tier
                let baseCols: Int
                if self.rottenThresholdTier >= 95 {
                    baseCols = isRegular ? 2 : 2
                } else {
                    baseCols = (isRegular && containerWidth >= 820) ? 3 : 2
                }
                let spacing: CGFloat = isRegular ? 16 : 12
                let itemWidth = floor((containerWidth - spacing * CGFloat(baseCols - 1)) / CGFloat(baseCols))
                let posterW = max(itemWidth - 16, 80)
                let extraHeight: CGFloat = (self.rottenThresholdTier >= 95) ? 142 : 132
                let itemHeight = round(posterW * 1.24) + extraHeight
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(
                        widthDimension: .fractionalWidth(1.0 / CGFloat(baseCols)),
                        heightDimension: .absolute(itemHeight)
                    )
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(itemHeight)),
                    subitem: item,
                    count: baseCols
                )
                group.interItemSpacing = .fixed(spacing)
                let sec = NSCollectionLayoutSection(group: group)
                sec.interGroupSpacing = isRegular ? 18 : 14
                sec.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: margin, bottom: 26, trailing: margin)
                return sec

            case .varietyStage:
                let cols = self.varietyColumns
                if cols == 2 {
                    // Alternating staggered stage-lightbox mosaic pairs (56%/44% then 44%/56%)
                    let spacing: CGFloat = 12
                    let usableW = max(containerWidth - spacing, 200)
                    let wideW = floor(usableW * 0.56)
                    let narrowW = floor(usableW - wideW)
                    let rowHeight = round(wideW * (9.0 / 16.0)) + 68

                    let wideItem = NSCollectionLayoutItem(
                        layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(wideW), heightDimension: .fractionalHeight(1.0))
                    )
                    let narrowItem = NSCollectionLayoutItem(
                        layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(narrowW), heightDimension: .fractionalHeight(1.0))
                    )
                    let rowA = NSCollectionLayoutGroup.horizontal(
                        layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(rowHeight)),
                        subitems: [wideItem, narrowItem]
                    )
                    rowA.interItemSpacing = .fixed(spacing)

                    let rowB = NSCollectionLayoutGroup.horizontal(
                        layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(rowHeight)),
                        subitems: [narrowItem, wideItem]
                    )
                    rowB.interItemSpacing = .fixed(spacing)

                    let pairHeight = rowHeight * 2.0 + spacing
                    let mosaicPair = NSCollectionLayoutGroup.vertical(
                        layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(pairHeight)),
                        subitems: [rowA, rowB]
                    )
                    mosaicPair.interItemSpacing = .fixed(spacing)

                    let sec = NSCollectionLayoutSection(group: mosaicPair)
                    sec.interGroupSpacing = spacing
                    sec.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: margin, bottom: 26, trailing: margin)
                    return sec
                } else {
                    let spacing: CGFloat = (cols == 1) ? 18 : 9
                    let itemWidth = floor((containerWidth - spacing * CGFloat(cols - 1)) / CGFloat(cols))
                    let textExtra: CGFloat = (cols == 1) ? 88 : 42
                    let itemHeight = round(itemWidth * (9.0 / 16.0)) + textExtra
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
                    sec.interGroupSpacing = spacing
                    sec.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: margin, bottom: 26, trailing: margin)
                    return sec
                }

            case .posterWall:
                let cols: Int
                if isRegular {
                    cols = max(self.allCuratedGridCols + 1, 4)
                } else {
                    cols = self.allCuratedGridCols
                }
                let spacing: CGFloat = isRegular ? 16 : 11
                let itemWidth = floor((containerWidth - spacing * CGFloat(cols - 1)) / CGFloat(cols))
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
                if sections.contains(.trendingHero) {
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
            case .header(_, let badge, let title, let subtitle, let gestureHint, let accentHex, let itemCount):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedScrollableHeaderCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedScrollableHeaderCell
                cell.configure(
                    badge: badge,
                    title: title,
                    subtitle: subtitle,
                    gestureHint: gestureHint,
                    accentColor: Self.color(fromHex: accentHex),
                    itemCount: itemCount
                )
                return cell

            case .preset(_, let title, let accentHex, let selected):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedPresetChipCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedPresetChipCell
                cell.configure(
                    title: title,
                    accentColor: Self.color(fromHex: accentHex),
                    selected: selected
                )
                return cell

            case .trendingHero(_, let video, let rank):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedSpotlightHeroCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedSpotlightHeroCell
                cell.configure(video: video, rank: rank, spotlightXRay: self.spotlightXRayEnabled)
                return cell

            case .trendingBento(_, let video, let rank):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedTrendingBentoCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedTrendingBentoCell
                cell.configure(
                    video: video,
                    rank: rank,
                    tier: self.trendingLayoutTier,
                    spotlightXRay: self.spotlightXRayEnabled,
                    caption: Self.editorialHighlight(for: video)
                )
                return cell

            case .fanCard(_, let video, let rank):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedFanParallaxCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedFanParallaxCell
                cell.configure(
                    video: video,
                    rank: rank,
                    sortByRating: self.cnHotSortByRating,
                    fanSpread: self.fanSpreadProgress,
                    commentary: Self.editorialHighlight(for: video)
                )
                return cell

            case .chronicleRow(_, _, let video, let rank):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedChronicleCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedChronicleCell
                cell.configure(
                    video: video,
                    rank: rank,
                    densityMode: self.chronicleDensityMode,
                    review: Self.editorialHighlight(for: video)
                )
                return cell

            case .criticCard(_, let video, let freshPercent):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedCriticCardCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedCriticCardCell
                cell.configure(
                    video: video,
                    freshPercent: freshPercent,
                    highlight: Self.criticHighlight(for: video),
                    flipped: self.rottenFlipped
                )
                return cell

            case .varietyStage(_, let video):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedVarietyStageCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedVarietyStageCell
                cell.configure(
                    video: video,
                    columns: self.varietyColumns,
                    cornerRadius: self.varietyCornerRadius
                )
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
            guard let self = self else { return nil }
            let sections = self.dataSource.snapshot().sectionIdentifiers
            guard indexPath.section < sections.count else { return nil }
            let section = sections[indexPath.section]

            if kind == CuratedChronicleEraHeaderView.elementKind, case .chronicleEra(let era) = section {
                let header = collectionView.dequeueReusableSupplementaryView(
                    ofKind: kind,
                    withReuseIdentifier: CuratedChronicleEraHeaderView.reuseIdentifier,
                    for: indexPath
                ) as! CuratedChronicleEraHeaderView
                let count = self.dataSource.snapshot().numberOfItems(inSection: section)
                header.configure(era: era, subtitle: Self.eraSubtitle(for: era), count: count)
                return header
            }

            guard kind == ShelfHeaderReusableView.elementKind else { return nil }
            let header = collectionView.dequeueReusableSupplementaryView(
                ofKind: kind,
                withReuseIdentifier: ShelfHeaderReusableView.reuseIdentifier,
                for: indexPath
            ) as! ShelfHeaderReusableView
            switch section {
            case .trendingBento:
                header.configure(title: "光影画报 Bento 流", subtitle: "双指捏合切换 1/2/4 列 · 三指聚光灯")
            case .posterWall:
                header.configure(title: "全部精选片单", subtitle: nil)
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
            let chronicleDemoYears = ["2025", "2014", "2003", "1994", "2024", "2018", "2008", "1999", "2023", "2011"]
            for (idx, spec) in CuratedDiscoveryService.modules.enumerated() where Self.ordinaryTopicSet.contains(spec.id) {
                let shift = idx % max(demo.count, 1)
                var rotated = Array(demo.dropFirst(shift) + demo.prefix(shift))
                if spec.id == "douban_top" {
                    rotated = rotated.enumerated().map { itemIdx, video in
                        var copy = video
                        copy.year = chronicleDemoYears[itemIdx % chronicleDemoYears.count]
                        return copy
                    }
                }
                videosByPreset[spec.id] = rotated
            }
            if let initId = initialPresetId, let injected = injectedVideos, !injected.isEmpty {
                videosByPreset[initId] = injected
            }
            return
        }
        #endif

        _ = CuratedDiscoveryService.warmFromDisk()
        for spec in CuratedDiscoveryService.modules where Self.ordinaryTopicSet.contains(spec.id) {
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
                        for mod in waveModules where !mod.items.isEmpty && Self.ordinaryTopicSet.contains(mod.id) {
                            self.videosByPreset[mod.id] = mod.items
                            changed = true
                        }
                        if changed {
                            self.applySnapshot(rebuildLayout: false, animated: false)
                        }
                    }
                }
            )
            await MainActor.run { [weak self] in
                guard let self = self, !Task.isCancelled else { return }
                for mod in fetched where !mod.items.isEmpty && Self.ordinaryTopicSet.contains(mod.id) {
                    self.videosByPreset[mod.id] = mod.items
                }
                self.refreshControl.endRefreshing()
                self.applySnapshot(rebuildLayout: false, animated: false)
            }
        }
    }

    private func currentVideosForActivePreset() -> [CmsVideo] {
        let raw: [CmsVideo]
        if activePresetId == Self.allPresetsId {
            var seenTitles = Set<String>()
            var seenIds = Set<String>()
            var combined: [CmsVideo] = []
            for spec in CuratedDiscoveryService.modules where Self.ordinaryTopicSet.contains(spec.id) {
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

    private func applySnapshot(rebuildLayout: Bool, animated: Bool) {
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
        var displayedCount = videos.count

        var snapshot = NSDiffableDataSourceSnapshot<SectionKind, WallItem>()
        snapshot.appendSections([.header, .presets])

        // Only expose ordinary curated topic chips (studio 3D galleries are entered exclusively from Home)
        var presetItems: [WallItem] = [
            .preset(
                id: Self.allPresetsId,
                title: "全部精选",
                accentHex: 0x0A84FF,
                selected: activePresetId == Self.allPresetsId
            ),
        ]
        for topicId in Self.ordinaryTopicIds {
            if let spec = CuratedDiscoveryService.modules.first(where: { $0.id == topicId }) {
                presetItems.append(.preset(
                    id: spec.id,
                    title: spec.title,
                    accentHex: spec.accentHex,
                    selected: activePresetId == spec.id
                ))
            }
        }
        snapshot.appendItems(presetItems, toSection: .presets)

        // 5 Distinct Bespoke Visual Layouts
        switch activePresetId {
        case "weekly_trending":
            if trendingLayoutTier == 1 {
                // Tier 1: Spotlight #1 Hero + 2-Col Bento Editorial Flow
                if let first = videos.first {
                    snapshot.appendSections([.trendingHero])
                    snapshot.appendItems([.trendingHero(presetId: activePresetId, video: first, rank: 1)], toSection: .trendingHero)
                }
                if videos.count > 1 {
                    snapshot.appendSections([.trendingBento])
                    let rest = videos[1...].enumerated().map { offset, video in
                        WallItem.trendingBento(presetId: activePresetId, video: video, rank: offset + 2)
                    }
                    snapshot.appendItems(rest, toSection: .trendingBento)
                }
            } else {
                // Tier 0 (1-Col Giant Magazine) or Tier 2 (4-Col Panoramic Wall)
                if !videos.isEmpty {
                    snapshot.appendSections([.trendingBento])
                    let items = videos.enumerated().map { idx, video in
                        WallItem.trendingBento(presetId: activePresetId, video: video, rank: idx + 1)
                    }
                    snapshot.appendItems(items, toSection: .trendingBento)
                }
            }

        case "cn_hot":
            let ordered: [CmsVideo]
            if cnHotSortByRating {
                ordered = videos.sorted { ($0.doubanScore ?? 0.0) > ($1.doubanScore ?? 0.0) }
            } else {
                ordered = videos
            }
            if !ordered.isEmpty {
                snapshot.appendSections([.fanDeck])
                let cards = ordered.enumerated().map { idx, video in
                    WallItem.fanCard(presetId: activePresetId, video: video, rank: idx + 1)
                }
                snapshot.appendItems(cards, toSection: .fanDeck)
            }

        case "douban_top":
            var grouped: [String: [(rank: Int, video: CmsVideo)]] = [:]
            for (idx, video) in videos.enumerated() {
                let era = Self.decadeEra(for: video.year)
                grouped[era, default: []].append((rank: idx + 1, video: video))
            }
            let availableEras = Self.chronicleEraOrder.filter { !(grouped[$0] ?? []).isEmpty }
            activeChronicleEras = availableEras.count > 1 ? availableEras : Self.chronicleEraOrder
            if activeChronicleEraIndex >= activeChronicleEras.count {
                activeChronicleEraIndex = 0
            }
            for era in availableEras {
                let rows = grouped[era] ?? []
                guard !rows.isEmpty else { continue }
                let section = SectionKind.chronicleEra(era)
                snapshot.appendSections([section])
                let items = rows.map { entry in
                    WallItem.chronicleRow(presetId: activePresetId, era: era, video: entry.video, rank: entry.rank)
                }
                snapshot.appendItems(items, toSection: section)
            }

        case "rotten_tomatoes":
            let scored = videos.map { (video: $0, fresh: Self.resolvedFreshPercent(for: $0)) }
            let filtered = scored.filter { $0.fresh >= rottenThresholdTier }
            let resolved: [(video: CmsVideo, fresh: Int)]
            if !filtered.isEmpty {
                resolved = filtered
            } else {
                // Keep top highest-freshness gems if demo data falls slightly below 95%
                resolved = Array(scored.sorted { $0.fresh > $1.fresh }.prefix(min(3, scored.count)))
            }
            displayedCount = resolved.count
            if !resolved.isEmpty {
                snapshot.appendSections([.criticGrid])
                let criticItems = resolved.map { pair in
                    WallItem.criticCard(presetId: activePresetId, video: pair.video, freshPercent: pair.fresh)
                }
                snapshot.appendItems(criticItems, toSection: .criticGrid)
            }

        case "cn_variety":
            let cluster = activeVarietyCluster
            let clustered: [CmsVideo]
            if cluster == .all {
                clustered = videos
            } else {
                let hits = videos.filter { VarietyGenreCluster.classify($0) == cluster }
                clustered = hits.isEmpty ? videos : hits
            }
            displayedCount = clustered.count
            if !clustered.isEmpty {
                snapshot.appendSections([.varietyStage])
                let stageItems = clustered.map { WallItem.varietyStage(presetId: activePresetId, video: $0) }
                snapshot.appendItems(stageItems, toSection: .varietyStage)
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

        snapshot.appendItems([
            .header(
                presetId: activePresetId,
                badge: headerBadge,
                title: headerTitle,
                subtitle: headerSubtitle,
                gestureHint: gestureHintForActivePreset(),
                accentHex: accentHex,
                itemCount: displayedCount
            ),
        ], toSection: .header)

        updateModeBadgePill()

        let shouldAnimateDiff = animated && !UIAccessibility.isReduceMotionEnabled
        dataSource.apply(snapshot, animatingDifferences: shouldAnimateDiff)
        if rebuildLayout {
            collectionView.setCollectionViewLayout(makeLayout(), animated: shouldAnimateDiff)
        }
        if activePresetId == "weekly_trending" {
            syncVisibleTrendingSpotlight(animated: false)
        } else if activePresetId == "cn_hot" {
            syncVisibleFanCells()
        } else if activePresetId == "douban_top" {
            syncVisibleChronicleCells()
        } else if activePresetId == "cn_variety" {
            syncVisibleVarietyCells()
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
        applySnapshot(rebuildLayout: false, animated: false)
    }

    // MARK: - Selection

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let item = dataSource.itemIdentifier(for: indexPath) else { return }
        switch item {
        case .header:
            return

        case .preset(let id, _, _, _):
            MarcoHaptics.selection()
            guard id != activePresetId else { return }
            activePresetId = id
            applySnapshot(rebuildLayout: true, animated: false)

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

    private static func decadeEra(for yearText: String) -> String {
        let digits = yearText.filter { $0.isNumber }
        if digits.count >= 4, let year = Int(digits.prefix(4)) {
            if year >= 2020 { return "2020s" }
            if year >= 2010 { return "2010s" }
            if year >= 2000 { return "2000s" }
            return "1990s"
        }
        return "2020s"
    }

    private static func eraSubtitle(for era: String) -> String {
        switch era {
        case "2020s": return "新世代口碑高峰"
        case "2010s": return "黄金十年影史佳作"
        case "2000s": return "千禧年代经典回响"
        default: return "胶片年代传世巅峰"
        }
    }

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
            return "影评认证口碑力荐，表演张力与叙事节奏俱佳 · \(video.actor)"
        }
        if !video.remarks.isEmpty {
            return "海外权威影评一致盛赞 · \(video.remarks)"
        }
        return "烂番茄新鲜认证口碑佳作，视听与口碑双丰收。"
    }

    private static func color(fromHex hex: UInt32) -> UIColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: 1.0)
    }
}

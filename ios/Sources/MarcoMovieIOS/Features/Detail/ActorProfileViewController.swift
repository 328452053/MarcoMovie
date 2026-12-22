// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Actor Profile Library (Adaptive HD Rotating Hero Portrait, Bio Card & 3-Column Sortable Poster Wall)

import MarcoIOSCore
import UIKit

// MARK: - Upper Hero Showcase + Middle Biography + Sort Header Cell

private final class ActorProfileOverviewCell: UICollectionViewCell {
    static let reuseIdentifier = "ActorProfileOverviewCell"

    var onTapShuffleHero: (() -> Void)?
    var onTapToggleBio: (() -> Void)?
    var onTapSearchAll: (() -> Void)?
    var onSelectSortOrder: ((ActorWorksSortOrder) -> Void)?

    // Upper Hero Showcase
    let heroContainer = UIView()
    private var heroHeightConstraint: NSLayoutConstraint!
    private let monogramBackdropLayer = CAGradientLayer()
    private let monogramLabel = UILabel()
    private let ambientBackdropImageView = UIImageView()
    private let ambientBlurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterialDark))
    private let heroImageView = UIImageView()
    private let topScrimView = MarcoScrimOverlayView(
        colors: [
            UIColor.black.withAlphaComponent(0.50),
            UIColor.black.withAlphaComponent(0.14),
            .clear,
        ],
        locations: [0.0, 0.45, 1.0]
    )
    private let bottomScrimView = MarcoScrimOverlayView(
        colors: [
            .clear,
            UIColor.black.withAlphaComponent(0.45),
            UIColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 0.96),
            UIColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 1.0),
        ],
        locations: [0.0, 0.50, 0.86, 1.0]
    )
    private let actorTitleLabel = UILabel()
    private let foreignSubtitleLabel = UILabel()
    private let roleBadgeLabel = UILabel()
    private let shuffleHeroButton = UIButton(type: .system)

    // Middle Personal Profile Card
    private let bioCard = UIView()
    private var bioLeadingConstraint: NSLayoutConstraint!
    private var bioTrailingConstraint: NSLayoutConstraint!
    private let bioSectionTitleLabel = UILabel()
    private let searchAllButton = UIButton(type: .system)
    private let metaChipsStack = UIStackView()
    private let biographyLabel = UILabel()
    private let expandBioButton = UIButton(type: .system)

    // Lower Works Header + 3-Option Sort Bar
    private let worksHeaderRow = UIView()
    private var worksHeaderLeadingConstraint: NSLayoutConstraint!
    private var worksHeaderTrailingConstraint: NSLayoutConstraint!
    private let worksTitleLabel = UILabel()
    private let worksCountBadge = UILabel()
    private let sortControl = UISegmentedControl(items: ActorWorksSortOrder.allCases.map(\.title))

    private var currentHeroImage: UIImage?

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

        // 1. Upper Hero Container
        heroContainer.translatesAutoresizingMaskIntoConstraints = false
        heroContainer.backgroundColor = UIColor(red: 0.06, green: 0.07, blue: 0.11, alpha: 1.0)
        heroContainer.clipsToBounds = true
        heroContainer.accessibilityIdentifier = "marco.actor_profile.hero_container"
        contentView.addSubview(heroContainer)

        monogramBackdropLayer.colors = [
            UIColor(red: 0.16, green: 0.22, blue: 0.44, alpha: 1.0).cgColor,
            UIColor(red: 0.06, green: 0.08, blue: 0.14, alpha: 1.0).cgColor,
        ]
        monogramBackdropLayer.startPoint = CGPoint(x: 0.15, y: 0.0)
        monogramBackdropLayer.endPoint = CGPoint(x: 0.85, y: 1.0)
        heroContainer.layer.addSublayer(monogramBackdropLayer)

        monogramLabel.translatesAutoresizingMaskIntoConstraints = false
        monogramLabel.font = UIFont.systemFont(ofSize: 78, weight: .heavy)
        monogramLabel.textColor = UIColor.white.withAlphaComponent(0.22)
        monogramLabel.textAlignment = .center
        heroContainer.addSubview(monogramLabel)

        ambientBackdropImageView.translatesAutoresizingMaskIntoConstraints = false
        ambientBackdropImageView.contentMode = .scaleAspectFill
        ambientBackdropImageView.clipsToBounds = true
        ambientBackdropImageView.isHidden = true
        heroContainer.addSubview(ambientBackdropImageView)

        ambientBlurView.translatesAutoresizingMaskIntoConstraints = false
        ambientBlurView.alpha = 0.88
        ambientBlurView.isHidden = true
        heroContainer.addSubview(ambientBlurView)

        heroImageView.translatesAutoresizingMaskIntoConstraints = false
        heroImageView.contentMode = .scaleAspectFill
        heroImageView.clipsToBounds = true
        heroImageView.accessibilityIdentifier = "marco.actor_profile.hero_image"
        heroContainer.addSubview(heroImageView)

        topScrimView.translatesAutoresizingMaskIntoConstraints = false
        topScrimView.isUserInteractionEnabled = false
        heroContainer.addSubview(topScrimView)

        bottomScrimView.translatesAutoresizingMaskIntoConstraints = false
        bottomScrimView.isUserInteractionEnabled = false
        heroContainer.addSubview(bottomScrimView)

        roleBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        roleBadgeLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .bold)
        roleBadgeLabel.textColor = UIColor(red: 0.72, green: 0.86, blue: 1.0, alpha: 1.0)
        roleBadgeLabel.backgroundColor = UIColor(red: 0.16, green: 0.44, blue: 0.88, alpha: 0.34)
        roleBadgeLabel.applyContinuousCorners(8)
        roleBadgeLabel.clipsToBounds = true
        heroContainer.addSubview(roleBadgeLabel)

        actorTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        actorTitleLabel.font = UIFont.systemFont(ofSize: 30, weight: .heavy)
        actorTitleLabel.textColor = .white
        actorTitleLabel.numberOfLines = 2
        actorTitleLabel.layer.shadowColor = UIColor.black.cgColor
        actorTitleLabel.layer.shadowOpacity = 0.65
        actorTitleLabel.layer.shadowRadius = 6
        actorTitleLabel.layer.shadowOffset = CGSize(width: 0, height: 2)
        heroContainer.addSubview(actorTitleLabel)

        foreignSubtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        foreignSubtitleLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .medium)
        foreignSubtitleLabel.textColor = UIColor.white.withAlphaComponent(0.76)
        foreignSubtitleLabel.numberOfLines = 1
        heroContainer.addSubview(foreignSubtitleLabel)

        shuffleHeroButton.translatesAutoresizingMaskIntoConstraints = false
        shuffleHeroButton.setImage(MarcoSymbols.image("arrow.triangle.2.circlepath", pointSize: 11.5, weight: .bold), for: .normal)
        shuffleHeroButton.setTitle(" 换张形象照", for: .normal)
        shuffleHeroButton.titleLabel?.font = UIFont.systemFont(ofSize: 11.5, weight: .semibold)
        shuffleHeroButton.tintColor = .white
        shuffleHeroButton.setTitleColor(.white, for: .normal)
        shuffleHeroButton.backgroundColor = UIColor.white.withAlphaComponent(0.16)
        shuffleHeroButton.contentEdgeInsets = UIEdgeInsets(top: 6, left: 11, bottom: 6, right: 11)
        shuffleHeroButton.applyContinuousCorners(14)
        shuffleHeroButton.applyHairlineBorder(color: UIColor.white.withAlphaComponent(0.24))
        shuffleHeroButton.accessibilityIdentifier = "marco.actor_profile.shuffle_hero_button"
        shuffleHeroButton.addAction(UIAction { [weak self] _ in
            MarcoHaptics.selection()
            self?.onTapShuffleHero?()
        }, for: .touchUpInside)
        heroContainer.addSubview(shuffleHeroButton)

        // 2. Middle Biography Card
        bioCard.translatesAutoresizingMaskIntoConstraints = false
        bioCard.backgroundColor = MarcoColors.cardSurface
        bioCard.applyContinuousCorners(18)
        bioCard.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        bioCard.accessibilityIdentifier = "marco.actor_profile.bio_card"
        contentView.addSubview(bioCard)

        bioSectionTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        bioSectionTitleLabel.text = "个人资料"
        bioSectionTitleLabel.font = UIFont.systemFont(ofSize: 16, weight: .bold)
        bioSectionTitleLabel.textColor = MarcoColors.primaryText
        bioCard.addSubview(bioSectionTitleLabel)

        searchAllButton.translatesAutoresizingMaskIntoConstraints = false
        searchAllButton.setImage(MarcoSymbols.image("magnifyingglass", pointSize: 11.5, weight: .semibold), for: .normal)
        searchAllButton.setTitle(" 全网搜TA", for: .normal)
        searchAllButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        searchAllButton.tintColor = MarcoColors.accentTint
        searchAllButton.setTitleColor(MarcoColors.accentTint, for: .normal)
        searchAllButton.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.14)
        searchAllButton.contentEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)
        searchAllButton.applyContinuousCorners(12)
        searchAllButton.accessibilityIdentifier = "marco.actor_profile.search_all_button"
        searchAllButton.addAction(UIAction { [weak self] _ in
            MarcoHaptics.selection()
            self?.onTapSearchAll?()
        }, for: .touchUpInside)
        bioCard.addSubview(searchAllButton)

        let bioBodyStack = UIStackView()
        bioBodyStack.translatesAutoresizingMaskIntoConstraints = false
        bioBodyStack.axis = .vertical
        bioBodyStack.spacing = 8
        bioCard.addSubview(bioBodyStack)

        metaChipsStack.axis = .vertical
        metaChipsStack.spacing = 6
        bioBodyStack.addArrangedSubview(metaChipsStack)

        biographyLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .regular)
        biographyLabel.textColor = MarcoColors.secondaryText
        biographyLabel.numberOfLines = 4
        bioBodyStack.addArrangedSubview(biographyLabel)

        expandBioButton.titleLabel?.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        expandBioButton.setTitleColor(MarcoColors.accentTint, for: .normal)
        expandBioButton.contentHorizontalAlignment = .leading
        expandBioButton.addAction(UIAction { [weak self] _ in
            MarcoHaptics.light()
            self?.onTapToggleBio?()
        }, for: .touchUpInside)
        bioBodyStack.addArrangedSubview(expandBioButton)

        // 3. Works Poster Wall Header + Sort Control
        worksHeaderRow.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(worksHeaderRow)

        worksTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        worksTitleLabel.text = "个人作品"
        worksTitleLabel.font = MarcoTypography.sectionHeader
        worksTitleLabel.textColor = MarcoColors.primaryText
        worksHeaderRow.addSubview(worksTitleLabel)

        worksCountBadge.translatesAutoresizingMaskIntoConstraints = false
        worksCountBadge.font = MarcoTypography.monospacedDigits(size: 12.5, weight: .semibold, textStyle: .caption1)
        worksCountBadge.textColor = MarcoColors.tertiaryText
        worksHeaderRow.addSubview(worksCountBadge)

        sortControl.translatesAutoresizingMaskIntoConstraints = false
        sortControl.selectedSegmentIndex = 0
        sortControl.accessibilityIdentifier = "marco.actor_profile.sort_control"
        sortControl.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            let all = ActorWorksSortOrder.allCases
            let idx = max(0, min(all.count - 1, self.sortControl.selectedSegmentIndex))
            MarcoHaptics.selection()
            self.onSelectSortOrder?(all[idx])
        }, for: .valueChanged)
        worksHeaderRow.addSubview(sortControl)

        heroHeightConstraint = heroContainer.heightAnchor.constraint(equalToConstant: 420)
        bioLeadingConstraint = bioCard.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16)
        bioTrailingConstraint = bioCard.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16)
        worksHeaderLeadingConstraint = worksHeaderRow.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16)
        worksHeaderTrailingConstraint = worksHeaderRow.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16)

        NSLayoutConstraint.activate([
            heroContainer.topAnchor.constraint(equalTo: contentView.topAnchor),
            heroContainer.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            heroContainer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            heroHeightConstraint,

            monogramLabel.centerXAnchor.constraint(equalTo: heroContainer.centerXAnchor),
            monogramLabel.centerYAnchor.constraint(equalTo: heroContainer.centerYAnchor, constant: -18),

            ambientBackdropImageView.topAnchor.constraint(equalTo: heroContainer.topAnchor),
            ambientBackdropImageView.leadingAnchor.constraint(equalTo: heroContainer.leadingAnchor),
            ambientBackdropImageView.trailingAnchor.constraint(equalTo: heroContainer.trailingAnchor),
            ambientBackdropImageView.bottomAnchor.constraint(equalTo: heroContainer.bottomAnchor),

            ambientBlurView.topAnchor.constraint(equalTo: heroContainer.topAnchor),
            ambientBlurView.leadingAnchor.constraint(equalTo: heroContainer.leadingAnchor),
            ambientBlurView.trailingAnchor.constraint(equalTo: heroContainer.trailingAnchor),
            ambientBlurView.bottomAnchor.constraint(equalTo: heroContainer.bottomAnchor),

            heroImageView.topAnchor.constraint(equalTo: heroContainer.topAnchor),
            heroImageView.leadingAnchor.constraint(equalTo: heroContainer.leadingAnchor),
            heroImageView.trailingAnchor.constraint(equalTo: heroContainer.trailingAnchor),
            heroImageView.bottomAnchor.constraint(equalTo: heroContainer.bottomAnchor),

            topScrimView.topAnchor.constraint(equalTo: heroContainer.topAnchor),
            topScrimView.leadingAnchor.constraint(equalTo: heroContainer.leadingAnchor),
            topScrimView.trailingAnchor.constraint(equalTo: heroContainer.trailingAnchor),
            topScrimView.heightAnchor.constraint(equalToConstant: 112),

            bottomScrimView.leadingAnchor.constraint(equalTo: heroContainer.leadingAnchor),
            bottomScrimView.trailingAnchor.constraint(equalTo: heroContainer.trailingAnchor),
            bottomScrimView.bottomAnchor.constraint(equalTo: heroContainer.bottomAnchor),
            bottomScrimView.heightAnchor.constraint(equalTo: heroContainer.heightAnchor, multiplier: 0.56),

            roleBadgeLabel.leadingAnchor.constraint(equalTo: actorTitleLabel.leadingAnchor),
            roleBadgeLabel.bottomAnchor.constraint(equalTo: actorTitleLabel.topAnchor, constant: -8),
            roleBadgeLabel.heightAnchor.constraint(equalToConstant: 22),

            actorTitleLabel.leadingAnchor.constraint(equalTo: heroContainer.safeAreaLayoutGuide.leadingAnchor, constant: 18),
            actorTitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: shuffleHeroButton.leadingAnchor, constant: -12),
            actorTitleLabel.bottomAnchor.constraint(equalTo: foreignSubtitleLabel.topAnchor, constant: -3),

            foreignSubtitleLabel.leadingAnchor.constraint(equalTo: actorTitleLabel.leadingAnchor),
            foreignSubtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: shuffleHeroButton.leadingAnchor, constant: -12),
            foreignSubtitleLabel.bottomAnchor.constraint(equalTo: heroContainer.bottomAnchor, constant: -16),

            shuffleHeroButton.trailingAnchor.constraint(equalTo: heroContainer.safeAreaLayoutGuide.trailingAnchor, constant: -18),
            shuffleHeroButton.bottomAnchor.constraint(equalTo: heroContainer.bottomAnchor, constant: -18),

            bioCard.topAnchor.constraint(equalTo: heroContainer.bottomAnchor, constant: 10),
            bioLeadingConstraint,
            bioTrailingConstraint,

            bioSectionTitleLabel.topAnchor.constraint(equalTo: bioCard.topAnchor, constant: 15),
            bioSectionTitleLabel.leadingAnchor.constraint(equalTo: bioCard.leadingAnchor, constant: 16),

            searchAllButton.centerYAnchor.constraint(equalTo: bioSectionTitleLabel.centerYAnchor),
            searchAllButton.trailingAnchor.constraint(equalTo: bioCard.trailingAnchor, constant: -14),
            searchAllButton.leadingAnchor.constraint(greaterThanOrEqualTo: bioSectionTitleLabel.trailingAnchor, constant: 10),

            bioBodyStack.topAnchor.constraint(equalTo: bioSectionTitleLabel.bottomAnchor, constant: 12),
            bioBodyStack.leadingAnchor.constraint(equalTo: bioCard.leadingAnchor, constant: 16),
            bioBodyStack.trailingAnchor.constraint(equalTo: bioCard.trailingAnchor, constant: -16),
            bioBodyStack.bottomAnchor.constraint(equalTo: bioCard.bottomAnchor, constant: -14),

            worksHeaderRow.topAnchor.constraint(equalTo: bioCard.bottomAnchor, constant: 20),
            worksHeaderLeadingConstraint,
            worksHeaderTrailingConstraint,
            worksHeaderRow.heightAnchor.constraint(equalToConstant: 38),

            worksTitleLabel.leadingAnchor.constraint(equalTo: worksHeaderRow.leadingAnchor),
            worksTitleLabel.centerYAnchor.constraint(equalTo: worksHeaderRow.centerYAnchor),

            worksCountBadge.leadingAnchor.constraint(equalTo: worksTitleLabel.trailingAnchor, constant: 6),
            worksCountBadge.centerYAnchor.constraint(equalTo: worksHeaderRow.centerYAnchor),

            sortControl.trailingAnchor.constraint(equalTo: worksHeaderRow.trailingAnchor),
            sortControl.centerYAnchor.constraint(equalTo: worksHeaderRow.centerYAnchor),
            sortControl.leadingAnchor.constraint(greaterThanOrEqualTo: worksCountBadge.trailingAnchor, constant: 10),
        ])
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        monogramBackdropLayer.frame = heroContainer.bounds
        CATransaction.commit()
        applyAdaptiveHeroFraming()
    }

    func configure(
        detail: ActorProfileDetail,
        heroHeight: CGFloat,
        horizontalMargin: CGFloat,
        heroImage: UIImage?,
        canShuffleHero: Bool,
        isBioExpanded: Bool,
        sortOrder: ActorWorksSortOrder,
        isLoading: Bool
    ) {
        if abs(heroHeightConstraint.constant - heroHeight) > 0.5 {
            heroHeightConstraint.constant = heroHeight
        }
        bioLeadingConstraint.constant = horizontalMargin
        bioTrailingConstraint.constant = -horizontalMargin
        worksHeaderLeadingConstraint.constant = horizontalMargin
        worksHeaderTrailingConstraint.constant = -horizontalMargin

        actorTitleLabel.text = detail.actorName
        monogramLabel.text = detail.actorName.first.map { String($0).uppercased() } ?? "★"

        let profText = detail.profession.isEmpty ? "演职员" : detail.profession
        roleBadgeLabel.text = "  \(profText)  "

        if !detail.foreignName.isEmpty {
            foreignSubtitleLabel.text = detail.foreignName
        } else if !detail.birthplace.isEmpty {
            foreignSubtitleLabel.text = detail.birthplace
        } else {
            foreignSubtitleLabel.text = isLoading ? "正在同步高清资料与作品库…" : "演职员档案"
        }

        shuffleHeroButton.isHidden = !canShuffleHero

        currentHeroImage = heroImage
        if let img = heroImage {
            heroImageView.image = img
            heroImageView.isHidden = false
            monogramLabel.isHidden = true
            applyAdaptiveHeroFraming()
        } else {
            heroImageView.image = nil
            heroImageView.isHidden = true
            ambientBackdropImageView.image = nil
            ambientBackdropImageView.isHidden = true
            ambientBlurView.isHidden = true
            monogramLabel.isHidden = false
        }

        // Rebuild structured metadata rows
        for v in metaChipsStack.arrangedSubviews {
            metaChipsStack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }
        var metaPairs: [(symbol: String, label: String, value: String)] = []
        if !detail.profession.isEmpty {
            metaPairs.append(("person.fill", "身份", detail.profession))
        }
        if !detail.birthday.isEmpty {
            let bdayValue = detail.constellation.isEmpty ? detail.birthday : "\(detail.birthday) · \(detail.constellation)"
            metaPairs.append(("calendar", "出生", bdayValue))
        } else if !detail.constellation.isEmpty {
            metaPairs.append(("sparkles", "星座", detail.constellation))
        }
        if !detail.birthplace.isEmpty {
            metaPairs.append(("mappin.and.ellipse", "出生地", detail.birthplace))
        }
        for pair in metaPairs {
            metaChipsStack.addArrangedSubview(Self.makeMetaRow(symbol: pair.symbol, label: pair.label, value: pair.value))
        }
        metaChipsStack.isHidden = metaPairs.isEmpty

        let bioText = detail.biography.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayBio: String
        if !bioText.isEmpty {
            displayBio = bioText
        } else if isLoading {
            displayBio = "正在检索演员个人简介与代表作品…"
        } else {
            displayBio = "暂无更多文字简介，可在下方浏览个人参演作品或点击右上角「全网搜TA」检索全部片源。"
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        biographyLabel.attributedText = NSAttributedString(
            string: displayBio,
            attributes: [
                .font: UIFont.systemFont(ofSize: 13.5, weight: .regular),
                .foregroundColor: MarcoColors.secondaryText,
                .paragraphStyle: paragraph,
            ]
        )
        biographyLabel.numberOfLines = isBioExpanded ? 0 : 4

        let shouldOfferExpand = bioText.count > 96
        expandBioButton.isHidden = !shouldOfferExpand
        expandBioButton.setTitle(isBioExpanded ? "收起简介 ▲" : "展开全部简介 ▼", for: .normal)

        worksCountBadge.text = detail.works.isEmpty ? "" : "\(detail.works.count)"
        if let idx = ActorWorksSortOrder.allCases.firstIndex(of: sortOrder), sortControl.selectedSegmentIndex != idx {
            sortControl.selectedSegmentIndex = idx
        }
    }

    /// Adapts how the HD portrait or character still fills the hero viewport:
    /// - When a vertical portrait (`imgAspect < 0.92`) renders inside a wide landscape/tablet viewport
    ///   (`boxAspect > 1.25`), activates the dual-layer blurred cinema ambient backdrop + sharp centered portrait
    ///   so faces are never chopped off!
    /// - When photo orientation matches the viewport (portrait-in-portrait or landscape-still-in-landscape),
    ///   uses full-bleed `.scaleAspectFill` with top-weighted `contentsRect` headroom bias so foreheads/eyes stay intact.
    private func applyAdaptiveHeroFraming() {
        guard let img = currentHeroImage else { return }
        let boxW = max(1, heroContainer.bounds.width)
        let boxH = max(1, heroContainer.bounds.height)
        let boxAspect = boxW / boxH
        let imgW = max(1, img.size.width)
        let imgH = max(1, img.size.height)
        let imgAspect = imgW / imgH

        if boxAspect > 1.25 && imgAspect < 0.92 {
            // Dual-layer cinema framing for vertical portrait inside wide landscape stage
            ambientBackdropImageView.image = img
            ambientBackdropImageView.isHidden = false
            ambientBlurView.isHidden = false
            heroImageView.contentMode = .scaleAspectFit
            heroImageView.layer.contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        } else {
            ambientBackdropImageView.isHidden = true
            ambientBlurView.isHidden = true
            heroImageView.contentMode = .scaleAspectFill
            // Top-weighted crop bias when image is taller than the viewport box
            if imgAspect < boxAspect {
                let visibleHeightRatio = min(1.0, max(0.35, imgAspect / boxAspect))
                let topOffset = max(0.0, (1.0 - visibleHeightRatio) * 0.14)
                heroImageView.layer.contentsRect = CGRect(x: 0, y: topOffset, width: 1.0, height: visibleHeightRatio)
            } else {
                heroImageView.layer.contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
            }
        }
    }

    private static func makeMetaRow(symbol: String, label: String, value: String) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 8

        let icon = UIImageView(
            image: MarcoSymbols.image(
                symbol,
                pointSize: 12,
                weight: .semibold,
                hierarchicalColor: MarcoColors.accentTint
            )
        )
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 16),
            icon.heightAnchor.constraint(equalToConstant: 18),
        ])

        let keyLbl = UILabel()
        keyLbl.text = "\(label)："
        keyLbl.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        keyLbl.textColor = MarcoColors.tertiaryText
        keyLbl.setContentHuggingPriority(.required, for: .horizontal)
        keyLbl.setContentCompressionResistancePriority(.required, for: .horizontal)

        let valLbl = UILabel()
        valLbl.text = value
        valLbl.font = UIFont.systemFont(ofSize: 12.5, weight: .medium)
        valLbl.textColor = MarcoColors.primaryText
        valLbl.numberOfLines = 2

        row.addArrangedSubview(icon)
        row.addArrangedSubview(keyLbl)
        row.addArrangedSubview(valLbl)
        return row
    }
}

// MARK: - Empty Filmography Placeholder Cell

private final class ActorWorksEmptyStateCell: UICollectionViewCell {
    static let reuseIdentifier = "ActorWorksEmptyStateCell"
    private let messageLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        let card = UIView()
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = MarcoColors.cardSurface
        card.applyContinuousCorners(16)
        card.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        contentView.addSubview(card)

        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        messageLabel.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        messageLabel.textColor = MarcoColors.secondaryText
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        card.addSubview(messageLabel)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            card.heightAnchor.constraint(greaterThanOrEqualToConstant: 88),

            messageLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            messageLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            messageLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            messageLabel.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(text: String) {
        messageLabel.text = text
    }
}

// MARK: - Actor Profile Library View Controller

public final class ActorProfileViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegate, UIGestureRecognizerDelegate {
    private let store: AppStateStore
    private let seedMember: CastMember
    private let originSite: CmsSite?
    private let localCatalogVideos: [CmsVideo]
    private let isPrivateContext: Bool
    private let onSearchQuery: ((String) -> Void)?

    private var collectionView: UICollectionView!
    private let floatingBackButton = UIButton(type: .system)
    private let floatingTitlePill = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterialDark))
    private let floatingTitleLabel = UILabel()

    private var profileDetail: ActorProfileDetail
    private var sortedWorks: [ActorFilmographyItem] = []
    private var sortOrder: ActorWorksSortOrder = .popularity
    private var isBioExpanded: Bool = false
    private var isLoadingProfile: Bool = true

    private var selectedHeroPhoto: ActorHeroPhoto?
    private var loadedHeroImage: UIImage?
    private var failedHeroUrls = Set<String>()
    private var lastHeroOrientationIsLandscape: Bool?
    private var pendingOrientationRelayout: Bool = false
    private let autoLoadOnMount: Bool

    private var profileLoadTask: Task<Void, Never>?
    private var heroImageTask: Task<Void, Never>?
    private weak var previousPopGestureDelegate: UIGestureRecognizerDelegate?

    public init(
        store: AppStateStore = .shared,
        member: CastMember,
        originSite: CmsSite? = nil,
        localCatalogVideos: [CmsVideo] = [],
        isPrivate: Bool = false,
        autoLoadOnMount: Bool = true,
        onSearchQuery: ((String) -> Void)? = nil
    ) {
        self.store = store
        self.seedMember = member
        self.originSite = originSite
        self.localCatalogVideos = localCatalogVideos
        self.isPrivateContext = isPrivate || store.isPrivacySpaceUnlocked || (originSite?.isEffectivelyPrivate == true)
        self.autoLoadOnMount = autoLoadOnMount
        self.onSearchQuery = onSearchQuery

        let seedPhotos: [ActorHeroPhoto] = {
            guard !(isPrivate || store.isPrivacySpaceUnlocked || (originSite?.isEffectivelyPrivate == true)) else {
                return []
            }
            let hd = ActorProfileService.upgradeToHdPhotoUrl(member.avatarUrl, forHero: true)
            return hd.isEmpty ? [] : [ActorHeroPhoto(url: hd, width: 720, height: 1020, source: "seed")]
        }()
        let seedWorks = ActorProfileService.extractLocalCatalogWorks(forActorName: member.name, from: localCatalogVideos)
        self.profileDetail = ActorProfileDetail(
            actorName: member.name,
            profession: member.role.isEmpty ? "演员" : member.role,
            heroPhotos: seedPhotos,
            works: seedWorks
        )
        self.sortedWorks = ActorProfileService.sortWorks(seedWorks, by: .popularity)
        super.init(nibName: nil, bundle: nil)
        if #available(iOS 18.0, *) {
            preferredTransition = nil
        }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        profileLoadTask?.cancel()
        heroImageTask?.cancel()
    }

    // MARK: - Lifecycle

    public override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = MarcoColors.canvasBackground
        view.accessibilityIdentifier = "marco.actor_profile.root"
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.backButtonTitle = "返回"
        navigationItem.backButtonDisplayMode = .minimal

        setupCollectionView()
        setupFloatingTopControls()

        if autoLoadOnMount {
            if !profileDetail.heroPhotos.isEmpty {
                pickAndLoadAdaptiveHeroPhoto(forceRotate: false)
            }
            startFetchingFullActorProfile()
        }
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let nav = navigationController {
            if nav.topViewController === self && !nav.isNavigationBarHidden {
                nav.setNavigationBarHidden(true, animated: false)
            }
            if MarcoInteractivePopCoordinator.hasInstalledDelegate(on: nav) {
                MarcoInteractivePopCoordinator.ensureActive(on: nav)
            } else if let popGesture = nav.interactivePopGestureRecognizer {
                if popGesture.delegate !== self {
                    previousPopGestureDelegate = popGesture.delegate
                    popGesture.delegate = self
                }
                popGesture.isEnabled = nav.viewControllers.count > 1
            }
        }
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if let nav = navigationController,
           let prev = previousPopGestureDelegate,
           nav.interactivePopGestureRecognizer?.delegate === self
        {
            nav.interactivePopGestureRecognizer?.delegate = prev
        }
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let viewport = currentHeroViewportSize()
        let isLandscapeViewport = (viewport.width / max(1, viewport.height)) >= 1.08
        if let last = lastHeroOrientationIsLandscape, last != isLandscapeViewport {
            lastHeroOrientationIsLandscape = isLandscapeViewport
            guard !pendingOrientationRelayout else { return }
            pendingOrientationRelayout = true
            // Defer collection view relayout outside UIKit's active layout pass to prevent re-entrant
            // compositional layout solver invalidation.
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.pendingOrientationRelayout = false
                if self.autoLoadOnMount && self.profileDetail.heroPhotos.count > 1 {
                    self.pickAndLoadAdaptiveHeroPhoto(forceRotate: false)
                }
                guard self.isViewLoaded else { return }
                UIView.performWithoutAnimation {
                    self.collectionView.collectionViewLayout.invalidateLayout()
                    self.collectionView.reloadData()
                }
            }
        } else if lastHeroOrientationIsLandscape == nil {
            lastHeroOrientationIsLandscape = isLandscapeViewport
        }
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        (navigationController?.viewControllers.count ?? 0) > 1
    }

    // MARK: - Layout & Subviews

    private func currentHorizontalMargin(for containerWidth: CGFloat? = nil) -> CGFloat {
        let w = containerWidth ?? (view.bounds.width > 1 ? view.bounds.width : UIScreen.main.bounds.width)
        if w >= 900 { return 32 }
        if w >= 640 { return 24 }
        return 16
    }

    /// Computes the upper Hero display area dimensions adapted to the active device's screen size & posture.
    private func currentHeroViewportSize(for targetSize: CGSize? = nil) -> CGSize {
        let boundsSize = targetSize ?? (view.bounds.width > 1 ? view.bounds.size : UIScreen.main.bounds.size)
        let w = max(320, boundsSize.width)
        let h = max(320, boundsSize.height)

        let heroH: CGFloat
        if w > h && h < 500 {
            // iPhone Landscape: wide cinema banner
            heroH = min(max(round(h * 0.66), 220), 300)
        } else if w >= 640 {
            // iPad / Large Unfolded Tablet: balanced editorial stage
            heroH = w >= h
                ? min(max(round(w * 0.44), 340), 470)
                : min(max(round(w * 0.60), 390), 520)
        } else {
            // iPhone Portrait: tall 3:3.5 full-bleed portrait poster stage
            heroH = min(max(round(w * 1.15), 370), round(h * 0.56))
        }
        return CGSize(width: w, height: heroH)
    }

    /// Pure deterministic height calculator for Section 0 (Hero + Bio Card + Works Sort Header) so
    /// `UICollectionViewCompositionalLayout` uses `.absolute` sizing with zero self-sizing solver churn.
    private func computeOverviewSectionHeight(for containerWidth: CGFloat) -> CGFloat {
        let w = max(320, containerWidth)
        let refH = view.bounds.height > 1 ? view.bounds.height : UIScreen.main.bounds.height
        let heroH = currentHeroViewportSize(for: CGSize(width: w, height: refH)).height
        let margin = currentHorizontalMargin(for: w)
        let bioInnerW = max(140, w - margin * 2 - 32)

        var metaRowsCount = 0
        var metaExtraLineHeight: CGFloat = 0
        let metaFont = UIFont.systemFont(ofSize: 12.5, weight: .medium)
        func countMeta(_ val: String) {
            guard !val.isEmpty else { return }
            metaRowsCount += 1
            let availValW = max(80, bioInnerW - 72)
            let rect = (val as NSString).boundingRect(
                with: CGSize(width: availValW, height: 40),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: [.font: metaFont],
                context: nil
            )
            metaExtraLineHeight += max(18, ceil(rect.height))
        }
        countMeta(profileDetail.profession)
        if !profileDetail.birthday.isEmpty {
            let bdayVal = profileDetail.constellation.isEmpty
                ? profileDetail.birthday
                : "\(profileDetail.birthday) · \(profileDetail.constellation)"
            countMeta(bdayVal)
        } else {
            countMeta(profileDetail.constellation)
        }
        countMeta(profileDetail.birthplace)

        let metaTotalH: CGFloat = metaRowsCount > 0
            ? (metaExtraLineHeight + CGFloat(max(0, metaRowsCount - 1)) * 6 + 8)
            : 0

        let bioText = profileDetail.biography.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayBio: String
        if !bioText.isEmpty {
            displayBio = bioText
        } else if isLoadingProfile {
            displayBio = "正在检索演员个人简介与代表作品…"
        } else {
            displayBio = "暂无更多文字简介，可在下方浏览个人参演作品或点击右上角「全网搜TA」检索全部片源。"
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        let attrBio = NSAttributedString(
            string: displayBio,
            attributes: [
                .font: UIFont.systemFont(ofSize: 13.5, weight: .regular),
                .paragraphStyle: paragraph,
            ]
        )
        let maxBioBoxH: CGFloat = isBioExpanded ? 8000 : 86
        let measuredBioH = ceil(
            attrBio.boundingRect(
                with: CGSize(width: bioInnerW, height: maxBioBoxH),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            ).height
        ) + 4

        let shouldOfferExpand = bioText.count > 96
        let expandH: CGFloat = shouldOfferExpand ? (8 + 28) : 0

        // bioCard = 15 (top) + 21 (section title) + 12 (stack top) + metaTotalH + measuredBioH + expandH + 14 (bottom)
        let bioCardH = 15 + 21 + 12 + metaTotalH + measuredBioH + expandH + 14
        // total = heroH + 10 (bioCard top) + bioCardH + 20 (worksHeader top) + 38 (worksHeader) + 10 (bottom breathing)
        return heroH + 10 + bioCardH + 20 + 38 + 10
    }

    private func setupCollectionView() {
        let layout = UICollectionViewCompositionalLayout { [weak self] sectionIndex, env in
            guard let self = self else { return nil }
            let containerW = env.container.effectiveContentSize.width
            let margin = self.currentHorizontalMargin(for: containerW)

            if sectionIndex == 0 {
                let overviewH = self.computeOverviewSectionHeight(for: containerW)
                let itemSize = NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1.0),
                    heightDimension: .absolute(overviewH)
                )
                let item = NSCollectionLayoutItem(layoutSize: itemSize)
                let group = NSCollectionLayoutGroup.horizontal(layoutSize: itemSize, subitems: [item])
                let section = NSCollectionLayoutSection(group: group)
                section.contentInsets = .zero
                return section
            }

            // Section 1: Works Poster Wall — strictly 3 columns per row ("一行三个") when works exist
            if self.sortedWorks.isEmpty {
                let emptySize = NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1.0),
                    heightDimension: .absolute(104)
                )
                let item = NSCollectionLayoutItem(layoutSize: emptySize)
                let group = NSCollectionLayoutGroup.horizontal(layoutSize: emptySize, subitems: [item])
                let section = NSCollectionLayoutSection(group: group)
                section.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: margin, bottom: 36, trailing: margin)
                return section
            }

            let interItemSpacing: CGFloat = containerW >= 640 ? 16 : 10
            let availableW = max(180, containerW - margin * 2 - interItemSpacing * 2)
            let cardW = floor(availableW / 3.0)
            let cardH = ceil(cardW * 1.50 + 46)

            let itemSize = NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1.0 / 3.0),
                heightDimension: .absolute(cardH)
            )
            let item = NSCollectionLayoutItem(layoutSize: itemSize)
            let groupSize = NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1.0),
                heightDimension: .absolute(cardH)
            )
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: groupSize, subitem: item, count: 3)
            group.interItemSpacing = .fixed(interItemSpacing)

            let section = NSCollectionLayoutSection(group: group)
            section.interGroupSpacing = containerW >= 640 ? 18 : 14
            section.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: margin, bottom: 40, trailing: margin)
            return section
        }

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.accessibilityIdentifier = "marco.actor_profile.collection_view"
        collectionView.register(ActorProfileOverviewCell.self, forCellWithReuseIdentifier: ActorProfileOverviewCell.reuseIdentifier)
        collectionView.register(PosterCardCell.self, forCellWithReuseIdentifier: PosterCardCell.reuseIdentifier)
        collectionView.register(ActorWorksEmptyStateCell.self, forCellWithReuseIdentifier: ActorWorksEmptyStateCell.reuseIdentifier)
        view.addSubview(collectionView)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func setupFloatingTopControls() {
        floatingBackButton.translatesAutoresizingMaskIntoConstraints = false
        floatingBackButton.setImage(MarcoSymbols.image("chevron.left", pointSize: 16, weight: .bold), for: .normal)
        floatingBackButton.tintColor = .white
        floatingBackButton.backgroundColor = UIColor.black.withAlphaComponent(0.38)
        floatingBackButton.layer.cornerRadius = 19
        floatingBackButton.applyHairlineBorder(color: UIColor.white.withAlphaComponent(0.22))
        floatingBackButton.accessibilityIdentifier = "marco.actor_profile.back_button"
        floatingBackButton.accessibilityLabel = "返回"
        floatingBackButton.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            MarcoHaptics.light()
            if let nav = self.navigationController, nav.viewControllers.count > 1 {
                nav.popViewController(animated: true)
            } else {
                self.dismiss(animated: true)
            }
        }, for: .touchUpInside)
        view.addSubview(floatingBackButton)

        floatingTitlePill.translatesAutoresizingMaskIntoConstraints = false
        floatingTitlePill.applyContinuousCorners(16)
        floatingTitlePill.clipsToBounds = true
        floatingTitlePill.applyHairlineBorder(color: UIColor.white.withAlphaComponent(0.16))
        floatingTitlePill.alpha = 0
        view.addSubview(floatingTitlePill)

        floatingTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        floatingTitleLabel.text = seedMember.name
        floatingTitleLabel.font = UIFont.systemFont(ofSize: 14, weight: .bold)
        floatingTitleLabel.textColor = .white
        floatingTitlePill.contentView.addSubview(floatingTitleLabel)

        NSLayoutConstraint.activate([
            floatingBackButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            floatingBackButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            floatingBackButton.widthAnchor.constraint(equalToConstant: 38),
            floatingBackButton.heightAnchor.constraint(equalToConstant: 38),

            floatingTitlePill.centerYAnchor.constraint(equalTo: floatingBackButton.centerYAnchor),
            floatingTitlePill.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            floatingTitlePill.heightAnchor.constraint(equalToConstant: 32),
            floatingTitlePill.leadingAnchor.constraint(greaterThanOrEqualTo: floatingBackButton.trailingAnchor, constant: 12),

            floatingTitleLabel.leadingAnchor.constraint(equalTo: floatingTitlePill.contentView.leadingAnchor, constant: 14),
            floatingTitleLabel.trailingAnchor.constraint(equalTo: floatingTitlePill.contentView.trailingAnchor, constant: -14),
            floatingTitleLabel.centerYAnchor.constraint(equalTo: floatingTitlePill.contentView.centerYAnchor),
        ])
    }

    // MARK: - Profile & Adaptive HD Hero Loading

    private func actorRotationKey() -> String {
        "\(seedMember.name)|\(seedMember.doubanCelebrityId)"
    }

    private func startFetchingFullActorProfile() {
        profileLoadTask?.cancel()
        let memberSnapshot = seedMember
        let tmdbKey = store.storage.tmdbApiKey()
        let storageRef = store.storage
        let localVideos = localCatalogVideos
        let privateFlag = isPrivateContext

        profileLoadTask = Task { [weak self] in
            let fetched = await ActorProfileService.shared.fetchActorProfile(
                member: memberSnapshot,
                tmdbApiKey: tmdbKey,
                storage: storageRef,
                localCatalogVideos: localVideos,
                isPrivate: privateFlag
            )
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self = self else { return }
                self.isLoadingProfile = false
                self.profileDetail = fetched
                self.floatingTitleLabel.text = fetched.actorName
                self.sortedWorks = ActorProfileService.sortWorks(fetched.works, by: self.sortOrder)
                self.pickAndLoadAdaptiveHeroPhoto(forceRotate: true)
                UIView.performWithoutAnimation {
                    self.collectionView.collectionViewLayout.invalidateLayout()
                    self.collectionView.reloadData()
                }
            }
        }
    }

    private func pickAndLoadAdaptiveHeroPhoto(forceRotate: Bool) {
        guard !isPrivateContext else { return }
        let eligible = profileDetail.heroPhotos.filter { !failedHeroUrls.contains($0.url) }
        guard !eligible.isEmpty else { return }

        let viewport = currentHeroViewportSize()
        let viewportRatio = Double(viewport.width / max(1, viewport.height))
        let actorKey = actorRotationKey()
        let storageRef = store.storage

        heroImageTask?.cancel()
        heroImageTask = Task { [weak self] in
            let chosen: ActorHeroPhoto?
            if forceRotate {
                chosen = await ActorProfileService.shared.pickNextAdaptiveHeroPhoto(
                    forActorKey: actorKey,
                    from: eligible,
                    viewportAspectRatio: viewportRatio
                )
            } else {
                let lastUrl = await ActorProfileService.shared.lastShownHeroUrl(forActorKey: actorKey)
                chosen = ActorProfileService.selectAdaptiveHeroPhoto(
                    from: eligible,
                    viewportAspectRatio: viewportRatio,
                    previousUrl: lastUrl
                )
            }
            guard let targetPhoto = chosen, !Task.isCancelled else { return }

            await MainActor.run { [weak self] in
                self?.selectedHeroPhoto = targetPhoto
            }

            guard let bytes = await ActorProfileService.shared.fetchHdHeroImageBytes(
                url: targetPhoto.url,
                storage: storageRef
            ),
                  !Task.isCancelled,
                  let decoded = UIImage(data: bytes)
            else {
                await MainActor.run { [weak self] in
                    guard let self = self else { return }
                    self.failedHeroUrls.insert(targetPhoto.url)
                    if self.failedHeroUrls.count < self.profileDetail.heroPhotos.count {
                        self.pickAndLoadAdaptiveHeroPhoto(forceRotate: false)
                    }
                }
                return
            }

            // Guarantee HD visual clarity: if a decoded image is unexpectedly tiny (< 280px max edge)
            // while other untried candidates exist in `heroPhotos`, automatically hop to the next candidate!
            let pixelMaxEdge = max(decoded.size.width * decoded.scale, decoded.size.height * decoded.scale)
            let remainingAlternatives = eligible.count - 1
            if pixelMaxEdge < 280 && remainingAlternatives > 0 {
                await MainActor.run { [weak self] in
                    guard let self = self else { return }
                    self.failedHeroUrls.insert(targetPhoto.url)
                    self.pickAndLoadAdaptiveHeroPhoto(forceRotate: false)
                }
                return
            }

            await MainActor.run { [weak self] in
                guard let self = self else { return }
                self.selectedHeroPhoto = targetPhoto
                self.loadedHeroImage = decoded
                self.reloadOverviewSection()
            }
        }
    }

    private func reloadOverviewSection() {
        guard isViewLoaded else { return }
        if let cell = collectionView.cellForItem(at: IndexPath(item: 0, section: 0)) as? ActorProfileOverviewCell {
            configureOverviewCell(cell)
        } else {
            UIView.performWithoutAnimation {
                collectionView.collectionViewLayout.invalidateLayout()
                collectionView.reloadData()
            }
        }
    }

    private func applySortOrder(_ nextOrder: ActorWorksSortOrder) {
        guard sortOrder != nextOrder else { return }
        sortOrder = nextOrder
        sortedWorks = ActorProfileService.sortWorks(profileDetail.works, by: nextOrder)
        guard isViewLoaded else { return }
        UIView.performWithoutAnimation {
            collectionView.collectionViewLayout.invalidateLayout()
            collectionView.reloadData()
        }
    }

    private func triggerSearch(for query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let onSearchQuery = onSearchQuery {
            onSearchQuery(trimmed)
        } else if let coordinator = marcoRootCoordinator {
            coordinator.openSearch(withQuery: trimmed)
        } else {
            let searchVC = SearchViewController(store: store, initialQuery: trimmed)
            navigationController?.setNavigationBarHidden(false, animated: false)
            navigationController?.pushViewController(searchVC, animated: true)
        }
    }

    private func openFilmographyWork(_ item: ActorFilmographyItem) {
        if let localVideo = item.matchedLocalVideo,
           let targetSite = originSite ?? store.activeSite
        {
            let detailVC = VideoDetailViewController(
                store: store,
                site: targetSite,
                video: localVideo,
                onActorSearch: onSearchQuery
            )
            navigationController?.pushViewController(detailVC, animated: true)
            return
        }

        if isPrivateContext {
            triggerSearch(for: item.title)
            return
        }

        // Open `VideoDetailViewController` in curated auto-aggregation mode so playable lines across all
        // subscribed depots resolve seamlessly inside the detail page!
        let curatedSite = CmsSite(
            key: "curated",
            name: "演员作品库",
            type: 3,
            api: ""
        )
        let placeholderVideo = CmsVideo(
            id: "curated_\(item.id)",
            title: item.title,
            poster: item.posterUrl,
            remarks: item.rating > 0 ? String(format: "%.1f", item.rating) : item.year,
            year: item.year,
            actor: profileDetail.actorName,
            description: item.subtitleRole
        )
        let detailVC = VideoDetailViewController(
            store: store,
            site: curatedSite,
            video: placeholderVideo,
            onActorSearch: onSearchQuery
        )
        navigationController?.pushViewController(detailVC, animated: true)
    }

    // MARK: - UICollectionViewDataSource & Delegate

    public func numberOfSections(in collectionView: UICollectionView) -> Int {
        2
    }

    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        if section == 0 { return 1 }
        return max(1, sortedWorks.count)
    }

    private func configureOverviewCell(_ cell: ActorProfileOverviewCell) {
        let heroSize = currentHeroViewportSize()
        let margin = currentHorizontalMargin(for: heroSize.width)
        let canShuffle = !isPrivateContext && profileDetail.heroPhotos.filter({ !failedHeroUrls.contains($0.url) }).count > 1

        cell.configure(
            detail: profileDetail,
            heroHeight: heroSize.height,
            horizontalMargin: margin,
            heroImage: loadedHeroImage,
            canShuffleHero: canShuffle,
            isBioExpanded: isBioExpanded,
            sortOrder: sortOrder,
            isLoading: isLoadingProfile
        )
        cell.onTapShuffleHero = { [weak self] in
            self?.pickAndLoadAdaptiveHeroPhoto(forceRotate: true)
        }
        cell.onTapToggleBio = { [weak self] in
            guard let self = self else { return }
            self.isBioExpanded.toggle()
            UIView.performWithoutAnimation {
                self.collectionView.collectionViewLayout.invalidateLayout()
                self.collectionView.reloadData()
            }
        }
        cell.onTapSearchAll = { [weak self] in
            guard let self = self else { return }
            self.triggerSearch(for: self.profileDetail.actorName)
        }
        cell.onSelectSortOrder = { [weak self] order in
            self?.applySortOrder(order)
        }
    }

    public func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        if indexPath.section == 0 {
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: ActorProfileOverviewCell.reuseIdentifier,
                for: indexPath
            ) as! ActorProfileOverviewCell
            configureOverviewCell(cell)
            return cell
        }

        if sortedWorks.isEmpty {
            let emptyCell = collectionView.dequeueReusableCell(
                withReuseIdentifier: ActorWorksEmptyStateCell.reuseIdentifier,
                for: indexPath
            ) as! ActorWorksEmptyStateCell
            let msg = isLoadingProfile
                ? "正在加载 \(profileDetail.actorName) 的个人作品海报墙…"
                : "暂未检索到公开作品海报，可点击上方「全网搜TA」在订阅源内检索。"
            emptyCell.configure(text: msg)
            return emptyCell
        }

        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: PosterCardCell.reuseIdentifier,
            for: indexPath
        ) as! PosterCardCell
        let work = sortedWorks[indexPath.item]
        let ratingText = work.rating > 0 ? String(format: "%.1f", work.rating) : nil
        let badgeText = !work.year.isEmpty ? work.year : (work.mediaType == "tv" ? "剧集" : nil)
        let model = PosterCardModel(
            id: work.id,
            title: work.title,
            subtitle: work.subtitleRole.isEmpty ? nil : work.subtitleRole,
            badge: badgeText,
            rating: ratingText,
            posterURL: work.posterUrl.isEmpty ? nil : work.posterUrl,
            isPrivate: isPrivateContext,
            year: work.year.isEmpty ? nil : work.year,
            lookupTitle: autoLoadOnMount ? work.title : nil,
            tmdbApiKey: (isPrivateContext || !autoLoadOnMount) ? "" : store.storage.tmdbApiKey()
        )
        cell.configure(with: model)
        return cell
    }

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard indexPath.section == 1, !sortedWorks.isEmpty, indexPath.item < sortedWorks.count else { return }
        MarcoHaptics.selection()
        openFilmographyWork(sortedWorks[indexPath.item])
    }

    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let heroH = currentHeroViewportSize().height
        let threshold = max(120, heroH - 96)
        let progress = max(0, min(1, (scrollView.contentOffset.y - threshold) / 48.0))
        floatingTitlePill.alpha = progress
    }

    // MARK: - Testing Hooks

    public var heroViewportSizeForTesting: CGSize {
        loadViewIfNeeded()
        return currentHeroViewportSize()
    }

    public var currentHeroPhotoUrlForTesting: String? {
        selectedHeroPhoto?.url
    }

    public var currentSortOrderForTesting: ActorWorksSortOrder {
        sortOrder
    }

    public var displayedWorkTitlesForTesting: [String] {
        sortedWorks.map(\.title)
    }

    public var worksGridColumnCountForTesting: Int {
        3
    }

    public func injectProfileForTesting(_ detail: ActorProfileDetail, viewportSize: CGSize? = nil) {
        loadViewIfNeeded()
        profileLoadTask?.cancel()
        heroImageTask?.cancel()
        isLoadingProfile = false
        profileDetail = detail
        sortedWorks = ActorProfileService.sortWorks(detail.works, by: sortOrder)
        let vp = currentHeroViewportSize(for: viewportSize)
        let ratio = Double(vp.width / max(1, vp.height))
        selectedHeroPhoto = ActorProfileService.selectAdaptiveHeroPhoto(
            from: detail.heroPhotos,
            viewportAspectRatio: ratio,
            previousUrl: nil,
            randomIndexSelector: { _ in 0 }
        )
        UIView.performWithoutAnimation {
            collectionView.collectionViewLayout.invalidateLayout()
            collectionView.reloadData()
            collectionView.layoutIfNeeded()
        }
    }

    public func selectSortOrderForTesting(_ order: ActorWorksSortOrder) {
        loadViewIfNeeded()
        applySortOrder(order)
        UIView.performWithoutAnimation {
            collectionView.layoutIfNeeded()
        }
    }
}

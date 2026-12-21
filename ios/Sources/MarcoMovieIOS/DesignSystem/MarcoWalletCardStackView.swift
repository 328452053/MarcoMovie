// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Tactile Physical Card Deck, Poster Cards, Shared-Element Detail Dock & Floating 3-Way Pill Bar

import MarcoIOSCore
import UIKit

// MARK: - Unified Wallet Hub Tabs (Bottom 3-Way Floating Pills)

public enum MarcoWalletHubTab: Int, CaseIterable, Sendable {
    case subscriptions = 0
    case live = 1
    case netdisk = 2

    public var title: String {
        switch self {
        case .subscriptions: return "订阅"
        case .live: return "直播"
        case .netdisk: return "网盘"
        }
    }

    public var headerTitle: String {
        switch self {
        case .subscriptions: return "订阅"
        case .live: return "直播"
        case .netdisk: return "网盘"
        }
    }

    public var symbolName: String {
        switch self {
        case .subscriptions: return "rectangle.stack.fill"
        case .live: return "tv.fill"
        case .netdisk: return "icloud.fill"
        }
    }

    public var accessibilityIdentifier: String {
        switch self {
        case .subscriptions: return "marco.wallet.tab.subscriptions"
        case .live: return "marco.wallet.tab.live"
        case .netdisk: return "marco.wallet.tab.netdisk"
        }
    }
}

// MARK: - Poster Motif Style

/// Subtle geometric/typographic poster background motifs inspired by studio print business cards.
public enum MarcoWalletPosterPattern: Int, CaseIterable, Sendable {
    case editorialMonogram = 0
    case diagonalRibbon = 1
    case studioCircles = 2
    case swissGrid = 3
}

// MARK: - Detail Quick-Action Tile Spec (Rounded Icon+Label Row under Docked Card)

public struct MarcoWalletQuickActionSpec {
    public let title: String
    public let symbolName: String
    public let tint: UIColor?
    public let isDestructive: Bool
    public let accessibilityIdentifier: String?
    public let handler: () -> Void

    public init(
        title: String,
        symbolName: String,
        tint: UIColor? = nil,
        isDestructive: Bool = false,
        accessibilityIdentifier: String? = nil,
        handler: @escaping () -> Void
    ) {
        self.title = title
        self.symbolName = symbolName
        self.tint = tint
        self.isDestructive = isDestructive
        self.accessibilityIdentifier = accessibilityIdentifier
        self.handler = handler
    }
}

// MARK: - Wallet Card Descriptor

/// Visual & interactive specification for a single physical poster card inside `MarcoWalletCardStackView`.
/// Tapping any card smoothly docks that exact card to the top of the canvas (below a circular `<` button)
/// and glides up its full interactive detail body with zero jarring modal jump.
public struct MarcoWalletCardSpec {
    public let id: String
    public let title: String
    public let tag: String
    public let subtitle: String
    public let footerText: String
    public let statusText: String
    public let statusTint: UIColor
    public let statusBackground: UIColor
    public let gradientStart: UIColor
    public let gradientEnd: UIColor
    public let isLightCard: Bool
    public let symbolName: String
    public let brandIcon: MarcoResourceBrandIcon?
    public let watermarkSymbolName: String?
    public let monogramText: String?
    public let posterPattern: MarcoWalletPosterPattern
    public let detailTitle: String?
    public let detailSubtitle: String?
    public let quickActions: [MarcoWalletQuickActionSpec]
    public let accessibilityIdentifier: String?
    /// Lazy builder returning the full interactive content view displayed below the docked card.
    public let expandedBodyBuilder: (() -> UIView)?
    /// Callback fired after a docked card finishes returning to the physical deck.
    public let onPutBack: (() -> Void)?
    /// Tap handler (invoked directly when `expandedBodyBuilder == nil`, or notified when expanding).
    public let onTap: () -> Void

    public init(
        id: String,
        title: String,
        tag: String = "",
        subtitle: String = "",
        footerText: String = "",
        statusText: String = "",
        statusTint: UIColor = .white,
        statusBackground: UIColor = UIColor.white.withAlphaComponent(0.20),
        gradientStart: UIColor,
        gradientEnd: UIColor,
        isLightCard: Bool = false,
        symbolName: String = "rectangle.stack.fill",
        brandIcon: MarcoResourceBrandIcon? = nil,
        watermarkSymbolName: String? = nil,
        monogramText: String? = nil,
        posterPattern: MarcoWalletPosterPattern = .editorialMonogram,
        detailTitle: String? = nil,
        detailSubtitle: String? = nil,
        quickActions: [MarcoWalletQuickActionSpec] = [],
        accessibilityIdentifier: String? = nil,
        expandedBodyBuilder: (() -> UIView)? = nil,
        onPutBack: (() -> Void)? = nil,
        onTap: @escaping () -> Void
    ) {
        self.id = id
        self.title = title
        self.tag = tag
        self.subtitle = subtitle
        self.footerText = footerText
        self.statusText = statusText
        self.statusTint = statusTint
        self.statusBackground = statusBackground
        self.gradientStart = gradientStart
        self.gradientEnd = gradientEnd
        self.isLightCard = isLightCard
        self.symbolName = symbolName
        self.brandIcon = brandIcon
        self.watermarkSymbolName = watermarkSymbolName
        self.monogramText = monogramText
        self.posterPattern = posterPattern
        self.detailTitle = detailTitle
        self.detailSubtitle = detailSubtitle
        self.quickActions = quickActions
        self.accessibilityIdentifier = accessibilityIdentifier
        self.expandedBodyBuilder = expandedBodyBuilder
        self.onPutBack = onPutBack
        self.onTap = onTap
    }
}

// MARK: - Quick-Action Rounded Tile Row (Matches Reference Detail Action Strip)

public final class MarcoWalletQuickActionTilesRow: UIView {
    private let stackView = UIStackView()

    public init(actions: [MarcoWalletQuickActionSpec]) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setup(actions: actions)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup(actions: [MarcoWalletQuickActionSpec]) {
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .horizontal
        stackView.spacing = 10
        stackView.distribution = .fillEqually
        stackView.alignment = .fill
        addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: topAnchor),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        for spec in actions {
            let tile = makeTile(for: spec)
            stackView.addArrangedSubview(tile)
        }
    }

    private func makeTile(for spec: MarcoWalletQuickActionSpec) -> UIControl {
        let tile = UIControl()
        tile.translatesAutoresizingMaskIntoConstraints = false
        tile.accessibilityIdentifier = spec.accessibilityIdentifier
        tile.backgroundColor = MarcoColors.cardSurface
        tile.applyContinuousCorners(16)
        tile.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        tile.heightAnchor.constraint(equalToConstant: 66).isActive = true

        let fg: UIColor
        if spec.isDestructive {
            fg = MarcoColors.destructive
        } else if let custom = spec.tint {
            fg = custom
        } else {
            fg = MarcoColors.primaryText
        }

        let inner = UIStackView()
        inner.translatesAutoresizingMaskIntoConstraints = false
        inner.axis = .vertical
        inner.alignment = .center
        inner.spacing = 5
        inner.isUserInteractionEnabled = false
        tile.addSubview(inner)

        let iconView = UIImageView(image: MarcoSymbols.image(
            spec.symbolName,
            pointSize: 18,
            weight: .semibold,
            hierarchicalColor: fg
        ))
        iconView.contentMode = .scaleAspectFit

        let titleLbl = UILabel()
        titleLbl.text = spec.title
        titleLbl.font = UIFont.systemFont(ofSize: 11.5, weight: .semibold)
        titleLbl.textColor = spec.isDestructive ? MarcoColors.destructive : MarcoColors.primaryText
        titleLbl.numberOfLines = 1
        titleLbl.adjustsFontSizeToFitWidth = true
        titleLbl.minimumScaleFactor = 0.80

        inner.addArrangedSubview(iconView)
        inner.addArrangedSubview(titleLbl)

        NSLayoutConstraint.activate([
            inner.centerXAnchor.constraint(equalTo: tile.centerXAnchor),
            inner.centerYAnchor.constraint(equalTo: tile.centerYAnchor),
            inner.leadingAnchor.constraint(greaterThanOrEqualTo: tile.leadingAnchor, constant: 6),
            inner.trailingAnchor.constraint(lessThanOrEqualTo: tile.trailingAnchor, constant: -6),
        ])

        tile.addAction(UIAction { [weak tile] _ in
            MarcoHaptics.selection()
            if let tile = tile {
                UIView.animate(withDuration: 0.12, animations: {
                    tile.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
                }) { _ in
                    UIView.animate(withDuration: 0.22, delay: 0, usingSpringWithDamping: 0.72, initialSpringVelocity: 0.5) {
                        tile.transform = .identity
                    }
                }
            }
            spec.handler()
        }, for: .touchUpInside)

        return tile
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            for view in stackView.arrangedSubviews {
                view.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            }
        }
    }
}

// MARK: - Individual Physical Poster Pass Card View

/// Single tactile studio-poster card with rich geometric graphic motifs, oversized cropped monogram,
/// crisp top header strip (legible even when stacked tightly), brand squircle emblem, and realistic elevation shadow.
public final class MarcoWalletCardView: UIControl {
    private let cardSurface = UIView()
    private let gradientLayer = CAGradientLayer()
    private let sheenLayer = CAGradientLayer()
    private let geometricAccentLayer = CAShapeLayer()
    private let geometricAccentLayerSecondary = CAShapeLayer()
    private let specularTopLine = UIView()
    private let innerBorderLayer = CAShapeLayer()

    // Expressive poster graphic background elements
    private let monogramLabel = UILabel()
    private let watermarkView = UIImageView()

    // Top exposed pass strip (always crisp and readable in Tight Deck & Fanned Stack)
    private let topStripContainer = UIView()
    private let iconSlotContainer = UIView()
    private var brandSquircle: MarcoGradientSquircleView?
    private let symbolBadge = UIView()
    private let symbolIconView = UIImageView()
    private let titleStack = UIStackView()
    private let titleLabel = UILabel()
    private let tagLabel = UILabel()
    private let statusPill = UILabel()

    // Lower poster body area
    private let bodyStack = UIStackView()
    private let subtitleLabel = UILabel()
    private let footerDivider = UIView()
    private let footerRow = UIStackView()
    private let footerLabel = UILabel()
    private let arrowBadge = UIView()
    private let arrowIconView = UIImageView()

    private var tapHandler: (() -> Void)?
    private var currentIsLightCard = false
    private var currentPattern: MarcoWalletPosterPattern = .editorialMonogram
    private var lastLayoutBounds: CGRect = .zero
    private var isTouchTracking = false

    public var cardId: String = ""

    /// Resting 3D depth transform assigned by the deck physics engine (restored after press bounce).
    internal var restingTransform3D: CATransform3D = CATransform3DIdentity

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = .clear
        clipsToBounds = false
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.22
        layer.shadowRadius = 18
        layer.shadowOffset = CGSize(width: 0, height: 8)

        cardSurface.translatesAutoresizingMaskIntoConstraints = false
        cardSurface.isUserInteractionEnabled = false
        cardSurface.applyContinuousCorners(22, clipsToBounds: true)
        addSubview(cardSurface)

        gradientLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        gradientLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        cardSurface.layer.insertSublayer(gradientLayer, at: 0)

        cardSurface.layer.insertSublayer(geometricAccentLayer, at: 1)
        cardSurface.layer.insertSublayer(geometricAccentLayerSecondary, at: 2)

        // Subtle studio metallic sheen across physical card face
        sheenLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        sheenLayer.endPoint = CGPoint(x: 0.9, y: 1.0)
        sheenLayer.colors = [
            UIColor.white.withAlphaComponent(0.20).cgColor,
            UIColor.white.withAlphaComponent(0.04).cgColor,
            UIColor.clear.cgColor,
            UIColor.black.withAlphaComponent(0.12).cgColor,
        ]
        sheenLayer.locations = [0.0, 0.28, 0.65, 1.0]
        cardSurface.layer.insertSublayer(sheenLayer, at: 3)

        innerBorderLayer.fillColor = UIColor.clear.cgColor
        innerBorderLayer.lineWidth = 1.0
        cardSurface.layer.addSublayer(innerBorderLayer)

        specularTopLine.translatesAutoresizingMaskIntoConstraints = false
        specularTopLine.isUserInteractionEnabled = false
        specularTopLine.backgroundColor = UIColor.white.withAlphaComponent(0.42)
        cardSurface.addSubview(specularTopLine)

        // Oversized cropped editorial display monogram (gives each card gallery-poster character)
        monogramLabel.translatesAutoresizingMaskIntoConstraints = false
        monogramLabel.font = UIFont.systemFont(ofSize: 64, weight: .black)
        monogramLabel.textAlignment = .right
        monogramLabel.numberOfLines = 1
        monogramLabel.isUserInteractionEnabled = false
        monogramLabel.alpha = 0.11
        cardSurface.addSubview(monogramLabel)

        watermarkView.translatesAutoresizingMaskIntoConstraints = false
        watermarkView.contentMode = .scaleAspectFit
        watermarkView.isUserInteractionEnabled = false
        watermarkView.alpha = 0.13
        cardSurface.addSubview(watermarkView)

        topStripContainer.translatesAutoresizingMaskIntoConstraints = false
        topStripContainer.isUserInteractionEnabled = false
        cardSurface.addSubview(topStripContainer)

        iconSlotContainer.translatesAutoresizingMaskIntoConstraints = false
        iconSlotContainer.isUserInteractionEnabled = false
        iconSlotContainer.backgroundColor = .clear
        topStripContainer.addSubview(iconSlotContainer)

        symbolBadge.translatesAutoresizingMaskIntoConstraints = false
        symbolBadge.isUserInteractionEnabled = false
        symbolBadge.applyContinuousCorners(12)
        iconSlotContainer.addSubview(symbolBadge)

        symbolIconView.translatesAutoresizingMaskIntoConstraints = false
        symbolIconView.contentMode = .scaleAspectFit
        symbolBadge.addSubview(symbolIconView)

        titleStack.translatesAutoresizingMaskIntoConstraints = false
        titleStack.axis = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 2
        titleStack.isUserInteractionEnabled = false
        topStripContainer.addSubview(titleStack)

        titleLabel.font = UIFont.systemFont(ofSize: 17.5, weight: .bold)
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        tagLabel.font = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        tagLabel.numberOfLines = 1
        tagLabel.lineBreakMode = .byTruncatingTail
        tagLabel.applyContinuousCorners(6)
        tagLabel.setContentHuggingPriority(.required, for: .horizontal)

        titleStack.addArrangedSubview(titleLabel)
        titleStack.addArrangedSubview(tagLabel)

        statusPill.translatesAutoresizingMaskIntoConstraints = false
        statusPill.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        statusPill.textAlignment = .center
        statusPill.applyContinuousCorners(11)
        statusPill.setContentHuggingPriority(.required, for: .horizontal)
        statusPill.setContentCompressionResistancePriority(.required, for: .horizontal)
        topStripContainer.addSubview(statusPill)

        bodyStack.translatesAutoresizingMaskIntoConstraints = false
        bodyStack.axis = .vertical
        bodyStack.spacing = 10
        bodyStack.alignment = .fill
        bodyStack.isUserInteractionEnabled = false
        cardSurface.addSubview(bodyStack)

        subtitleLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .medium)
        subtitleLabel.numberOfLines = 2
        subtitleLabel.lineBreakMode = .byTruncatingTail

        footerDivider.translatesAutoresizingMaskIntoConstraints = false
        footerDivider.heightAnchor.constraint(equalToConstant: 0.6).isActive = true

        footerRow.axis = .horizontal
        footerRow.alignment = .center
        footerRow.spacing = 8

        footerLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        footerLabel.numberOfLines = 1
        footerLabel.lineBreakMode = .byTruncatingMiddle
        footerLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        arrowBadge.translatesAutoresizingMaskIntoConstraints = false
        arrowBadge.applyContinuousCorners(11)
        arrowBadge.widthAnchor.constraint(equalToConstant: 22).isActive = true
        arrowBadge.heightAnchor.constraint(equalToConstant: 22).isActive = true

        arrowIconView.translatesAutoresizingMaskIntoConstraints = false
        arrowIconView.contentMode = .scaleAspectFit
        arrowBadge.addSubview(arrowIconView)
        NSLayoutConstraint.activate([
            arrowIconView.centerXAnchor.constraint(equalTo: arrowBadge.centerXAnchor),
            arrowIconView.centerYAnchor.constraint(equalTo: arrowBadge.centerYAnchor),
            arrowIconView.widthAnchor.constraint(equalToConstant: 11),
            arrowIconView.heightAnchor.constraint(equalToConstant: 11),
        ])

        footerRow.addArrangedSubview(footerLabel)
        footerRow.addArrangedSubview(arrowBadge)

        bodyStack.addArrangedSubview(subtitleLabel)
        bodyStack.addArrangedSubview(footerDivider)
        bodyStack.addArrangedSubview(footerRow)

        let pixel = 1.0 / max(UIScreen.main.scale, 1.0)
        NSLayoutConstraint.activate([
            cardSurface.topAnchor.constraint(equalTo: topAnchor),
            cardSurface.leadingAnchor.constraint(equalTo: leadingAnchor),
            cardSurface.trailingAnchor.constraint(equalTo: trailingAnchor),
            cardSurface.bottomAnchor.constraint(equalTo: bottomAnchor),

            specularTopLine.topAnchor.constraint(equalTo: cardSurface.topAnchor),
            specularTopLine.leadingAnchor.constraint(equalTo: cardSurface.leadingAnchor, constant: 20),
            specularTopLine.trailingAnchor.constraint(equalTo: cardSurface.trailingAnchor, constant: -20),
            specularTopLine.heightAnchor.constraint(equalToConstant: max(1.0, pixel)),

            monogramLabel.trailingAnchor.constraint(equalTo: cardSurface.trailingAnchor, constant: -8),
            monogramLabel.bottomAnchor.constraint(equalTo: cardSurface.bottomAnchor, constant: 8),
            monogramLabel.leadingAnchor.constraint(greaterThanOrEqualTo: cardSurface.leadingAnchor, constant: 12),

            watermarkView.trailingAnchor.constraint(equalTo: cardSurface.trailingAnchor, constant: -14),
            watermarkView.bottomAnchor.constraint(equalTo: cardSurface.bottomAnchor, constant: -32),
            watermarkView.widthAnchor.constraint(equalToConstant: 86),
            watermarkView.heightAnchor.constraint(equalToConstant: 86),

            topStripContainer.topAnchor.constraint(equalTo: cardSurface.topAnchor, constant: 14),
            topStripContainer.leadingAnchor.constraint(equalTo: cardSurface.leadingAnchor, constant: 16),
            topStripContainer.trailingAnchor.constraint(equalTo: cardSurface.trailingAnchor, constant: -16),
            topStripContainer.heightAnchor.constraint(equalToConstant: 44),

            iconSlotContainer.leadingAnchor.constraint(equalTo: topStripContainer.leadingAnchor),
            iconSlotContainer.centerYAnchor.constraint(equalTo: topStripContainer.centerYAnchor),
            iconSlotContainer.widthAnchor.constraint(equalToConstant: 42),
            iconSlotContainer.heightAnchor.constraint(equalToConstant: 42),

            symbolBadge.topAnchor.constraint(equalTo: iconSlotContainer.topAnchor, constant: 1),
            symbolBadge.leadingAnchor.constraint(equalTo: iconSlotContainer.leadingAnchor, constant: 1),
            symbolBadge.trailingAnchor.constraint(equalTo: iconSlotContainer.trailingAnchor, constant: -1),
            symbolBadge.bottomAnchor.constraint(equalTo: iconSlotContainer.bottomAnchor, constant: -1),

            symbolIconView.centerXAnchor.constraint(equalTo: symbolBadge.centerXAnchor),
            symbolIconView.centerYAnchor.constraint(equalTo: symbolBadge.centerYAnchor),
            symbolIconView.widthAnchor.constraint(equalToConstant: 20),
            symbolIconView.heightAnchor.constraint(equalToConstant: 20),

            titleStack.leadingAnchor.constraint(equalTo: iconSlotContainer.trailingAnchor, constant: 11),
            titleStack.centerYAnchor.constraint(equalTo: topStripContainer.centerYAnchor),
            titleStack.trailingAnchor.constraint(lessThanOrEqualTo: statusPill.leadingAnchor, constant: -8),

            statusPill.trailingAnchor.constraint(equalTo: topStripContainer.trailingAnchor),
            statusPill.centerYAnchor.constraint(equalTo: topStripContainer.centerYAnchor),
            statusPill.heightAnchor.constraint(equalToConstant: 24),

            bodyStack.leadingAnchor.constraint(equalTo: cardSurface.leadingAnchor, constant: 16),
            bodyStack.trailingAnchor.constraint(equalTo: cardSurface.trailingAnchor, constant: -16),
            bodyStack.bottomAnchor.constraint(equalTo: cardSurface.bottomAnchor, constant: -15),
        ])

        addTarget(self, action: #selector(handleTouchDown), for: [.touchDown, .touchDragEnter])
        addTarget(self, action: #selector(handleTouchUp), for: [.touchDragExit, .touchCancel, .touchUpOutside])
        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
    }

    public func configure(with spec: MarcoWalletCardSpec) {
        cardId = spec.id
        accessibilityIdentifier = spec.accessibilityIdentifier
        accessibilityLabel = "\(spec.title) \(spec.statusText)"
        tapHandler = spec.onTap
        currentIsLightCard = spec.isLightCard
        currentPattern = spec.posterPattern

        let primaryInk: UIColor = spec.isLightCard
            ? UIColor(red: 0.08, green: 0.10, blue: 0.14, alpha: 1.0)
            : .white
        let secondaryInk: UIColor = spec.isLightCard
            ? UIColor(red: 0.22, green: 0.25, blue: 0.32, alpha: 0.88)
            : UIColor.white.withAlphaComponent(0.88)
        let tertiaryInk: UIColor = spec.isLightCard
            ? UIColor(red: 0.30, green: 0.34, blue: 0.42, alpha: 0.78)
            : UIColor.white.withAlphaComponent(0.76)

        gradientLayer.colors = [spec.gradientStart.cgColor, spec.gradientEnd.cgColor]
        specularTopLine.backgroundColor = spec.isLightCard
            ? UIColor.white.withAlphaComponent(0.85)
            : UIColor.white.withAlphaComponent(0.40)
        innerBorderLayer.strokeColor = spec.isLightCard
            ? UIColor.black.withAlphaComponent(0.08).cgColor
            : UIColor.white.withAlphaComponent(0.18).cgColor

        if let brand = spec.brandIcon {
            symbolBadge.isHidden = true
            let squircle: MarcoGradientSquircleView
            if let existing = brandSquircle {
                squircle = existing
            } else {
                let created = MarcoGradientSquircleView(cornerRadius: 12, iconSize: 26)
                created.translatesAutoresizingMaskIntoConstraints = false
                created.isUserInteractionEnabled = false
                iconSlotContainer.addSubview(created)
                NSLayoutConstraint.activate([
                    created.topAnchor.constraint(equalTo: iconSlotContainer.topAnchor),
                    created.leadingAnchor.constraint(equalTo: iconSlotContainer.leadingAnchor),
                    created.trailingAnchor.constraint(equalTo: iconSlotContainer.trailingAnchor),
                    created.bottomAnchor.constraint(equalTo: iconSlotContainer.bottomAnchor),
                ])
                brandSquircle = created
                squircle = created
            }
            squircle.isHidden = false
            squircle.configure(brand: brand, iconSize: 26, cornerRadius: 12)
            squircle.layer.borderWidth = 1.0
            squircle.layer.borderColor = UIColor.white.withAlphaComponent(0.32).cgColor
        } else {
            brandSquircle?.isHidden = true
            symbolBadge.isHidden = false
            symbolBadge.backgroundColor = spec.isLightCard
                ? UIColor.black.withAlphaComponent(0.08)
                : UIColor.white.withAlphaComponent(0.20)
            symbolIconView.image = MarcoSymbols.image(
                spec.symbolName,
                pointSize: 18,
                weight: .semibold,
                hierarchicalColor: primaryInk
            )
        }

        titleLabel.text = spec.title
        titleLabel.textColor = primaryInk

        let trimmedTag = spec.tag.trimmingCharacters(in: .whitespacesAndNewlines)
        tagLabel.isHidden = trimmedTag.isEmpty
        tagLabel.text = trimmedTag.isEmpty ? nil : " \(trimmedTag) "
        tagLabel.textColor = spec.isLightCard ? primaryInk : UIColor.white.withAlphaComponent(0.92)
        tagLabel.backgroundColor = spec.isLightCard
            ? UIColor.black.withAlphaComponent(0.07)
            : UIColor.white.withAlphaComponent(0.18)

        let trimmedStatus = spec.statusText.trimmingCharacters(in: .whitespacesAndNewlines)
        statusPill.isHidden = trimmedStatus.isEmpty
        statusPill.text = trimmedStatus.isEmpty ? nil : "  \(trimmedStatus)  "
        statusPill.textColor = spec.statusTint
        statusPill.backgroundColor = spec.statusBackground

        let trimmedSub = spec.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        subtitleLabel.isHidden = trimmedSub.isEmpty
        subtitleLabel.text = trimmedSub
        subtitleLabel.textColor = secondaryInk

        footerDivider.backgroundColor = spec.isLightCard
            ? UIColor.black.withAlphaComponent(0.10)
            : UIColor.white.withAlphaComponent(0.18)

        let trimmedFooter = spec.footerText.trimmingCharacters(in: .whitespacesAndNewlines)
        footerLabel.text = trimmedFooter.isEmpty ? spec.title : trimmedFooter
        footerLabel.textColor = tertiaryInk

        arrowBadge.backgroundColor = spec.isLightCard
            ? UIColor.black.withAlphaComponent(0.08)
            : UIColor.white.withAlphaComponent(0.18)
        arrowIconView.image = MarcoSymbols.image(
            "arrow.up.right",
            pointSize: 10,
            weight: .bold,
            hierarchicalColor: primaryInk
        )

        // Poster graphic motif (monogram OR watermark)
        let resolvedMonogram = (spec.monogramText?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
        if let mono = resolvedMonogram {
            monogramLabel.text = mono.uppercased()
            monogramLabel.textColor = primaryInk
            monogramLabel.isHidden = false
            watermarkView.isHidden = true
        } else {
            monogramLabel.isHidden = true
            let wmSymbol = spec.watermarkSymbolName ?? spec.symbolName
            watermarkView.image = MarcoSymbols.image(
                wmSymbol,
                pointSize: 64,
                weight: .bold,
                hierarchicalColor: primaryInk
            )
            watermarkView.isHidden = false
        }

        updateGeometricMotif(in: cardSurface.bounds)
    }

    public func setArrowHidden(_ hidden: Bool) {
        arrowBadge.isHidden = hidden
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = cardSurface.bounds
        sheenLayer.frame = cardSurface.bounds
        innerBorderLayer.frame = cardSurface.bounds
        innerBorderLayer.path = UIBezierPath(
            roundedRect: cardSurface.bounds.insetBy(dx: 0.5, dy: 0.5),
            cornerRadius: 21.5
        ).cgPath
        CATransaction.commit()

        if bounds.size != lastLayoutBounds.size, bounds.width > 1, bounds.height > 1 {
            lastLayoutBounds = bounds
            layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 22).cgPath
            updateGeometricMotif(in: cardSurface.bounds)
        }
    }

    private func updateGeometricMotif(in rect: CGRect) {
        guard rect.width > 10, rect.height > 10 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        geometricAccentLayer.frame = rect
        geometricAccentLayerSecondary.frame = rect

        let primaryFill = (currentIsLightCard ? UIColor.black : UIColor.white).withAlphaComponent(0.08).cgColor
        let secondaryFill = (currentIsLightCard ? UIColor.black : UIColor.white).withAlphaComponent(0.05).cgColor
        geometricAccentLayer.fillColor = primaryFill
        geometricAccentLayerSecondary.fillColor = secondaryFill

        switch currentPattern {
        case .editorialMonogram:
            // Crisp diagonal editorial cut in lower-right corner
            let path = UIBezierPath()
            path.move(to: CGPoint(x: rect.width * 0.58, y: rect.height))
            path.addLine(to: CGPoint(x: rect.width, y: rect.height * 0.24))
            path.addLine(to: CGPoint(x: rect.width, y: rect.height))
            path.close()
            geometricAccentLayer.path = path.cgPath

            let arc = UIBezierPath(
                ovalIn: CGRect(x: -rect.width * 0.14, y: rect.height * 0.42, width: rect.height * 0.95, height: rect.height * 0.95)
            )
            geometricAccentLayerSecondary.path = arc.cgPath

        case .diagonalRibbon:
            let ribbon = UIBezierPath()
            ribbon.move(to: CGPoint(x: rect.width * 0.44, y: 0))
            ribbon.addLine(to: CGPoint(x: rect.width * 0.72, y: 0))
            ribbon.addLine(to: CGPoint(x: rect.width * 0.52, y: rect.height))
            ribbon.addLine(to: CGPoint(x: rect.width * 0.24, y: rect.height))
            ribbon.close()
            geometricAccentLayer.path = ribbon.cgPath

            let pill = UIBezierPath(
                roundedRect: CGRect(x: rect.width * 0.74, y: rect.height * 0.34, width: rect.width * 0.34, height: rect.height * 0.42),
                cornerRadius: 24
            )
            geometricAccentLayerSecondary.path = pill.cgPath

        case .studioCircles:
            let bigOrb = UIBezierPath(
                ovalIn: CGRect(x: rect.width * 0.56, y: -rect.height * 0.22, width: rect.height * 1.15, height: rect.height * 1.15)
            )
            geometricAccentLayer.path = bigOrb.cgPath

            let smallOrb = UIBezierPath(
                ovalIn: CGRect(x: rect.width * 0.42, y: rect.height * 0.52, width: rect.height * 0.70, height: rect.height * 0.70)
            )
            geometricAccentLayerSecondary.path = smallOrb.cgPath

        case .swissGrid:
            let block = UIBezierPath(
                roundedRect: CGRect(x: rect.width * 0.66, y: rect.height * 0.18, width: rect.width * 0.42, height: rect.height * 0.58),
                cornerRadius: 18
            )
            geometricAccentLayer.path = block.cgPath

            let stripe = UIBezierPath(
                roundedRect: CGRect(x: -16, y: rect.height * 0.64, width: rect.width * 0.56, height: rect.height * 0.46),
                cornerRadius: 18
            )
            geometricAccentLayerSecondary.path = stripe.cgPath
        }
        CATransaction.commit()
    }

    @objc private func handleTouchDown() {
        isTouchTracking = true
        UIView.animate(
            withDuration: 0.16,
            delay: 0,
            options: [.curveEaseOut, .allowUserInteraction]
        ) {
            var pressed = self.restingTransform3D
            pressed = CATransform3DScale(pressed, 0.975, 0.975, 1.0)
            self.layer.transform = pressed
        }
    }

    @objc private func handleTouchUp() {
        guard isTouchTracking else { return }
        isTouchTracking = false
        UIView.animate(
            withDuration: 0.34,
            delay: 0,
            usingSpringWithDamping: 0.72,
            initialSpringVelocity: 0.5,
            options: [.allowUserInteraction]
        ) {
            self.layer.transform = self.restingTransform3D
        }
    }

    @objc private func handleTap() {
        isTouchTracking = false
        UIView.animate(
            withDuration: 0.22,
            delay: 0,
            options: [.curveEaseOut, .allowUserInteraction]
        ) {
            self.layer.transform = self.restingTransform3D
        }
        MarcoHaptics.selection()
        tapHandler?()
    }
}

// MARK: - Floating Bottom 3-Way Pill Switcher (订阅 | 直播 | 网盘)

/// Floating frosted-glass 3-way segmented pill dock anchored above the Home Indicator,
/// featuring a spring-animated sliding high-contrast solid pill matching the reference video.
public final class MarcoFloatingDeckTabBarView: UIView {
    private let shadowContainer = UIView()
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterial))
    private let activeIndicatorView = UIView()
    private let buttonsStack = UIStackView()
    private var tabButtons: [MarcoWalletHubTab: UIButton] = [:]

    public private(set) var selectedTab: MarcoWalletHubTab = .subscriptions
    public var onSelectTab: ((MarcoWalletHubTab) -> Void)?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        accessibilityIdentifier = "marco.wallet.floating_tab_bar"

        shadowContainer.translatesAutoresizingMaskIntoConstraints = false
        shadowContainer.backgroundColor = .clear
        shadowContainer.layer.shadowColor = UIColor.black.cgColor
        shadowContainer.layer.shadowRadius = 20
        shadowContainer.layer.shadowOffset = CGSize(width: 0, height: 8)
        addSubview(shadowContainer)

        blurView.translatesAutoresizingMaskIntoConstraints = false
        blurView.applyContinuousCorners(26, clipsToBounds: true)
        blurView.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        shadowContainer.addSubview(blurView)

        activeIndicatorView.applyContinuousCorners(21)
        activeIndicatorView.isUserInteractionEnabled = false
        blurView.contentView.addSubview(activeIndicatorView)

        buttonsStack.translatesAutoresizingMaskIntoConstraints = false
        buttonsStack.axis = .horizontal
        buttonsStack.alignment = .fill
        buttonsStack.distribution = .fillEqually
        buttonsStack.spacing = 4
        blurView.contentView.addSubview(buttonsStack)

        for tab in MarcoWalletHubTab.allCases {
            let btn = UIButton(type: .system)
            btn.accessibilityIdentifier = tab.accessibilityIdentifier
            btn.setTitle(tab.title, for: .normal)
            btn.titleLabel?.font = UIFont.systemFont(ofSize: 14.5, weight: .semibold)
            btn.titleLabel?.numberOfLines = 1
            btn.contentEdgeInsets = UIEdgeInsets(top: 0, left: 18, bottom: 0, right: 18)
            btn.addAction(UIAction { [weak self] _ in
                guard let self = self else { return }
                guard self.selectedTab != tab else { return }
                MarcoHaptics.selection()
                self.setSelectedTab(tab, animated: true)
                self.onSelectTab?(tab)
            }, for: .touchUpInside)
            tabButtons[tab] = btn
            buttonsStack.addArrangedSubview(btn)
        }

        NSLayoutConstraint.activate([
            shadowContainer.topAnchor.constraint(equalTo: topAnchor),
            shadowContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
            shadowContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
            shadowContainer.bottomAnchor.constraint(equalTo: bottomAnchor),
            shadowContainer.heightAnchor.constraint(equalToConstant: 52),
            shadowContainer.widthAnchor.constraint(greaterThanOrEqualToConstant: 248),

            blurView.topAnchor.constraint(equalTo: shadowContainer.topAnchor),
            blurView.leadingAnchor.constraint(equalTo: shadowContainer.leadingAnchor),
            blurView.trailingAnchor.constraint(equalTo: shadowContainer.trailingAnchor),
            blurView.bottomAnchor.constraint(equalTo: shadowContainer.bottomAnchor),

            buttonsStack.topAnchor.constraint(equalTo: blurView.contentView.topAnchor, constant: 4),
            buttonsStack.leadingAnchor.constraint(equalTo: blurView.contentView.leadingAnchor, constant: 4),
            buttonsStack.trailingAnchor.constraint(equalTo: blurView.contentView.trailingAnchor, constant: -4),
            buttonsStack.bottomAnchor.constraint(equalTo: blurView.contentView.bottomAnchor, constant: -4),
        ])

        applyColors()
    }

    public func setSelectedTab(_ tab: MarcoWalletHubTab, animated: Bool) {
        selectedTab = tab
        applyColors()
        layoutIfNeeded()
        updateIndicatorFrame(animated: animated)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        shadowContainer.layer.shadowPath = UIBezierPath(
            roundedRect: shadowContainer.bounds,
            cornerRadius: 26
        ).cgPath
        updateIndicatorFrame(animated: false)
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            applyColors()
        }
    }

    private func applyColors() {
        let isDark = traitCollection.userInterfaceStyle == .dark
        shadowContainer.layer.shadowOpacity = isDark ? 0.42 : 0.14
        blurView.applyHairlineBorder(color: MarcoColors.hairlineBorder)

        // Exact signature high-contrast monochrome pill from the reference video
        let activeFill = isDark
            ? UIColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 1.0)
            : UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)
        let activeFg = isDark
            ? UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)
            : UIColor.white
        let inactiveFg = MarcoColors.secondaryText

        activeIndicatorView.backgroundColor = activeFill

        for (tab, btn) in tabButtons {
            let isSelected = (tab == selectedTab)
            btn.setTitleColor(isSelected ? activeFg : inactiveFg, for: .normal)
            btn.titleLabel?.font = UIFont.systemFont(
                ofSize: 14.5,
                weight: isSelected ? .bold : .medium
            )
        }
    }

    private func updateIndicatorFrame(animated: Bool) {
        guard let targetBtn = tabButtons[selectedTab], targetBtn.bounds.width > 1 else { return }
        let targetFrame = buttonsStack.convert(targetBtn.frame, to: blurView.contentView)
        guard animated && !UIAccessibility.isReduceMotionEnabled else {
            activeIndicatorView.frame = targetFrame
            return
        }
        UIView.animate(
            withDuration: 0.36,
            delay: 0,
            usingSpringWithDamping: 0.80,
            initialSpringVelocity: 0.6,
            options: [.beginFromCurrentState, .allowUserInteraction]
        ) {
            self.activeIndicatorView.frame = targetFrame
        }
    }
}

// MARK: - Z-Sorted Hit-Testing Card Stage

private final class MarcoPhysicalDeckCanvasView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01 else { return nil }
        // Test subviews strictly in descending visual layer zPosition so overlapping cards
        // in Tight Deck & Fanned Stack ALWAYS dispatch taps to the visually frontmost card!
        let sorted = subviews.sorted { lhs, rhs in
            if lhs.layer.zPosition != rhs.layer.zPosition {
                return lhs.layer.zPosition > rhs.layer.zPosition
            }
            return false
        }
        for subview in sorted {
            guard !subview.isHidden, subview.alpha > 0.05 else { continue }
            let converted = convert(point, to: subview)
            if let hit = subview.hitTest(converted, with: event) {
                return hit
            }
        }
        return super.hitTest(point, with: event)
    }
}

// MARK: - Right-Edge Minimalist Vertical Index / Quick-Scrub Rail

private final class MarcoDeckIndexRailView: UIControl {
    private var dotViews: [UIView] = []
    private var itemCount: Int = 0
    private var activeIndex: Int = 0
    public var onScrubToIndex: ((Int) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        isExclusiveTouch = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(count: Int, activeIndex: Int) {
        let clampedCount = max(0, count)
        isHidden = clampedCount < 3
        if clampedCount != itemCount {
            itemCount = clampedCount
            for dot in dotViews { dot.removeFromSuperview() }
            dotViews.removeAll()
            let visibleDots = min(clampedCount, 14)
            for _ in 0..<visibleDots {
                let dot = UIView()
                dot.isUserInteractionEnabled = false
                addSubview(dot)
                dotViews.append(dot)
            }
            setNeedsLayout()
        }
        updateActiveIndex(activeIndex)
    }

    func updateActiveIndex(_ index: Int) {
        guard itemCount > 0, !dotViews.isEmpty else { return }
        let clamped = max(0, min(itemCount - 1, index))
        activeIndex = clamped
        let mappedDot: Int
        if itemCount <= dotViews.count {
            mappedDot = clamped
        } else {
            let ratio = Double(clamped) / Double(max(1, itemCount - 1))
            mappedDot = Int(round(ratio * Double(dotViews.count - 1)))
        }
        for (idx, dot) in dotViews.enumerated() {
            let isActive = idx == mappedDot
            dot.backgroundColor = isActive
                ? MarcoColors.primaryText
                : MarcoColors.tertiaryText.withAlphaComponent(0.38)
            dot.transform = isActive
                ? CGAffineTransform(scaleX: 1.45, y: 1.45)
                : .identity
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !dotViews.isEmpty else { return }
        let spacing: CGFloat = 11
        let dotSize: CGFloat = 4
        let totalH = CGFloat(dotViews.count - 1) * spacing + dotSize
        let startY = (bounds.height - totalH) * 0.5
        let cx = bounds.width * 0.5
        for (idx, dot) in dotViews.enumerated() {
            let y = startY + CGFloat(idx) * spacing
            dot.bounds = CGRect(x: 0, y: 0, width: dotSize, height: dotSize)
            dot.center = CGPoint(x: cx, y: y + dotSize * 0.5)
            dot.layer.cornerRadius = dotSize * 0.5
        }
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        handleTouch(touch)
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        handleTouch(touch)
        return true
    }

    private func handleTouch(_ touch: UITouch) {
        guard itemCount > 1, !dotViews.isEmpty else { return }
        let y = touch.location(in: self).y
        let firstY = dotViews.first?.center.y ?? 0
        let lastY = dotViews.last?.center.y ?? bounds.height
        let span = max(1.0, lastY - firstY)
        let frac = max(0.0, min(1.0, (y - firstY) / span))
        let targetIdx = Int(round(frac * CGFloat(itemCount - 1)))
        if targetIdx != activeIndex {
            MarcoHaptics.selection()
            updateActiveIndex(targetIdx)
            onScrubToIndex?(targetIdx)
        }
    }
}

// MARK: - Full-Canvas Interactive Physical Card Deck (Pinch-to-Zoom + Shared-Element Detail Dock)

/// Interactive full-canvas physical card deck inspired by tactile business-card / Apple Wallet motion:
/// - **Two-finger pinch-to-zoom (`UIPinchGestureRecognizer`)** smoothly interpolates spacing across
///   `紧凑叠堆 -> 错落叠堆 -> 景深翻页 -> 舒展列表` with elastic inertia, 3D perspective depth, and haptic detents.
/// - **Tap any card** to smoothly glide & dock that exact card to the top of the screen below a circular `<` button,
///   revealing its full interactive detail controls with zero jarring modal cut.
/// - **Tap `<`, swipe down on the docked card, or tap blank canvas** to spring the card cleanly back into its exact slot.
public final class MarcoWalletCardStackView: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    // Legacy properties retained for source compatibility
    public var collapsedPeekHeight: CGFloat = 54
    public var frontCardHeight: CGFloat = 198
    public var fannedCardSpacing: CGFloat = 14

    /// Top & bottom breathing insets inside the full-canvas scroll viewport (e.g. room for floating 3-way pills).
    public var deckTopInset: CGFloat = 10 {
        didSet { layoutDeckCards(animated: false) }
    }
    public var deckBottomInset: CGFloat = 96 {
        didSet { layoutDeckCards(animated: false) }
    }

    /// Host view covering the full screen (typically `viewController.view`) where the seamless
    /// shared-element docked card detail stage mounts. Falls back to `self` if nil.
    public weak var floatingStageHostView: UIView?

    /// Fired whenever pinch-to-zoom or preset changes the active spacing mode / progress.
    public var onSpacingModeChanged: ((MarcoDeckSpacingMode, Double) -> Void)?

    /// Fired when a card smoothly expands into the docked detail view (`true`) or returns to the deck (`false`).
    public var onCardExpansionChanged: ((Bool, String?) -> Void)?

    /// Current continuous pinch spacing progress ∈ [0.0, 1.0]. Default: `.fannedStack` (0.44).
    public private(set) var spacingProgress: Double = MarcoPhysicalDeckPhysics.defaultSpacingProgress

    public var currentSpacingMode: MarcoDeckSpacingMode {
        MarcoPhysicalDeckPhysics.mode(for: spacingProgress)
    }

    /// Legacy compatibility property (`true` when spaced out to flat gallery list).
    public var isFanned: Bool {
        currentSpacingMode == .spacedGallery
    }

    /// Currently docked/expanded card ID, or `nil` when browsing the deck.
    public private(set) var liftedCardId: String?

    // Testing inspection hooks
    public var cardCountForTesting: Int { specs.count }
    public var isFloatingCardVisibleForTesting: Bool { activeDetailOverlay != nil }
    public var liftedCardIdForTesting: String? { liftedCardId }
    public var spacingProgressForTesting: Double { spacingProgress }
    public var activeSpacingModeForTesting: MarcoDeckSpacingMode { currentSpacingMode }
    public var cardViewportCenterYsForTesting: [CGFloat] {
        cardViews.map { $0.center.y - scrollView.contentOffset.y }
    }
    public var cardTransformsForTesting: [CATransform3D] {
        cardViews.map(\.layer.transform)
    }

    // Core canvas views
    private let scrollView = UIScrollView()
    private let canvasView = MarcoPhysicalDeckCanvasView()
    private let indexRail = MarcoDeckIndexRailView()

    // Ephemeral pinch HUD pill (floats cleanly at top-center while pinching)
    private let pinchHudPill = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterial))
    private let pinchHudIcon = UIImageView()
    private let pinchHudLabel = UILabel()
    private var pinchHudHideWorkItem: DispatchWorkItem?

    // Pinch gesture state
    private lazy var pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
    private var pinchStartProgress: Double = MarcoPhysicalDeckPhysics.defaultSpacingProgress
    private var pinchAnchorViewportY: Double = 240.0
    private var lastHapticMode: MarcoDeckSpacingMode = .fannedStack

    // Backing cards & empty state
    private var specs: [MarcoWalletCardSpec] = []
    private var cardViews: [MarcoWalletCardView] = []
    private var lastPoses: [MarcoPhysicalDeckCardPose] = []
    private var emptyCardView: UIControl?
    private var emptyTapHandler: (() -> Void)?
    private var lastViewportSize: CGSize = .zero

    // Seamless Shared-Element Docked Detail Stage
    private var activeDetailOverlay: DockedCardDetailOverlayView?
    private weak var activeLiftedSourceCard: MarcoWalletCardView?
    private var activePutBackCallback: (() -> Void)?
    private var activeDetailStageHost: UIView?
    private var isTransitioningDetail = false

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        clipsToBounds = false

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.backgroundColor = .clear
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.clipsToBounds = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delegate = self
        addSubview(scrollView)

        canvasView.backgroundColor = .clear
        canvasView.clipsToBounds = false
        scrollView.addSubview(canvasView)

        indexRail.accessibilityIdentifier = "marco.wallet.deck.index_rail"
        indexRail.onScrubToIndex = { [weak self] idx in
            self?.scrollToCard(at: idx, animated: false)
        }
        addSubview(indexRail)

        // Ephemeral Pinch Mode HUD Pill
        pinchHudPill.translatesAutoresizingMaskIntoConstraints = false
        pinchHudPill.applyContinuousCorners(16, clipsToBounds: true)
        pinchHudPill.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        pinchHudPill.alpha = 0
        pinchHudPill.isUserInteractionEnabled = false
        addSubview(pinchHudPill)

        let hudStack = UIStackView()
        hudStack.translatesAutoresizingMaskIntoConstraints = false
        hudStack.axis = .horizontal
        hudStack.alignment = .center
        hudStack.spacing = 6
        pinchHudPill.contentView.addSubview(hudStack)

        pinchHudIcon.contentMode = .scaleAspectFit
        pinchHudLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        pinchHudLabel.textColor = MarcoColors.primaryText

        hudStack.addArrangedSubview(pinchHudIcon)
        hudStack.addArrangedSubview(pinchHudLabel)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            indexRail.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            indexRail.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -24),
            indexRail.widthAnchor.constraint(equalToConstant: 20),
            indexRail.heightAnchor.constraint(equalToConstant: 196),

            pinchHudPill.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            pinchHudPill.centerXAnchor.constraint(equalTo: centerXAnchor),
            pinchHudPill.heightAnchor.constraint(equalToConstant: 32),

            hudStack.topAnchor.constraint(equalTo: pinchHudPill.contentView.topAnchor, constant: 6),
            hudStack.leadingAnchor.constraint(equalTo: pinchHudPill.contentView.leadingAnchor, constant: 12),
            hudStack.trailingAnchor.constraint(equalTo: pinchHudPill.contentView.trailingAnchor, constant: -12),
            hudStack.bottomAnchor.constraint(equalTo: pinchHudPill.contentView.bottomAnchor, constant: -6),
        ])

        pinchGesture.delegate = self
        addGestureRecognizer(pinchGesture)
    }

    // MARK: - Public Data & Spacing API

    public func setCards(
        _ newSpecs: [MarcoWalletCardSpec],
        emptyState: (icon: String, title: String, subtitle: String, onTap: (() -> Void)?)? = nil,
        animatedTransition: Bool = false
    ) {
        // Keep active docked detail alive and live-updated if its card still exists
        if let activeId = liftedCardId {
            if let updatedSpec = newSpecs.first(where: { $0.id == activeId }) {
                activeDetailOverlay?.updateHeader(with: updatedSpec)
            } else {
                putBackLiftedCard(animated: false)
            }
        }

        specs = newSpecs

        for view in cardViews {
            view.removeFromSuperview()
        }
        cardViews.removeAll()
        emptyCardView?.removeFromSuperview()
        emptyCardView = nil
        emptyTapHandler = nil

        if newSpecs.isEmpty {
            indexRail.configure(count: 0, activeIndex: 0)
            if let empty = emptyState {
                buildEmptyStateCard(
                    icon: empty.icon,
                    title: empty.title,
                    subtitle: empty.subtitle,
                    onTap: empty.onTap
                )
            }
            scrollView.setContentOffset(.zero, animated: false)
            layoutDeckCards(animated: false)
            return
        }

        for spec in newSpecs {
            let card = MarcoWalletCardView()
            let wrappedSpec = MarcoWalletCardSpec(
                id: spec.id,
                title: spec.title,
                tag: spec.tag,
                subtitle: spec.subtitle,
                footerText: spec.footerText,
                statusText: spec.statusText,
                statusTint: spec.statusTint,
                statusBackground: spec.statusBackground,
                gradientStart: spec.gradientStart,
                gradientEnd: spec.gradientEnd,
                isLightCard: spec.isLightCard,
                symbolName: spec.symbolName,
                brandIcon: spec.brandIcon,
                watermarkSymbolName: spec.watermarkSymbolName,
                monogramText: spec.monogramText,
                posterPattern: spec.posterPattern,
                detailTitle: spec.detailTitle,
                detailSubtitle: spec.detailSubtitle,
                quickActions: spec.quickActions,
                accessibilityIdentifier: spec.accessibilityIdentifier,
                expandedBodyBuilder: spec.expandedBodyBuilder,
                onPutBack: spec.onPutBack,
                onTap: { [weak self] in
                    self?.handleCardTapped(specId: spec.id)
                }
            )
            card.configure(with: wrappedSpec)
            if spec.id == liftedCardId {
                activeLiftedSourceCard = card
                card.alpha = 0
            }
            canvasView.addSubview(card)
            cardViews.append(card)
        }

        indexRail.configure(count: newSpecs.count, activeIndex: 0)

        if animatedTransition && !UIAccessibility.isReduceMotionEnabled {
            for (idx, card) in cardViews.enumerated() where card.cardId != liftedCardId {
                card.alpha = 0
                card.layer.transform = CATransform3DMakeTranslation(0, 26 + CGFloat(min(idx, 5)) * 8, 0)
            }
            layoutDeckCards(animated: false)
            UIView.animate(
                withDuration: 0.44,
                delay: 0,
                usingSpringWithDamping: 0.84,
                initialSpringVelocity: 0.5,
                options: [.allowUserInteraction, .beginFromCurrentState]
            ) {
                self.applyComputedPosesToCards()
            }
        } else {
            layoutDeckCards(animated: false)
        }
    }

    public func resetScrollToTop(animated: Bool = false) {
        scrollView.setContentOffset(.zero, animated: animated)
        layoutDeckCards(animated: animated)
    }

    public func setSpacingMode(_ mode: MarcoDeckSpacingMode, animated: Bool, showHud: Bool = false) {
        setSpacingProgress(mode.presetProgress, animated: animated, showHud: showHud)
    }

    public func setSpacingProgress(_ progress: Double, animated: Bool, showHud: Bool = false) {
        let clamped = MarcoPhysicalDeckPhysics.clamp(progress, min: 0.0, max: 1.0)
        let oldProgress = spacingProgress
        let oldMode = currentSpacingMode
        spacingProgress = clamped
        let newMode = currentSpacingMode

        let vh = Double(max(bounds.height, 480))
        let cardSize = resolvedCardSize()
        let adjustedOffset = MarcoPhysicalDeckPhysics.adjustedScrollOffsetForPinch(
            oldProgress: oldProgress,
            newProgress: clamped,
            oldOffset: Double(scrollView.contentOffset.y),
            cardCount: specs.count,
            cardHeight: Double(cardSize.height),
            viewportHeight: vh,
            topInset: Double(deckTopInset),
            bottomInset: Double(deckBottomInset),
            anchorViewportY: vh * 0.45
        )
        scrollView.setContentOffset(CGPoint(x: 0, y: CGFloat(adjustedOffset)), animated: false)

        if oldMode != newMode {
            lastHapticMode = newMode
            onSpacingModeChanged?(newMode, clamped)
        }
        if showHud {
            showPinchHud(for: newMode, autoHide: true)
        }
        layoutDeckCards(animated: animated)
    }

    /// Legacy compatibility API: `true` expands to `.spacedGallery`, `false` returns to `.fannedStack`.
    public func setFanned(_ fanned: Bool, animated: Bool) {
        setSpacingMode(fanned ? .spacedGallery : .fannedStack, animated: animated, showHud: false)
    }

    public func scrollToCard(at index: Int, animated: Bool) {
        guard !specs.isEmpty else { return }
        let clampedIdx = max(0, min(specs.count - 1, index))
        let cardSize = resolvedCardSize()
        let vh = Double(max(bounds.height, 480))
        let stride = MarcoPhysicalDeckPhysics.scrollStride(for: spacingProgress, cardHeight: Double(cardSize.height))
        let contentH = MarcoPhysicalDeckPhysics.contentHeight(
            cardCount: specs.count,
            spacingProgress: spacingProgress,
            cardHeight: Double(cardSize.height),
            viewportHeight: vh,
            topInset: Double(deckTopInset),
            bottomInset: Double(deckBottomInset)
        )
        let maxOffset = max(0.0, contentH - vh)
        let targetY = MarcoPhysicalDeckPhysics.clamp(Double(clampedIdx) * stride, min: 0.0, max: maxOffset)
        scrollView.setContentOffset(CGPoint(x: 0, y: CGFloat(targetY)), animated: animated)
        if !animated {
            layoutDeckCards(animated: false)
        }
    }

    /// Programmatically dock & expand a card by ID into the seamless shared-element detail stage.
    @discardableResult
    public func liftCard(withId id: String, animated: Bool) -> Bool {
        guard let idx = specs.firstIndex(where: { $0.id == id }),
              idx < cardViews.count
        else {
            return false
        }
        let spec = specs[idx]
        guard spec.expandedBodyBuilder != nil else {
            spec.onTap()
            return false
        }
        presentDockedDetail(for: spec, sourceCard: cardViews[idx], animated: animated)
        return true
    }

    /// Smoothly springs any docked detail card back into its exact physical slot in the deck.
    public func putBackLiftedCard(animated: Bool, completion: (() -> Void)? = nil) {
        guard let overlay = activeDetailOverlay else {
            completion?()
            return
        }
        guard !isTransitioningDetail else { return }
        isTransitioningDetail = true

        let sourceCard = activeLiftedSourceCard
        let putBackCallback = activePutBackCallback
        let host = activeDetailStageHost ?? resolvedStageHost()

        // Ensure deck layout is fresh before computing return target
        layoutDeckCards(animated: false)

        let finishPutBack = { [weak self] in
            guard let self = self else { return }
            overlay.removeFromSuperview()
            sourceCard?.alpha = 1.0
            for card in self.cardViews where card !== sourceCard {
                card.alpha = self.poseAlpha(forCardId: card.cardId)
            }
            self.indexRail.alpha = 1.0
            self.activeDetailOverlay = nil
            self.activeLiftedSourceCard = nil
            self.activePutBackCallback = nil
            self.activeDetailStageHost = nil
            self.liftedCardId = nil
            self.isTransitioningDetail = false
            self.onCardExpansionChanged?(false, nil)
            putBackCallback?()
            completion?()
        }

        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        guard animated && !reduceMotion, let sourceCard = sourceCard, sourceCard.window != nil, host.bounds.width > 1 else {
            finishPutBack()
            return
        }

        // Convert exact target card center & size in host coordinates
        let targetCenterInHost = canvasView.convert(sourceCard.center, to: host)
        let targetSize = sourceCard.bounds.size
        let targetTransform = sourceCard.restingTransform3D

        overlay.prepareForDismissAnimation()

        UIView.animate(
            withDuration: 0.20,
            delay: 0,
            options: [.curveEaseIn, .allowUserInteraction]
        ) {
            overlay.animateDetailChromeOut()
        }

        UIView.animate(
            withDuration: 0.44,
            delay: 0,
            usingSpringWithDamping: 0.85,
            initialSpringVelocity: 0.45,
            options: [.allowUserInteraction, .beginFromCurrentState]
        ) {
            overlay.morphHeroCard(
                toCenter: targetCenterInHost,
                size: targetSize,
                transform3D: targetTransform
            )
            overlay.backgroundView.alpha = 0.0
            for card in self.cardViews where card !== sourceCard {
                card.alpha = self.poseAlpha(forCardId: card.cardId)
            }
            self.indexRail.alpha = 1.0
        } completion: { _ in
            finishPutBack()
        }
    }

    public func tapBlankSpaceToPutBackForTesting(animated: Bool = false) {
        putBackLiftedCard(animated: animated)
    }

    public func refreshFloatingCardLayout(animated: Bool = true) {
        activeDetailOverlay?.refreshDetailContentLayout(animated: animated)
    }

    // MARK: - Pinch-to-Zoom Physics Gesture

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        guard activeDetailOverlay == nil, specs.count >= 2 else { return }
        switch recognizer.state {
        case .began:
            pinchStartProgress = spacingProgress
            lastHapticMode = currentSpacingMode
            pinchAnchorViewportY = Double(recognizer.location(in: self).y)
            showPinchHud(for: currentSpacingMode, autoHide: false)

        case .changed:
            // Natural logarithmic scale mapping so pinching in (0.5x) and pinching out (2.0x) feel symmetric
            let scale = max(0.25, min(3.5, Double(recognizer.scale)))
            let delta = log2(scale) * 0.48
            let nextProgress = MarcoPhysicalDeckPhysics.clamp(pinchStartProgress + delta, min: 0.0, max: 1.0)
            let oldProgress = spacingProgress
            spacingProgress = nextProgress

            let cardSize = resolvedCardSize()
            let vh = Double(max(bounds.height, 480))
            let adjustedOffset = MarcoPhysicalDeckPhysics.adjustedScrollOffsetForPinch(
                oldProgress: oldProgress,
                newProgress: nextProgress,
                oldOffset: Double(scrollView.contentOffset.y),
                cardCount: specs.count,
                cardHeight: Double(cardSize.height),
                viewportHeight: vh,
                topInset: Double(deckTopInset),
                bottomInset: Double(deckBottomInset),
                anchorViewportY: pinchAnchorViewportY
            )
            scrollView.setContentOffset(CGPoint(x: 0, y: CGFloat(adjustedOffset)), animated: false)
            layoutDeckCards(animated: false)

            let mode = currentSpacingMode
            if mode != lastHapticMode {
                lastHapticMode = mode
                MarcoHaptics.selection()
                onSpacingModeChanged?(mode, nextProgress)
            }
            showPinchHud(for: mode, autoHide: false)

        case .ended, .cancelled, .failed:
            // Soft magnetic snap only near the very tight / very wide ends; keep continuous custom spacing elsewhere
            var settled = spacingProgress
            if settled < 0.14 {
                settled = MarcoDeckSpacingMode.tightDeck.presetProgress
            } else if settled > 0.88 {
                settled = MarcoDeckSpacingMode.spacedGallery.presetProgress
            }
            if abs(settled - spacingProgress) > 0.005 {
                setSpacingProgress(settled, animated: true, showHud: true)
            } else {
                showPinchHud(for: currentSpacingMode, autoHide: true)
            }
            onSpacingModeChanged?(currentSpacingMode, spacingProgress)

        default:
            break
        }
    }

    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        if gestureRecognizer === pinchGesture && otherGestureRecognizer === scrollView.panGestureRecognizer {
            return true
        }
        return false
    }

    private func showPinchHud(for mode: MarcoDeckSpacingMode, autoHide: Bool) {
        pinchHudHideWorkItem?.cancel()
        pinchHudIcon.image = MarcoSymbols.image(
            mode.symbolName,
            pointSize: 13,
            weight: .semibold,
            hierarchicalColor: MarcoColors.primaryText
        )
        pinchHudLabel.text = mode.displayTitle
        if pinchHudPill.alpha < 0.99 {
            UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                self.pinchHudPill.alpha = 1.0
            }
        }
        if autoHide {
            let item = DispatchWorkItem { [weak self] in
                UIView.animate(withDuration: 0.28, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState]) {
                    self?.pinchHudPill.alpha = 0.0
                }
            }
            pinchHudHideWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: item)
        }
    }

    // MARK: - Layout & Real-Time Scroll Physics

    public override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != lastViewportSize {
            lastViewportSize = bounds.size
            layoutDeckCards(animated: false)
        }
        if let overlay = activeDetailOverlay, let host = activeDetailStageHost {
            overlay.frame = host.bounds
        }
    }

    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        applyComputedPosesToCards()
    }

    private func resolvedCardSize() -> CGSize {
        let hostW = bounds.width > 1 ? bounds.width : max(UIScreen.main.bounds.width, 375)
        let cardW = min(max(hostW - 40, 260), 460)
        // Classic horizontal business-card / studio-poster proportion (~1.68:1)
        let cardH = max(184, min(224, round(cardW * 0.57)))
        return CGSize(width: cardW, height: cardH)
    }

    private func layoutDeckCards(animated: Bool) {
        let hostW = bounds.width > 1 ? bounds.width : max(UIScreen.main.bounds.width, 375)
        let hostH = bounds.height > 1 ? bounds.height : max(UIScreen.main.bounds.height - 200, 520)
        let cardSize = resolvedCardSize()

        let contentH = CGFloat(
            MarcoPhysicalDeckPhysics.contentHeight(
                cardCount: specs.count,
                spacingProgress: spacingProgress,
                cardHeight: Double(cardSize.height),
                viewportHeight: Double(hostH),
                topInset: Double(deckTopInset),
                bottomInset: Double(deckBottomInset)
            )
        )
        if abs(scrollView.contentSize.height - contentH) > 0.5 || abs(scrollView.contentSize.width - hostW) > 0.5 {
            scrollView.contentSize = CGSize(width: hostW, height: contentH)
        }
        canvasView.frame = CGRect(x: 0, y: 0, width: hostW, height: max(contentH, hostH))

        if let emptyCard = emptyCardView {
            let emptyW = min(max(hostW - 40, 260), 440)
            let emptyH: CGFloat = 196
            emptyCard.frame = CGRect(
                x: (hostW - emptyW) * 0.5,
                y: deckTopInset + 24,
                width: emptyW,
                height: emptyH
            )
            return
        }

        let applyBlock = {
            self.applyComputedPosesToCards()
        }

        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.42,
                delay: 0,
                usingSpringWithDamping: 0.84,
                initialSpringVelocity: 0.45,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: applyBlock
            )
        } else {
            applyBlock()
        }
    }

    private func applyComputedPosesToCards() {
        guard !cardViews.isEmpty else { return }
        let hostW = bounds.width > 1 ? bounds.width : max(UIScreen.main.bounds.width, 375)
        let hostH = bounds.height > 1 ? bounds.height : max(UIScreen.main.bounds.height - 200, 520)
        let cardSize = resolvedCardSize()
        let scrollY = Double(scrollView.contentOffset.y)
        let isDark = traitCollection.userInterfaceStyle == .dark

        let poses = MarcoPhysicalDeckPhysics.layoutCards(
            cardCount: cardViews.count,
            spacingProgress: spacingProgress,
            scrollOffset: scrollY,
            cardHeight: Double(cardSize.height),
            viewportHeight: Double(hostH),
            topInset: Double(deckTopInset),
            bottomInset: Double(deckBottomInset)
        )
        lastPoses = poses

        var focalIdx = 0
        for (idx, card) in cardViews.enumerated() where idx < poses.count {
            let pose = poses[idx]
            if pose.isFocal { focalIdx = idx }

            let needsLayout = card.bounds.size != cardSize
            if needsLayout {
                card.bounds = CGRect(origin: .zero, size: cardSize)
                card.layoutIfNeeded()
            }

            // Place in scroll content coordinates so the card tracks scroll smoothly
            let contentCenterY = CGFloat(scrollY + pose.viewportCenterY)
            card.center = CGPoint(x: hostW * 0.5, y: contentCenterY)

            var t = CATransform3DIdentity
            t.m34 = -1.0 / 920.0
            if abs(pose.rotationXRadians) > 0.0005 {
                t = CATransform3DRotate(t, CGFloat(pose.rotationXRadians), 1.0, 0.0, 0.0)
            }
            if abs(pose.scale - 1.0) > 0.0005 {
                t = CATransform3DScale(t, CGFloat(pose.scale), CGFloat(pose.scale), 1.0)
            }
            card.restingTransform3D = t
            card.layer.transform = t
            card.layer.zPosition = CGFloat(pose.zPosition)
            let shadowMultiplier: Float = isDark ? 1.65 : 1.0
            card.layer.shadowOpacity = min(0.48, Float(pose.shadowOpacity) * shadowMultiplier)

            if activeDetailOverlay != nil {
                card.alpha = 0
            } else {
                card.alpha = CGFloat(pose.alpha)
            }
        }

        indexRail.updateActiveIndex(focalIdx)
    }

    private func poseAlpha(forCardId id: String) -> CGFloat {
        guard let idx = specs.firstIndex(where: { $0.id == id }), idx < lastPoses.count else {
            return 1.0
        }
        return CGFloat(lastPoses[idx].alpha)
    }

    // MARK: - Seamless Shared-Element Card Tap -> Top-Docked Detail Stage

    private func handleCardTapped(specId: String) {
        guard let idx = specs.firstIndex(where: { $0.id == specId }),
              idx < cardViews.count
        else {
            return
        }
        let spec = specs[idx]
        guard spec.expandedBodyBuilder != nil else {
            spec.onTap()
            return
        }
        presentDockedDetail(for: spec, sourceCard: cardViews[idx], animated: true)
    }

    private func resolvedStageHost() -> UIView {
        if let custom = floatingStageHostView, custom.bounds.width > 1, custom.bounds.height > 1 {
            return custom
        }
        var ancestor: UIView? = superview
        var deepestValid: UIView = self
        while let current = ancestor {
            if current.bounds.width > 1, current.bounds.height > 1 {
                deepestValid = current
            }
            if current is UIWindow { break }
            ancestor = current.superview
        }
        return deepestValid
    }

    private func presentDockedDetail(
        for spec: MarcoWalletCardSpec,
        sourceCard: MarcoWalletCardView,
        animated: Bool
    ) {
        guard !isTransitioningDetail else { return }
        if liftedCardId == spec.id, activeDetailOverlay != nil { return }
        if activeDetailOverlay != nil {
            putBackLiftedCard(animated: false)
        }
        guard let bodyBuilder = spec.expandedBodyBuilder else { return }

        isTransitioningDetail = true
        spec.onTap()

        let host = resolvedStageHost()
        host.layoutIfNeeded()
        layoutDeckCards(animated: false)

        let bodyView = bodyBuilder()
        let cardSize = sourceCard.bounds.width > 10 ? sourceCard.bounds.size : resolvedCardSize()
        let startCenterInHost = (sourceCard.superview != nil && host.bounds.width > 1)
            ? canvasView.convert(sourceCard.center, to: host)
            : CGPoint(x: host.bounds.midX, y: host.bounds.midY)
        let startTransform = sourceCard.restingTransform3D

        let overlay = DockedCardDetailOverlayView(
            spec: spec,
            bodyView: bodyView,
            cardSize: cardSize,
            onDismissRequested: { [weak self] in
                self?.putBackLiftedCard(animated: true)
            }
        )
        overlay.frame = host.bounds
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(overlay)
        overlay.layoutIfNeeded()

        activeDetailOverlay = overlay
        activeLiftedSourceCard = sourceCard
        activePutBackCallback = spec.onPutBack
        activeDetailStageHost = host
        liftedCardId = spec.id
        onCardExpansionChanged?(true, spec.id)

        sourceCard.alpha = 0
        let reduceMotion = UIAccessibility.isReduceMotionEnabled

        guard animated && !reduceMotion && host.bounds.width > 1 else {
            for card in cardViews { card.alpha = 0 }
            indexRail.alpha = 0
            overlay.snapToPresentedState()
            isTransitioningDetail = false
            return
        }

        // Start from the exact physical deck card position & 3D tilt, then spring-dock cleanly to the top!
        overlay.prepareForPresentAnimation(
            startCenter: startCenterInHost,
            startSize: cardSize,
            startTransform3D: startTransform
        )

        UIView.animate(
            withDuration: 0.48,
            delay: 0,
            usingSpringWithDamping: 0.84,
            initialSpringVelocity: 0.55,
            options: [.allowUserInteraction, .beginFromCurrentState]
        ) {
            overlay.animateHeroCardToDockedState()
            overlay.backgroundView.alpha = 1.0
            for card in self.cardViews where card !== sourceCard {
                card.alpha = 0.0
            }
            self.indexRail.alpha = 0.0
        } completion: { [weak self] _ in
            self?.isTransitioningDetail = false
        }

        UIView.animate(
            withDuration: 0.36,
            delay: 0.08,
            usingSpringWithDamping: 0.88,
            initialSpringVelocity: 0.4,
            options: [.allowUserInteraction]
        ) {
            overlay.animateDetailChromeIn()
        }
    }

    // MARK: - Empty State Studio Pass Card

    private func buildEmptyStateCard(
        icon: String,
        title: String,
        subtitle: String,
        onTap: (() -> Void)?
    ) {
        emptyTapHandler = onTap
        let card = UIControl()
        card.backgroundColor = MarcoColors.cardSurface
        card.applyContinuousCorners(22)
        card.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        if onTap != nil {
            card.addTarget(self, action: #selector(handleEmptyCardTap), for: .touchUpInside)
        }

        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 10
        stack.isUserInteractionEnabled = false
        card.addSubview(stack)

        let iconWrap = UIView()
        iconWrap.translatesAutoresizingMaskIntoConstraints = false
        iconWrap.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.12)
        iconWrap.applyContinuousCorners(16)
        iconWrap.widthAnchor.constraint(equalToConstant: 48).isActive = true
        iconWrap.heightAnchor.constraint(equalToConstant: 48).isActive = true

        let iconView = UIImageView(image: MarcoSymbols.image(
            icon,
            pointSize: 22,
            weight: .semibold,
            hierarchicalColor: MarcoColors.accentTint
        ))
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconWrap.addSubview(iconView)
        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: iconWrap.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconWrap.centerYAnchor),
        ])

        let titleLbl = UILabel()
        titleLbl.text = title
        titleLbl.font = UIFont.systemFont(ofSize: 16.5, weight: .bold)
        titleLbl.textColor = MarcoColors.primaryText
        titleLbl.textAlignment = .center

        let subLbl = UILabel()
        subLbl.text = subtitle
        subLbl.font = MarcoTypography.caption
        subLbl.textColor = MarcoColors.secondaryText
        subLbl.textAlignment = .center
        subLbl.numberOfLines = 3

        stack.addArrangedSubview(iconWrap)
        stack.addArrangedSubview(titleLbl)
        stack.addArrangedSubview(subLbl)

        if onTap != nil {
            let cta = UILabel()
            cta.text = "  + 立即添加  "
            cta.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
            cta.textColor = MarcoColors.accentTint
            cta.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.12)
            cta.applyContinuousCorners(12)
            cta.heightAnchor.constraint(equalToConstant: 26).isActive = true
            stack.addArrangedSubview(cta)
        }

        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -22),
        ])

        canvasView.addSubview(card)
        emptyCardView = card
    }

    @objc private func handleEmptyCardTap() {
        MarcoHaptics.selection()
        emptyTapHandler?()
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            emptyCardView?.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            pinchHudPill.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            applyComputedPosesToCards()
        }
    }
}

// MARK: - Seamless Top-Docked Shared-Element Detail Stage (Exact Match to Reference Detail View)

private final class DockedCardDetailOverlayView: UIView, UIGestureRecognizerDelegate {
    let backgroundView = UIView()
    private let scrollView = UIScrollView()
    private let backButton = UIButton(type: .system)
    private let heroCardView = MarcoWalletCardView()
    private let detailContentContainer = UIView()
    private let detailStack = UIStackView()
    private let identityTitleLabel = UILabel()
    private let identitySubtitleLabel = UILabel()
    private var quickActionsRow: MarcoWalletQuickActionTilesRow?
    private let customBodyContainer = UIView()
    private let dismissPanGesture = UIPanGestureRecognizer()

    private let cardSize: CGSize
    private let onDismissRequested: () -> Void
    private var isCustomPanning = false

    private var heroTopAnchorConstraint: NSLayoutConstraint?
    private var heroCenterXConstraint: NSLayoutConstraint?
    private var heroWidthConstraint: NSLayoutConstraint?
    private var heroHeightConstraint: NSLayoutConstraint?
    private var detailTopConstraint: NSLayoutConstraint?

    init(
        spec: MarcoWalletCardSpec,
        bodyView: UIView,
        cardSize: CGSize,
        onDismissRequested: @escaping () -> Void
    ) {
        self.cardSize = cardSize
        self.onDismissRequested = onDismissRequested
        super.init(frame: .zero)
        setup(spec: spec, bodyView: bodyView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup(spec: MarcoWalletCardSpec, bodyView: UIView) {
        backgroundColor = .clear
        accessibilityIdentifier = "marco.wallet.floating_card_overlay"

        backgroundView.translatesAutoresizingMaskIntoConstraints = false
        backgroundView.backgroundColor = MarcoColors.canvasBackground
        addSubview(backgroundView)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.backgroundColor = .clear
        scrollView.alwaysBounceVertical = true
        scrollView.showsVerticalScrollIndicator = false
        scrollView.clipsToBounds = false
        scrollView.keyboardDismissMode = .interactive
        addSubview(scrollView)

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(handleDetailKeyboardFrame(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleDetailKeyboardHide(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)

        let tapBlank = UITapGestureRecognizer(target: self, action: #selector(handleBlankBackgroundTap(_:)))
        tapBlank.cancelsTouchesInView = false
        tapBlank.delegate = self
        scrollView.addGestureRecognizer(tapBlank)

        // Circular floating '<' back button matching reference video top-left
        backButton.translatesAutoresizingMaskIntoConstraints = false
        backButton.accessibilityIdentifier = "marco.wallet.detail.back_button"
        backButton.accessibilityLabel = "返回卡包"
        backButton.setImage(
            MarcoSymbols.image("chevron.left", pointSize: 15, weight: .bold, hierarchicalColor: MarcoColors.primaryText),
            for: .normal
        )
        backButton.backgroundColor = MarcoColors.cardSurface
        backButton.applyContinuousCorners(19)
        backButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        backButton.layer.shadowColor = UIColor.black.cgColor
        backButton.layer.shadowOpacity = 0.08
        backButton.layer.shadowRadius = 8
        backButton.layer.shadowOffset = CGSize(width: 0, height: 3)
        backButton.addTarget(self, action: #selector(handleBackTapped), for: .touchUpInside)
        addSubview(backButton)

        // Shared-element Hero Card docked cleanly at top of the scroll canvas
        heroCardView.translatesAutoresizingMaskIntoConstraints = false
        heroCardView.isUserInteractionEnabled = true
        configureHeroCard(with: spec)
        scrollView.addSubview(heroCardView)

        dismissPanGesture.addTarget(self, action: #selector(handleHeroPan(_:)))
        dismissPanGesture.delegate = self
        heroCardView.addGestureRecognizer(dismissPanGesture)

        // Apple-style Detail Body directly underneath the docked card
        detailContentContainer.translatesAutoresizingMaskIntoConstraints = false
        detailContentContainer.backgroundColor = .clear
        scrollView.addSubview(detailContentContainer)

        detailStack.translatesAutoresizingMaskIntoConstraints = false
        detailStack.axis = .vertical
        detailStack.spacing = 14
        detailStack.alignment = .fill
        detailContentContainer.addSubview(detailStack)

        // Identity Title & Subtitle block (like "Felix Young / Surf instructor · Low Tide")
        let resolvedTitle = (spec.detailTitle?.isEmpty == false) ? spec.detailTitle! : spec.title
        let resolvedSub = (spec.detailSubtitle?.isEmpty == false) ? spec.detailSubtitle! : spec.subtitle
        let identityBlock = UIStackView()
        identityBlock.axis = .vertical
        identityBlock.spacing = 3
        identityBlock.alignment = .leading

        identityTitleLabel.text = resolvedTitle
        identityTitleLabel.font = UIFont.systemFont(ofSize: 24, weight: .bold)
        identityTitleLabel.textColor = MarcoColors.primaryText
        identityTitleLabel.numberOfLines = 2

        identitySubtitleLabel.text = resolvedSub
        identitySubtitleLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .regular)
        identitySubtitleLabel.textColor = MarcoColors.secondaryText
        identitySubtitleLabel.numberOfLines = 2
        identitySubtitleLabel.isHidden = resolvedSub.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        identityBlock.addArrangedSubview(identityTitleLabel)
        identityBlock.addArrangedSubview(identitySubtitleLabel)
        detailStack.addArrangedSubview(identityBlock)

        if !spec.quickActions.isEmpty {
            let row = MarcoWalletQuickActionTilesRow(actions: spec.quickActions)
            quickActionsRow = row
            detailStack.addArrangedSubview(row)
        }

        customBodyContainer.translatesAutoresizingMaskIntoConstraints = false
        customBodyContainer.backgroundColor = .clear
        bodyView.translatesAutoresizingMaskIntoConstraints = false
        customBodyContainer.addSubview(bodyView)
        NSLayoutConstraint.activate([
            bodyView.topAnchor.constraint(equalTo: customBodyContainer.topAnchor),
            bodyView.leadingAnchor.constraint(equalTo: customBodyContainer.leadingAnchor),
            bodyView.trailingAnchor.constraint(equalTo: customBodyContainer.trailingAnchor),
            bodyView.bottomAnchor.constraint(equalTo: customBodyContainer.bottomAnchor),
        ])
        detailStack.addArrangedSubview(customBodyContainer)

        let guide = safeAreaLayoutGuide
        let hWidth = heroCardView.widthAnchor.constraint(equalToConstant: cardSize.width)
        let hHeight = heroCardView.heightAnchor.constraint(equalToConstant: cardSize.height)
        let hTop = heroCardView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 58)
        let hCenter = heroCardView.centerXAnchor.constraint(equalTo: scrollView.contentLayoutGuide.centerXAnchor)
        let dTop = detailContentContainer.topAnchor.constraint(equalTo: heroCardView.bottomAnchor, constant: 18)
        heroWidthConstraint = hWidth
        heroHeightConstraint = hHeight
        heroTopAnchorConstraint = hTop
        heroCenterXConstraint = hCenter
        detailTopConstraint = dTop

        NSLayoutConstraint.activate([
            backgroundView.topAnchor.constraint(equalTo: topAnchor),
            backgroundView.leadingAnchor.constraint(equalTo: leadingAnchor),
            backgroundView.trailingAnchor.constraint(equalTo: trailingAnchor),
            backgroundView.bottomAnchor.constraint(equalTo: bottomAnchor),

            scrollView.topAnchor.constraint(equalTo: guide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            backButton.topAnchor.constraint(equalTo: guide.topAnchor, constant: 10),
            backButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            backButton.widthAnchor.constraint(equalToConstant: 38),
            backButton.heightAnchor.constraint(equalToConstant: 38),

            hWidth,
            hHeight,
            hTop,
            hCenter,

            dTop,
            detailContentContainer.widthAnchor.constraint(equalTo: heroCardView.widthAnchor),
            detailContentContainer.centerXAnchor.constraint(equalTo: scrollView.contentLayoutGuide.centerXAnchor),
            detailContentContainer.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -40),

            detailStack.topAnchor.constraint(equalTo: detailContentContainer.topAnchor),
            detailStack.leadingAnchor.constraint(equalTo: detailContentContainer.leadingAnchor),
            detailStack.trailingAnchor.constraint(equalTo: detailContentContainer.trailingAnchor),
            detailStack.bottomAnchor.constraint(equalTo: detailContentContainer.bottomAnchor),
        ])
    }

    private func configureHeroCard(with spec: MarcoWalletCardSpec) {
        let headerSpec = MarcoWalletCardSpec(
            id: spec.id,
            title: spec.title,
            tag: spec.tag,
            subtitle: spec.subtitle,
            footerText: spec.footerText,
            statusText: spec.statusText,
            statusTint: spec.statusTint,
            statusBackground: spec.statusBackground,
            gradientStart: spec.gradientStart,
            gradientEnd: spec.gradientEnd,
            isLightCard: spec.isLightCard,
            symbolName: spec.symbolName,
            brandIcon: spec.brandIcon,
            watermarkSymbolName: spec.watermarkSymbolName,
            monogramText: spec.monogramText,
            posterPattern: spec.posterPattern,
            accessibilityIdentifier: nil,
            onTap: { [weak self] in
                self?.onDismissRequested()
            }
        )
        heroCardView.configure(with: headerSpec)
        heroCardView.setArrowHidden(true)
    }

    func updateHeader(with spec: MarcoWalletCardSpec) {
        configureHeroCard(with: spec)
        let resolvedTitle = (spec.detailTitle?.isEmpty == false) ? spec.detailTitle! : spec.title
        let resolvedSub = (spec.detailSubtitle?.isEmpty == false) ? spec.detailSubtitle! : spec.subtitle
        identityTitleLabel.text = resolvedTitle
        identitySubtitleLabel.text = resolvedSub
        identitySubtitleLabel.isHidden = resolvedSub.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func refreshDetailContentLayout(animated: Bool) {
        let update = {
            self.detailContentContainer.setNeedsLayout()
            self.scrollView.layoutIfNeeded()
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.24, delay: 0, options: [.curveEaseOut, .allowUserInteraction], animations: update)
        } else {
            update()
        }
    }

    // MARK: - Shared-Element Morph Lifecycle

    func snapToPresentedState() {
        backgroundView.alpha = 1.0
        backButton.alpha = 1.0
        backButton.transform = .identity
        detailContentContainer.alpha = 1.0
        detailContentContainer.transform = .identity
        heroCardView.layer.transform = CATransform3DIdentity
    }

    func prepareForPresentAnimation(startCenter: CGPoint, startSize: CGSize, startTransform3D: CATransform3D) {
        layoutIfNeeded()
        backgroundView.alpha = 0.0
        backButton.alpha = 0.0
        backButton.transform = CGAffineTransform(scaleX: 0.72, y: 0.72)
        detailContentContainer.alpha = 0.0
        detailContentContainer.transform = CGAffineTransform(translationX: 0, y: 44)

        let dockedCenterInSelf = scrollView.convert(heroCardView.center, to: self)
        let dx = startCenter.x - dockedCenterInSelf.x
        let dy = startCenter.y - dockedCenterInSelf.y
        let sx = max(0.5, startSize.width / max(1.0, heroCardView.bounds.width))
        let sy = max(0.5, startSize.height / max(1.0, heroCardView.bounds.height))

        var t = CATransform3DMakeTranslation(dx, dy, 0)
        t = CATransform3DConcat(startTransform3D, t)
        if abs(sx - 1.0) > 0.01 || abs(sy - 1.0) > 0.01 {
            t = CATransform3DScale(t, sx, sy, 1.0)
        }
        heroCardView.layer.transform = t
    }

    func animateHeroCardToDockedState() {
        heroCardView.layer.transform = CATransform3DIdentity
    }

    func animateDetailChromeIn() {
        backButton.alpha = 1.0
        backButton.transform = .identity
        detailContentContainer.alpha = 1.0
        detailContentContainer.transform = .identity
    }

    func prepareForDismissAnimation() {
        scrollView.isScrollEnabled = false
    }

    func animateDetailChromeOut() {
        backButton.alpha = 0.0
        backButton.transform = CGAffineTransform(scaleX: 0.78, y: 0.78)
        detailContentContainer.alpha = 0.0
        detailContentContainer.transform = CGAffineTransform(translationX: 0, y: 36)
    }

    func morphHeroCard(toCenter targetCenterInSelf: CGPoint, size targetSize: CGSize, transform3D: CATransform3D) {
        let dockedCenterInSelf = scrollView.convert(heroCardView.center, to: self)
        let dx = targetCenterInSelf.x - dockedCenterInSelf.x
        let dy = targetCenterInSelf.y - dockedCenterInSelf.y
        let sx = max(0.5, targetSize.width / max(1.0, heroCardView.bounds.width))
        let sy = max(0.5, targetSize.height / max(1.0, heroCardView.bounds.height))

        var t = CATransform3DMakeTranslation(dx, dy, 0)
        t = CATransform3DConcat(transform3D, t)
        if abs(sx - 1.0) > 0.01 || abs(sy - 1.0) > 0.01 {
            t = CATransform3DScale(t, sx, sy, 1.0)
        }
        heroCardView.layer.transform = t
    }

    // MARK: - Interactive Dismiss Gestures

    @objc private func handleBackTapped() {
        MarcoHaptics.selection()
        onDismissRequested()
    }

    @objc private func handleBlankBackgroundTap(_ recognizer: UITapGestureRecognizer) {
        let pt = recognizer.location(in: scrollView)
        if heroCardView.frame.contains(pt) || detailContentContainer.frame.contains(pt) {
            return
        }
        MarcoHaptics.selection()
        onDismissRequested()
    }

    @objc private func handleHeroPan(_ recognizer: UIPanGestureRecognizer) {
        let translation = recognizer.translation(in: self)
        let velocity = recognizer.velocity(in: self)
        switch recognizer.state {
        case .began:
            isCustomPanning = true
        case .changed:
            let dy = max(-18, translation.y)
            let progress = max(0, min(1, dy / 180))
            let scale = 1.0 - progress * 0.05
            heroCardView.layer.transform = CATransform3DScale(
                CATransform3DMakeTranslation(0, dy * 0.85, 0),
                scale,
                scale,
                1.0
            )
            detailContentContainer.alpha = 1.0 - progress * 0.85
            detailContentContainer.transform = CGAffineTransform(translationX: 0, y: dy * 0.35)
            backButton.alpha = 1.0 - progress
        case .ended, .cancelled:
            isCustomPanning = false
            if translation.y > 68 || velocity.y > 480 {
                MarcoHaptics.selection()
                onDismissRequested()
            } else {
                UIView.animate(
                    withDuration: 0.36,
                    delay: 0,
                    usingSpringWithDamping: 0.82,
                    initialSpringVelocity: 0.5,
                    options: [.allowUserInteraction]
                ) {
                    self.heroCardView.layer.transform = CATransform3DIdentity
                    self.detailContentContainer.alpha = 1.0
                    self.detailContentContainer.transform = .identity
                    self.backButton.alpha = 1.0
                }
            }
        default:
            break
        }
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === dismissPanGesture {
            let v = dismissPanGesture.velocity(in: self)
            return v.y > abs(v.x) * 1.15 && scrollView.contentOffset.y <= 4
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if gestureRecognizer is UITapGestureRecognizer {
            if let v = touch.view, v is UIControl || v is UITextView || v is UITextField {
                return false
            }
        }
        return true
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func handleDetailKeyboardFrame(_ note: Notification) {
        guard let endFrame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        let localFrame = convert(endFrame, from: nil)
        let overlap = max(0, bounds.maxY - localFrame.minY - safeAreaInsets.bottom)
        let bottomInset = max(24, overlap + 18)
        scrollView.contentInset.bottom = bottomInset
        scrollView.verticalScrollIndicatorInsets.bottom = bottomInset
    }

    @objc private func handleDetailKeyboardHide(_ note: Notification) {
        scrollView.contentInset.bottom = 0
        scrollView.verticalScrollIndicatorInsets.bottom = 0
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            backButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        }
    }
}

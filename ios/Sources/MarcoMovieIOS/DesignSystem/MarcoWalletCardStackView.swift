// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Apple Wallet Stacked Card Deck Component

import UIKit

// MARK: - Wallet Card Descriptor

/// Visual specification for a single Apple Wallet-style pass card inside `MarcoWalletCardStackView`.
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
    public let accessibilityIdentifier: String?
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
        accessibilityIdentifier: String? = nil,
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
        self.accessibilityIdentifier = accessibilityIdentifier
        self.onTap = onTap
    }
}

// MARK: - Individual Wallet Pass Card View

/// Single tactile Apple Wallet pass card with subtle top specular rim, upward cast shadow,
/// concise top strip (visible when stacked), and rich body (visible on the frontmost card or when fanned).
public final class MarcoWalletCardView: UIControl {
    private let cardSurface = UIView()
    private let gradientLayer = CAGradientLayer()
    private let specularTopLine = UIView()
    private let watermarkView = UIImageView()

    // Top exposed strip (always clean and crisp in stacked mode)
    private let topStripContainer = UIView()
    private let iconSlotContainer = UIView()
    private var brandSquircle: MarcoGradientSquircleView?
    private let symbolBadge = UIView()
    private let symbolIconView = UIImageView()
    private let titleLabel = UILabel()
    private let tagLabel = UILabel()
    private let statusPill = UILabel()
    private let chevronView = UIImageView()

    // Body area (visible on the frontmost card or when deck is expanded)
    private let bodyStack = UIStackView()
    private let subtitleLabel = UILabel()
    private let footerLabel = UILabel()

    private var tapHandler: (() -> Void)?
    private var currentIsLightCard = false
    private var lastShadowBounds: CGRect = .zero

    public var cardId: String = ""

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
        layer.shadowRadius = 11
        layer.shadowOffset = CGSize(width: 0, height: -4)

        cardSurface.translatesAutoresizingMaskIntoConstraints = false
        cardSurface.isUserInteractionEnabled = false
        cardSurface.applyContinuousCorners(18, clipsToBounds: true)
        addSubview(cardSurface)

        gradientLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        gradientLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        cardSurface.layer.insertSublayer(gradientLayer, at: 0)

        specularTopLine.translatesAutoresizingMaskIntoConstraints = false
        specularTopLine.isUserInteractionEnabled = false
        specularTopLine.backgroundColor = UIColor.white.withAlphaComponent(0.32)
        cardSurface.addSubview(specularTopLine)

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
        symbolBadge.applyContinuousCorners(10)
        iconSlotContainer.addSubview(symbolBadge)

        symbolIconView.translatesAutoresizingMaskIntoConstraints = false
        symbolIconView.contentMode = .scaleAspectFit
        symbolBadge.addSubview(symbolIconView)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 15.5, weight: .bold)
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        topStripContainer.addSubview(titleLabel)

        tagLabel.translatesAutoresizingMaskIntoConstraints = false
        tagLabel.font = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        tagLabel.numberOfLines = 1
        tagLabel.lineBreakMode = .byTruncatingTail
        tagLabel.applyContinuousCorners(5.5)
        tagLabel.setContentHuggingPriority(.required, for: .horizontal)
        tagLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        topStripContainer.addSubview(tagLabel)

        statusPill.translatesAutoresizingMaskIntoConstraints = false
        statusPill.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        statusPill.textAlignment = .center
        statusPill.applyContinuousCorners(9)
        statusPill.setContentHuggingPriority(.required, for: .horizontal)
        statusPill.setContentCompressionResistancePriority(.required, for: .horizontal)
        topStripContainer.addSubview(statusPill)

        chevronView.translatesAutoresizingMaskIntoConstraints = false
        chevronView.contentMode = .scaleAspectFit
        topStripContainer.addSubview(chevronView)

        bodyStack.translatesAutoresizingMaskIntoConstraints = false
        bodyStack.axis = .vertical
        bodyStack.spacing = 4
        bodyStack.alignment = .leading
        bodyStack.isUserInteractionEnabled = false
        cardSurface.addSubview(bodyStack)

        subtitleLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .medium)
        subtitleLabel.numberOfLines = 1
        subtitleLabel.lineBreakMode = .byTruncatingTail

        footerLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        footerLabel.numberOfLines = 1
        footerLabel.lineBreakMode = .byTruncatingMiddle

        bodyStack.addArrangedSubview(subtitleLabel)
        bodyStack.addArrangedSubview(footerLabel)

        let pixel = 1.0 / max(UIScreen.main.scale, 1.0)
        NSLayoutConstraint.activate([
            cardSurface.topAnchor.constraint(equalTo: topAnchor),
            cardSurface.leadingAnchor.constraint(equalTo: leadingAnchor),
            cardSurface.trailingAnchor.constraint(equalTo: trailingAnchor),
            cardSurface.bottomAnchor.constraint(equalTo: bottomAnchor),

            specularTopLine.topAnchor.constraint(equalTo: cardSurface.topAnchor),
            specularTopLine.leadingAnchor.constraint(equalTo: cardSurface.leadingAnchor, constant: 14),
            specularTopLine.trailingAnchor.constraint(equalTo: cardSurface.trailingAnchor, constant: -14),
            specularTopLine.heightAnchor.constraint(equalToConstant: max(0.75, pixel)),

            watermarkView.trailingAnchor.constraint(equalTo: cardSurface.trailingAnchor, constant: -12),
            watermarkView.bottomAnchor.constraint(equalTo: cardSurface.bottomAnchor, constant: 10),
            watermarkView.widthAnchor.constraint(equalToConstant: 72),
            watermarkView.heightAnchor.constraint(equalToConstant: 72),

            topStripContainer.topAnchor.constraint(equalTo: cardSurface.topAnchor),
            topStripContainer.leadingAnchor.constraint(equalTo: cardSurface.leadingAnchor),
            topStripContainer.trailingAnchor.constraint(equalTo: cardSurface.trailingAnchor),
            topStripContainer.heightAnchor.constraint(equalToConstant: 54),

            iconSlotContainer.leadingAnchor.constraint(equalTo: topStripContainer.leadingAnchor, constant: 14),
            iconSlotContainer.centerYAnchor.constraint(equalTo: topStripContainer.centerYAnchor),
            iconSlotContainer.widthAnchor.constraint(equalToConstant: 36),
            iconSlotContainer.heightAnchor.constraint(equalToConstant: 36),

            symbolBadge.topAnchor.constraint(equalTo: iconSlotContainer.topAnchor),
            symbolBadge.leadingAnchor.constraint(equalTo: iconSlotContainer.leadingAnchor),
            symbolBadge.trailingAnchor.constraint(equalTo: iconSlotContainer.trailingAnchor),
            symbolBadge.bottomAnchor.constraint(equalTo: iconSlotContainer.bottomAnchor),

            symbolIconView.centerXAnchor.constraint(equalTo: symbolBadge.centerXAnchor),
            symbolIconView.centerYAnchor.constraint(equalTo: symbolBadge.centerYAnchor),
            symbolIconView.widthAnchor.constraint(equalToConstant: 18),
            symbolIconView.heightAnchor.constraint(equalToConstant: 18),

            titleLabel.leadingAnchor.constraint(equalTo: iconSlotContainer.trailingAnchor, constant: 10),
            titleLabel.centerYAnchor.constraint(equalTo: topStripContainer.centerYAnchor),

            tagLabel.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: 6),
            tagLabel.centerYAnchor.constraint(equalTo: topStripContainer.centerYAnchor),
            tagLabel.heightAnchor.constraint(equalToConstant: 18),
            tagLabel.trailingAnchor.constraint(lessThanOrEqualTo: statusPill.leadingAnchor, constant: -6),

            chevronView.trailingAnchor.constraint(equalTo: topStripContainer.trailingAnchor, constant: -13),
            chevronView.centerYAnchor.constraint(equalTo: topStripContainer.centerYAnchor),
            chevronView.widthAnchor.constraint(equalToConstant: 11),
            chevronView.heightAnchor.constraint(equalToConstant: 11),

            statusPill.trailingAnchor.constraint(equalTo: chevronView.leadingAnchor, constant: -7),
            statusPill.centerYAnchor.constraint(equalTo: topStripContainer.centerYAnchor),
            statusPill.heightAnchor.constraint(equalToConstant: 21),

            bodyStack.topAnchor.constraint(equalTo: topStripContainer.bottomAnchor, constant: 6),
            bodyStack.leadingAnchor.constraint(equalTo: cardSurface.leadingAnchor, constant: 16),
            bodyStack.trailingAnchor.constraint(lessThanOrEqualTo: cardSurface.trailingAnchor, constant: -64),
            bodyStack.bottomAnchor.constraint(lessThanOrEqualTo: cardSurface.bottomAnchor, constant: -12),
        ])

        addTarget(self, action: #selector(handleTouchUpInside), for: .touchUpInside)
    }

    public func configure(with spec: MarcoWalletCardSpec) {
        cardId = spec.id
        tapHandler = spec.onTap
        currentIsLightCard = spec.isLightCard
        accessibilityIdentifier = spec.accessibilityIdentifier
        accessibilityLabel = "\(spec.title) \(spec.statusText)"

        let startResolved = spec.gradientStart.resolvedColor(with: traitCollection)
        let endResolved = spec.gradientEnd.resolvedColor(with: traitCollection)
        gradientLayer.colors = [startResolved.cgColor, endResolved.cgColor]

        let fgPrimary: UIColor = spec.isLightCard ? MarcoColors.primaryText : .white
        let fgSecondary: UIColor = spec.isLightCard
            ? MarcoColors.secondaryText
            : UIColor.white.withAlphaComponent(0.84)
        let fgTertiary: UIColor = spec.isLightCard
            ? MarcoColors.tertiaryText
            : UIColor.white.withAlphaComponent(0.68)

        if let brandIcon = spec.brandIcon {
            let squircle: MarcoGradientSquircleView
            if let existing = brandSquircle {
                squircle = existing
            } else {
                let created = MarcoGradientSquircleView(cornerRadius: 10, iconSize: 21)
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
            symbolBadge.isHidden = true
            squircle.configure(brand: brandIcon, iconSize: 21, cornerRadius: 10)
        } else {
            brandSquircle?.removeFromSuperview()
            brandSquircle = nil
            symbolBadge.isHidden = false
            symbolBadge.backgroundColor = spec.isLightCard
                ? MarcoColors.accentTint.withAlphaComponent(0.14)
                : UIColor.white.withAlphaComponent(0.20)
            symbolIconView.image = MarcoSymbols.image(
                spec.symbolName,
                pointSize: 16,
                weight: .semibold,
                hierarchicalColor: spec.isLightCard ? MarcoColors.accentTint : .white
            )
        }

        titleLabel.text = spec.title
        titleLabel.textColor = fgPrimary

        if spec.tag.isEmpty {
            tagLabel.isHidden = true
            tagLabel.text = nil
        } else {
            tagLabel.isHidden = false
            tagLabel.text = "  \(spec.tag)  "
            tagLabel.textColor = spec.isLightCard ? MarcoColors.accentTint : UIColor.white.withAlphaComponent(0.95)
            tagLabel.backgroundColor = spec.isLightCard
                ? MarcoColors.accentTint.withAlphaComponent(0.12)
                : UIColor.white.withAlphaComponent(0.18)
        }

        if spec.statusText.isEmpty {
            statusPill.isHidden = true
            statusPill.text = nil
        } else {
            statusPill.isHidden = false
            statusPill.text = "  \(spec.statusText)  "
            statusPill.textColor = spec.statusTint
            statusPill.backgroundColor = spec.statusBackground
        }

        chevronView.image = MarcoSymbols.image(
            "chevron.right",
            pointSize: 11,
            weight: .bold,
            hierarchicalColor: fgTertiary
        )

        subtitleLabel.text = spec.subtitle
        subtitleLabel.textColor = fgSecondary
        subtitleLabel.isHidden = spec.subtitle.isEmpty

        footerLabel.text = spec.footerText
        footerLabel.textColor = fgTertiary
        footerLabel.isHidden = spec.footerText.isEmpty

        if let watermark = spec.watermarkSymbolName ?? (spec.brandIcon == nil ? spec.symbolName : nil) {
            watermarkView.image = MarcoSymbols.image(
                watermark,
                pointSize: 56,
                weight: .regular,
                hierarchicalColor: spec.isLightCard ? MarcoColors.primaryText : .white
            )
            watermarkView.isHidden = false
        } else {
            watermarkView.isHidden = true
        }

        specularTopLine.backgroundColor = spec.isLightCard
            ? MarcoColors.elevatedHairline
            : UIColor.white.withAlphaComponent(0.32)
        cardSurface.applyHairlineBorder(
            color: spec.isLightCard ? MarcoColors.hairlineBorder : UIColor.white.withAlphaComponent(0.20)
        )
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = cardSurface.bounds
        CATransaction.commit()
        if bounds.width > 1 && bounds.height > 1 && bounds != lastShadowBounds {
            lastShadowBounds = bounds
            layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 18).cgPath
        }
    }

    public override var isHighlighted: Bool {
        didSet {
            guard !UIAccessibility.isReduceMotionEnabled else {
                alpha = isHighlighted ? 0.88 : 1.0
                return
            }
            UIView.animate(
                withDuration: isHighlighted ? 0.14 : 0.28,
                delay: 0,
                usingSpringWithDamping: 0.78,
                initialSpringVelocity: 0.4,
                options: [.allowUserInteraction, .beginFromCurrentState]
            ) {
                self.transform = self.isHighlighted
                    ? CGAffineTransform(translationX: 0, y: -5).scaledBy(x: 1.01, y: 1.01)
                    : .identity
            }
        }
    }

    @objc private func handleTouchUpInside() {
        MarcoHaptics.selection()
        tapHandler?()
    }
}

// MARK: - Apple Wallet Stacked Card Deck Container

/// Renders an ordered list of `MarcoWalletCardSpec` items as an overlapping Apple Wallet card stack.
/// In collapsed stack state, each card cleanly exposes its top `54pt` pass strip while the frontmost card
/// reveals its full `114pt` body. Supports smooth optional fanning (`isFanned`) and empty-state rendering.
public final class MarcoWalletCardStackView: UIView {
    public var collapsedPeekHeight: CGFloat = 54 {
        didSet {
            if abs(oldValue - collapsedPeekHeight) > 0.5 {
                invalidateIntrinsicContentSize()
                setNeedsLayout()
            }
        }
    }

    public var frontCardHeight: CGFloat = 112 {
        didSet {
            if abs(oldValue - frontCardHeight) > 0.5 {
                invalidateIntrinsicContentSize()
                setNeedsLayout()
            }
        }
    }

    public var fannedCardSpacing: CGFloat = 10

    public private(set) var isFanned: Bool = false
    private var cardViews: [MarcoWalletCardView] = []
    private var emptyCardView: UIControl?
    private var lastHeight: CGFloat = 0

    public var cardCountForTesting: Int { cardViews.count }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Updates the deck with a new set of card specs, reusing existing views where possible.
    public func setCards(
        _ specs: [MarcoWalletCardSpec],
        emptyState: (icon: String, title: String, subtitle: String, onTap: (() -> Void)?)? = nil
    ) {
        clearEmptyCard()

        if specs.isEmpty {
            for v in cardViews {
                v.removeFromSuperview()
            }
            cardViews.removeAll()
            if let empty = emptyState {
                mountEmptyCard(icon: empty.icon, title: empty.title, subtitle: empty.subtitle, onTap: empty.onTap)
            }
            invalidateIntrinsicContentSize()
            setNeedsLayout()
            return
        }

        // Reuse or allocate card views to match count cleanly
        while cardViews.count > specs.count {
            let removed = cardViews.removeLast()
            removed.removeFromSuperview()
        }
        while cardViews.count < specs.count {
            let view = MarcoWalletCardView()
            addSubview(view)
            cardViews.append(view)
        }

        for (idx, spec) in specs.enumerated() {
            let card = cardViews[idx]
            card.configure(with: spec)
            bringSubviewToFront(card)
        }

        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    public func setFanned(_ fanned: Bool, animated: Bool = true) {
        guard isFanned != fanned else { return }
        isFanned = fanned
        invalidateIntrinsicContentSize()
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.34,
                delay: 0,
                usingSpringWithDamping: 0.84,
                initialSpringVelocity: 0.45,
                options: [.allowUserInteraction, .beginFromCurrentState]
            ) {
                self.setNeedsLayout()
                self.layoutIfNeeded()
                self.superview?.layoutIfNeeded()
            }
        } else {
            setNeedsLayout()
            layoutIfNeeded()
        }
    }

    public override var intrinsicContentSize: CGSize {
        if emptyCardView != nil {
            return CGSize(width: UIView.noIntrinsicMetric, height: 92)
        }
        let count = cardViews.count
        guard count > 0 else {
            return CGSize(width: UIView.noIntrinsicMetric, height: 0)
        }
        let totalHeight: CGFloat
        if isFanned {
            totalHeight = CGFloat(count) * frontCardHeight + CGFloat(max(0, count - 1)) * fannedCardSpacing
        } else {
            totalHeight = CGFloat(max(0, count - 1)) * collapsedPeekHeight + frontCardHeight
        }
        return CGSize(width: UIView.noIntrinsicMetric, height: totalHeight)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        guard w > 1 else { return }

        if let empty = emptyCardView {
            empty.frame = CGRect(x: 0, y: 0, width: w, height: 92)
            return
        }

        let count = cardViews.count
        guard count > 0 else { return }

        var y: CGFloat = 0
        for (idx, card) in cardViews.enumerated() {
            let isFront = (idx == count - 1)
            let cardH: CGFloat = frontCardHeight
            // Subtle progressive horizontal taper for back cards in stacked mode (max 3pt per edge)
            let depthFromFront = max(0, count - 1 - idx)
            let edgeInset: CGFloat = isFanned ? 0 : min(3.0, CGFloat(min(depthFromFront, 3)) * 1.0)
            let savedTransform = card.transform
            card.transform = .identity
            card.frame = CGRect(x: edgeInset, y: y, width: max(1, w - edgeInset * 2), height: cardH)
            card.layoutIfNeeded()
            card.transform = savedTransform
            card.layer.shadowOpacity = (idx == 0 && !isFanned) ? 0.10 : 0.22

            if isFanned {
                y += cardH + (isFront ? 0 : fannedCardSpacing)
            } else {
                y += isFront ? cardH : collapsedPeekHeight
            }
        }

        if abs(y - lastHeight) > 0.5 {
            lastHeight = y
            invalidateIntrinsicContentSize()
        }
    }

    private func clearEmptyCard() {
        emptyCardView?.removeFromSuperview()
        emptyCardView = nil
    }

    private func mountEmptyCard(icon: String, title: String, subtitle: String, onTap: (() -> Void)?) {
        let card = UIControl()
        card.backgroundColor = MarcoColors.cardSurface
        card.applyContinuousCorners(18)
        card.applyHairlineBorder()

        let hStack = UIStackView()
        hStack.translatesAutoresizingMaskIntoConstraints = false
        hStack.axis = .horizontal
        hStack.alignment = .center
        hStack.spacing = 12
        hStack.isUserInteractionEnabled = false
        card.addSubview(hStack)

        let badge = UIView()
        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.12)
        badge.applyContinuousCorners(12)
        badge.widthAnchor.constraint(equalToConstant: 44).isActive = true
        badge.heightAnchor.constraint(equalToConstant: 44).isActive = true

        let iconView = UIImageView(image: MarcoSymbols.image(
            icon,
            pointSize: 19,
            weight: .semibold,
            hierarchicalColor: MarcoColors.accentTint
        ))
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        badge.addSubview(iconView)
        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: badge.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: badge.centerYAnchor),
        ])

        let textStack = UIStackView()
        textStack.axis = .vertical
        textStack.spacing = 3

        let titleLbl = UILabel()
        titleLbl.text = title
        titleLbl.font = MarcoTypography.cardTitle
        titleLbl.textColor = MarcoColors.primaryText

        let subLbl = UILabel()
        subLbl.text = subtitle
        subLbl.font = MarcoTypography.caption
        subLbl.textColor = MarcoColors.secondaryText
        subLbl.numberOfLines = 2

        textStack.addArrangedSubview(titleLbl)
        textStack.addArrangedSubview(subLbl)

        hStack.addArrangedSubview(badge)
        hStack.addArrangedSubview(textStack)

        if let onTap = onTap {
            let plus = UIImageView(image: MarcoSymbols.image(
                "plus.circle.fill",
                pointSize: 20,
                weight: .semibold,
                hierarchicalColor: MarcoColors.accentTint
            ))
            plus.setContentHuggingPriority(.required, for: .horizontal)
            hStack.addArrangedSubview(plus)
            card.addAction(UIAction { _ in
                MarcoHaptics.selection()
                onTap()
            }, for: .touchUpInside)
        } else {
            card.isUserInteractionEnabled = false
        }

        NSLayoutConstraint.activate([
            hStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            hStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            hStack.centerYAnchor.constraint(equalTo: card.centerYAnchor),
        ])

        addSubview(card)
        emptyCardView = card
    }
}

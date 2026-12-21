// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Interactive Floating Apple Wallet Stacked Card Deck Component

import UIKit

// MARK: - Wallet Card Descriptor

/// Visual & interactive specification for a single Apple Wallet-style pass card inside `MarcoWalletCardStackView`.
/// When `expandedBodyBuilder` is supplied, tapping a card smoothly lifts it out of the 3D-stacked deck into a
/// floating focal card revealing its full interactive content while non-selected cards recede underneath;
/// tapping any blank space (or swiping down / tapping "放回") smoothly springs the card back into the deck.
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
    /// Optional lazy builder returning the full interactive content view displayed inside the lifted floating card.
    public let expandedBodyBuilder: (() -> UIView)?
    /// Optional callback fired after a lifted floating card finishes returning to the stack.
    public let onPutBack: (() -> Void)?
    /// Fallback / side-effect tap handler. When `expandedBodyBuilder == nil`, tapping invokes `onTap()` directly;
    /// when `expandedBodyBuilder != nil`, `onTap()` is also notified when the card begins lifting.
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
        self.accessibilityIdentifier = accessibilityIdentifier
        self.expandedBodyBuilder = expandedBodyBuilder
        self.onPutBack = onPutBack
        self.onTap = onTap
    }
}

// MARK: - Individual Wallet Pass Card View

/// Single tactile Apple Wallet pass card with subtle angled glass sheen, top specular rim,
/// deep upward cast shadow, concise top pass strip (visible when stacked), and rich body.
public final class MarcoWalletCardView: UIControl {
    private let cardSurface = UIView()
    private let gradientLayer = CAGradientLayer()
    private let sheenLayer = CAGradientLayer()
    private let specularTopLine = UIView()
    private let watermarkView = UIImageView()

    // Top exposed pass strip (always clean, crisp, and tactile in stacked mode)
    private let topStripContainer = UIView()
    private let iconSlotContainer = UIView()
    private var brandSquircle: MarcoGradientSquircleView?
    private let symbolBadge = UIView()
    private let symbolIconView = UIImageView()
    private let titleLabel = UILabel()
    private let tagLabel = UILabel()
    private let statusPill = UILabel()
    private let chevronView = UIImageView()

    // Body area (visible on the frontmost card or when deck is fanned)
    private let bodyStack = UIStackView()
    private let subtitleLabel = UILabel()
    private let footerLabel = UILabel()

    private var tapHandler: (() -> Void)?
    private var currentIsLightCard = false
    private var lastShadowBounds: CGRect = .zero
    private var isTouchTracking = false

    public var cardId: String = ""

    /// Base 3D depth transform applied by `MarcoWalletCardStackView` when idle (preserved across highlight presses).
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
        layer.shadowOpacity = 0.28
        layer.shadowRadius = 16
        layer.shadowOffset = CGSize(width: 0, height: -5)

        cardSurface.translatesAutoresizingMaskIntoConstraints = false
        cardSurface.isUserInteractionEnabled = false
        cardSurface.applyContinuousCorners(22, clipsToBounds: true)
        addSubview(cardSurface)

        gradientLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        gradientLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        cardSurface.layer.insertSublayer(gradientLayer, at: 0)

        // Subtle diagonal metallic/glass sheen across physical pass face
        sheenLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        sheenLayer.endPoint = CGPoint(x: 0.85, y: 1.0)
        sheenLayer.colors = [
            UIColor.white.withAlphaComponent(0.22).cgColor,
            UIColor.white.withAlphaComponent(0.05).cgColor,
            UIColor.clear.cgColor,
            UIColor.black.withAlphaComponent(0.10).cgColor,
        ]
        sheenLayer.locations = [0.0, 0.28, 0.62, 1.0]
        cardSurface.layer.insertSublayer(sheenLayer, at: 1)

        specularTopLine.translatesAutoresizingMaskIntoConstraints = false
        specularTopLine.isUserInteractionEnabled = false
        specularTopLine.backgroundColor = UIColor.white.withAlphaComponent(0.42)
        cardSurface.addSubview(specularTopLine)

        watermarkView.translatesAutoresizingMaskIntoConstraints = false
        watermarkView.contentMode = .scaleAspectFit
        watermarkView.isUserInteractionEnabled = false
        watermarkView.alpha = 0.14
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
        symbolBadge.applyContinuousCorners(11)
        iconSlotContainer.addSubview(symbolBadge)

        symbolIconView.translatesAutoresizingMaskIntoConstraints = false
        symbolIconView.contentMode = .scaleAspectFit
        symbolBadge.addSubview(symbolIconView)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .bold)
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        topStripContainer.addSubview(titleLabel)

        tagLabel.translatesAutoresizingMaskIntoConstraints = false
        tagLabel.font = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        tagLabel.numberOfLines = 1
        tagLabel.lineBreakMode = .byTruncatingTail
        tagLabel.applyContinuousCorners(6)
        tagLabel.setContentHuggingPriority(.required, for: .horizontal)
        tagLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        topStripContainer.addSubview(tagLabel)

        statusPill.translatesAutoresizingMaskIntoConstraints = false
        statusPill.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        statusPill.textAlignment = .center
        statusPill.applyContinuousCorners(10)
        statusPill.setContentHuggingPriority(.required, for: .horizontal)
        statusPill.setContentCompressionResistancePriority(.required, for: .horizontal)
        topStripContainer.addSubview(statusPill)

        chevronView.translatesAutoresizingMaskIntoConstraints = false
        chevronView.contentMode = .scaleAspectFit
        topStripContainer.addSubview(chevronView)

        bodyStack.translatesAutoresizingMaskIntoConstraints = false
        bodyStack.axis = .vertical
        bodyStack.spacing = 6
        bodyStack.alignment = .leading
        bodyStack.isUserInteractionEnabled = false
        cardSurface.addSubview(bodyStack)

        subtitleLabel.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        subtitleLabel.numberOfLines = 2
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
            specularTopLine.leadingAnchor.constraint(equalTo: cardSurface.leadingAnchor, constant: 18),
            specularTopLine.trailingAnchor.constraint(equalTo: cardSurface.trailingAnchor, constant: -18),
            specularTopLine.heightAnchor.constraint(equalToConstant: max(1.0, pixel)),

            watermarkView.trailingAnchor.constraint(equalTo: cardSurface.trailingAnchor, constant: -12),
            watermarkView.bottomAnchor.constraint(equalTo: cardSurface.bottomAnchor, constant: 12),
            watermarkView.widthAnchor.constraint(equalToConstant: 82),
            watermarkView.heightAnchor.constraint(equalToConstant: 82),

            topStripContainer.topAnchor.constraint(equalTo: cardSurface.topAnchor),
            topStripContainer.leadingAnchor.constraint(equalTo: cardSurface.leadingAnchor),
            topStripContainer.trailingAnchor.constraint(equalTo: cardSurface.trailingAnchor),
            topStripContainer.heightAnchor.constraint(equalToConstant: 56),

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

            chevronView.trailingAnchor.constraint(equalTo: topStripContainer.trailingAnchor, constant: -14),
            chevronView.centerYAnchor.constraint(equalTo: topStripContainer.centerYAnchor),
            chevronView.widthAnchor.constraint(equalToConstant: 12),
            chevronView.heightAnchor.constraint(equalToConstant: 12),

            statusPill.trailingAnchor.constraint(equalTo: chevronView.leadingAnchor, constant: -7),
            statusPill.centerYAnchor.constraint(equalTo: topStripContainer.centerYAnchor),
            statusPill.heightAnchor.constraint(equalToConstant: 21),

            bodyStack.topAnchor.constraint(equalTo: topStripContainer.bottomAnchor, constant: 8),
            bodyStack.leadingAnchor.constraint(equalTo: cardSurface.leadingAnchor, constant: 16),
            bodyStack.trailingAnchor.constraint(lessThanOrEqualTo: cardSurface.trailingAnchor, constant: -68),
            bodyStack.bottomAnchor.constraint(lessThanOrEqualTo: cardSurface.bottomAnchor, constant: -14),
        ])

        addTarget(self, action: #selector(handleTouchUpInside), for: .touchUpInside)
    }

    public func configure(with spec: MarcoWalletCardSpec, onCardTap: (() -> Void)? = nil) {
        cardId = spec.id
        tapHandler = onCardTap ?? spec.onTap
        currentIsLightCard = spec.isLightCard
        accessibilityIdentifier = spec.accessibilityIdentifier
        accessibilityLabel = "\(spec.title) \(spec.statusText)"

        let startResolved = spec.gradientStart.resolvedColor(with: traitCollection)
        let endResolved = spec.gradientEnd.resolvedColor(with: traitCollection)
        gradientLayer.colors = [startResolved.cgColor, endResolved.cgColor]

        let fgPrimary: UIColor = spec.isLightCard ? MarcoColors.primaryText : .white
        let fgSecondary: UIColor = spec.isLightCard
            ? MarcoColors.secondaryText
            : UIColor.white.withAlphaComponent(0.88)
        let fgTertiary: UIColor = spec.isLightCard
            ? MarcoColors.tertiaryText
            : UIColor.white.withAlphaComponent(0.72)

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
                : UIColor.white.withAlphaComponent(0.22)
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
            tagLabel.textColor = spec.isLightCard ? MarcoColors.accentTint : UIColor.white.withAlphaComponent(0.96)
            tagLabel.backgroundColor = spec.isLightCard
                ? MarcoColors.accentTint.withAlphaComponent(0.12)
                : UIColor.white.withAlphaComponent(0.20)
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

        let chevronSymbol = (spec.expandedBodyBuilder != nil) ? "chevron.up" : "chevron.right"
        chevronView.image = MarcoSymbols.image(
            chevronSymbol,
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
                pointSize: 64,
                weight: .regular,
                hierarchicalColor: spec.isLightCard ? MarcoColors.primaryText : .white
            )
            watermarkView.isHidden = false
        } else {
            watermarkView.isHidden = true
        }

        specularTopLine.backgroundColor = spec.isLightCard
            ? MarcoColors.elevatedHairline
            : UIColor.white.withAlphaComponent(0.42)
        cardSurface.applyHairlineBorder(
            color: spec.isLightCard ? MarcoColors.hairlineBorder : UIColor.white.withAlphaComponent(0.24)
        )
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = cardSurface.bounds
        sheenLayer.frame = cardSurface.bounds
        CATransaction.commit()
        if bounds.width > 1 && bounds.height > 1 && bounds != lastShadowBounds {
            lastShadowBounds = bounds
            layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 22).cgPath
        }
    }

    public override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue else { return }
            isTouchTracking = isHighlighted
            guard !UIAccessibility.isReduceMotionEnabled else {
                alpha = isHighlighted ? 0.90 : 1.0
                return
            }
            UIView.animate(
                withDuration: isHighlighted ? 0.14 : 0.30,
                delay: 0,
                usingSpringWithDamping: 0.74,
                initialSpringVelocity: 0.5,
                options: [.allowUserInteraction, .beginFromCurrentState]
            ) {
                if self.isHighlighted {
                    var lifted = self.restingTransform3D
                    lifted = CATransform3DTranslate(lifted, 0, -9, 18)
                    lifted = CATransform3DScale(lifted, 1.018, 1.018, 1.0)
                    self.layer.transform = lifted
                    self.layer.shadowOpacity = 0.38
                } else {
                    self.layer.transform = self.restingTransform3D
                    self.layer.shadowOpacity = 0.28
                }
            }
        }
    }

    @objc private func handleTouchUpInside() {
        MarcoHaptics.selection()
        tapHandler?()
    }
}

// MARK: - Floating Lifted Wallet Card Stage Overlay

/// Full-screen floating pass stage presented when a card is tapped in `MarcoWalletCardStackView`.
/// The card springs upward from its exact slot in the stack, unfolds its full interactive body
/// inside the same physical rounded pass container, and springs smoothly back into the deck when
/// tapping any blank space outside the card, swiping down, or tapping the header "放回" pill.
public final class MarcoWalletFloatingCardOverlayView: UIView, UIGestureRecognizerDelegate {
    private let blurBackdropView: UIVisualEffectView
    private let dimScrimView = UIView()
    private let floatingCardShadow = UIView()
    private let floatingCardSurface = UIView()

    // Glossy pass header (mirrors tapped card's visual identity)
    private let headerControl = UIControl()
    private let headerGradient = CAGradientLayer()
    private let headerSheen = CAGradientLayer()
    private let headerSpecularLine = UIView()
    private let headerIconSlot = UIView()
    private var headerBrandSquircle: MarcoGradientSquircleView?
    private let headerSymbolBadge = UIView()
    private let headerSymbolIcon = UIImageView()
    private let headerTitleLabel = UILabel()
    private let headerSubtitleLabel = UILabel()
    private let headerStatusPill = UILabel()
    private let putBackPillButton = UIButton(type: .system)

    // Scrollable full interactive body container
    private let bodyScrollView = UIScrollView()
    private let bodyContentHost = UIView()
    private var currentBodyView: UIView?

    // Subtle footer hint below the floating card ("轻点空白处放回卡包")
    private let blankSpaceHintLabel = UILabel()

    private let sourceRectProvider: () -> CGRect?
    private let onWillPutBack: () -> Void
    private let onDidPutBack: () -> Void

    private var currentSpec: MarcoWalletCardSpec
    private var isDismissing = false
    private var keyboardOverlapHeight: CGFloat = 0
    private var lastTargetFrame: CGRect = .zero

    public var cardId: String { currentSpec.id }

    init(
        spec: MarcoWalletCardSpec,
        expandedBody: UIView,
        sourceRectProvider: @escaping () -> CGRect?,
        onWillPutBack: @escaping () -> Void,
        onDidPutBack: @escaping () -> Void
    ) {
        self.currentSpec = spec
        self.sourceRectProvider = sourceRectProvider
        self.onWillPutBack = onWillPutBack
        self.onDidPutBack = onDidPutBack
        let blurStyle: UIBlurEffect.Style = .systemUltraThinMaterialDark
        self.blurBackdropView = UIVisualEffectView(effect: UIBlurEffect(style: blurStyle))
        super.init(frame: .zero)
        accessibilityIdentifier = "marco.wallet.floating_overlay"
        setupHierarchy(expandedBody: expandedBody)
        applyHeaderSpec(spec)
        registerKeyboardObservers()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func setupHierarchy(expandedBody: UIView) {
        backgroundColor = .clear

        blurBackdropView.translatesAutoresizingMaskIntoConstraints = false
        blurBackdropView.isUserInteractionEnabled = false
        addSubview(blurBackdropView)

        dimScrimView.translatesAutoresizingMaskIntoConstraints = false
        dimScrimView.backgroundColor = UIColor.black.withAlphaComponent(0.36)
        dimScrimView.accessibilityIdentifier = "marco.wallet.floating_backdrop"
        addSubview(dimScrimView)

        let blankTap = UITapGestureRecognizer(target: self, action: #selector(handleBlankSpaceTapped))
        blankTap.delegate = self
        dimScrimView.addGestureRecognizer(blankTap)

        blankSpaceHintLabel.translatesAutoresizingMaskIntoConstraints = false
        blankSpaceHintLabel.text = "轻点空白处或下拉放回卡包"
        blankSpaceHintLabel.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        blankSpaceHintLabel.textColor = UIColor.white.withAlphaComponent(0.76)
        blankSpaceHintLabel.textAlignment = .center
        blankSpaceHintLabel.isUserInteractionEnabled = false
        addSubview(blankSpaceHintLabel)

        floatingCardShadow.backgroundColor = .clear
        floatingCardShadow.clipsToBounds = false
        floatingCardShadow.layer.shadowColor = UIColor.black.cgColor
        floatingCardShadow.layer.shadowOpacity = 0.44
        floatingCardShadow.layer.shadowRadius = 28
        floatingCardShadow.layer.shadowOffset = CGSize(width: 0, height: 16)
        floatingCardShadow.accessibilityIdentifier = "marco.wallet.floating_card.\(currentSpec.id)"
        addSubview(floatingCardShadow)

        floatingCardSurface.translatesAutoresizingMaskIntoConstraints = false
        floatingCardSurface.backgroundColor = MarcoColors.canvasBackground
        floatingCardSurface.applyContinuousCorners(24, clipsToBounds: true)
        floatingCardSurface.applyHairlineBorder(color: UIColor.white.withAlphaComponent(0.24))
        floatingCardShadow.addSubview(floatingCardSurface)

        // Header pass banner (draggable downward to put back, tappable "放回")
        headerControl.translatesAutoresizingMaskIntoConstraints = false
        headerControl.clipsToBounds = true
        floatingCardSurface.addSubview(headerControl)

        let panGesture = UIPanGestureRecognizer(target: self, action: #selector(handleHeaderPan(_:)))
        headerControl.addGestureRecognizer(panGesture)

        headerGradient.startPoint = CGPoint(x: 0.0, y: 0.0)
        headerGradient.endPoint = CGPoint(x: 1.0, y: 1.0)
        headerControl.layer.insertSublayer(headerGradient, at: 0)

        headerSheen.startPoint = CGPoint(x: 0.0, y: 0.0)
        headerSheen.endPoint = CGPoint(x: 0.9, y: 1.0)
        headerSheen.colors = [
            UIColor.white.withAlphaComponent(0.22).cgColor,
            UIColor.white.withAlphaComponent(0.04).cgColor,
            UIColor.clear.cgColor,
        ]
        headerControl.layer.insertSublayer(headerSheen, at: 1)

        headerSpecularLine.translatesAutoresizingMaskIntoConstraints = false
        headerSpecularLine.isUserInteractionEnabled = false
        headerSpecularLine.backgroundColor = UIColor.white.withAlphaComponent(0.45)
        headerControl.addSubview(headerSpecularLine)

        let grabber = UIView()
        grabber.translatesAutoresizingMaskIntoConstraints = false
        grabber.backgroundColor = UIColor.white.withAlphaComponent(0.42)
        grabber.applyContinuousCorners(2)
        grabber.isUserInteractionEnabled = false
        headerControl.addSubview(grabber)

        headerIconSlot.translatesAutoresizingMaskIntoConstraints = false
        headerIconSlot.isUserInteractionEnabled = false
        headerControl.addSubview(headerIconSlot)

        headerSymbolBadge.translatesAutoresizingMaskIntoConstraints = false
        headerSymbolBadge.isUserInteractionEnabled = false
        headerSymbolBadge.applyContinuousCorners(11)
        headerIconSlot.addSubview(headerSymbolBadge)

        headerSymbolIcon.translatesAutoresizingMaskIntoConstraints = false
        headerSymbolIcon.contentMode = .scaleAspectFit
        headerSymbolBadge.addSubview(headerSymbolIcon)

        headerTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        headerTitleLabel.font = UIFont.systemFont(ofSize: 17, weight: .bold)
        headerTitleLabel.textColor = .white
        headerTitleLabel.numberOfLines = 1
        headerTitleLabel.lineBreakMode = .byTruncatingTail
        headerTitleLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        headerControl.addSubview(headerTitleLabel)

        headerSubtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        headerSubtitleLabel.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        headerSubtitleLabel.textColor = UIColor.white.withAlphaComponent(0.84)
        headerSubtitleLabel.numberOfLines = 1
        headerSubtitleLabel.lineBreakMode = .byTruncatingTail
        headerControl.addSubview(headerSubtitleLabel)

        headerStatusPill.translatesAutoresizingMaskIntoConstraints = false
        headerStatusPill.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        headerStatusPill.textAlignment = .center
        headerStatusPill.applyContinuousCorners(9)
        headerStatusPill.setContentHuggingPriority(.required, for: .horizontal)
        headerStatusPill.setContentCompressionResistancePriority(.required, for: .horizontal)
        headerControl.addSubview(headerStatusPill)

        putBackPillButton.translatesAutoresizingMaskIntoConstraints = false
        putBackPillButton.setTitle("放回", for: .normal)
        putBackPillButton.setTitleColor(.white, for: .normal)
        putBackPillButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        putBackPillButton.backgroundColor = UIColor.black.withAlphaComponent(0.24)
        putBackPillButton.contentEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)
        putBackPillButton.applyContinuousCorners(12)
        putBackPillButton.setContentHuggingPriority(.required, for: .horizontal)
        putBackPillButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        putBackPillButton.accessibilityIdentifier = "marco.wallet.floating_put_back"
        putBackPillButton.addTarget(self, action: #selector(handlePutBackButtonTapped), for: .touchUpInside)
        headerControl.addSubview(putBackPillButton)

        bodyScrollView.translatesAutoresizingMaskIntoConstraints = false
        bodyScrollView.alwaysBounceVertical = true
        bodyScrollView.showsVerticalScrollIndicator = true
        bodyScrollView.keyboardDismissMode = .interactive
        bodyScrollView.backgroundColor = MarcoColors.canvasBackground
        floatingCardSurface.addSubview(bodyScrollView)

        bodyContentHost.translatesAutoresizingMaskIntoConstraints = false
        bodyScrollView.addSubview(bodyContentHost)

        mountBodyView(expandedBody)

        NSLayoutConstraint.activate([
            blurBackdropView.topAnchor.constraint(equalTo: topAnchor),
            blurBackdropView.leadingAnchor.constraint(equalTo: leadingAnchor),
            blurBackdropView.trailingAnchor.constraint(equalTo: trailingAnchor),
            blurBackdropView.bottomAnchor.constraint(equalTo: bottomAnchor),

            dimScrimView.topAnchor.constraint(equalTo: topAnchor),
            dimScrimView.leadingAnchor.constraint(equalTo: leadingAnchor),
            dimScrimView.trailingAnchor.constraint(equalTo: trailingAnchor),
            dimScrimView.bottomAnchor.constraint(equalTo: bottomAnchor),

            floatingCardSurface.topAnchor.constraint(equalTo: floatingCardShadow.topAnchor),
            floatingCardSurface.leadingAnchor.constraint(equalTo: floatingCardShadow.leadingAnchor),
            floatingCardSurface.trailingAnchor.constraint(equalTo: floatingCardShadow.trailingAnchor),
            floatingCardSurface.bottomAnchor.constraint(equalTo: floatingCardShadow.bottomAnchor),

            headerControl.topAnchor.constraint(equalTo: floatingCardSurface.topAnchor),
            headerControl.leadingAnchor.constraint(equalTo: floatingCardSurface.leadingAnchor),
            headerControl.trailingAnchor.constraint(equalTo: floatingCardSurface.trailingAnchor),
            headerControl.heightAnchor.constraint(equalToConstant: 78),

            headerSpecularLine.topAnchor.constraint(equalTo: headerControl.topAnchor),
            headerSpecularLine.leadingAnchor.constraint(equalTo: headerControl.leadingAnchor, constant: 20),
            headerSpecularLine.trailingAnchor.constraint(equalTo: headerControl.trailingAnchor, constant: -20),
            headerSpecularLine.heightAnchor.constraint(equalToConstant: 1),

            grabber.topAnchor.constraint(equalTo: headerControl.topAnchor, constant: 7),
            grabber.centerXAnchor.constraint(equalTo: headerControl.centerXAnchor),
            grabber.widthAnchor.constraint(equalToConstant: 36),
            grabber.heightAnchor.constraint(equalToConstant: 4),

            headerIconSlot.leadingAnchor.constraint(equalTo: headerControl.leadingAnchor, constant: 16),
            headerIconSlot.centerYAnchor.constraint(equalTo: headerControl.centerYAnchor, constant: 4),
            headerIconSlot.widthAnchor.constraint(equalToConstant: 40),
            headerIconSlot.heightAnchor.constraint(equalToConstant: 40),

            headerSymbolBadge.topAnchor.constraint(equalTo: headerIconSlot.topAnchor),
            headerSymbolBadge.leadingAnchor.constraint(equalTo: headerIconSlot.leadingAnchor),
            headerSymbolBadge.trailingAnchor.constraint(equalTo: headerIconSlot.trailingAnchor),
            headerSymbolBadge.bottomAnchor.constraint(equalTo: headerIconSlot.bottomAnchor),

            headerSymbolIcon.centerXAnchor.constraint(equalTo: headerSymbolBadge.centerXAnchor),
            headerSymbolIcon.centerYAnchor.constraint(equalTo: headerSymbolBadge.centerYAnchor),
            headerSymbolIcon.widthAnchor.constraint(equalToConstant: 20),
            headerSymbolIcon.heightAnchor.constraint(equalToConstant: 20),

            putBackPillButton.trailingAnchor.constraint(equalTo: headerControl.trailingAnchor, constant: -14),
            putBackPillButton.centerYAnchor.constraint(equalTo: headerIconSlot.centerYAnchor),

            headerStatusPill.trailingAnchor.constraint(equalTo: putBackPillButton.leadingAnchor, constant: -8),
            headerStatusPill.centerYAnchor.constraint(equalTo: headerTitleLabel.centerYAnchor),
            headerStatusPill.heightAnchor.constraint(equalToConstant: 20),

            headerTitleLabel.topAnchor.constraint(equalTo: headerControl.topAnchor, constant: 20),
            headerTitleLabel.leadingAnchor.constraint(equalTo: headerIconSlot.trailingAnchor, constant: 12),
            headerTitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: headerStatusPill.leadingAnchor, constant: -6),

            headerSubtitleLabel.topAnchor.constraint(equalTo: headerTitleLabel.bottomAnchor, constant: 3),
            headerSubtitleLabel.leadingAnchor.constraint(equalTo: headerTitleLabel.leadingAnchor),
            headerSubtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: putBackPillButton.leadingAnchor, constant: -10),

            bodyScrollView.topAnchor.constraint(equalTo: headerControl.bottomAnchor),
            bodyScrollView.leadingAnchor.constraint(equalTo: floatingCardSurface.leadingAnchor),
            bodyScrollView.trailingAnchor.constraint(equalTo: floatingCardSurface.trailingAnchor),
            bodyScrollView.bottomAnchor.constraint(equalTo: floatingCardSurface.bottomAnchor),

            bodyContentHost.topAnchor.constraint(equalTo: bodyScrollView.contentLayoutGuide.topAnchor),
            bodyContentHost.leadingAnchor.constraint(equalTo: bodyScrollView.contentLayoutGuide.leadingAnchor),
            bodyContentHost.trailingAnchor.constraint(equalTo: bodyScrollView.contentLayoutGuide.trailingAnchor),
            bodyContentHost.bottomAnchor.constraint(equalTo: bodyScrollView.contentLayoutGuide.bottomAnchor),
            bodyContentHost.widthAnchor.constraint(equalTo: bodyScrollView.frameLayoutGuide.widthAnchor),
        ])
    }

    private func mountBodyView(_ bodyView: UIView) {
        currentBodyView?.removeFromSuperview()
        currentBodyView = bodyView
        bodyView.translatesAutoresizingMaskIntoConstraints = false
        bodyContentHost.addSubview(bodyView)
        NSLayoutConstraint.activate([
            bodyView.topAnchor.constraint(equalTo: bodyContentHost.topAnchor, constant: 14),
            bodyView.leadingAnchor.constraint(equalTo: bodyContentHost.leadingAnchor, constant: 14),
            bodyView.trailingAnchor.constraint(equalTo: bodyContentHost.trailingAnchor, constant: -14),
            bodyView.bottomAnchor.constraint(equalTo: bodyContentHost.bottomAnchor, constant: -18),
        ])
    }

    public func updateSpec(_ spec: MarcoWalletCardSpec) {
        currentSpec = spec
        applyHeaderSpec(spec)
    }

    private func applyHeaderSpec(_ spec: MarcoWalletCardSpec) {
        let startResolved = spec.gradientStart.resolvedColor(with: traitCollection)
        let endResolved = spec.gradientEnd.resolvedColor(with: traitCollection)
        headerGradient.colors = [startResolved.cgColor, endResolved.cgColor]

        headerTitleLabel.text = spec.title
        headerSubtitleLabel.text = spec.subtitle.isEmpty ? spec.footerText : spec.subtitle
        headerSubtitleLabel.isHidden = (headerSubtitleLabel.text ?? "").isEmpty

        if spec.statusText.isEmpty {
            headerStatusPill.isHidden = true
        } else {
            headerStatusPill.isHidden = false
            headerStatusPill.text = "  \(spec.statusText)  "
            headerStatusPill.textColor = spec.statusTint
            headerStatusPill.backgroundColor = spec.statusBackground
        }

        if let brandIcon = spec.brandIcon {
            let squircle: MarcoGradientSquircleView
            if let existing = headerBrandSquircle {
                squircle = existing
            } else {
                let created = MarcoGradientSquircleView(cornerRadius: 11, iconSize: 23)
                created.translatesAutoresizingMaskIntoConstraints = false
                created.isUserInteractionEnabled = false
                headerIconSlot.addSubview(created)
                NSLayoutConstraint.activate([
                    created.topAnchor.constraint(equalTo: headerIconSlot.topAnchor),
                    created.leadingAnchor.constraint(equalTo: headerIconSlot.leadingAnchor),
                    created.trailingAnchor.constraint(equalTo: headerIconSlot.trailingAnchor),
                    created.bottomAnchor.constraint(equalTo: headerIconSlot.bottomAnchor),
                ])
                headerBrandSquircle = created
                squircle = created
            }
            squircle.isHidden = false
            headerSymbolBadge.isHidden = true
            squircle.configure(brand: brandIcon, iconSize: 23, cornerRadius: 11)
        } else {
            headerBrandSquircle?.removeFromSuperview()
            headerBrandSquircle = nil
            headerSymbolBadge.isHidden = false
            headerSymbolBadge.backgroundColor = UIColor.white.withAlphaComponent(0.22)
            headerSymbolIcon.image = MarcoSymbols.image(
                spec.symbolName,
                pointSize: 18,
                weight: .semibold,
                hierarchicalColor: .white
            )
        }
    }

    private func computeFloatingCardTargetFrame(in containerBounds: CGRect) -> CGRect {
        let safeTop = safeAreaInsets.top
        let safeBottom = max(safeAreaInsets.bottom, keyboardOverlapHeight)
        let horizontalMargin: CGFloat = containerBounds.width > 560 ? 48 : 16
        let cardWidth = min(max(260, containerBounds.width - horizontalMargin * 2), 480)
        let maxAvailableHeight = max(240, containerBounds.height - safeTop - safeBottom - 96)

        // Measure intrinsic body height at full cardWidth (bodyView already carries 14pt horizontal insets)
        let fittedBodySize = bodyContentHost.systemLayoutSizeFitting(
            CGSize(width: cardWidth, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        let desiredHeight = min(maxAvailableHeight, max(220, 78 + fittedBodySize.height + 6))
        let topSpace = safeTop + 28
        let centeredY = topSpace + max(0, (maxAvailableHeight - desiredHeight) * 0.34)
        let clampedY = max(safeTop + 16, min(centeredY, containerBounds.height - safeBottom - desiredHeight - 44))
        return CGRect(
            x: floor((containerBounds.width - cardWidth) * 0.5),
            y: floor(clampedY),
            width: cardWidth,
            height: ceil(desiredHeight)
        )
    }

    public func present(in hostView: UIView, animated: Bool) {
        frame = hostView.bounds
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        hostView.addSubview(self)
        layoutIfNeeded()

        let targetFrame = computeFloatingCardTargetFrame(in: bounds)
        lastTargetFrame = targetFrame

        let initialRect = sourceRectProvider()
            ?? CGRect(x: targetFrame.minX, y: bounds.maxY - 120, width: targetFrame.width, height: 112)

        blankSpaceHintLabel.frame = CGRect(
            x: 20,
            y: min(bounds.height - max(safeAreaInsets.bottom, 16) - 22, targetFrame.maxY + 14),
            width: bounds.width - 40,
            height: 20
        )

        if animated && !UIAccessibility.isReduceMotionEnabled {
            blurBackdropView.alpha = 0
            dimScrimView.alpha = 0
            blankSpaceHintLabel.alpha = 0
            bodyScrollView.alpha = 0
            floatingCardShadow.frame = initialRect
            floatingCardShadow.layoutIfNeeded()
            headerGradient.frame = headerControl.bounds
            headerSheen.frame = headerControl.bounds

            UIView.animate(
                withDuration: 0.42,
                delay: 0,
                usingSpringWithDamping: 0.80,
                initialSpringVelocity: 0.55,
                options: [.allowUserInteraction, .beginFromCurrentState]
            ) {
                self.blurBackdropView.alpha = 1
                self.dimScrimView.alpha = 1
                self.blankSpaceHintLabel.alpha = 1
                self.bodyScrollView.alpha = 1
                self.floatingCardShadow.frame = targetFrame
                self.floatingCardShadow.layoutIfNeeded()
                self.headerGradient.frame = self.headerControl.bounds
                self.headerSheen.frame = self.headerControl.bounds
            }
        } else {
            blurBackdropView.alpha = 1
            dimScrimView.alpha = 1
            blankSpaceHintLabel.alpha = 1
            bodyScrollView.alpha = 1
            floatingCardShadow.frame = targetFrame
            floatingCardShadow.layoutIfNeeded()
            headerGradient.frame = headerControl.bounds
            headerSheen.frame = headerControl.bounds
        }
    }

    public func putBack(animated: Bool) {
        guard !isDismissing else { return }
        isDismissing = true
        endEditing(true)
        onWillPutBack()

        let returnRect = sourceRectProvider()
            ?? CGRect(
                x: lastTargetFrame.minX,
                y: min(bounds.maxY - 110, lastTargetFrame.minY + 140),
                width: max(240, lastTargetFrame.width),
                height: 112
            )

        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.34,
                delay: 0,
                usingSpringWithDamping: 0.86,
                initialSpringVelocity: 0.45,
                options: [.beginFromCurrentState]
            ) {
                self.blurBackdropView.alpha = 0
                self.dimScrimView.alpha = 0
                self.blankSpaceHintLabel.alpha = 0
                self.bodyScrollView.alpha = 0
                self.floatingCardShadow.transform = .identity
                self.floatingCardShadow.frame = returnRect
                self.floatingCardShadow.layoutIfNeeded()
                self.headerGradient.frame = self.headerControl.bounds
                self.headerSheen.frame = self.headerControl.bounds
            } completion: { _ in
                self.removeFromSuperview()
                self.onDidPutBack()
            }
        } else {
            removeFromSuperview()
            onDidPutBack()
        }
    }

    /// Re-measures and smoothly adjusts floating card height (e.g. when QR panel or manual Cookie input expands).
    public func refreshLayout(animated: Bool = true) {
        guard !isDismissing, bounds.width > 1 else { return }
        let targetFrame = computeFloatingCardTargetFrame(in: bounds)
        lastTargetFrame = targetFrame
        let hintY = min(bounds.height - max(safeAreaInsets.bottom, 16) - 22, targetFrame.maxY + 14)
        let apply = {
            self.floatingCardShadow.frame = targetFrame
            self.floatingCardShadow.layoutIfNeeded()
            self.headerGradient.frame = self.headerControl.bounds
            self.headerSheen.frame = self.headerControl.bounds
            self.blankSpaceHintLabel.frame = CGRect(x: 20, y: hintY, width: self.bounds.width - 40, height: 20)
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.28,
                delay: 0,
                usingSpringWithDamping: 0.86,
                initialSpringVelocity: 0.3,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: apply
            )
        } else {
            apply()
        }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        if !isDismissing && bounds.width > 1 {
            let target = computeFloatingCardTargetFrame(in: bounds)
            if abs(target.width - lastTargetFrame.width) > 1.0 || abs(target.height - lastTargetFrame.height) > 2.0 {
                lastTargetFrame = target
                if floatingCardShadow.transform == .identity {
                    floatingCardShadow.frame = target
                }
            }
            blankSpaceHintLabel.frame = CGRect(
                x: 20,
                y: min(bounds.height - max(safeAreaInsets.bottom, 16) - 22, lastTargetFrame.maxY + 14),
                width: bounds.width - 40,
                height: 20
            )
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        headerGradient.frame = headerControl.bounds
        headerSheen.frame = headerControl.bounds
        if floatingCardShadow.bounds.width > 1 && floatingCardShadow.bounds.height > 1 {
            floatingCardShadow.layer.shadowPath = UIBezierPath(
                roundedRect: floatingCardShadow.bounds,
                cornerRadius: 24
            ).cgPath
        }
        CATransaction.commit()
    }

    // MARK: - Gestures & Keyboard Avoidance

    @objc private func handleBlankSpaceTapped() {
        MarcoHaptics.selection()
        putBack(animated: true)
    }

    @objc private func handlePutBackButtonTapped() {
        MarcoHaptics.selection()
        putBack(animated: true)
    }

    @objc private func handleHeaderPan(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: self)
        let velocity = gesture.velocity(in: self)
        switch gesture.state {
        case .changed:
            let dy = translation.y >= 0 ? translation.y : translation.y * 0.25
            let progress = max(0, min(1, dy / 220))
            floatingCardShadow.transform = CGAffineTransform(translationX: 0, y: dy)
                .scaledBy(x: 1.0 - progress * 0.04, y: 1.0 - progress * 0.04)
            blurBackdropView.alpha = 1.0 - progress * 0.45
            dimScrimView.alpha = 1.0 - progress * 0.45
        case .ended, .cancelled:
            if translation.y > 72 || velocity.y > 540 {
                MarcoHaptics.selection()
                putBack(animated: true)
            } else {
                UIView.animate(
                    withDuration: 0.30,
                    delay: 0,
                    usingSpringWithDamping: 0.80,
                    initialSpringVelocity: 0.5,
                    options: [.allowUserInteraction, .beginFromCurrentState]
                ) {
                    self.floatingCardShadow.transform = .identity
                    self.blurBackdropView.alpha = 1
                    self.dimScrimView.alpha = 1
                }
            }
        default:
            break
        }
    }

    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        let pt = touch.location(in: self)
        return !floatingCardShadow.frame.contains(pt)
    }

    private func registerKeyboardObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleKeyboardFrameChanged(_:)),
            name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil
        )
    }

    @objc private func handleKeyboardFrameChanged(_ note: Notification) {
        guard !isDismissing,
              let endFrameScreen = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
        else { return }
        let localEnd = convert(endFrameScreen, from: nil)
        let overlap = max(0, bounds.maxY - localEnd.minY)
        keyboardOverlapHeight = overlap
        bodyScrollView.contentInset.bottom = overlap > 0 ? 16 : 0
        refreshLayout(animated: true)
    }
}

// MARK: - Apple Wallet Stacked Card Deck Container

/// Renders an ordered list of `MarcoWalletCardSpec` items as an interactive, 3D-layered Apple Wallet card stack.
/// In collapsed stack state, cards cascade with subtle 3D depth tilt, progressive scale taper, and elevated cast shadows.
/// Tapping any card with an `expandedBodyBuilder` smoothly springs that card upward into a floating overlay stage
/// showing its full interactive content while non-selected cards recede underneath; tapping any blank space puts it back.
public final class MarcoWalletCardStackView: UIView {
    public var collapsedPeekHeight: CGFloat = 52 {
        didSet {
            if abs(oldValue - collapsedPeekHeight) > 0.5 {
                invalidateIntrinsicContentSize()
                setNeedsLayout()
            }
        }
    }

    public var frontCardHeight: CGFloat = 132 {
        didSet {
            if abs(oldValue - frontCardHeight) > 0.5 {
                invalidateIntrinsicContentSize()
                setNeedsLayout()
            }
        }
    }

    public var fannedCardSpacing: CGFloat = 12

    /// Optional explicit host view for presenting the floating lifted card overlay (defaults to `window ?? nearestVC.view`).
    public weak var floatingStageHostView: UIView?

    public private(set) var isFanned: Bool = false
    public private(set) var liftedCardId: String?

    private var currentSpecs: [MarcoWalletCardSpec] = []
    private var cardViews: [MarcoWalletCardView] = []
    private var emptyCardView: UIControl?
    private var lastHeight: CGFloat = 0
    private weak var activeOverlay: MarcoWalletFloatingCardOverlayView?

    public var cardCountForTesting: Int { cardViews.count }
    public var liftedCardIdForTesting: String? { liftedCardId }
    public var isFloatingCardVisibleForTesting: Bool { activeOverlay?.superview != nil }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        activeOverlay?.removeFromSuperview()
    }

    /// Updates the deck with a new set of card specs, reusing existing views where possible.
    /// If a card is currently lifted, refreshes its floating header in place without dismissing it.
    public func setCards(
        _ specs: [MarcoWalletCardSpec],
        emptyState: (icon: String, title: String, subtitle: String, onTap: (() -> Void)?)? = nil
    ) {
        clearEmptyCard()
        currentSpecs = specs

        if specs.isEmpty {
            if activeOverlay != nil {
                putBackLiftedCard(animated: false)
            }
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
            card.configure(with: spec) { [weak self] in
                self?.handleCardTapped(spec: spec)
            }
            bringSubviewToFront(card)
        }

        if let activeId = liftedCardId {
            if let updatedSpec = specs.first(where: { $0.id == activeId }) {
                activeOverlay?.updateSpec(updatedSpec)
            } else {
                putBackLiftedCard(animated: false)
            }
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
                withDuration: 0.38,
                delay: 0,
                usingSpringWithDamping: 0.82,
                initialSpringVelocity: 0.48,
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

    /// Programmatically lifts the card matching `id` out of the deck into floating focus.
    @discardableResult
    public func liftCard(withId id: String, animated: Bool = true) -> Bool {
        guard let spec = currentSpecs.first(where: { $0.id == id }) else { return false }
        handleCardTapped(spec: spec, animated: animated)
        return liftedCardId == id
    }

    /// Smoothly springs the currently lifted floating card back into its slot in the deck.
    public func putBackLiftedCard(animated: Bool = true) {
        if let overlay = activeOverlay {
            overlay.putBack(animated: animated)
        } else {
            liftedCardId = nil
            restoreRecessedDeckCards(animated: animated)
        }
    }

    /// Refreshes the floating card's layout height (e.g. when inline QR or manual input expands).
    public func refreshFloatingCardLayout(animated: Bool = true) {
        activeOverlay?.refreshLayout(animated: animated)
    }

    /// Testing helper simulating a user tap on the blank backdrop outside the floating lifted card.
    public func tapBlankSpaceToPutBackForTesting(animated: Bool = false) {
        putBackLiftedCard(animated: animated)
    }

    private func handleCardTapped(spec: MarcoWalletCardSpec, animated: Bool = true) {
        guard let bodyBuilder = spec.expandedBodyBuilder else {
            spec.onTap()
            return
        }
        guard let hostView = resolveFloatingStageHostView() else {
            spec.onTap()
            return
        }
        if let existing = activeOverlay {
            if existing.cardId == spec.id {
                return
            }
            existing.putBack(animated: false)
        }

        spec.onTap()
        let bodyView = bodyBuilder()
        liftedCardId = spec.id

        let overlay = MarcoWalletFloatingCardOverlayView(
            spec: spec,
            expandedBody: bodyView,
            sourceRectProvider: { [weak self, weak hostView] in
                guard let self = self,
                      let hostView = hostView,
                      let cardView = self.cardViews.first(where: { $0.cardId == spec.id })
                else {
                    return nil
                }
                return cardView.convert(cardView.bounds, to: hostView)
            },
            onWillPutBack: { [weak self] in
                self?.restoreRecessedDeckCards(animated: animated)
            },
            onDidPutBack: { [weak self] in
                guard let self = self else { return }
                if self.liftedCardId == spec.id {
                    self.liftedCardId = nil
                }
                self.activeOverlay = nil
                self.restoreRecessedDeckCards(animated: false)
                spec.onPutBack?()
            }
        )
        activeOverlay = overlay
        recessNonSelectedDeckCards(selectedId: spec.id, animated: animated)
        overlay.present(in: hostView, animated: animated)
    }

    private func resolveFloatingStageHostView() -> UIView? {
        if let explicit = floatingStageHostView, explicit.bounds.width > 1 {
            return explicit
        }
        if let win = window {
            return win
        }
        var responder: UIResponder? = next
        var highestVCView: UIView?
        while let current = responder {
            if let vc = current as? UIViewController, vc.isViewLoaded, vc.view.bounds.width > 1 {
                highestVCView = vc.view
            }
            responder = current.next
        }
        return highestVCView ?? superview
    }

    private func recessNonSelectedDeckCards(selectedId: String, animated: Bool) {
        let apply = {
            for card in self.cardViews {
                if card.cardId == selectedId {
                    card.alpha = 0.0
                } else {
                    card.alpha = 0.36
                    var t = card.restingTransform3D
                    t = CATransform3DTranslate(t, 0, 14, -20)
                    t = CATransform3DScale(t, 0.94, 0.94, 1.0)
                    card.layer.transform = t
                }
            }
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.36,
                delay: 0,
                usingSpringWithDamping: 0.84,
                initialSpringVelocity: 0.35,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: apply
            )
        } else {
            apply()
        }
    }

    private func restoreRecessedDeckCards(animated: Bool) {
        let apply = {
            for card in self.cardViews {
                card.alpha = 1.0
                card.layer.transform = card.restingTransform3D
            }
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.34,
                delay: 0,
                usingSpringWithDamping: 0.84,
                initialSpringVelocity: 0.4,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: apply
            )
        } else {
            apply()
        }
    }

    public override var intrinsicContentSize: CGSize {
        if emptyCardView != nil {
            return CGSize(width: UIView.noIntrinsicMetric, height: 96)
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
            empty.frame = CGRect(x: 0, y: 0, width: w, height: 96)
            return
        }

        let count = cardViews.count
        guard count > 0 else { return }

        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        var y: CGFloat = 0
        for (idx, card) in cardViews.enumerated() {
            let isFront = (idx == count - 1)
            let cardH: CGFloat = frontCardHeight
            let depthFromFront = max(0, count - 1 - idx)
            let cappedDepth = min(depthFromFront, 6)

            // Progressive horizontal taper & 3D perspective pitch give back passes real physical card-pack depth
            let edgeInset: CGFloat = isFanned ? 0 : CGFloat(cappedDepth) * 1.4
            var resting3D = CATransform3DIdentity
            if !isFanned && !reduceMotion && cappedDepth > 0 {
                resting3D.m34 = -1.0 / 950.0
                let scale = max(0.935, 1.0 - CGFloat(cappedDepth) * 0.010)
                let pitchRadians = -CGFloat(min(cappedDepth, 4)) * (0.65 * .pi / 180.0)
                resting3D = CATransform3DScale(resting3D, scale, 1.0, 1.0)
                resting3D = CATransform3DRotate(resting3D, pitchRadians, 1.0, 0.0, 0.0)
            }
            card.restingTransform3D = resting3D

            card.layer.transform = CATransform3DIdentity
            card.frame = CGRect(x: edgeInset, y: y, width: max(1, w - edgeInset * 2), height: cardH)
            card.layoutIfNeeded()

            if let liftedId = liftedCardId {
                if card.cardId == liftedId {
                    card.alpha = 0.0
                    card.layer.transform = resting3D
                } else {
                    card.alpha = 0.36
                    var t = resting3D
                    t = CATransform3DTranslate(t, 0, 14, -20)
                    t = CATransform3DScale(t, 0.94, 0.94, 1.0)
                    card.layer.transform = t
                }
            } else {
                card.alpha = 1.0
                card.layer.transform = resting3D
            }

            card.layer.shadowOpacity = (idx == 0 && !isFanned) ? 0.14 : 0.28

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
        card.applyContinuousCorners(20)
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
        badge.widthAnchor.constraint(equalToConstant: 42).isActive = true
        badge.heightAnchor.constraint(equalToConstant: 42).isActive = true

        let iconView = UIImageView(image: MarcoSymbols.image(
            icon,
            pointSize: 18,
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

        if onTap != nil {
            let plusView = UIImageView(image: MarcoSymbols.image(
                "plus.circle.fill",
                pointSize: 22,
                weight: .semibold,
                hierarchicalColor: MarcoColors.accentTint
            ))
            plusView.translatesAutoresizingMaskIntoConstraints = false
            plusView.contentMode = .scaleAspectFit
            plusView.setContentHuggingPriority(.required, for: .horizontal)
            hStack.addArrangedSubview(plusView)
        }

        card.addSubview(hStack)
        NSLayoutConstraint.activate([
            hStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            hStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            hStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            hStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14),
        ])

        if let handler = onTap {
            card.addAction(UIAction { _ in
                MarcoHaptics.selection()
                handler()
            }, for: .touchUpInside)
        }

        addSubview(card)
        emptyCardView = card
    }
}

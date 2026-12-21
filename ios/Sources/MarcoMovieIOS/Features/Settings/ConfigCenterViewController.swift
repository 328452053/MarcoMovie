// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Unified Config Center (1:1 Port of flutter/lib/ui/netdisk_sheet.dart)

import MarcoIOSCore
import UIKit
import UniformTypeIdentifiers

// MARK: - Brand Visual Styling for All 11 Personal Netdisks

internal struct NetdiskBrandStyle {
    let provider: NetdiskProvider
    let colorStart: UIColor
    let colorEnd: UIColor
    let symbolName: String
    let shortTag: String
    let manualPlaceholder: String
    let supportsNativeQr: Bool
    let supportsPersonalBrowse: Bool

    static func style(for provider: NetdiskProvider) -> NetdiskBrandStyle {
        switch provider {
        case .quark:
            return NetdiskBrandStyle(
                provider: .quark,
                colorStart: UIColor(red: 0.24, green: 0.42, blue: 0.98, alpha: 1.0),
                colorEnd: UIColor(red: 0.36, green: 0.24, blue: 0.88, alpha: 1.0),
                symbolName: "bolt.circle.fill",
                shortTag: "夸父4K",
                manualPlaceholder: "粘贴夸克 Cookie（含 __pus / __puus）…",
                supportsNativeQr: true,
                supportsPersonalBrowse: true
            )
        case .uc:
            return NetdiskBrandStyle(
                provider: .uc,
                colorStart: UIColor(red: 0.98, green: 0.54, blue: 0.14, alpha: 1.0),
                colorEnd: UIColor(red: 0.88, green: 0.32, blue: 0.12, alpha: 1.0),
                symbolName: "flame.fill",
                shortTag: "优汐4K",
                manualPlaceholder: "粘贴 UC 网盘 Cookie（含 __pus / __puus）…",
                supportsNativeQr: true,
                supportsPersonalBrowse: true
            )
        case .ali:
            return NetdiskBrandStyle(
                provider: .ali,
                colorStart: UIColor(red: 0.38, green: 0.40, blue: 0.96, alpha: 1.0),
                colorEnd: UIColor(red: 0.24, green: 0.26, blue: 0.78, alpha: 1.0),
                symbolName: "icloud.fill",
                shortTag: "阿狸4K",
                manualPlaceholder: "粘贴阿里云盘 refresh_token 或 ali_token=…",
                supportsNativeQr: true,
                supportsPersonalBrowse: true
            )
        case .baidu:
            return NetdiskBrandStyle(
                provider: .baidu,
                colorStart: UIColor(red: 0.06, green: 0.54, blue: 0.96, alpha: 1.0),
                colorEnd: UIColor(red: 0.04, green: 0.34, blue: 0.82, alpha: 1.0),
                symbolName: "cloud.fill",
                shortTag: "嘟嘟4K",
                manualPlaceholder: "粘贴百度网盘 Cookie（含 BDUSS / STOKEN）…",
                supportsNativeQr: true,
                supportsPersonalBrowse: true
            )
        case .drive115:
            return NetdiskBrandStyle(
                provider: .drive115,
                colorStart: UIColor(red: 0.08, green: 0.66, blue: 0.58, alpha: 1.0),
                colorEnd: UIColor(red: 0.05, green: 0.44, blue: 0.46, alpha: 1.0),
                symbolName: "externaldrive.fill.badge.icloud",
                shortTag: "115原画",
                manualPlaceholder: "粘贴 115 Cookie（含 UID / CID / SEID）…",
                supportsNativeQr: true,
                supportsPersonalBrowse: true
            )
        case .xunlei:
            return NetdiskBrandStyle(
                provider: .xunlei,
                colorStart: UIColor(red: 0.220, green: 0.741, blue: 0.973, alpha: 1.0),
                colorEnd: UIColor(red: 0.008, green: 0.518, blue: 0.780, alpha: 1.0),
                symbolName: "bolt.fill",
                shortTag: "迅雷4K",
                manualPlaceholder: "粘贴迅雷云盘 Cookie 或 refresh_token / access_token…",
                supportsNativeQr: false,
                supportsPersonalBrowse: true
            )
        case .guangya:
            return NetdiskBrandStyle(
                provider: .guangya,
                colorStart: UIColor(red: 0.984, green: 0.749, blue: 0.141, alpha: 1.0),
                colorEnd: UIColor(red: 0.918, green: 0.345, blue: 0.047, alpha: 1.0),
                symbolName: "sparkles",
                shortTag: "光鸭4K",
                manualPlaceholder: "粘贴光鸭网盘 Cookie 或会话 Token…",
                supportsNativeQr: false,
                supportsPersonalBrowse: true
            )
        case .tianyi:
            return NetdiskBrandStyle(
                provider: .tianyi,
                colorStart: UIColor(red: 0.376, green: 0.647, blue: 0.980, alpha: 1.0),
                colorEnd: UIColor(red: 0.114, green: 0.306, blue: 0.847, alpha: 1.0),
                symbolName: "cloud.fill",
                shortTag: "天翼189",
                manualPlaceholder: "粘贴天翼云盘 Cookie（含 COOKIE_LOGIN_USER / SESSIONKEY）…",
                supportsNativeQr: false,
                supportsPersonalBrowse: true
            )
        case .yidong:
            return NetdiskBrandStyle(
                provider: .yidong,
                colorStart: UIColor(red: 0.204, green: 0.827, blue: 0.600, alpha: 1.0),
                colorEnd: UIColor(red: 0.055, green: 0.647, blue: 0.914, alpha: 1.0),
                symbolName: "antenna.radiowaves.left.and.right",
                shortTag: "移动139",
                manualPlaceholder: "粘贴移动云盘 Cookie（含 ORCHES-C-TOKEN / authorization）…",
                supportsNativeQr: false,
                supportsPersonalBrowse: true
            )
        case .pan123:
            return NetdiskBrandStyle(
                provider: .pan123,
                colorStart: UIColor(red: 0.388, green: 0.400, blue: 0.945, alpha: 1.0),
                colorEnd: UIColor(red: 0.263, green: 0.220, blue: 0.792, alpha: 1.0),
                symbolName: "tray.full.fill",
                shortTag: "123云盘",
                manualPlaceholder: "粘贴 123 云盘 Cookie 或 authorToken…",
                supportsNativeQr: false,
                supportsPersonalBrowse: true
            )
        case .pikpak:
            return NetdiskBrandStyle(
                provider: .pikpak,
                colorStart: UIColor(red: 0.486, green: 0.227, blue: 0.929, alpha: 1.0),
                colorEnd: UIColor(red: 0.145, green: 0.388, blue: 0.922, alpha: 1.0),
                symbolName: "paperplane.fill",
                shortTag: "PikPak",
                manualPlaceholder: "粘贴 PikPak refresh_token / access_token 或 Cookie…",
                supportsNativeQr: false,
                supportsPersonalBrowse: true
            )
        }
    }
}

// MARK: - Expandable Brand Netdisk Card

private final class ExpandableNetdiskCardView: UIView {
    let provider: NetdiskProvider
    private let brand: NetdiskBrandStyle

    private let mainStack = UIStackView()
    private let headerControl = UIControl()
    private let badgeView = MarcoGradientSquircleView(cornerRadius: 12, iconSize: 28)
    private let titleLabel = UILabel()
    private let lineTagLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let statusPill = UILabel()
    private let chevronView = UIImageView()

    private lazy var detailStack = UIStackView()
    private lazy var divider = UIView()
    private lazy var ucDualQrRow = UIStackView()
    private lazy var actionRowPrimary = UIStackView()
    private lazy var openAppAuthButton = UIButton(type: .system)
    private lazy var qrAuthButton = UIButton(type: .system)
    private lazy var ucTvQrAuthButton = UIButton(type: .system)
    private lazy var webAuthButton = UIButton(type: .system)

    private lazy var actionRowSecondary = UIStackView()
    private lazy var browseButton = UIButton(type: .system)
    private lazy var logoutButton = UIButton(type: .system)

    // Inline QR Container
    private lazy var qrContainer = UIView()
    private lazy var qrImageView = UIImageView()
    private lazy var qrSpinner = UIActivityIndicatorView(style: .medium)
    private lazy var qrStatusLabel = UILabel()
    private lazy var qrActionsStack = UIStackView()
    private lazy var qrOpenAppButton = UIButton(type: .system)
    private lazy var qrShareButton = UIButton(type: .system)
    private lazy var qrRefreshButton = UIButton(type: .system)
    private lazy var qrCancelButton = UIButton(type: .system)

    // Inline Manual Cookie/Token Box (lazy so collapsed cards never allocate TextKit 2 UITextView on open)
    private lazy var manualContainer = UIView()
    private lazy var manualHeaderLabel = UILabel()
    private lazy var manualTextView = UITextView()
    private lazy var manualFeedbackLabel = UILabel()
    private lazy var manualButtonsStack = UIStackView()
    private lazy var pasteButton = UIButton(type: .system)
    private lazy var verifySaveButton = UIButton(type: .system)

    var onToggleExpand: (() -> Void)?
    var onOpenAppAuth: (() -> Void)?
    var onWebAuth: (() -> Void)?
    var onStartQr: (() -> Void)?
    var onStartUcTvQr: (() -> Void)?
    var onRefreshQr: (() -> Void)?
    var onCancelQr: (() -> Void)?
    var onOpenQrApp: (() -> Void)?
    var onShareQr: ((UIView) -> Void)?
    var onBrowse: (() -> Void)?
    var onQuickSync: (() -> Void)?
    var onLogout: (() -> Void)?
    var onSaveManual: ((String) -> Void)?

    private var isExpandedState = false
    private var isDetailBodyBuilt = false
    private var isFloatingEmbedMode = false
    private var lastAppliedCredential: String = ""
    var isDetailBodyBuiltForTesting: Bool { isDetailBodyBuilt }

    init(provider: NetdiskProvider) {
        self.provider = provider
        self.brand = NetdiskBrandStyle.style(for: provider)
        super.init(frame: .zero)
        badgeView.configure(brand: MarcoResourceBrandIcon.from(provider: provider), iconSize: 28, cornerRadius: 12)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = MarcoColors.cardSurface
        applyContinuousCorners(MarcoRadii.card)
        applyHairlineBorder()

        mainStack.translatesAutoresizingMaskIntoConstraints = false
        mainStack.axis = .vertical
        mainStack.spacing = 0
        addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: topAnchor),
            mainStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: trailingAnchor),
            mainStack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        setupHeader()
    }

    private func setupHeader() {
        headerControl.translatesAutoresizingMaskIntoConstraints = false
        headerControl.addTarget(self, action: #selector(handleHeaderTap), for: .touchUpInside)
        mainStack.addArrangedSubview(headerControl)

        badgeView.translatesAutoresizingMaskIntoConstraints = false
        badgeView.isUserInteractionEnabled = false
        headerControl.addSubview(badgeView)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = provider.displayName
        titleLabel.font = MarcoTypography.bodySemibold
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        lineTagLabel.translatesAutoresizingMaskIntoConstraints = false
        lineTagLabel.text = "  \(brand.shortTag)  "
        lineTagLabel.font = MarcoTypography.badge
        lineTagLabel.textColor = brand.colorStart
        lineTagLabel.backgroundColor = brand.colorStart.withAlphaComponent(0.14)
        lineTagLabel.applyContinuousCorners(6)
        lineTagLabel.lineBreakMode = .byTruncatingTail
        lineTagLabel.setContentHuggingPriority(.required, for: .horizontal)
        lineTagLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = MarcoTypography.caption
        subtitleLabel.textColor = MarcoColors.secondaryText
        subtitleLabel.numberOfLines = (provider == .uc) ? 2 : 1
        subtitleLabel.lineBreakMode = .byTruncatingTail

        statusPill.translatesAutoresizingMaskIntoConstraints = false
        statusPill.font = MarcoTypography.badge
        statusPill.textAlignment = .center
        statusPill.applyContinuousCorners(9)
        statusPill.setContentHuggingPriority(.required, for: .horizontal)
        statusPill.setContentCompressionResistancePriority(.required, for: .horizontal)

        chevronView.translatesAutoresizingMaskIntoConstraints = false
        chevronView.image = MarcoSymbols.image(
            "chevron.down",
            pointSize: 13,
            weight: .semibold,
            hierarchicalColor: MarcoColors.tertiaryText
        )
        chevronView.contentMode = .scaleAspectFit

        headerControl.addSubview(titleLabel)
        headerControl.addSubview(lineTagLabel)
        headerControl.addSubview(subtitleLabel)
        headerControl.addSubview(statusPill)
        headerControl.addSubview(chevronView)

        NSLayoutConstraint.activate([
            headerControl.heightAnchor.constraint(greaterThanOrEqualToConstant: 70),

            badgeView.leadingAnchor.constraint(equalTo: headerControl.leadingAnchor, constant: 14),
            badgeView.centerYAnchor.constraint(equalTo: headerControl.centerYAnchor),
            badgeView.widthAnchor.constraint(equalToConstant: 42),
            badgeView.heightAnchor.constraint(equalToConstant: 42),

            titleLabel.topAnchor.constraint(equalTo: headerControl.topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: badgeView.trailingAnchor, constant: 12),

            lineTagLabel.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            lineTagLabel.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: 6),
            lineTagLabel.trailingAnchor.constraint(lessThanOrEqualTo: statusPill.leadingAnchor, constant: -6),
            lineTagLabel.heightAnchor.constraint(equalToConstant: 18),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevronView.leadingAnchor, constant: -10),
            subtitleLabel.bottomAnchor.constraint(equalTo: headerControl.bottomAnchor, constant: -14),

            chevronView.trailingAnchor.constraint(equalTo: headerControl.trailingAnchor, constant: -14),
            chevronView.centerYAnchor.constraint(equalTo: headerControl.centerYAnchor),
            chevronView.widthAnchor.constraint(equalToConstant: 14),
            chevronView.heightAnchor.constraint(equalToConstant: 14),

            statusPill.trailingAnchor.constraint(equalTo: chevronView.leadingAnchor, constant: -8),
            statusPill.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            statusPill.heightAnchor.constraint(equalToConstant: 20),
        ])
    }

    private func ensureDetailBodyBuiltIfNeeded() {
        guard !isDetailBodyBuilt else { return }
        isDetailBodyBuilt = true
        setupDetailBody()
    }

    private func setupDetailBody() {
        detailStack.axis = .vertical
        detailStack.spacing = 12
        detailStack.isLayoutMarginsRelativeArrangement = true
        detailStack.layoutMargins = isFloatingEmbedMode
            ? UIEdgeInsets(top: 2, left: 0, bottom: 2, right: 0)
            : UIEdgeInsets(top: 0, left: 14, bottom: 14, right: 14)
        detailStack.isHidden = !isExpandedState
        mainStack.addArrangedSubview(detailStack)

        divider.backgroundColor = MarcoColors.separator
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.isHidden = isFloatingEmbedMode
        let dividerH = divider.heightAnchor.constraint(equalToConstant: 1.0 / max(UIScreen.main.scale, 1.0))
        dividerH.priority = UILayoutPriority(999)
        dividerH.isActive = true
        detailStack.addArrangedSubview(divider)

        // Row 1: Open Native App Auth (when supported) + QR Login (when supported) + Web Auth
        let supportsNativeApp = NetdiskService.supportsNativeAppLaunch(driveKey: provider.rawValue)

        styleActionPill(
            openAppAuthButton,
            title: "打开 App 授权",
            symbol: "arrow.up.forward.app",
            fillColor: provider == .uc ? MarcoColors.subtleFill : brand.colorStart,
            foreground: provider == .uc ? MarcoColors.primaryText : .white
        )
        openAppAuthButton.accessibilityIdentifier = "marco.config_center.open_app.\(provider.rawValue)"
        openAppAuthButton.titleLabel?.minimumScaleFactor = 0.72
        openAppAuthButton.contentEdgeInsets = UIEdgeInsets(top: 6, left: 4, bottom: 6, right: 4)
        openAppAuthButton.addTarget(self, action: #selector(handleOpenAppAuth), for: .touchUpInside)
        openAppAuthButton.isHidden = !supportsNativeApp

        styleActionPill(
            qrAuthButton,
            title: provider == .uc ? "扫码① Cookie" : "扫码登录",
            symbol: "qrcode",
            fillColor: provider == .uc ? brand.colorStart : MarcoColors.subtleFill,
            foreground: provider == .uc ? .white : MarcoColors.primaryText
        )
        qrAuthButton.accessibilityIdentifier = provider == .uc
            ? "marco.config.uc.qr_cookie"
            : "marco.config_center.qr_auth.\(provider.rawValue)"
        qrAuthButton.titleLabel?.minimumScaleFactor = 0.75
        qrAuthButton.contentEdgeInsets = UIEdgeInsets(top: 6, left: 4, bottom: 6, right: 4)
        qrAuthButton.addTarget(self, action: #selector(handleStartQr), for: .touchUpInside)
        qrAuthButton.isHidden = !brand.supportsNativeQr

        styleActionPill(
            ucTvQrAuthButton,
            title: "扫码② TV原画",
            symbol: "tv",
            fillColor: MarcoColors.accentTint,
            foreground: .white
        )
        ucTvQrAuthButton.accessibilityIdentifier = "marco.config.uc.qr_tv_token"
        ucTvQrAuthButton.titleLabel?.minimumScaleFactor = 0.75
        ucTvQrAuthButton.contentEdgeInsets = UIEdgeInsets(top: 6, left: 6, bottom: 6, right: 6)
        ucTvQrAuthButton.addTarget(self, action: #selector(handleStartUcTvQr), for: .touchUpInside)
        ucTvQrAuthButton.isHidden = (provider != .uc)

        styleActionPill(
            webAuthButton,
            title: "网页登录",
            symbol: "safari.fill",
            fillColor: (supportsNativeApp || provider == .uc) ? MarcoColors.subtleFill : brand.colorStart,
            foreground: (supportsNativeApp || provider == .uc) ? MarcoColors.primaryText : .white
        )
        webAuthButton.accessibilityIdentifier = "marco.config_center.web_auth.\(provider.rawValue)"
        webAuthButton.titleLabel?.minimumScaleFactor = 0.75
        webAuthButton.contentEdgeInsets = UIEdgeInsets(top: 6, left: 4, bottom: 6, right: 4)
        webAuthButton.addTarget(self, action: #selector(handleWebAuth), for: .touchUpInside)

        actionRowPrimary.axis = .horizontal
        actionRowPrimary.spacing = 8
        actionRowPrimary.distribution = .fillEqually
        if provider == .uc {
            ucDualQrRow.axis = .horizontal
            ucDualQrRow.spacing = 8
            ucDualQrRow.distribution = .fillEqually
            ucDualQrRow.addArrangedSubview(qrAuthButton)
            ucDualQrRow.addArrangedSubview(ucTvQrAuthButton)
            detailStack.addArrangedSubview(ucDualQrRow)

            if supportsNativeApp {
                actionRowPrimary.addArrangedSubview(openAppAuthButton)
            }
            actionRowPrimary.addArrangedSubview(webAuthButton)
        } else if supportsNativeApp && brand.supportsNativeQr {
            actionRowPrimary.addArrangedSubview(openAppAuthButton)
            actionRowPrimary.addArrangedSubview(qrAuthButton)
            actionRowPrimary.addArrangedSubview(webAuthButton)
        } else if supportsNativeApp {
            actionRowPrimary.addArrangedSubview(openAppAuthButton)
            actionRowPrimary.addArrangedSubview(webAuthButton)
        } else if brand.supportsNativeQr {
            actionRowPrimary.addArrangedSubview(qrAuthButton)
            actionRowPrimary.addArrangedSubview(webAuthButton)
        } else {
            actionRowPrimary.addArrangedSubview(webAuthButton)
        }
        detailStack.addArrangedSubview(actionRowPrimary)

        // Row 2: Browse (or Sync to Subscriptions for extended drives) + Logout (visible when logged in)
        styleActionPill(
            browseButton,
            title: brand.supportsPersonalBrowse ? "浏览网盘文件" : "同步至订阅源",
            symbol: brand.supportsPersonalBrowse ? "folder.fill" : "arrow.triangle.2.circlepath",
            fillColor: MarcoColors.accentTint.withAlphaComponent(0.14),
            foreground: MarcoColors.accentTint
        )
        browseButton.addTarget(self, action: #selector(handleBrowse), for: .touchUpInside)

        styleActionPill(
            logoutButton,
            title: "退出登录",
            symbol: "arrow.right.square",
            fillColor: MarcoColors.destructive.withAlphaComponent(0.12),
            foreground: MarcoColors.destructive
        )
        logoutButton.addTarget(self, action: #selector(handleLogout), for: .touchUpInside)

        actionRowSecondary.axis = .horizontal
        actionRowSecondary.distribution = .fillEqually
        actionRowSecondary.spacing = 10
        actionRowSecondary.addArrangedSubview(browseButton)
        actionRowSecondary.addArrangedSubview(logoutButton)
        detailStack.addArrangedSubview(actionRowSecondary)

        // Inline QR Panel
        qrContainer.backgroundColor = MarcoColors.elevatedSurface
        qrContainer.applyContinuousCorners(14)
        qrContainer.applyHairlineBorder()
        qrContainer.isHidden = true

        let qrVStack = UIStackView()
        qrVStack.translatesAutoresizingMaskIntoConstraints = false
        qrVStack.axis = .vertical
        qrVStack.alignment = .center
        qrVStack.spacing = 10
        qrContainer.addSubview(qrVStack)

        let qrImageWrap = UIView()
        qrImageWrap.translatesAutoresizingMaskIntoConstraints = false
        qrImageWrap.backgroundColor = .white
        qrImageWrap.applyContinuousCorners(12)
        let qrWrapW = qrImageWrap.widthAnchor.constraint(equalToConstant: 172)
        let qrWrapH = qrImageWrap.heightAnchor.constraint(equalToConstant: 172)
        qrWrapW.priority = UILayoutPriority(999)
        qrWrapH.priority = UILayoutPriority(999)
        qrWrapW.isActive = true
        qrWrapH.isActive = true

        qrImageView.translatesAutoresizingMaskIntoConstraints = false
        qrImageView.contentMode = .scaleAspectFit
        qrImageWrap.addSubview(qrImageView)

        qrSpinner.translatesAutoresizingMaskIntoConstraints = false
        qrSpinner.color = .darkGray
        qrImageWrap.addSubview(qrSpinner)

        NSLayoutConstraint.activate([
            qrImageView.topAnchor.constraint(equalTo: qrImageWrap.topAnchor, constant: 8),
            qrImageView.leadingAnchor.constraint(equalTo: qrImageWrap.leadingAnchor, constant: 8),
            qrImageView.trailingAnchor.constraint(equalTo: qrImageWrap.trailingAnchor, constant: -8),
            qrImageView.bottomAnchor.constraint(equalTo: qrImageWrap.bottomAnchor, constant: -8),
            qrSpinner.centerXAnchor.constraint(equalTo: qrImageWrap.centerXAnchor),
            qrSpinner.centerYAnchor.constraint(equalTo: qrImageWrap.centerYAnchor),
        ])

        qrStatusLabel.font = MarcoTypography.caption
        qrStatusLabel.textColor = MarcoColors.secondaryText
        qrStatusLabel.textAlignment = .center
        qrStatusLabel.numberOfLines = 0

        styleCompactPill(qrOpenAppButton, title: "打开 App", symbol: "arrow.up.forward.app")
        qrOpenAppButton.addTarget(self, action: #selector(handleOpenQrApp), for: .touchUpInside)

        styleCompactPill(qrShareButton, title: "分享/保存", symbol: "square.and.arrow.up")
        qrShareButton.addTarget(self, action: #selector(handleShareQr), for: .touchUpInside)

        styleCompactPill(qrRefreshButton, title: "刷新码", symbol: "arrow.clockwise")
        qrRefreshButton.addTarget(self, action: #selector(handleRefreshQr), for: .touchUpInside)

        styleCompactPill(qrCancelButton, title: "关闭", symbol: "xmark")
        qrCancelButton.addTarget(self, action: #selector(handleCancelQr), for: .touchUpInside)

        let qrRowTop = UIStackView(arrangedSubviews: [qrOpenAppButton, qrShareButton])
        qrRowTop.axis = .horizontal
        qrRowTop.spacing = 8
        qrRowTop.distribution = .fillEqually

        let qrRowBottom = UIStackView(arrangedSubviews: [qrRefreshButton, qrCancelButton])
        qrRowBottom.axis = .horizontal
        qrRowBottom.spacing = 8
        qrRowBottom.distribution = .fillEqually

        qrActionsStack.axis = .vertical
        qrActionsStack.spacing = 8
        qrActionsStack.alignment = .fill
        qrActionsStack.addArrangedSubview(qrRowTop)
        qrActionsStack.addArrangedSubview(qrRowBottom)

        qrVStack.addArrangedSubview(qrImageWrap)
        qrVStack.addArrangedSubview(qrStatusLabel)
        qrVStack.addArrangedSubview(qrActionsStack)

        let qrBottom = qrVStack.bottomAnchor.constraint(equalTo: qrContainer.bottomAnchor, constant: -14)
        qrBottom.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            qrVStack.topAnchor.constraint(equalTo: qrContainer.topAnchor, constant: 14),
            qrVStack.leadingAnchor.constraint(equalTo: qrContainer.leadingAnchor, constant: 12),
            qrVStack.trailingAnchor.constraint(equalTo: qrContainer.trailingAnchor, constant: -12),
            qrBottom,
            qrActionsStack.widthAnchor.constraint(equalTo: qrVStack.widthAnchor),
        ])
        detailStack.addArrangedSubview(qrContainer)

        // Inline Manual Cookie/Token Panel
        manualContainer.backgroundColor = MarcoColors.elevatedSurface
        manualContainer.applyContinuousCorners(12)
        manualContainer.applyHairlineBorder()

        let manualVStack = UIStackView()
        manualVStack.translatesAutoresizingMaskIntoConstraints = false
        manualVStack.axis = .vertical
        manualVStack.spacing = 8
        manualContainer.addSubview(manualVStack)

        manualHeaderLabel.text = "手动粘贴 Cookie / Token（存入 Apple Keychain）"
        manualHeaderLabel.font = MarcoTypography.caption
        manualHeaderLabel.textColor = MarcoColors.secondaryText

        manualTextView.translatesAutoresizingMaskIntoConstraints = false
        manualTextView.font = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        manualTextView.textColor = MarcoColors.primaryText
        manualTextView.backgroundColor = MarcoColors.cardSurface
        manualTextView.autocorrectionType = .no
        manualTextView.autocapitalizationType = .none
        manualTextView.spellCheckingType = .no
        manualTextView.applyContinuousCorners(9)
        manualTextView.applyHairlineBorder()
        manualTextView.textContainerInset = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        let textHeight = manualTextView.heightAnchor.constraint(equalToConstant: 66)
        textHeight.priority = UILayoutPriority(999)
        textHeight.isActive = true

        manualFeedbackLabel.font = MarcoTypography.caption
        manualFeedbackLabel.numberOfLines = 0
        manualFeedbackLabel.isHidden = true

        styleCompactPill(pasteButton, title: "粘贴剪贴板", symbol: "doc.on.clipboard")
        pasteButton.addTarget(self, action: #selector(handlePaste), for: .touchUpInside)

        styleActionPill(
            verifySaveButton,
            title: provider == .quark ? "验证并保存" : "立即验证保存",
            symbol: "checkmark.shield.fill",
            fillColor: MarcoColors.primaryActionFill,
            foreground: MarcoColors.primaryActionForeground,
            height: 34
        )
        verifySaveButton.addTarget(self, action: #selector(handleSaveManual), for: .touchUpInside)

        manualButtonsStack.axis = .horizontal
        manualButtonsStack.spacing = 8
        manualButtonsStack.distribution = .fillEqually
        manualButtonsStack.addArrangedSubview(pasteButton)
        manualButtonsStack.addArrangedSubview(verifySaveButton)

        manualVStack.addArrangedSubview(manualHeaderLabel)
        manualVStack.addArrangedSubview(manualTextView)
        manualVStack.addArrangedSubview(manualFeedbackLabel)
        manualVStack.addArrangedSubview(manualButtonsStack)

        let manualBottom = manualVStack.bottomAnchor.constraint(equalTo: manualContainer.bottomAnchor, constant: -10)
        manualBottom.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            manualVStack.topAnchor.constraint(equalTo: manualContainer.topAnchor, constant: 10),
            manualVStack.leadingAnchor.constraint(equalTo: manualContainer.leadingAnchor, constant: 10),
            manualVStack.trailingAnchor.constraint(equalTo: manualContainer.trailingAnchor, constant: -10),
            manualBottom,
        ])
        detailStack.addArrangedSubview(manualContainer)
    }

    private func styleActionPill(
        _ button: UIButton,
        title: String,
        symbol: String,
        fillColor: UIColor,
        foreground: UIColor,
        height: CGFloat = 38
    ) {
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle(" \(title)", for: .normal)
        button.setTitleColor(foreground, for: .normal)
        button.tintColor = foreground
        button.titleLabel?.font = MarcoTypography.caption
        button.titleLabel?.lineBreakMode = .byTruncatingTail
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.85
        button.setImage(MarcoSymbols.image(symbol, pointSize: 13, weight: .semibold, hierarchicalColor: foreground), for: .normal)
        button.backgroundColor = fillColor
        button.applyContinuousCorners(10)
        button.contentEdgeInsets = UIEdgeInsets(top: 6, left: 8, bottom: 6, right: 8)
        let h = button.heightAnchor.constraint(equalToConstant: height)
        h.priority = UILayoutPriority(999)
        h.isActive = true
    }

    private func styleCompactPill(_ button: UIButton, title: String, symbol: String) {
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle(" \(title)", for: .normal)
        button.setTitleColor(MarcoColors.primaryText, for: .normal)
        button.tintColor = MarcoColors.accentTint
        button.titleLabel?.font = MarcoTypography.badge
        button.titleLabel?.lineBreakMode = .byTruncatingTail
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.85
        button.setImage(MarcoSymbols.image(symbol, pointSize: 12, weight: .medium, hierarchicalColor: MarcoColors.accentTint), for: .normal)
        button.backgroundColor = MarcoColors.subtleFill
        button.applyContinuousCorners(9)
        button.contentEdgeInsets = UIEdgeInsets(top: 6, left: 8, bottom: 6, right: 8)
        let h = button.heightAnchor.constraint(equalToConstant: 32)
        h.priority = UILayoutPriority(999)
        h.isActive = true
    }

    func update(
        isLoggedIn: Bool,
        isUsable: Bool,
        accountSummary: String,
        expanded: Bool,
        existingCredential: String,
        validationNote: (text: String, isError: Bool)?
    ) {
        isExpandedState = expanded
        chevronView.transform = expanded ? CGAffineTransform(rotationAngle: .pi) : .identity

        let ucDual: NetdiskService.UcDualCredential?
        if provider == .uc {
            let dual = NetdiskService.parseUcDualCredential(existingCredential)
            ucDual = dual
            if dual.isDualReady {
                statusPill.text = "  双凭据原画  "
                statusPill.textColor = MarcoColors.success
                statusPill.backgroundColor = MarcoColors.success.withAlphaComponent(0.15)
                subtitleLabel.text = "PC Cookie ✓ · TV 原画 Token ✓（免会员满速原画已就绪）"
            } else if dual.hasPcCookie && !dual.hasTvToken {
                statusPill.text = "  已授权  "
                statusPill.textColor = MarcoColors.success
                statusPill.backgroundColor = MarcoColors.success.withAlphaComponent(0.15)
                subtitleLabel.text = "PC Cookie ✓ · 未扫②（补扫 TV Token 解锁免会员满速原画）"
            } else if !dual.hasPcCookie && dual.hasTvToken {
                statusPill.text = "  仅 TV 令牌  "
                statusPill.textColor = MarcoColors.ratingGold
                statusPill.backgroundColor = MarcoColors.ratingGold.withAlphaComponent(0.16)
                subtitleLabel.text = "TV Token ✓ · 未扫①（补扫网页 Cookie 支持分享转存）"
            } else {
                statusPill.text = "  未登录  "
                statusPill.textColor = MarcoColors.tertiaryText
                statusPill.backgroundColor = MarcoColors.subtleFill
                subtitleLabel.text = "支持扫码①（网页 Cookie）+ 扫码②（TV 原画 Token）免会员满速"
            }
        } else {
            ucDual = nil
            if isLoggedIn && isUsable {
                statusPill.text = "  已授权  "
                statusPill.textColor = MarcoColors.success
                statusPill.backgroundColor = MarcoColors.success.withAlphaComponent(0.15)
            } else if isLoggedIn {
                statusPill.text = "  待校验  "
                statusPill.textColor = MarcoColors.ratingGold
                statusPill.backgroundColor = MarcoColors.ratingGold.withAlphaComponent(0.16)
            } else {
                statusPill.text = "  未登录  "
                statusPill.textColor = MarcoColors.tertiaryText
                statusPill.backgroundColor = MarcoColors.subtleFill
            }
            subtitleLabel.text = accountSummary
        }

        if !expanded {
            if isDetailBodyBuilt {
                detailStack.isHidden = true
            }
            return
        }

        ensureDetailBodyBuiltIfNeeded()
        detailStack.isHidden = false

        if let dual = ucDual {
            actionRowSecondary.isHidden = !(isLoggedIn || dual.hasPcCookie || dual.hasTvToken)
        } else {
            actionRowSecondary.isHidden = !isLoggedIn
        }

        if !manualTextView.isFirstResponder {
            if let dual = ucDual {
                let targetText = dual.hasPcCookie ? dual.pcCookie : ""
                if !targetText.isEmpty {
                    if manualTextView.text != targetText {
                        manualTextView.text = targetText
                    }
                    manualTextView.textColor = MarcoColors.primaryText
                } else if !lastAppliedCredential.isEmpty && !manualTextView.text.isEmpty {
                    manualTextView.text = ""
                }
                lastAppliedCredential = targetText
            } else if !existingCredential.isEmpty {
                let extracted = NetdiskSessionValidator.extractCookieHeader(
                    driveKey: provider.rawValue,
                    credential: existingCredential
                )
                if manualTextView.text != extracted {
                    manualTextView.text = extracted
                }
                manualTextView.textColor = MarcoColors.primaryText
                lastAppliedCredential = existingCredential
            } else {
                if !lastAppliedCredential.isEmpty && !manualTextView.text.isEmpty {
                    manualTextView.text = ""
                }
                lastAppliedCredential = ""
            }
        }
        manualHeaderLabel.text = brand.manualPlaceholder

        if let note = validationNote, !note.text.isEmpty {
            manualFeedbackLabel.isHidden = false
            manualFeedbackLabel.text = note.text
            manualFeedbackLabel.textColor = note.isError ? MarcoColors.destructive : MarcoColors.success
        } else {
            manualFeedbackLabel.isHidden = true
        }
    }

    func updateQrState(active: Bool, loading: Bool, qrImage: UIImage?, statusText: String, canOpenApp: Bool) {
        if !active && !isDetailBodyBuilt {
            return
        }
        if active {
            ensureDetailBodyBuiltIfNeeded()
        }
        qrContainer.isHidden = !active
        if loading {
            qrSpinner.startAnimating()
        } else {
            qrSpinner.stopAnimating()
        }
        qrImageView.image = qrImage
        qrStatusLabel.text = statusText
        qrOpenAppButton.isHidden = !canOpenApp
        qrShareButton.isEnabled = qrImage != nil
    }

    func setSavingManual(_ saving: Bool) {
        guard isDetailBodyBuilt else { return }
        verifySaveButton.isEnabled = !saving
        let title = saving ? " 正在验证…" : (provider == .quark ? " 验证并保存" : " 立即验证保存")
        verifySaveButton.setTitle(title, for: .normal)
    }

    func setModalSheetMode(_ enabled: Bool) {
        isFloatingEmbedMode = false
        headerControl.isHidden = false
        headerControl.isUserInteractionEnabled = !enabled
        chevronView.isHidden = enabled
        if enabled {
            backgroundColor = .clear
            layer.borderWidth = 0
            layer.borderColor = nil
        } else {
            backgroundColor = MarcoColors.cardSurface
            applyHairlineBorder()
        }
        if isDetailBodyBuilt {
            divider.isHidden = false
            detailStack.layoutMargins = UIEdgeInsets(top: 0, left: 14, bottom: 14, right: 14)
        }
    }

    func setFloatingEmbedMode(_ enabled: Bool) {
        isFloatingEmbedMode = enabled
        headerControl.isHidden = enabled
        headerControl.isUserInteractionEnabled = !enabled
        chevronView.isHidden = enabled
        if enabled {
            backgroundColor = .clear
            layer.borderWidth = 0
            layer.borderColor = nil
        } else {
            backgroundColor = MarcoColors.cardSurface
            applyHairlineBorder()
        }
        if isDetailBodyBuilt {
            divider.isHidden = enabled
            detailStack.layoutMargins = enabled
                ? UIEdgeInsets(top: 2, left: 0, bottom: 2, right: 0)
                : UIEdgeInsets(top: 0, left: 14, bottom: 14, right: 14)
        }
    }

    @objc private func handleHeaderTap() {
        MarcoHaptics.selection()
        onToggleExpand?()
    }

    @objc private func handleOpenAppAuth() {
        MarcoHaptics.selection()
        onOpenAppAuth?()
    }

    @objc private func handleWebAuth() {
        MarcoHaptics.selection()
        onWebAuth?()
    }

    @objc private func handleStartQr() {
        MarcoHaptics.selection()
        onStartQr?()
    }

    @objc private func handleStartUcTvQr() {
        MarcoHaptics.selection()
        onStartUcTvQr?()
    }

    @objc private func handleRefreshQr() {
        MarcoHaptics.selection()
        if let onRefreshQr = onRefreshQr {
            onRefreshQr()
        } else {
            onStartQr?()
        }
    }

    @objc private func handleCancelQr() {
        MarcoHaptics.light()
        onCancelQr?()
    }

    @objc private func handleOpenQrApp() {
        MarcoHaptics.selection()
        onOpenQrApp?()
    }

    @objc private func handleShareQr() {
        MarcoHaptics.selection()
        onShareQr?(qrShareButton)
    }

    @objc private func handleBrowse() {
        MarcoHaptics.selection()
        if brand.supportsPersonalBrowse {
            onBrowse?()
        } else {
            onQuickSync?()
        }
    }

    @objc private func handleLogout() {
        MarcoHaptics.warning()
        onLogout?()
    }

    @objc private func handlePaste() {
        MarcoHaptics.light()
        if let str = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines), !str.isEmpty {
            manualTextView.text = str
            manualTextView.textColor = MarcoColors.primaryText
        }
    }

    @objc private func handleSaveManual() {
        MarcoHaptics.selection()
        manualTextView.resignFirstResponder()
        onSaveManual?(manualTextView.text ?? "")
    }
}

// MARK: - Compact Netdisk Action Popup Sheet (Lifted from Stacked Wallet Card)

private final class NetdiskDriveActionSheetViewController: UIViewController {
    let provider: NetdiskProvider
    private let cardView: ExpandableNetdiskCardView
    private let onDismissed: () -> Void

    private let headerBar = UIView()
    private let titleLabel = UILabel()
    private let closeButton = UIButton(type: .system)
    private let scrollView = UIScrollView()
    private let contentWrapper = UIView()
    private var didFireDismiss = false

    init(
        provider: NetdiskProvider,
        cardView: ExpandableNetdiskCardView,
        onDismissed: @escaping () -> Void
    ) {
        self.provider = provider
        self.cardView = cardView
        self.onDismissed = onDismissed
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MarcoColors.canvasBackground
        view.accessibilityIdentifier = "marco.config_center.drive_popup.\(provider.rawValue)"

        let brand = NetdiskBrandStyle.style(for: provider)

        // Subtle tinted header accent strip
        headerBar.translatesAutoresizingMaskIntoConstraints = false
        headerBar.backgroundColor = MarcoColors.cardSurface
        view.addSubview(headerBar)

        let accentDot = UIView()
        accentDot.translatesAutoresizingMaskIntoConstraints = false
        accentDot.backgroundColor = brand.colorStart
        accentDot.layer.cornerRadius = 4
        headerBar.addSubview(accentDot)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = "\(provider.displayName) · 授权与管理"
        titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .bold)
        titleLabel.textColor = MarcoColors.primaryText
        headerBar.addSubview(titleLabel)

        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.setImage(
            MarcoSymbols.image("xmark.circle.fill", pointSize: 22, weight: .medium, hierarchicalColor: MarcoColors.tertiaryText),
            for: .normal
        )
        closeButton.accessibilityLabel = "关闭"
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        headerBar.addSubview(closeButton)

        let hairline = UIView()
        hairline.translatesAutoresizingMaskIntoConstraints = false
        hairline.backgroundColor = MarcoColors.separator
        headerBar.addSubview(hairline)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        scrollView.keyboardDismissMode = .interactive
        scrollView.contentInset.bottom = 24
        scrollView.verticalScrollIndicatorInsets.bottom = 24
        view.addSubview(scrollView)

        contentWrapper.translatesAutoresizingMaskIntoConstraints = false
        contentWrapper.backgroundColor = MarcoColors.cardSurface
        contentWrapper.applyContinuousCorners(MarcoRadii.card)
        contentWrapper.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        scrollView.addSubview(contentWrapper)

        cardView.removeFromSuperview()
        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.setModalSheetMode(true)
        contentWrapper.addSubview(cardView)

        NSLayoutConstraint.activate([
            headerBar.topAnchor.constraint(equalTo: view.topAnchor),
            headerBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            headerBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            headerBar.heightAnchor.constraint(equalToConstant: 56),

            accentDot.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor, constant: 18),
            accentDot.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor, constant: 2),
            accentDot.widthAnchor.constraint(equalToConstant: 8),
            accentDot.heightAnchor.constraint(equalToConstant: 8),

            titleLabel.leadingAnchor.constraint(equalTo: accentDot.trailingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor, constant: 2),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -10),

            closeButton.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor, constant: -14),
            closeButton.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor, constant: 2),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),

            hairline.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor),
            hairline.bottomAnchor.constraint(equalTo: headerBar.bottomAnchor),
            hairline.heightAnchor.constraint(equalToConstant: 1.0 / max(UIScreen.main.scale, 1.0)),

            scrollView.topAnchor.constraint(equalTo: headerBar.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            contentWrapper.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 14),
            contentWrapper.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 14),
            contentWrapper.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -14),
            contentWrapper.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -20),

            cardView.topAnchor.constraint(equalTo: contentWrapper.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: contentWrapper.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: contentWrapper.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: contentWrapper.bottomAnchor),
        ])

        let nc = NotificationCenter.default
        nc.addObserver(
            self,
            selector: #selector(handleKeyboardWillChangeFrame(_:)),
            name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil
        )
        nc.addObserver(
            self,
            selector: #selector(handleKeyboardWillHide(_:)),
            name: UIResponder.keyboardWillHideNotification,
            object: nil
        )
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || navigationController?.isBeingDismissed == true {
            fireDismissOnce()
        }
    }

    private func fireDismissOnce() {
        guard !didFireDismiss else { return }
        didFireDismiss = true
        onDismissed()
    }

    @objc private func closeTapped() {
        MarcoHaptics.light()
        dismiss(animated: true) { [weak self] in
            self?.fireDismissOnce()
        }
    }

    @objc private func handleKeyboardWillChangeFrame(_ note: Notification) {
        guard let endFrame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        let localFrame = view.convert(endFrame, from: nil)
        let overlap = max(0, view.bounds.maxY - localFrame.minY - view.safeAreaInsets.bottom)
        let inset = max(24, overlap + 16)
        scrollView.contentInset.bottom = inset
        scrollView.verticalScrollIndicatorInsets.bottom = inset
    }

    @objc private func handleKeyboardWillHide(_ note: Notification) {
        scrollView.contentInset.bottom = 24
        scrollView.verticalScrollIndicatorInsets.bottom = 24
    }
}

// MARK: - Unified Physical Card Wallet Hub (订阅 | 直播 | 网盘 + Pinch-to-Zoom + Shared-Element Detail Dock)

public final class ConfigCenterViewController: UIViewController, UIDocumentPickerDelegate {
    private static var displayProviders: [NetdiskProvider] {
        NetdiskProvider.defaultOrder
    }

    private let store: AppStateStore
    private let initialDriveFilter: NetdiskProvider?
    private let focusSourceConfigCenters: Bool
    private var activeTab: MarcoWalletHubTab

    /// Optional callback invoked when right navigation bar items refresh (used when embedded by `SourcesSettingsViewController`).
    internal var onNavigationItemsUpdated: (([UIBarButtonItem]) -> Void)?

    /// Exposed for layout verification tests to assert full-width non-shrunk top layout.
    public var mainContentStackForTesting: UIStackView { contentStack }

    /// Exposed for performance regression tests verifying collapsed netdisk cards do not eagerly construct UITextView detail bodies on load.
    public var builtDetailCardCountForTesting: Int {
        driveCards.values.filter(\.isDetailBodyBuiltForTesting).count
    }

    /// Exposed for simulator QA verifying interactive physical card deck, pinch-to-zoom, and 3-way tab switching.
    public var sourceCentersWalletDeckForTesting: MarcoWalletCardStackView { walletDeck }
    public var netdiskWalletDeckForTesting: MarcoWalletCardStackView { walletDeck }
    public var subscriptionsWalletDeckForTesting: MarcoWalletCardStackView { walletDeck }
    public var liveSourcesWalletDeckForTesting: MarcoWalletCardStackView { walletDeck }
    public var activeWalletTabForTesting: MarcoWalletHubTab { activeTab }
    public var floatingTabBarForTesting: MarcoFloatingDeckTabBarView { floatingTabBar }

    public func selectWalletTabForTesting(_ tab: MarcoWalletHubTab, animated: Bool = false) {
        selectTab(tab, animated: animated)
    }

    // Minimal Editorial Studio Header (opaque MarcoColors.cardSurface — never dark smoky MarcoGlassSurfaceView)
    private let summaryCard = UIView()
    private let contentStack = UIStackView()
    private var contentLeadingConstraint: NSLayoutConstraint?
    private var contentTrailingConstraint: NSLayoutConstraint?
    private let summaryTitleLabel = UILabel()
    private let summaryCountPill = UILabel()
    private let spacingModePillButton = UIButton(type: .system)
    private let summaryStatsLabel = UILabel()

    // Slim horizontal contextual 1-tap utility strip (changes cleanly per active tab)
    private let utilityScrollView = UIScrollView()
    private let utilityPillStack = UIStackView()
    private let syncAllButton = UIButton(type: .system)
    private let priorityButton = UIButton(type: .system)
    private let validateAllButton = UIButton(type: .system)
    private let lanTransferButton = UIButton(type: .system)
    private let batchSitesPillButton = UIButton(type: .system)
    private let spiderGatewayPillButton = UIButton(type: .system)
    private let runtimesPillButton = UIButton(type: .system)
    private let addRemoteLivePillButton = UIButton(type: .system)
    private let importLocalLivePillButton = UIButton(type: .system)
    private let privacyImportButton = UIButton(type: .system)
    private let priorityStripView = UIView()
    private let prioritySummaryLabel = UILabel()

    // Transient feedback receipt banner (hidden until sync / mutation produces a status receipt)
    private let syncReceiptBanner = UIView()
    private let syncReceiptLabel = UILabel()
    private var receiptHideWorkItem: DispatchWorkItem?

    // Full-Canvas Interactive Physical Card Deck + Bottom Floating 3-Way Pill Dock
    private let walletDeck = MarcoWalletCardStackView()
    private let bottomFadeLayer = CAGradientLayer()
    private let bottomFadeView = UIView()
    private let floatingTabBar = MarcoFloatingDeckTabBarView()

    // Top-right nav bar buttons (+ 添加源 & ··· 更多管理)
    private let addSourceNavButton = UIButton(type: .system)
    private let moreManageNavButton = UIButton(type: .system)

    // Backing Data — Subscriptions & Live Sources
    private var subscriptions: [SubscriptionEntry] = []
    private var standaloneLives: [StandaloneLiveSource] = []
    private var bundledLives: [LiveSource] = []

    // Backing Data — Per-Source Config Centers (loaded off-main-thread!)
    private var sourceCenterStatuses: [SourceConfigCenterStatus] = []
    private var sourceCentersLoadTask: Task<Void, Never>?
    private var sourceCentersLoadGeneration: UInt64 = 0
    private var needsFullRefreshWhenVisible = false

    // Backing Data — 11 Personal Netdisks (lazy detail card cache)
    private struct DriveCredentialSnapshot {
        let credential: String
        let isLoggedIn: Bool
        let isUsable: Bool
    }

    private var driveCards: [NetdiskProvider: ExpandableNetdiskCardView] = [:]
    private var lastDriveSnapshots: [NetdiskProvider: DriveCredentialSnapshot] = [:]
    private var expandedProviders: Set<NetdiskProvider> = []
    private var feedbackByProvider: [NetdiskProvider: (text: String, isError: Bool)] = [:]
    private weak var activeDriveSheet: NetdiskDriveActionSheetViewController?
    private var activeSheetProvider: NetdiskProvider?

    private enum UcQrMode {
        case pcCookie
        case tvToken
    }

    private var activeQrProvider: NetdiskProvider?
    private var activeUcQrMode: UcQrMode = .pcCookie
    private var activeQrSession: NetdiskQrSession?
    private var activeQrImage: UIImage?
    private var qrPollTask: Task<Void, Never>?
    private var immediateQrPollTask: Task<Void, Never>?
    private var isImmediateQrPollInFlight = false
    private var didScrollToInitialDrive = false
    private var didFocusSourceCenters = false

    private let autoOpenBrowserOnLogin: Bool
    private var didAutoOpenBrowserAfterLogin = false

    private var presentationAnchorForDriveActions: UIViewController {
        if let sheet = activeDriveSheet, sheet.presentingViewController != nil, !sheet.isBeingDismissed {
            return sheet
        }
        return self
    }

    public init(
        store: AppStateStore = .shared,
        initialDriveFilter: NetdiskProvider? = nil,
        autoOpenBrowserOnLogin: Bool = false,
        focusSourceConfigCenters: Bool = false,
        initialTab: MarcoWalletHubTab = .netdisk
    ) {
        self.store = store
        self.initialDriveFilter = initialDriveFilter
        self.autoOpenBrowserOnLogin = autoOpenBrowserOnLogin
        self.focusSourceConfigCenters = focusSourceConfigCenters
        self.activeTab = (initialDriveFilter != nil || focusSourceConfigCenters) ? .netdisk : initialTab
        super.init(nibName: nil, bundle: nil)
        if let initial = initialDriveFilter {
            expandedProviders.insert(initial)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        receiptHideWorkItem?.cancel()
        sourceCentersLoadTask?.cancel()
        qrPollTask?.cancel()
        immediateQrPollTask?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    public static func presentSheet(
        from presenter: UIViewController,
        store: AppStateStore = .shared,
        initialDriveFilter: NetdiskProvider? = nil,
        autoOpenBrowserOnLogin: Bool = false,
        focusSourceConfigCenters: Bool = false,
        initialTab: MarcoWalletHubTab = .netdisk
    ) {
        let vc = ConfigCenterViewController(
            store: store,
            initialDriveFilter: initialDriveFilter,
            autoOpenBrowserOnLogin: autoOpenBrowserOnLogin,
            focusSourceConfigCenters: focusSourceConfigCenters,
            initialTab: initialTab
        )
        vc.navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "完成",
            style: .done,
            target: vc,
            action: #selector(closeSheetTapped)
        )
        let options = MarcoModalOptions(
            detents: [.large],
            preferredFormSheetSize: CGSize(width: 580, height: 700),
            prefersGrabberVisible: true,
            wrapInNavigationController: true
        )
        MarcoModalPresenter.present(vc, from: presenter, options: options)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = ""
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = MarcoColors.canvasBackground

        configureNavigationButtons()
        setupUnifiedWalletLayout()
        buildMinimalStudioHeader()
        buildPhysicalDeckAndBottomPills()

        // If caller specifically requested an initial drive filter, lazily pre-build ONLY that one card
        // so `builtDetailCardCountForTesting == 1` while default opening keeps `0`.
        if let initial = initialDriveFilter {
            _ = ensureDriveCard(for: initial)
            refreshCard(for: initial)
        }

        floatingTabBar.setSelectedTab(activeTab, animated: false)
        refreshAllUI(refreshSourceCenters: true, animatedDeck: false)

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(handleStateChanged), name: .marcoStateDidChange, object: nil)
        nc.addObserver(self, selector: #selector(handleStateChanged), name: .marcoSiteDidChange, object: nil)
        nc.addObserver(self, selector: #selector(handlePrivacyDidChange), name: .marcoPrivacyDidChange, object: nil)
        nc.addObserver(self, selector: #selector(handleAppReturnedToForeground), name: UIApplication.didBecomeActiveNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleAppReturnedToForeground), name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    private func syncWalletFloatingStageHost() {
        let host = navigationController?.view ?? parent?.navigationController?.view ?? view
        walletDeck.floatingStageHostView = host
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        syncWalletFloatingStageHost()
        if needsFullRefreshWhenVisible {
            needsFullRefreshWhenVisible = false
            refreshAllUI(refreshSourceCenters: true, animatedDeck: false)
        }
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            walletDeck.putBackLiftedCard(animated: false)
        }
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        syncWalletFloatingStageHost()
        updateContentHorizontalMargins()
        updateBottomFadeGradient()
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard isViewLoaded else { return }
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            updateContentHorizontalMargins()
        }
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            refreshChromeStylesForTraitChange()
            updateBottomFadeGradient()
            renderActiveTabDeck(animated: false)
        }
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        syncWalletFloatingStageHost()
        if !didScrollToInitialDrive, let target = initialDriveFilter {
            didScrollToInitialDrive = true
            selectTab(.netdisk, animated: false)
            presentDriveActionPopup(for: target)
        } else if focusSourceConfigCenters, !didFocusSourceCenters {
            didFocusSourceCenters = true
            selectTab(.netdisk, animated: false)
            walletDeck.resetScrollToTop(animated: true)
        }
    }

    @objc private func closeSheetTapped() {
        walletDeck.putBackLiftedCard(animated: false)
        sourceCentersLoadTask?.cancel()
        qrPollTask?.cancel()
        immediateQrPollTask?.cancel()
        dismiss(animated: true)
    }

    @objc private func handleStateChanged() {
        guard viewIfLoaded?.window != nil else {
            needsFullRefreshWhenVisible = true
            return
        }
        needsFullRefreshWhenVisible = false
        refreshAllUI(refreshSourceCenters: true, animatedDeck: false)
    }

    @objc private func handlePrivacyDidChange() {
        cancelActiveQr()
        feedbackByProvider.removeAll()
        needsFullRefreshWhenVisible = false
        refreshAllUI(refreshSourceCenters: true, animatedDeck: false)
    }

    @objc private func handleAppReturnedToForeground() {
        pollActiveQrSessionNow()
    }

    private func updateContentHorizontalMargins() {
        let width = view.bounds.width
        guard width > 0 else { return }
        let sideMargin: CGFloat
        if width > 860 {
            sideMargin = max(24, floor((width - 720) * 0.5))
        } else {
            sideMargin = traitCollection.horizontalSizeClass == .regular ? 24 : 18
        }
        if contentLeadingConstraint?.constant != sideMargin {
            contentLeadingConstraint?.constant = sideMargin
            contentTrailingConstraint?.constant = -sideMargin
        }
    }

    private func updateBottomFadeGradient() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bottomFadeLayer.frame = bottomFadeView.bounds
        let bg = MarcoColors.canvasBackground.resolvedColor(with: traitCollection)
        bottomFadeLayer.colors = [
            bg.withAlphaComponent(0.0).cgColor,
            bg.withAlphaComponent(0.76).cgColor,
            bg.withAlphaComponent(0.96).cgColor,
        ]
        bottomFadeLayer.locations = [0.0, 0.58, 1.0]
        CATransaction.commit()
    }

    // MARK: - Top-Right Navigation Items (+ 添加源 & ··· Management Menu)

    internal func makeNavigationRightBarButtonItems() -> [UIBarButtonItem] {
        rebuildNavigationMenus()
        navigationItem.rightBarButtonItems = nil
        return [
            UIBarButtonItem(customView: addSourceNavButton),
            UIBarButtonItem(customView: moreManageNavButton),
        ]
    }

    private func configureNavigationButtons() {
        // Prominent Top-Right "+ 添加源" capsule button
        addSourceNavButton.translatesAutoresizingMaskIntoConstraints = false
        addSourceNavButton.accessibilityIdentifier = "marco.settings.sources.add_resource_library"
        addSourceNavButton.setTitle(" 添加源", for: .normal)
        addSourceNavButton.titleLabel?.font = UIFont.systemFont(ofSize: 13.5, weight: .semibold)
        addSourceNavButton.applyContinuousCorners(16)
        addSourceNavButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: 11, bottom: 0, right: 12)
        addSourceNavButton.heightAnchor.constraint(equalToConstant: 32).isActive = true
        addSourceNavButton.showsMenuAsPrimaryAction = true

        // Clean Circular "···" Management Menu button
        moreManageNavButton.translatesAutoresizingMaskIntoConstraints = false
        moreManageNavButton.accessibilityIdentifier = "marco.wallet.more_management_button"
        moreManageNavButton.accessibilityLabel = "更多源与网盘管理"
        moreManageNavButton.applyContinuousCorners(16)
        moreManageNavButton.widthAnchor.constraint(equalToConstant: 32).isActive = true
        moreManageNavButton.heightAnchor.constraint(equalToConstant: 32).isActive = true
        moreManageNavButton.showsMenuAsPrimaryAction = true

        applyNavButtonColors()
        rebuildNavigationMenus()
        if parent == nil {
            navigationItem.rightBarButtonItems = [
                UIBarButtonItem(customView: addSourceNavButton),
                UIBarButtonItem(customView: moreManageNavButton),
            ]
        }
    }

    private func applyNavButtonColors() {
        let isDark = traitCollection.userInterfaceStyle == .dark
        let pillFill = isDark
            ? UIColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 1.0)
            : UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)
        let pillInk = isDark
            ? UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)
            : UIColor.white
        addSourceNavButton.backgroundColor = pillFill
        addSourceNavButton.setTitleColor(pillInk, for: .normal)
        addSourceNavButton.tintColor = pillInk
        addSourceNavButton.setImage(
            MarcoSymbols.image("plus", pointSize: 12.5, weight: .bold, hierarchicalColor: pillInk),
            for: .normal
        )

        moreManageNavButton.backgroundColor = Self.secondaryPillFillColor
        moreManageNavButton.tintColor = MarcoColors.primaryText
        moreManageNavButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        moreManageNavButton.setImage(
            MarcoSymbols.image("ellipsis", pointSize: 14, weight: .bold, hierarchicalColor: MarcoColors.primaryText),
            for: .normal
        )
    }

    private func rebuildNavigationMenus() {
        // 1. "+ 添加源" pull-down menu (covers Subscriptions, Live, and Personal Resource Libraries!)
        let addRemoteSubAction = UIAction(
            title: "添加远程订阅源（URL / 多仓）",
            image: UIImage(systemName: "globe")
        ) { [weak self] _ in
            MarcoHaptics.selection()
            self?.promptAddUrlSubscription()
        }
        let addJsonSubAction = UIAction(
            title: "粘贴本地 JSON 订阅配置",
            image: UIImage(systemName: "doc.text")
        ) { [weak self] _ in
            MarcoHaptics.selection()
            self?.promptAddJsonSubscription()
        }
        let addRemoteLiveAction = UIAction(
            title: "添加远程直播源（M3U / TXT）",
            image: UIImage(systemName: "antenna.radiowaves.left.and.right")
        ) { [weak self] _ in
            MarcoHaptics.selection()
            self?.promptStandaloneLiveEditor(existing: nil)
        }
        let addLocalLiveAction = UIAction(
            title: "导入本地直播文件（.m3u / .txt）",
            image: UIImage(systemName: "folder.fill")
        ) { [weak self] _ in
            MarcoHaptics.selection()
            self?.presentLocalLiveFilePicker()
        }
        let addMediaLibraryAction = UIAction(
            title: "添加资源库（Emby / NAS / 网盘）",
            image: UIImage(systemName: "externaldrive.fill.badge.icloud")
        ) { [weak self] _ in
            guard let self = self else { return }
            MarcoHaptics.selection()
            AddResourceLibraryViewController.presentSheet(from: self, store: self.store)
        }

        let sourceGroup = UIMenu(options: .displayInline, children: [addRemoteSubAction, addJsonSubAction])
        let liveGroup = UIMenu(options: .displayInline, children: [addRemoteLiveAction, addLocalLiveAction])
        let mediaGroup = UIMenu(options: .displayInline, children: [addMediaLibraryAction])
        addSourceNavButton.menu = UIMenu(title: "添加片源与资源库", children: [sourceGroup, liveGroup, mediaGroup])

        // 2. "···" Unified Management & Pinch-Spacing Menu
        let currentMode = walletDeck.currentSpacingMode
        let densityActions = MarcoDeckSpacingMode.allCases.map { mode in
            UIAction(
                title: mode.displayTitle,
                image: UIImage(systemName: mode.symbolName),
                state: mode == currentMode ? .on : .off
            ) { [weak self] _ in
                guard let self = self else { return }
                MarcoHaptics.selection()
                self.walletDeck.setSpacingMode(mode, animated: true, showHud: true)
                self.updateSpacingModePill()
                self.rebuildNavigationMenus()
            }
        }
        let densityMenu = UIMenu(
            title: "卡片间距排布（支持双指捏合）",
            image: UIImage(systemName: currentMode.symbolName),
            children: densityActions
        )

        let sourceManagementMenu = UIMenu(
            title: "片源与引擎管理",
            options: .displayInline,
            children: [
                UIAction(title: "片源与线路批量管理", image: UIImage(systemName: "slider.horizontal.3")) { [weak self] _ in
                    self?.openBatchSiteManagerTapped()
                },
                UIAction(title: "蜘蛛网关配置（JAR 转发）", image: UIImage(systemName: "network")) { [weak self] _ in
                    self?.openSpiderGatewayTapped()
                },
                UIAction(title: "本机脚本与解码运行时状态", image: UIImage(systemName: "cpu")) { [weak self] _ in
                    self?.openRuntimesSheetTapped()
                },
            ]
        )

        let prioritizeOn = store.storage.preferences().prioritizeLoggedInDrives
        var netdiskActions: [UIAction] = [
            UIAction(title: "一键同步 Cookie 至全部订阅源", image: UIImage(systemName: "arrow.triangle.2.circlepath")) { [weak self] _ in
                self?.syncAllNetdiskCredentialsTapped()
            },
            UIAction(
                title: "优先展示已登录网盘线路",
                image: UIImage(systemName: "checkmark.circle"),
                state: prioritizeOn ? .on : .off
            ) { [weak self] _ in
                guard let self = self else { return }
                MarcoHaptics.selection()
                self.store.savePlaybackPreferences { $0.prioritizeLoggedInDrives.toggle() }
                self.refreshAllUI(refreshSourceCenters: false, animatedDeck: false)
            },
            UIAction(title: "网盘线路优先级排序", image: UIImage(systemName: "arrow.up.arrow.down")) { [weak self] _ in
                self?.openDrivePriorityTapped()
            },
            UIAction(title: "校验全部网盘会话", image: UIImage(systemName: "checkmark.seal")) { [weak self] _ in
                self?.validateAllAccountsTapped()
            },
            UIAction(title: "局域网扫码快传", image: UIImage(systemName: "qrcode.viewfinder")) { [weak self] _ in
                self?.openLanTransferTapped()
            },
        ]
        if store.isPrivacySpaceUnlocked {
            netdiskActions.append(
                UIAction(title: "一键读取外部空间设置", image: UIImage(systemName: "square.and.arrow.down")) { [weak self] _ in
                    guard let self = self else { return }
                    self.importOuterSettingsTapped(self.moreManageNavButton)
                }
            )
        }
        let netdiskMenu = UIMenu(title: "网盘与同步管理", options: .displayInline, children: netdiskActions)

        moreManageNavButton.menu = UIMenu(title: "卡包管理", children: [densityMenu, sourceManagementMenu, netdiskMenu])
    }

    // MARK: - View Construction (Full-Canvas Studio Layout)

    private func setupUnifiedWalletLayout() {
        summaryCard.translatesAutoresizingMaskIntoConstraints = false
        summaryCard.accessibilityIdentifier = "marco.config_center.summary_card"
        summaryCard.backgroundColor = MarcoColors.cardSurface
        view.addSubview(summaryCard)

        let headerSeparator = UIView()
        headerSeparator.translatesAutoresizingMaskIntoConstraints = false
        headerSeparator.backgroundColor = MarcoColors.hairlineBorder
        summaryCard.addSubview(headerSeparator)

        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.axis = .vertical
        contentStack.spacing = 9
        contentStack.alignment = .fill
        summaryCard.addSubview(contentStack)

        walletDeck.translatesAutoresizingMaskIntoConstraints = false
        walletDeck.accessibilityIdentifier = "marco.config_center.netdisk_wallet_deck"
        walletDeck.deckTopInset = 10
        walletDeck.deckBottomInset = 102
        walletDeck.floatingStageHostView = navigationController?.view ?? view
        walletDeck.onSpacingModeChanged = { [weak self] _, _ in
            self?.updateSpacingModePill()
            self?.rebuildNavigationMenus()
        }
        walletDeck.onCardExpansionChanged = { [weak self] isExpanded, _ in
            self?.handleDeckExpansionChanged(isExpanded: isExpanded)
        }
        view.addSubview(walletDeck)

        bottomFadeView.translatesAutoresizingMaskIntoConstraints = false
        bottomFadeView.isUserInteractionEnabled = false
        bottomFadeView.backgroundColor = .clear
        bottomFadeView.layer.addSublayer(bottomFadeLayer)
        view.addSubview(bottomFadeView)

        floatingTabBar.onSelectTab = { [weak self] tab in
            self?.selectTab(tab, animated: true)
        }
        view.addSubview(floatingTabBar)

        let guide = view.safeAreaLayoutGuide
        let initialMargin: CGFloat = traitCollection.horizontalSizeClass == .regular ? 24 : 18
        let leadingC = contentStack.leadingAnchor.constraint(equalTo: summaryCard.leadingAnchor, constant: initialMargin)
        let trailingC = contentStack.trailingAnchor.constraint(equalTo: summaryCard.trailingAnchor, constant: -initialMargin)
        contentLeadingConstraint = leadingC
        contentTrailingConstraint = trailingC

        NSLayoutConstraint.activate([
            summaryCard.topAnchor.constraint(equalTo: guide.topAnchor),
            summaryCard.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            summaryCard.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            contentStack.topAnchor.constraint(equalTo: summaryCard.topAnchor, constant: 8),
            contentStack.bottomAnchor.constraint(equalTo: summaryCard.bottomAnchor, constant: -10),
            leadingC,
            trailingC,

            headerSeparator.leadingAnchor.constraint(equalTo: summaryCard.leadingAnchor),
            headerSeparator.trailingAnchor.constraint(equalTo: summaryCard.trailingAnchor),
            headerSeparator.bottomAnchor.constraint(equalTo: summaryCard.bottomAnchor),
            headerSeparator.heightAnchor.constraint(equalToConstant: 1.0 / max(UIScreen.main.scale, 1.0)),

            walletDeck.topAnchor.constraint(equalTo: summaryCard.bottomAnchor),
            walletDeck.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            walletDeck.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            walletDeck.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            bottomFadeView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomFadeView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomFadeView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            bottomFadeView.heightAnchor.constraint(equalToConstant: 108),

            floatingTabBar.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            floatingTabBar.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -10),
        ])
    }

    private func buildMinimalStudioHeader() {
        // Row 1: Bold left-aligned Editorial Title ("订阅" / "直播" / "网盘") + Count Badge + Compact Pinch Density Pill
        let titleRow = UIStackView()
        titleRow.axis = .horizontal
        titleRow.alignment = .center
        titleRow.spacing = 8

        summaryTitleLabel.font = UIFont.systemFont(ofSize: 27, weight: .bold)
        summaryTitleLabel.textColor = MarcoColors.primaryText
        summaryTitleLabel.setContentHuggingPriority(.required, for: .horizontal)

        summaryCountPill.font = MarcoTypography.monospacedDigits(size: 11.5, weight: .semibold)
        summaryCountPill.textColor = MarcoColors.secondaryText
        summaryCountPill.backgroundColor = Self.secondaryPillFillColor
        summaryCountPill.applyContinuousCorners(10)
        summaryCountPill.heightAnchor.constraint(equalToConstant: 22).isActive = true
        summaryCountPill.setContentHuggingPriority(.required, for: .horizontal)

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        spacingModePillButton.accessibilityIdentifier = "marco.wallet.spacing_mode_pill"
        spacingModePillButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        spacingModePillButton.setTitleColor(MarcoColors.secondaryText, for: .normal)
        spacingModePillButton.tintColor = MarcoColors.secondaryText
        spacingModePillButton.backgroundColor = Self.secondaryPillFillColor
        spacingModePillButton.applyContinuousCorners(13)
        spacingModePillButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        spacingModePillButton.contentEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)
        spacingModePillButton.heightAnchor.constraint(equalToConstant: 28).isActive = true
        spacingModePillButton.setContentHuggingPriority(.required, for: .horizontal)
        spacingModePillButton.addTarget(self, action: #selector(cycleSpacingModeTapped), for: .touchUpInside)

        titleRow.addArrangedSubview(summaryTitleLabel)
        titleRow.addArrangedSubview(summaryCountPill)
        titleRow.addArrangedSubview(spacer)
        titleRow.addArrangedSubview(spacingModePillButton)

        // Concise editorial subtitle (single line, clean studio hierarchy)
        summaryStatsLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .regular)
        summaryStatsLabel.textColor = Self.highContrastBodyInk
        summaryStatsLabel.numberOfLines = 1
        summaryStatsLabel.lineBreakMode = .byTruncatingTail

        // Ultra-slim contextual 1-tap management pills row (keeps gallery clean while preserving 1-tap ergonomics!)
        utilityScrollView.translatesAutoresizingMaskIntoConstraints = false
        utilityScrollView.showsHorizontalScrollIndicator = false
        utilityScrollView.showsVerticalScrollIndicator = false
        utilityScrollView.alwaysBounceHorizontal = true
        utilityScrollView.heightAnchor.constraint(equalToConstant: 34).isActive = true

        utilityPillStack.translatesAutoresizingMaskIntoConstraints = false
        utilityPillStack.axis = .horizontal
        utilityPillStack.spacing = 8
        utilityPillStack.alignment = .center
        utilityScrollView.addSubview(utilityPillStack)

        NSLayoutConstraint.activate([
            utilityPillStack.topAnchor.constraint(equalTo: utilityScrollView.contentLayoutGuide.topAnchor),
            utilityPillStack.bottomAnchor.constraint(equalTo: utilityScrollView.contentLayoutGuide.bottomAnchor),
            utilityPillStack.leadingAnchor.constraint(equalTo: utilityScrollView.contentLayoutGuide.leadingAnchor),
            utilityPillStack.trailingAnchor.constraint(equalTo: utilityScrollView.contentLayoutGuide.trailingAnchor),
            utilityPillStack.heightAnchor.constraint(equalTo: utilityScrollView.frameLayoutGuide.heightAnchor),
        ])

        // Configure contextual utility pills
        configureUtilityPill(syncAllButton, title: "一键同步", symbol: "arrow.triangle.2.circlepath", accent: true)
        syncAllButton.accessibilityIdentifier = "marco.config_center.sync_all_button"
        syncAllButton.addTarget(self, action: #selector(syncAllNetdiskCredentialsTapped), for: .touchUpInside)

        configureUtilityPill(priorityButton, title: "线路排序", symbol: "arrow.up.arrow.down", accent: false)
        priorityButton.addTarget(self, action: #selector(openDrivePriorityTapped), for: .touchUpInside)

        configureUtilityPill(validateAllButton, title: "校验会话", symbol: "checkmark.seal", accent: false)
        validateAllButton.addTarget(self, action: #selector(validateAllAccountsTapped), for: .touchUpInside)

        configureUtilityPill(lanTransferButton, title: "扫码快传", symbol: "qrcode.viewfinder", accent: false)
        lanTransferButton.addTarget(self, action: #selector(openLanTransferTapped), for: .touchUpInside)

        configureUtilityPill(batchSitesPillButton, title: "片源管理", symbol: "slider.horizontal.3", accent: false)
        batchSitesPillButton.accessibilityIdentifier = "marco.settings.sources.batch_site_manager"
        batchSitesPillButton.addTarget(self, action: #selector(openBatchSiteManagerTapped), for: .touchUpInside)

        configureUtilityPill(spiderGatewayPillButton, title: "蜘蛛网关", symbol: "network", accent: false)
        spiderGatewayPillButton.accessibilityIdentifier = "marco.settings.sources.spider_gateway_entry"
        spiderGatewayPillButton.addTarget(self, action: #selector(openSpiderGatewayTapped), for: .touchUpInside)

        configureUtilityPill(runtimesPillButton, title: "本机运行时", symbol: "cpu", accent: false)
        runtimesPillButton.accessibilityIdentifier = "marco.settings.sources.runtimes_section"
        runtimesPillButton.addTarget(self, action: #selector(openRuntimesSheetTapped), for: .touchUpInside)

        configureUtilityPill(addRemoteLivePillButton, title: "远程直播地址", symbol: "antenna.radiowaves.left.and.right", accent: true)
        addRemoteLivePillButton.accessibilityIdentifier = "marco.settings.sources.add_live_source_button"
        addRemoteLivePillButton.addTarget(self, action: #selector(addRemoteLiveTapped), for: .touchUpInside)

        configureUtilityPill(importLocalLivePillButton, title: "本地 M3U / TXT", symbol: "folder.fill", accent: false)
        importLocalLivePillButton.addTarget(self, action: #selector(importLocalLiveTapped), for: .touchUpInside)

        privacyImportButton.accessibilityIdentifier = "marco.privacy.import_outer_settings_button"
        privacyImportButton.setTitle(" 读取外部设置", for: .normal)
        privacyImportButton.setTitleColor(.black, for: .normal)
        privacyImportButton.tintColor = .black
        privacyImportButton.titleLabel?.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        privacyImportButton.setImage(
            MarcoSymbols.image("square.and.arrow.down", pointSize: 11.5, weight: .semibold, hierarchicalColor: .black),
            for: .normal
        )
        privacyImportButton.backgroundColor = MarcoColors.ratingGold
        privacyImportButton.applyContinuousCorners(15)
        privacyImportButton.contentEdgeInsets = UIEdgeInsets(top: 5, left: 11, bottom: 5, right: 11)
        privacyImportButton.heightAnchor.constraint(equalToConstant: 30).isActive = true
        privacyImportButton.addTarget(self, action: #selector(importOuterSettingsTapped(_:)), for: .touchUpInside)

        // Subtle priority summary chip (kept clean and hidden unless priority order customized or on tap)
        priorityStripView.translatesAutoresizingMaskIntoConstraints = false
        priorityStripView.backgroundColor = Self.priorityStripFillColor
        priorityStripView.applyContinuousCorners(9)
        priorityStripView.applyHairlineBorder(color: Self.priorityStripBorderColor)
        priorityStripView.isHidden = true

        prioritySummaryLabel.translatesAutoresizingMaskIntoConstraints = false
        prioritySummaryLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .medium)
        prioritySummaryLabel.textColor = Self.priorityStripInkColor
        prioritySummaryLabel.numberOfLines = 1
        prioritySummaryLabel.lineBreakMode = .byTruncatingTail
        priorityStripView.addSubview(prioritySummaryLabel)
        NSLayoutConstraint.activate([
            prioritySummaryLabel.topAnchor.constraint(equalTo: priorityStripView.topAnchor, constant: 5),
            prioritySummaryLabel.leadingAnchor.constraint(equalTo: priorityStripView.leadingAnchor, constant: 9),
            prioritySummaryLabel.trailingAnchor.constraint(equalTo: priorityStripView.trailingAnchor, constant: -9),
            prioritySummaryLabel.bottomAnchor.constraint(equalTo: priorityStripView.bottomAnchor, constant: -5),
        ])

        // Transient Sync / Action Receipt Banner
        syncReceiptBanner.translatesAutoresizingMaskIntoConstraints = false
        syncReceiptBanner.accessibilityIdentifier = "marco.config_center.sync_receipt_banner"
        syncReceiptBanner.backgroundColor = MarcoColors.success.withAlphaComponent(0.13)
        syncReceiptBanner.applyContinuousCorners(10)
        syncReceiptBanner.applyHairlineBorder(color: MarcoColors.success.withAlphaComponent(0.36))
        syncReceiptBanner.isHidden = true

        let receiptTap = UITapGestureRecognizer(target: self, action: #selector(dismissSyncReceiptBanner))
        syncReceiptBanner.addGestureRecognizer(receiptTap)

        let receiptIcon = UIImageView(image: MarcoSymbols.image(
            "checkmark.circle.fill",
            pointSize: 14,
            weight: .semibold,
            hierarchicalColor: MarcoColors.success
        ))
        receiptIcon.translatesAutoresizingMaskIntoConstraints = false
        receiptIcon.setContentHuggingPriority(.required, for: .horizontal)

        syncReceiptLabel.translatesAutoresizingMaskIntoConstraints = false
        syncReceiptLabel.font = MarcoTypography.caption
        syncReceiptLabel.textColor = MarcoColors.primaryText
        syncReceiptLabel.numberOfLines = 2

        syncReceiptBanner.addSubview(receiptIcon)
        syncReceiptBanner.addSubview(syncReceiptLabel)
        NSLayoutConstraint.activate([
            receiptIcon.leadingAnchor.constraint(equalTo: syncReceiptBanner.leadingAnchor, constant: 10),
            receiptIcon.topAnchor.constraint(equalTo: syncReceiptBanner.topAnchor, constant: 8),
            receiptIcon.widthAnchor.constraint(equalToConstant: 15),
            receiptIcon.heightAnchor.constraint(equalToConstant: 15),

            syncReceiptLabel.leadingAnchor.constraint(equalTo: receiptIcon.trailingAnchor, constant: 7),
            syncReceiptLabel.trailingAnchor.constraint(equalTo: syncReceiptBanner.trailingAnchor, constant: -10),
            syncReceiptLabel.topAnchor.constraint(equalTo: syncReceiptBanner.topAnchor, constant: 7),
            syncReceiptLabel.bottomAnchor.constraint(equalTo: syncReceiptBanner.bottomAnchor, constant: -7),
        ])

        contentStack.addArrangedSubview(titleRow)
        contentStack.addArrangedSubview(summaryStatsLabel)
        contentStack.addArrangedSubview(utilityScrollView)
        contentStack.addArrangedSubview(syncReceiptBanner)

        updateSpacingModePill()
    }

    private func buildPhysicalDeckAndBottomPills() {
        rebuildContextualUtilityPills()
    }

    private func configureUtilityPill(_ button: UIButton, title: String, symbol: String, accent: Bool) {
        let fg: UIColor = accent ? .white : MarcoColors.primaryText
        let bg: UIColor = accent ? MarcoColors.accentTint : Self.secondaryPillFillColor
        button.setTitle(" \(title)", for: .normal)
        button.setTitleColor(fg, for: .normal)
        button.tintColor = fg
        button.titleLabel?.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        button.titleLabel?.numberOfLines = 1
        button.setImage(MarcoSymbols.image(symbol, pointSize: 12, weight: .semibold, hierarchicalColor: fg), for: .normal)
        button.backgroundColor = bg
        button.applyContinuousCorners(15)
        if !accent {
            button.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        }
        button.contentEdgeInsets = UIEdgeInsets(top: 5, left: 11, bottom: 5, right: 12)
        button.heightAnchor.constraint(equalToConstant: 30).isActive = true
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    private func rebuildContextualUtilityPills() {
        for view in utilityPillStack.arrangedSubviews {
            utilityPillStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let pills: [UIButton]
        switch activeTab {
        case .subscriptions:
            var list: [UIButton] = [batchSitesPillButton, spiderGatewayPillButton, runtimesPillButton]
            if store.isPrivacySpaceUnlocked { list.append(privacyImportButton) }
            pills = list
        case .live:
            var list: [UIButton] = [addRemoteLivePillButton, importLocalLivePillButton, batchSitesPillButton]
            if store.isPrivacySpaceUnlocked { list.append(privacyImportButton) }
            pills = list
        case .netdisk:
            var list: [UIButton] = [syncAllButton, priorityButton, validateAllButton, lanTransferButton]
            if store.isPrivacySpaceUnlocked { list.append(privacyImportButton) }
            pills = list
        }

        for pill in pills {
            utilityPillStack.addArrangedSubview(pill)
        }
        utilityScrollView.setContentOffset(.zero, animated: false)
    }

    private func updateSpacingModePill() {
        let mode = walletDeck.currentSpacingMode
        spacingModePillButton.setTitle(" \(mode.displayTitle)", for: .normal)
        spacingModePillButton.setImage(
            MarcoSymbols.image(mode.symbolName, pointSize: 11.5, weight: .semibold, hierarchicalColor: MarcoColors.secondaryText),
            for: .normal
        )
    }

    private func refreshChromeStylesForTraitChange() {
        applyNavButtonColors()
        spacingModePillButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        priorityButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        validateAllButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        lanTransferButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        batchSitesPillButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        spiderGatewayPillButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        runtimesPillButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        importLocalLivePillButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        syncReceiptBanner.applyHairlineBorder(color: MarcoColors.success.withAlphaComponent(0.36))
    }

    private func handleDeckExpansionChanged(isExpanded: Bool) {
        let targetAlpha: CGFloat = isExpanded ? 0.0 : 1.0
        let targetTransform = isExpanded ? CGAffineTransform(translationX: 0, y: 24) : .identity
        UIView.animate(withDuration: 0.26, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
            self.floatingTabBar.alpha = targetAlpha
            self.floatingTabBar.transform = targetTransform
            self.bottomFadeView.alpha = targetAlpha
            self.summaryCard.alpha = targetAlpha
        }
        floatingTabBar.isUserInteractionEnabled = !isExpanded
    }

    // MARK: - 3-Way Tab Switching (订阅 | 直播 | 网盘)

    private func selectTab(_ tab: MarcoWalletHubTab, animated: Bool) {
        let changed = (activeTab != tab)
        if walletDeck.isFloatingCardVisibleForTesting {
            walletDeck.putBackLiftedCard(animated: false)
        }
        activeTab = tab
        floatingTabBar.setSelectedTab(tab, animated: animated)
        if changed {
            rebuildContextualUtilityPills()
            walletDeck.resetScrollToTop(animated: false)
        }
        updateHeaderSummary()
        renderActiveTabDeck(animated: animated && changed)
        rebuildNavigationMenus()
    }

    @objc private func cycleSpacingModeTapped() {
        MarcoHaptics.selection()
        let next = walletDeck.currentSpacingMode.nextCycledMode
        walletDeck.setSpacingMode(next, animated: true, showHud: true)
        updateSpacingModePill()
        rebuildNavigationMenus()
    }

    // MARK: - Shared Theme Colors & Styles

    internal static let highContrastBodyInk: UIColor = MarcoColors.dynamic(
        light: UIColor(red: 0.247, green: 0.278, blue: 0.345, alpha: 1.0),
        dark: UIColor(red: 0.761, green: 0.796, blue: 0.867, alpha: 1.0)
    )

    internal static let secondaryPillFillColor: UIColor = MarcoColors.dynamic(
        light: UIColor(red: 0.933, green: 0.945, blue: 0.969, alpha: 1.0),
        dark: UIColor(red: 0.141, green: 0.157, blue: 0.212, alpha: 1.0)
    )

    private static let priorityStripFillColor: UIColor = MarcoColors.dynamic(
        light: UIColor(red: 0.929, green: 0.961, blue: 1.000, alpha: 1.0),
        dark: UIColor(red: 0.114, green: 0.161, blue: 0.247, alpha: 1.0)
    )

    private static let priorityStripBorderColor: UIColor = MarcoColors.dynamic(
        light: UIColor(red: 0.000, green: 0.353, blue: 0.780, alpha: 0.18),
        dark: UIColor(red: 0.431, green: 0.714, blue: 1.000, alpha: 0.26)
    )

    private static let priorityStripInkColor: UIColor = MarcoColors.dynamic(
        light: UIColor(red: 0.000, green: 0.314, blue: 0.698, alpha: 1.0),
        dark: UIColor(red: 0.576, green: 0.792, blue: 1.000, alpha: 1.0)
    )

    // MARK: - Data Refresh

    private func refreshAllUI(refreshSourceCenters: Bool = true, animatedDeck: Bool = false) {
        let isPriv = store.isPrivacySpaceUnlocked

        // 1. Subscriptions & Live Sources
        subscriptions = store.storage.subscriptions().filter { $0.isEffectivelyPrivate == isPriv }
        standaloneLives = store.storage.standaloneLiveSources(isPrivate: isPriv)
        let standaloneUrls = Set(
            standaloneLives
                .map { $0.url.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )
        let rawBundled = isPriv ? store.config.privateSupportedLives : store.config.publicSupportedLives
        bundledLives = rawBundled.filter { live in
            let normalized = live.url.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return normalized.isEmpty || !standaloneUrls.contains(normalized)
        }

        // 2. 11 Personal Netdisks snapshot
        let snapshots = snapshotDriveCredentials(for: Self.displayProviders)
        lastDriveSnapshots = snapshots

        // 3. Contextual pill dynamic titles
        let availableSites = store.visibleAvailableSites()
        batchSitesPillButton.setTitle(
            availableSites.isEmpty ? " 片源管理" : " 片源管理 (\(availableSites.count))",
            for: .normal
        )
        let gw = store.storage.spiderGatewayConfig()
        let gwLabel = (gw.enabled && !gw.normalizedBaseUrl.isEmpty) ? " 蜘蛛网关 · 开" : " 蜘蛛网关"
        spiderGatewayPillButton.setTitle(gwLabel, for: .normal)
        let readyRuntimes = [
            MarcoBuildCapabilities.hasQuickJS,
            MarcoBuildCapabilities.hasCatpaw,
            MarcoBuildCapabilities.hasCPython,
            MarcoBuildCapabilities.hasMpv,
        ].filter { $0 }.count
        runtimesPillButton.setTitle(" 运行时 \(readyRuntimes)/4", for: .normal)

        let prefs = store.storage.preferences()
        let orderNames = prefs.netdiskDriveOrder.compactMap { NetdiskProvider.fromKey($0)?.tvName }
        let orderText = orderNames.isEmpty
            ? NetdiskProvider.defaultOrder.map(\.tvName).joined(separator: " > ")
            : orderNames.joined(separator: " > ")
        prioritySummaryLabel.text = "线路优先序：\(orderText)"

        updateHeaderSummary()
        rebuildNavigationMenus()

        if refreshSourceCenters {
            scheduleSourceConfigCentersRefresh()
        }

        renderActiveTabDeck(animated: animatedDeck)

        // Refresh only lazily instantiated drive detail cards
        for provider in driveCards.keys {
            refreshCard(for: provider, snapshot: snapshots[provider])
        }
    }

    private func updateHeaderSummary() {
        let isPriv = store.isPrivacySpaceUnlocked
        let privacyPrefix = isPriv ? "隐私空间 · " : ""
        switch activeTab {
        case .subscriptions:
            summaryTitleLabel.text = "订阅"
            summaryCountPill.text = "  \(subscriptions.count) 条  "
            let enabledCount = subscriptions.filter(\.enabled).count
            let centerSuffix = sourceCenterStatuses.isEmpty ? "" : " · \(sourceCenterStatuses.count) 个源配置中心"
            summaryStatsLabel.text = "\(privacyPrefix)已启用 \(enabledCount)/\(subscriptions.count) 条订阅\(centerSuffix) · 双指捏合调节叠堆"
        case .live:
            let totalLives = standaloneLives.count + bundledLives.count
            summaryTitleLabel.text = "直播"
            summaryCountPill.text = "  \(totalLives) 源  "
            summaryStatsLabel.text = "\(privacyPrefix)独立 \(standaloneLives.count) 源 · 订阅内置 \(bundledLives.count) 源 · 双指捏合调节叠堆"
        case .netdisk:
            let loggedCount = lastDriveSnapshots.values.filter(\.isLoggedIn).count
            summaryTitleLabel.text = "网盘"
            summaryCountPill.text = "  \(loggedCount)/\(Self.displayProviders.count)  "
            let centerHint = sourceCenterStatuses.isEmpty ? "一次授权全片源同步" : "含 \(sourceCenterStatuses.count) 个源配置中心 + 11 大网盘"
            summaryStatsLabel.text = "\(privacyPrefix)\(centerHint) · 双指捏合调节叠堆"
        }
        updateSpacingModePill()
    }

    // MARK: - Off-Main-Thread Source Config Center Inspection

    private func scheduleSourceConfigCentersRefresh() {
        sourceCentersLoadTask?.cancel()
        sourceCentersLoadGeneration &+= 1
        let generation = sourceCentersLoadGeneration

        if store.visibleConfigCenterSites().isEmpty {
            sourceCenterStatuses = []
            renderSourceConfigCenterRows()
            return
        }

        sourceCentersLoadTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            let statuses = await self.store.loadVisibleSourceConfigCenterStatuses(includeMaskedExtPreview: false)
            guard !Task.isCancelled, self.sourceCentersLoadGeneration == generation else { return }
            self.sourceCenterStatuses = statuses
            self.renderSourceConfigCenterRows()
        }
    }

    private func renderSourceConfigCenterRows() {
        updateHeaderSummary()
        if activeTab == .netdisk || activeTab == .subscriptions {
            renderActiveTabDeck(animated: false)
        }
    }

    // MARK: - Render Active Deck Tab

    private func renderActiveTabDeck(animated: Bool) {
        switch activeTab {
        case .subscriptions:
            walletDeck.accessibilityIdentifier = "marco.settings.sources.subscriptions_wallet"
            let specs = buildSubscriptionCardSpecs()
            walletDeck.setCards(
                specs,
                emptyState: (
                    icon: "rectangle.stack.fill",
                    title: "暂未添加订阅源",
                    subtitle: "点击右上角「+ 添加源」或轻点此处，导入单仓、多仓 URL 或本地 JSON 订阅配置",
                    onTap: { [weak self] in
                        self?.promptAddUrlSubscription()
                    }
                ),
                animatedTransition: animated
            )
        case .live:
            walletDeck.accessibilityIdentifier = "marco.settings.sources.live_wallet"
            let specs = buildLiveSourceCardSpecs()
            walletDeck.setCards(
                specs,
                emptyState: (
                    icon: "tv.fill",
                    title: "暂无直播源",
                    subtitle: "支持添加远程 M3U / M3U8 / TXT 地址或导入本地文件，订阅内置直播源也会自动汇聚于此",
                    onTap: { [weak self] in
                        self?.promptStandaloneLiveEditor(existing: nil)
                    }
                ),
                animatedTransition: animated
            )
        case .netdisk:
            walletDeck.accessibilityIdentifier = "marco.config_center.netdisk_wallet_deck"
            let specs = buildNetdiskAndSourceCenterCardSpecs()
            walletDeck.setCards(specs, emptyState: nil, animatedTransition: animated)
        }
    }

    // MARK: - Card Spec Builders (Poster-Grade Curated Designs)

    private static let subscriptionPalettes: [(UIColor, UIColor)] = [
        (UIColor(red: 0.88, green: 0.25, blue: 0.16, alpha: 1.0), UIColor(red: 0.96, green: 0.44, blue: 0.22, alpha: 1.0)),
        (UIColor(red: 0.09, green: 0.30, blue: 0.72, alpha: 1.0), UIColor(red: 0.15, green: 0.50, blue: 0.90, alpha: 1.0)),
        (UIColor(red: 0.07, green: 0.46, blue: 0.40, alpha: 1.0), UIColor(red: 0.12, green: 0.65, blue: 0.53, alpha: 1.0)),
        (UIColor(red: 0.24, green: 0.21, blue: 0.64, alpha: 1.0), UIColor(red: 0.42, green: 0.32, blue: 0.86, alpha: 1.0)),
        (UIColor(red: 0.52, green: 0.18, blue: 0.48, alpha: 1.0), UIColor(red: 0.78, green: 0.28, blue: 0.58, alpha: 1.0)),
        (UIColor(red: 0.68, green: 0.36, blue: 0.10, alpha: 1.0), UIColor(red: 0.88, green: 0.54, blue: 0.16, alpha: 1.0)),
    ]

    private static let livePalettes: [(UIColor, UIColor)] = [
        (UIColor(red: 0.78, green: 0.18, blue: 0.24, alpha: 1.0), UIColor(red: 0.94, green: 0.36, blue: 0.30, alpha: 1.0)),
        (UIColor(red: 0.66, green: 0.20, blue: 0.44, alpha: 1.0), UIColor(red: 0.88, green: 0.34, blue: 0.56, alpha: 1.0)),
        (UIColor(red: 0.08, green: 0.48, blue: 0.58, alpha: 1.0), UIColor(red: 0.16, green: 0.68, blue: 0.74, alpha: 1.0)),
        (UIColor(red: 0.72, green: 0.38, blue: 0.10, alpha: 1.0), UIColor(red: 0.92, green: 0.56, blue: 0.18, alpha: 1.0)),
        (UIColor(red: 0.14, green: 0.52, blue: 0.34, alpha: 1.0), UIColor(red: 0.24, green: 0.72, blue: 0.48, alpha: 1.0)),
    ]

    private func buildSubscriptionCardSpecs() -> [MarcoWalletCardSpec] {
        let patterns = MarcoWalletPosterPattern.allCases
        return subscriptions.enumerated().map { idx, sub in
            let palette: (UIColor, UIColor) = sub.enabled
                ? Self.subscriptionPalettes[idx % Self.subscriptionPalettes.count]
                : (UIColor(red: 0.27, green: 0.29, blue: 0.34, alpha: 1.0), UIColor(red: 0.37, green: 0.40, blue: 0.46, alpha: 1.0))

            let resolvedGroup = sub.group.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? (sub.isEffectivelyPrivate ? "隐私分组" : "默认分组")
                : sub.group.trimmingCharacters(in: .whitespacesAndNewlines)

            let detectedCenter = sourceCenterStatuses.first(where: { $0.site.subscriptionId == sub.id })

            let tag: String = {
                if !sub.depots.isEmpty {
                    return "\(resolvedGroup) · \(sub.depots.count)仓"
                }
                if detectedCenter != nil {
                    return "\(resolvedGroup) · 含配置中心"
                }
                return resolvedGroup
            }()

            let statusText = sub.enabled ? "\(sub.siteCount) 站 · \(sub.liveCount) 播" : "已停用"
            let statusBg = sub.enabled
                ? UIColor.white.withAlphaComponent(0.24)
                : UIColor.black.withAlphaComponent(0.30)

            let subtitle: String = {
                if !sub.depots.isEmpty {
                    let active = sub.activeDepotName.isEmpty ? "默认子仓" : sub.activeDepotName
                    return "当前子仓：\(active)"
                }
                return sub.enabled
                    ? "\(sub.siteCount) 个影视片源站点 · \(sub.liveCount) 个内置直播"
                    : "当前已停用 · 轻点展开恢复启用或编辑"
            }()

            let footer: String = {
                if !sub.warehouseUrl.isEmpty { return sub.warehouseUrl }
                if !sub.url.isEmpty { return sub.url }
                return "本地 JSON 文本导入配置"
            }()

            let monogram: String = {
                if !sub.depots.isEmpty { return "\(sub.depots.count)DC" }
                if detectedCenter != nil { return "CFG" }
                let asciiLetters = sub.name.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) && $0.isASCII }
                let ascii = String(String.UnicodeScalarView(asciiLetters))
                if ascii.count >= 2 { return String(ascii.prefix(4)).uppercased() }
                return "SUB\(idx + 1)"
            }()

            let hasRemoteUrl = !sub.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !sub.warehouseUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

            var quickActions: [MarcoWalletQuickActionSpec] = []
            if hasRemoteUrl {
                quickActions.append(
                    MarcoWalletQuickActionSpec(
                        title: "刷新",
                        symbolName: "arrow.clockwise",
                        tint: MarcoColors.accentTint
                    ) { [weak self] in
                        self?.refreshSubscriptionFromQuickAction(sub)
                    }
                )
            }
            quickActions.append(
                MarcoWalletQuickActionSpec(
                    title: "改备注",
                    symbolName: "pencil",
                    tint: MarcoColors.primaryText,
                    accessibilityIdentifier: "marco.settings.sources.sub_floating.edit_remark"
                ) { [weak self] in
                    self?.promptRenameSubscription(sub)
                }
            )
            quickActions.append(
                MarcoWalletQuickActionSpec(
                    title: "改分组",
                    symbolName: "folder.fill",
                    tint: MarcoColors.primaryText,
                    accessibilityIdentifier: "marco.settings.sources.sub_floating.edit_group"
                ) { [weak self] in
                    self?.promptEditSubscriptionGroup(sub)
                }
            )
            if let center = detectedCenter {
                quickActions.append(
                    MarcoWalletQuickActionSpec(
                        title: "配置中心",
                        symbolName: "slider.horizontal.3",
                        tint: UIColor.systemIndigo
                    ) { [weak self] in
                        guard let self = self else { return }
                        self.walletDeck.putBackLiftedCard(animated: false)
                        SourceConfigCenterDetailViewController.presentOrPush(
                            from: self,
                            store: self.store,
                            site: center.site
                        )
                    }
                )
            } else if !sub.depots.isEmpty {
                quickActions.append(
                    MarcoWalletQuickActionSpec(
                        title: "切子仓",
                        symbolName: "shippingbox.fill",
                        tint: MarcoColors.accentTint
                    ) { [weak self] in
                        self?.openMultiDepotPicker(for: sub)
                    }
                )
            } else if hasRemoteUrl {
                quickActions.append(
                    MarcoWalletQuickActionSpec(
                        title: "复制",
                        symbolName: "doc.on.doc",
                        tint: MarcoColors.primaryText
                    ) { [weak self] in
                        let value = !sub.warehouseUrl.isEmpty ? sub.warehouseUrl : sub.url
                        guard !value.isEmpty else { return }
                        UIPasteboard.general.string = value
                        MarcoHaptics.success()
                        self?.showSyncReceiptBanner("已复制「\(sub.name)」订阅地址")
                    }
                )
            }

            return MarcoWalletCardSpec(
                id: "sub_\(sub.id)",
                title: sub.name.isEmpty ? "未命名订阅" : sub.name,
                tag: tag,
                subtitle: subtitle,
                footerText: footer,
                statusText: statusText,
                statusTint: .white,
                statusBackground: statusBg,
                gradientStart: palette.0,
                gradientEnd: palette.1,
                isLightCard: false,
                symbolName: !sub.depots.isEmpty ? "shippingbox.fill" : "globe",
                watermarkSymbolName: !sub.depots.isEmpty ? "shippingbox.fill" : "film.fill",
                monogramText: monogram,
                posterPattern: patterns[idx % patterns.count],
                detailTitle: sub.name.isEmpty ? "未命名订阅" : sub.name,
                detailSubtitle: "\(resolvedGroup) · \(statusText)",
                quickActions: quickActions,
                accessibilityIdentifier: "marco.settings.sources.sub_card.\(idx)",
                expandedBodyBuilder: { [weak self] in
                    guard let self = self else { return UIView() }
                    return self.buildSubscriptionDetailBody(for: sub, detectedCenter: detectedCenter)
                },
                onTap: {}
            )
        }
    }

    private func buildLiveSourceCardSpecs() -> [MarcoWalletCardSpec] {
        let patterns = MarcoWalletPosterPattern.allCases
        var specs: [MarcoWalletCardSpec] = []
        var paletteIdx = 0

        for live in standaloneLives {
            let palette: (UIColor, UIColor) = live.enabled
                ? Self.livePalettes[paletteIdx % Self.livePalettes.count]
                : (UIColor(red: 0.28, green: 0.30, blue: 0.35, alpha: 1.0), UIColor(red: 0.38, green: 0.40, blue: 0.46, alpha: 1.0))
            let pattern = patterns[paletteIdx % patterns.count]
            paletteIdx += 1

            let isLocalInline = live.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let subtitle = isLocalInline
                ? "本地文件导入 · \(live.logoTemplate.isEmpty ? "默认台标" : "自定义台标")"
                : (live.logoTemplate.isEmpty ? "远程 M3U / TXT 直播频道源" : "自定义台标模板已配置")
            let footer = isLocalInline ? "内联直播列表（约 \(max(1, live.inlineContent.count / 1024)) KB）" : live.url

            var quickActions: [MarcoWalletQuickActionSpec] = [
                MarcoWalletQuickActionSpec(title: "编辑", symbolName: "pencil", tint: MarcoColors.accentTint) { [weak self] in
                    guard let self = self else { return }
                    self.walletDeck.putBackLiftedCard(animated: false)
                    self.promptStandaloneLiveEditor(existing: live)
                },
            ]
            if !live.url.isEmpty {
                quickActions.append(
                    MarcoWalletQuickActionSpec(title: "复制地址", symbolName: "doc.on.doc", tint: MarcoColors.primaryText) { [weak self] in
                        UIPasteboard.general.string = live.url
                        MarcoHaptics.success()
                        self?.showSyncReceiptBanner("已复制直播源地址")
                    }
                )
            }
            quickActions.append(
                MarcoWalletQuickActionSpec(title: "删除", symbolName: "trash", isDestructive: true) { [weak self] in
                    self?.confirmDeleteStandaloneLive(live)
                }
            )

            specs.append(
                MarcoWalletCardSpec(
                    id: "live_standalone_\(live.id)",
                    title: live.name.isEmpty ? "独立直播源" : live.name,
                    tag: live.isPrivate ? "隐私独立" : "独立直播",
                    subtitle: subtitle,
                    footerText: footer,
                    statusText: live.enabled ? "已启用" : "已停用",
                    statusTint: .white,
                    statusBackground: live.enabled ? UIColor.white.withAlphaComponent(0.24) : UIColor.black.withAlphaComponent(0.30),
                    gradientStart: palette.0,
                    gradientEnd: palette.1,
                    symbolName: "antenna.radiowaves.left.and.right",
                    watermarkSymbolName: "tv.fill",
                    monogramText: isLocalInline ? "M3U" : "LIVE",
                    posterPattern: pattern,
                    detailTitle: live.name.isEmpty ? "独立直播源" : live.name,
                    detailSubtitle: subtitle,
                    quickActions: quickActions,
                    accessibilityIdentifier: "marco.settings.sources.live_card.standalone.\(live.id)",
                    expandedBodyBuilder: { [weak self] in
                        guard let self = self else { return UIView() }
                        return self.buildStandaloneLiveDetailBody(for: live)
                    },
                    onTap: {}
                )
            )
        }

        let subNameById = Dictionary(uniqueKeysWithValues: subscriptions.map { ($0.id, $0.name) })
        for (idx, live) in bundledLives.enumerated() {
            let palette = Self.livePalettes[paletteIdx % Self.livePalettes.count]
            let pattern = patterns[paletteIdx % patterns.count]
            paletteIdx += 1

            let ownerName = subNameById[live.subscriptionId] ?? (live.origin.isEmpty ? "订阅内置" : live.origin)
            let ownerSub = subscriptions.first(where: { $0.id == live.subscriptionId })
            let isInline = live.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let subtitle = "来自订阅：\(ownerName)"
            let footer = isInline ? "订阅内嵌直播源" : live.url

            var quickActions: [MarcoWalletQuickActionSpec] = []
            if !live.url.isEmpty {
                quickActions.append(
                    MarcoWalletQuickActionSpec(title: "复制地址", symbolName: "doc.on.doc", tint: MarcoColors.accentTint) { [weak self] in
                        UIPasteboard.general.string = live.url
                        MarcoHaptics.success()
                        self?.showSyncReceiptBanner("已复制直播源地址")
                    }
                )
            }
            if let sub = ownerSub {
                quickActions.append(
                    MarcoWalletQuickActionSpec(title: "所属订阅", symbolName: "rectangle.stack.fill", tint: MarcoColors.primaryText) { [weak self] in
                        guard let self = self else { return }
                        self.selectTab(.subscriptions, animated: false)
                        _ = self.walletDeck.liftCard(withId: "sub_\(sub.id)", animated: true)
                    }
                )
            }

            specs.append(
                MarcoWalletCardSpec(
                    id: "live_bundled_\(idx)_\(live.id)",
                    title: live.name.isEmpty ? "订阅直播源" : live.name,
                    tag: "订阅内置",
                    subtitle: subtitle,
                    footerText: footer,
                    statusText: live.group.isEmpty ? "生效中" : live.group,
                    statusTint: .white,
                    statusBackground: UIColor.white.withAlphaComponent(0.22),
                    gradientStart: palette.0,
                    gradientEnd: palette.1,
                    symbolName: "tv.fill",
                    watermarkSymbolName: "tv.fill",
                    monogramText: "IPTV",
                    posterPattern: pattern,
                    detailTitle: live.name.isEmpty ? "订阅直播源" : live.name,
                    detailSubtitle: subtitle,
                    quickActions: quickActions,
                    accessibilityIdentifier: "marco.settings.sources.live_card.bundled.\(idx)",
                    expandedBodyBuilder: { [weak self] in
                        guard let self = self else { return UIView() }
                        return self.buildBundledLiveDetailBody(for: live, ownerName: ownerName, ownerSub: ownerSub)
                    },
                    onTap: {}
                )
            )
        }

        return specs
    }

    private func buildNetdiskAndSourceCenterCardSpecs() -> [MarcoWalletCardSpec] {
        let patterns = MarcoWalletPosterPattern.allCases
        var specs: [MarcoWalletCardSpec] = []

        // 1. Auto-detected Per-Source Config Centers (rendered seamlessly at the front of the Netdisk deck)
        for (idx, status) in sourceCenterStatuses.enumerated() {
            let palette = Self.walletPalette(for: status.kind)
            let (pillText, _, _) = Self.syncSummaryPillStyle(for: status)
            let syncedDrives = status.driveEntries.filter { $0.isSyncedToSource }
            let pendingDrives = status.driveEntries.filter { $0.channel == .pendingSync }
            let bodySubtitle: String = {
                if !syncedDrives.isEmpty {
                    let names = syncedDrives.prefix(4).map {
                        IOSDrivePrioritySheetViewController.driveShortName(for: $0.provider.rawValue)
                    }
                    let suffix = syncedDrives.count > 4 ? " 等 \(syncedDrives.count) 盘" : ""
                    if !pendingDrives.isEmpty {
                        return "已同步：\(names.joined(separator: " · "))\(suffix) ｜ 待同步 \(pendingDrives.count) 项"
                    }
                    return "已同步：\(names.joined(separator: " · "))\(suffix)"
                }
                return "所属订阅：\(status.subscriptionName) · 轻点展开源内配置中心"
            }()
            let pillBg: UIColor = {
                if status.loggedInDriveCount > 0 && status.pendingDriveCount == 0 {
                    return UIColor(red: 0.16, green: 0.80, blue: 0.44, alpha: 0.30)
                }
                if status.pendingDriveCount > 0 {
                    return UIColor(red: 1.0, green: 0.65, blue: 0.15, alpha: 0.32)
                }
                return UIColor.white.withAlphaComponent(0.22)
            }()

            let quickActions: [MarcoWalletQuickActionSpec] = [
                MarcoWalletQuickActionSpec(
                    title: "完整配置",
                    symbolName: "slider.horizontal.3",
                    tint: MarcoColors.accentTint,
                    accessibilityIdentifier: "marco.config_center.floating.open_source_center.\(status.site.key)"
                ) { [weak self] in
                    guard let self = self else { return }
                    self.walletDeck.putBackLiftedCard(animated: false)
                    SourceConfigCenterDetailViewController.presentOrPush(
                        from: self,
                        store: self.store,
                        site: status.site
                    )
                },
                MarcoWalletQuickActionSpec(
                    title: "同步Cookie",
                    symbolName: "arrow.triangle.2.circlepath",
                    tint: MarcoColors.primaryText
                ) { [weak self] in
                    self?.syncAllNetdiskCredentialsTapped()
                },
                MarcoWalletQuickActionSpec(
                    title: "改备注",
                    symbolName: "pencil",
                    tint: MarcoColors.primaryText,
                    accessibilityIdentifier: "marco.config_center.floating.edit_remark.\(status.site.key)"
                ) { [weak self] in
                    self?.promptEditSourceCenterRemark(for: status)
                },
            ]

            specs.append(
                MarcoWalletCardSpec(
                    id: status.site.key,
                    title: status.site.name.isEmpty ? status.kind.displayTitle : status.site.name,
                    tag: "源配置中心 · \(status.kind.badgeTitle)",
                    subtitle: bodySubtitle,
                    footerText: "所属：\(status.subscriptionName) · \(status.kind.displayTitle)",
                    statusText: pillText,
                    statusTint: .white,
                    statusBackground: pillBg,
                    gradientStart: palette.start,
                    gradientEnd: palette.end,
                    isLightCard: false,
                    symbolName: palette.symbol,
                    brandIcon: nil,
                    watermarkSymbolName: palette.symbol,
                    monogramText: palette.monogram,
                    posterPattern: patterns[idx % patterns.count],
                    detailTitle: status.site.name.isEmpty ? status.kind.displayTitle : status.site.name,
                    detailSubtitle: "所属订阅：\(status.subscriptionName) · \(status.kind.displayTitle)",
                    quickActions: quickActions,
                    accessibilityIdentifier: "marco.config_center.source_center_row.\(status.site.key)",
                    expandedBodyBuilder: { [weak self] in
                        guard let self = self else { return UIView() }
                        return self.buildFloatingSourceCenterBody(for: status)
                    },
                    onTap: {}
                )
            )
        }

        // 2. All 11 Personal Netdisks (with authentic MarcoGradientSquircleView emblems & lazy ExpandableNetdiskCardView!)
        let providers = Self.displayProviders
        let resolvedSnapshots = lastDriveSnapshots.isEmpty ? snapshotDriveCredentials(for: providers) : lastDriveSnapshots

        for (idx, provider) in providers.enumerated() {
            let brand = NetdiskBrandStyle.style(for: provider)
            let snap = resolvedSnapshots[provider] ?? snapshotDriveCredential(for: provider)
            let summary: String = {
                if provider == .uc {
                    let dual = NetdiskService.parseUcDualCredential(snap.credential)
                    if dual.isDualReady {
                        return "PC Cookie ✓ · TV 原画 Token ✓（免会员满速原画已就绪）"
                    } else if dual.hasPcCookie {
                        return "PC Cookie ✓ · 可补扫② TV 原画 Token 解锁满速原画"
                    } else if dual.hasTvToken {
                        return "TV Token ✓ · 可补扫① 网页 Cookie 支持分享转存"
                    }
                    return "支持扫码①（网页 Cookie）+ 扫码②（TV 原画 Token）"
                }
                return buildAccountSummary(
                    provider: provider,
                    credential: snap.credential,
                    isLoggedIn: snap.isLoggedIn,
                    isUsable: snap.isUsable
                )
            }()

            let (statusText, statusBg): (String, UIColor) = {
                if provider == .uc {
                    let dual = NetdiskService.parseUcDualCredential(snap.credential)
                    if dual.isDualReady {
                        return ("双凭据原画", UIColor(red: 0.16, green: 0.82, blue: 0.44, alpha: 0.32))
                    } else if dual.hasPcCookie {
                        return ("已授权", UIColor(red: 0.16, green: 0.82, blue: 0.44, alpha: 0.30))
                    } else if dual.hasTvToken {
                        return ("仅 TV 令牌", UIColor(red: 1.0, green: 0.72, blue: 0.18, alpha: 0.34))
                    }
                    return ("未登录", UIColor.white.withAlphaComponent(0.18))
                }
                if snap.isLoggedIn && snap.isUsable {
                    return ("已授权", UIColor(red: 0.16, green: 0.82, blue: 0.44, alpha: 0.32))
                } else if snap.isLoggedIn {
                    return ("待校验", UIColor(red: 1.0, green: 0.72, blue: 0.18, alpha: 0.34))
                }
                return ("未登录", UIColor.white.withAlphaComponent(0.18))
            }()

            // Logged-in drives glow in vibrant full brand color; unlogged drives sit in refined deep-tinted studio palettes
            let gradStart: UIColor = snap.isLoggedIn
                ? brand.colorStart
                : Self.blendedColor(brand.colorStart, with: UIColor(red: 0.13, green: 0.15, blue: 0.21, alpha: 1.0), ratio: 0.46)
            let gradEnd: UIColor = snap.isLoggedIn
                ? brand.colorEnd
                : Self.blendedColor(brand.colorEnd, with: UIColor(red: 0.08, green: 0.09, blue: 0.14, alpha: 1.0), ratio: 0.52)

            let supportsApp = NetdiskService.supportsNativeAppLaunch(driveKey: provider.rawValue)
            var quickActions: [MarcoWalletQuickActionSpec] = []
            if brand.supportsNativeQr {
                quickActions.append(
                    MarcoWalletQuickActionSpec(title: supportsApp ? "App/扫码" : "扫码登录", symbolName: "qrcode", tint: brand.colorStart) { [weak self] in
                        self?.startQrLogin(for: provider, ucMode: .pcCookie, autoOpenNativeApp: false)
                    }
                )
            } else if supportsApp {
                quickActions.append(
                    MarcoWalletQuickActionSpec(title: "App 授权", symbolName: "arrow.up.forward.app.fill", tint: brand.colorStart) { [weak self] in
                        self?.launchNativeAppAuth(for: provider)
                    }
                )
            }
            quickActions.append(
                MarcoWalletQuickActionSpec(title: "网页登录", symbolName: "globe", tint: MarcoColors.primaryText) { [weak self] in
                    self?.startWebAuth(for: provider)
                }
            )
            quickActions.append(
                MarcoWalletQuickActionSpec(title: "浏览网盘", symbolName: "folder.fill", tint: MarcoColors.primaryText) { [weak self] in
                    self?.openDriveBrowser(for: provider)
                }
            )
            quickActions.append(
                MarcoWalletQuickActionSpec(title: "同步Cookie", symbolName: "arrow.triangle.2.circlepath", tint: MarcoColors.accentTint) { [weak self] in
                    self?.syncAllNetdiskCredentialsTapped()
                }
            )

            specs.append(
                MarcoWalletCardSpec(
                    id: provider.rawValue,
                    title: provider.displayName,
                    tag: brand.shortTag,
                    subtitle: summary,
                    footerText: snap.isLoggedIn
                        ? "Apple Keychain 加密存储 · 轻点展开管理或浏览"
                        : "支持 App / 扫码 / 网页自动捕获 / 手动凭证",
                    statusText: statusText,
                    statusTint: .white,
                    statusBackground: statusBg,
                    gradientStart: gradStart,
                    gradientEnd: gradEnd,
                    isLightCard: false,
                    symbolName: brand.symbolName,
                    brandIcon: MarcoResourceBrandIcon.from(provider: provider),
                    watermarkSymbolName: brand.symbolName,
                    monogramText: Self.netdiskMonogram(for: provider),
                    posterPattern: patterns[(idx + 1) % patterns.count],
                    detailTitle: provider.displayName,
                    detailSubtitle: "\(brand.shortTag) · \(statusText)",
                    quickActions: quickActions,
                    accessibilityIdentifier: "marco.config_center.wallet_card.\(provider.rawValue)",
                    expandedBodyBuilder: { [weak self] in
                        guard let self = self else { return UIView() }
                        self.expandedProviders.insert(provider)
                        let card = self.ensureDriveCard(for: provider)
                        card.removeFromSuperview()
                        card.setFloatingEmbedMode(true)
                        self.refreshCard(for: provider)
                        return card
                    },
                    onPutBack: { [weak self] in
                        guard let self = self else { return }
                        self.expandedProviders.remove(provider)
                        if self.activeQrProvider == provider {
                            self.cancelActiveQr()
                        }
                        self.refreshAllUI(refreshSourceCenters: true, animatedDeck: false)
                    },
                    onTap: {}
                )
            )
        }

        return specs
    }

    private static func netdiskMonogram(for provider: NetdiskProvider) -> String {
        switch provider {
        case .quark: return "QUARK"
        case .uc: return "UC4K"
        case .ali: return "ALI"
        case .baidu: return "BAIDU"
        case .drive115: return "115"
        case .xunlei: return "XL"
        case .guangya: return "GY"
        case .tianyi: return "189"
        case .yidong: return "139"
        case .pan123: return "123"
        case .pikpak: return "PIK"
        }
    }

    private static func walletPalette(
        for kind: SourceConfigCenterKind
    ) -> (start: UIColor, end: UIColor, symbol: String, monogram: String) {
        switch kind {
        case .catpaw:
            return (
                UIColor(red: 0.35, green: 0.33, blue: 0.88, alpha: 1.0),
                UIColor(red: 0.18, green: 0.18, blue: 0.56, alpha: 1.0),
                "pawprint.fill",
                "CAT"
            )
        case .python:
            return (
                UIColor(red: 0.10, green: 0.56, blue: 0.54, alpha: 1.0),
                UIColor(red: 0.06, green: 0.32, blue: 0.42, alpha: 1.0),
                "terminal.fill",
                "PY3"
            )
        case .javascript:
            return (
                UIColor(red: 0.85, green: 0.50, blue: 0.10, alpha: 1.0),
                UIColor(red: 0.62, green: 0.28, blue: 0.08, alpha: 1.0),
                "curlybraces",
                "JS"
            )
        case .wex:
            return (
                UIColor(red: 0.52, green: 0.24, blue: 0.86, alpha: 1.0),
                UIColor(red: 0.28, green: 0.12, blue: 0.58, alpha: 1.0),
                "sparkles.rectangle.stack.fill",
                "WEX"
            )
        case .csp:
            return (
                UIColor(red: 0.14, green: 0.44, blue: 0.88, alpha: 1.0),
                UIColor(red: 0.08, green: 0.24, blue: 0.60, alpha: 1.0),
                "slider.horizontal.3",
                "CSP"
            )
        case .generic:
            return (
                UIColor(red: 0.24, green: 0.34, blue: 0.54, alpha: 1.0),
                UIColor(red: 0.13, green: 0.20, blue: 0.36, alpha: 1.0),
                "gearshape.2.fill",
                "CFG"
            )
        }
    }

    fileprivate static func syncSummaryPillStyle(
        for status: SourceConfigCenterStatus
    ) -> (text: String, fg: UIColor, bg: UIColor) {
        if status.loggedInDriveCount == 0 {
            if status.embeddedOnlyDriveCount > 0 {
                return ("源自带 \(status.embeddedOnlyDriveCount) 盘", MarcoColors.accentTint, MarcoColors.accentTint.withAlphaComponent(0.14))
            }
            return ("未登录网盘", MarcoColors.secondaryText, MarcoColors.cardSurface)
        }
        if status.pendingDriveCount == 0 {
            return (
                "已同步 \(status.syncedDriveCount)/\(status.loggedInDriveCount)",
                MarcoColors.success,
                MarcoColors.success.withAlphaComponent(0.15)
            )
        }
        return (
            "待同步 \(status.pendingDriveCount) 项",
            UIColor.systemOrange,
            UIColor.systemOrange.withAlphaComponent(0.16)
        )
    }

    private static func blendedColor(_ a: UIColor, with b: UIColor, ratio: CGFloat) -> UIColor {
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 1
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 1
        a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        let t = max(0, min(1, ratio))
        return UIColor(
            red: ar * (1 - t) + br * t,
            green: ag * (1 - t) + bg * t,
            blue: ab * (1 - t) + bb * t,
            alpha: 1.0
        )
    }

    // MARK: - Grouped Detail Body Builders (Matches Reference Video Grouped Apple Cards)

    private func makeGroupedDetailCard(title: String? = nil, arrangedSubviews: [UIView]) -> UIView {
        let wrapper = UIStackView()
        wrapper.axis = .vertical
        wrapper.spacing = 6
        wrapper.alignment = .fill

        if let title = title, !title.isEmpty {
            let cap = UILabel()
            cap.text = title
            cap.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
            cap.textColor = MarcoColors.tertiaryText
            wrapper.addArrangedSubview(cap)
        }

        let card = UIView()
        card.backgroundColor = MarcoColors.cardSurface
        card.applyContinuousCorners(16)
        card.applyHairlineBorder(color: MarcoColors.hairlineBorder)

        let inner = UIStackView()
        inner.translatesAutoresizingMaskIntoConstraints = false
        inner.axis = .vertical
        inner.spacing = 10
        inner.alignment = .fill
        card.addSubview(inner)

        for (i, sub) in arrangedSubviews.enumerated() {
            if i > 0 {
                let div = UIView()
                div.backgroundColor = MarcoColors.hairlineBorder
                div.heightAnchor.constraint(equalToConstant: 1.0 / max(UIScreen.main.scale, 1.0)).isActive = true
                inner.addArrangedSubview(div)
            }
            inner.addArrangedSubview(sub)
        }

        NSLayoutConstraint.activate([
            inner.topAnchor.constraint(equalTo: card.topAnchor, constant: 13),
            inner.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            inner.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            inner.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -13),
        ])
        wrapper.addArrangedSubview(card)
        return wrapper
    }

    private func makeKeyValueRow(label: String, value: String, monospaced: Bool = false) -> UIView {
        let v = UIStackView()
        v.axis = .vertical
        v.spacing = 3
        v.alignment = .fill

        let k = UILabel()
        k.text = label
        k.font = UIFont.systemFont(ofSize: 11.5, weight: .medium)
        k.textColor = MarcoColors.tertiaryText

        let val = UILabel()
        val.text = value
        val.font = monospaced
            ? UIFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
            : UIFont.systemFont(ofSize: 14, weight: .medium)
        val.textColor = MarcoColors.primaryText
        val.numberOfLines = 3
        val.lineBreakMode = .byTruncatingMiddle

        v.addArrangedSubview(k)
        v.addArrangedSubview(val)
        return v
    }

    private func makeDetailActionButton(
        title: String,
        symbol: String,
        primary: Bool = false,
        destructive: Bool = false
    ) -> UIButton {
        let btn = UIButton(type: .system)
        let fg: UIColor = destructive ? MarcoColors.destructive : (primary ? .white : MarcoColors.primaryText)
        let bg: UIColor = destructive
            ? MarcoColors.destructive.withAlphaComponent(0.11)
            : (primary ? MarcoColors.accentTint : MarcoColors.cardSurface)
        btn.setTitle(" \(title)", for: .normal)
        btn.setTitleColor(fg, for: .normal)
        btn.tintColor = fg
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        btn.setImage(MarcoSymbols.image(symbol, pointSize: 13.5, weight: .semibold, hierarchicalColor: fg), for: .normal)
        btn.backgroundColor = bg
        btn.applyContinuousCorners(14)
        if !primary && !destructive {
            btn.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        }
        btn.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return btn
    }

    private func buildSubscriptionDetailBody(
        for initialSub: SubscriptionEntry,
        detectedCenter: SourceConfigCenterStatus?
    ) -> UIView {
        var currentSub = initialSub
        let root = UIStackView()
        root.axis = .vertical
        root.spacing = 14
        root.alignment = .fill

        // 1. Toggle + Metadata Grouped Card
        let toggleRow = UIStackView()
        toggleRow.axis = .horizontal
        toggleRow.alignment = .center
        let toggleTitle = UILabel()
        toggleTitle.text = "启用此订阅源"
        toggleTitle.font = UIFont.systemFont(ofSize: 14.5, weight: .semibold)
        toggleTitle.textColor = MarcoColors.primaryText
        let enableSwitch = UISwitch()
        enableSwitch.isOn = currentSub.enabled
        enableSwitch.onTintColor = MarcoColors.accentTint
        enableSwitch.addAction(UIAction { [weak self, weak enableSwitch] _ in
            guard let self = self, let sw = enableSwitch else { return }
            MarcoHaptics.selection()
            var all = self.store.storage.subscriptions()
            if let idx = all.firstIndex(where: { $0.id == currentSub.id }) {
                all[idx].enabled = sw.isOn
                currentSub.enabled = sw.isOn
                self.store.storage.saveSubscriptions(all)
                self.store.reloadConfig()
                if !currentSub.isEffectivelyPrivate {
                    self.store.scheduleAutoSyncIfEnabled(delaySeconds: 2.5)
                }
                self.refreshAllUI(refreshSourceCenters: true, animatedDeck: false)
            }
        }, for: .valueChanged)
        toggleRow.addArrangedSubview(toggleTitle)
        toggleRow.addArrangedSubview(enableSwitch)

        let displayUrl = !currentSub.warehouseUrl.isEmpty
            ? currentSub.warehouseUrl
            : (currentSub.url.isEmpty ? "本地 JSON 文本导入配置" : currentSub.url)
        let resolvedGroup = currentSub.group.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (currentSub.isEffectivelyPrivate ? "隐私分组" : "默认分组")
            : currentSub.group.trimmingCharacters(in: .whitespacesAndNewlines)

        var rows: [UIView] = [
            toggleRow,
            makeKeyValueRow(label: "订阅地址", value: displayUrl, monospaced: true),
            makeKeyValueRow(
                label: "收录统计与分组",
                value: "\(currentSub.siteCount) 个影视站点 · \(currentSub.liveCount) 个内置直播 · 分组：\(resolvedGroup)"
            ),
        ]
        if !currentSub.depots.isEmpty {
            let active = currentSub.activeDepotName.isEmpty ? "默认子仓" : currentSub.activeDepotName
            rows.append(makeKeyValueRow(label: "多仓模式（共 \(currentSub.depots.count) 仓）", value: "当前激活子仓：\(active)"))
        }
        root.addArrangedSubview(makeGroupedDetailCard(title: "订阅详情", arrangedSubviews: rows))

        // 2. Multi-depot switch button (when multi-depot)
        if !currentSub.depots.isEmpty {
            let depotBtn = makeDetailActionButton(
                title: "切换 / 合并子仓库（共 \(currentSub.depots.count) 个）",
                symbol: "shippingbox.fill",
                primary: true
            )
            depotBtn.addAction(UIAction { [weak self] _ in
                self?.openMultiDepotPicker(for: currentSub)
            }, for: .touchUpInside)
            root.addArrangedSubview(depotBtn)
        }

        // 3. Direct Source Config Center entry if detected
        if let center = detectedCenter {
            let cfgBtn = makeDetailActionButton(
                title: "打开该订阅源「\(center.site.name)」配置中心",
                symbol: "slider.horizontal.3",
                primary: currentSub.depots.isEmpty
            )
            cfgBtn.addAction(UIAction { [weak self] _ in
                guard let self = self else { return }
                MarcoHaptics.selection()
                self.walletDeck.putBackLiftedCard(animated: false)
                SourceConfigCenterDetailViewController.presentOrPush(from: self, store: self.store, site: center.site)
            }, for: .touchUpInside)
            root.addArrangedSubview(cfgBtn)
        }

        // 4. Delete destructive button
        let deleteBtn = makeDetailActionButton(title: "删除此订阅源", symbol: "trash", destructive: true)
        deleteBtn.addAction(UIAction { [weak self] _ in
            self?.confirmDeleteSubscription(currentSub)
        }, for: .touchUpInside)
        root.addArrangedSubview(deleteBtn)

        return root
    }

    private func buildStandaloneLiveDetailBody(for initialLive: StandaloneLiveSource) -> UIView {
        var currentLive = initialLive
        let root = UIStackView()
        root.axis = .vertical
        root.spacing = 14
        root.alignment = .fill

        let toggleRow = UIStackView()
        toggleRow.axis = .horizontal
        toggleRow.alignment = .center
        let toggleLbl = UILabel()
        toggleLbl.text = "在直播频道中启用"
        toggleLbl.font = UIFont.systemFont(ofSize: 14.5, weight: .semibold)
        toggleLbl.textColor = MarcoColors.primaryText
        let sw = UISwitch()
        sw.isOn = currentLive.enabled
        sw.onTintColor = MarcoColors.accentTint
        sw.addAction(UIAction { [weak self, weak sw] _ in
            guard let self = self, let sw = sw else { return }
            MarcoHaptics.selection()
            currentLive.enabled = sw.isOn
            currentLive.updatedAt = Int64(Date().timeIntervalSince1970 * 1000)
            self.store.storage.upsertStandaloneLiveSource(currentLive)
            self.store.reloadConfig()
            self.refreshAllUI(refreshSourceCenters: false, animatedDeck: false)
        }, for: .valueChanged)
        toggleRow.addArrangedSubview(toggleLbl)
        toggleRow.addArrangedSubview(sw)

        let addrText = currentLive.url.isEmpty
            ? "内联本地直播列表（约 \(max(1, currentLive.inlineContent.count / 1024)) KB）"
            : currentLive.url
        var rows: [UIView] = [
            toggleRow,
            makeKeyValueRow(
                label: "来源类型",
                value: currentLive.url.isEmpty ? "本地文件导入（M3U / TXT）" : "独立远程直播源"
            ),
            makeKeyValueRow(label: "直播源地址", value: addrText, monospaced: true),
        ]
        if !currentLive.logoTemplate.isEmpty {
            rows.append(makeKeyValueRow(label: "台标模板", value: currentLive.logoTemplate, monospaced: true))
        }
        root.addArrangedSubview(makeGroupedDetailCard(title: "直播源信息", arrangedSubviews: rows))

        return root
    }

    private func buildBundledLiveDetailBody(
        for live: LiveSource,
        ownerName: String,
        ownerSub: SubscriptionEntry?
    ) -> UIView {
        let root = UIStackView()
        root.axis = .vertical
        root.spacing = 14
        root.alignment = .fill

        let rows: [UIView] = [
            makeKeyValueRow(label: "所属订阅源", value: ownerName),
            makeKeyValueRow(label: "直播源地址", value: live.url.isEmpty ? "订阅内嵌直播源" : live.url, monospaced: true),
            makeKeyValueRow(
                label: "同步说明",
                value: "订阅内置直播源随对应订阅自动更新与启停，如需独立控制可在所属订阅卡片中管理。"
            ),
        ]
        root.addArrangedSubview(makeGroupedDetailCard(title: "订阅内置直播源", arrangedSubviews: rows))

        if let sub = ownerSub {
            let jumpBtn = makeDetailActionButton(
                title: "前往所属订阅「\(sub.name)」",
                symbol: "rectangle.stack.fill",
                primary: true
            )
            jumpBtn.addAction(UIAction { [weak self] _ in
                guard let self = self else { return }
                MarcoHaptics.selection()
                self.selectTab(.subscriptions, animated: false)
                _ = self.walletDeck.liftCard(withId: "sub_\(sub.id)", animated: true)
            }, for: .touchUpInside)
            root.addArrangedSubview(jumpBtn)
        }

        return root
    }

    private func buildFloatingSourceCenterBody(for status: SourceConfigCenterStatus) -> UIView {
        let root = UIStackView()
        root.accessibilityIdentifier = "marco.config_center.source_centers_section"
        root.axis = .vertical
        root.spacing = 14
        root.alignment = .fill

        var rows: [UIView] = [
            makeKeyValueRow(
                label: "同步机制",
                value: status.syncMechanismSummary.isEmpty
                    ? "支持打开该订阅源原生配置菜单与全网盘 Cookie 同步核验"
                    : status.syncMechanismSummary
            ),
        ]

        let activeDriveEntries = status.driveEntries.filter {
            $0.isLoggedInGlobally || $0.isSyncedToSource || $0.channel == .extEmbedded || $0.channel == .pendingSync
        }
        if !activeDriveEntries.isEmpty {
            let driveRowsStack = UIStackView()
            driveRowsStack.axis = .vertical
            driveRowsStack.spacing = 7

            let headerLbl = UILabel()
            headerLbl.text = "网盘凭证同步明细（\(activeDriveEntries.count)）"
            headerLbl.font = UIFont.systemFont(ofSize: 11.5, weight: .semibold)
            headerLbl.textColor = MarcoColors.tertiaryText
            driveRowsStack.addArrangedSubview(headerLbl)

            for entry in activeDriveEntries.prefix(6) {
                let row = UIStackView()
                row.axis = .horizontal
                row.alignment = .center
                row.spacing = 8

                let nameLbl = UILabel()
                nameLbl.text = entry.provider.displayName
                nameLbl.font = MarcoTypography.caption
                nameLbl.textColor = MarcoColors.primaryText

                let spacer = UIView()
                spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

                let badge = UILabel()
                badge.text = "  \(entry.channel.shortLabel)  "
                badge.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
                badge.applyContinuousCorners(7)
                badge.setContentHuggingPriority(.required, for: .horizontal)
                badge.heightAnchor.constraint(equalToConstant: 20).isActive = true
                if entry.isSyncedToSource {
                    badge.textColor = MarcoColors.success
                    badge.backgroundColor = MarcoColors.success.withAlphaComponent(0.14)
                } else if entry.channel == .pendingSync {
                    badge.textColor = UIColor.systemOrange
                    badge.backgroundColor = UIColor.systemOrange.withAlphaComponent(0.15)
                } else if entry.channel == .extEmbedded {
                    badge.textColor = MarcoColors.accentTint
                    badge.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.14)
                } else {
                    badge.textColor = MarcoColors.secondaryText
                    badge.backgroundColor = MarcoColors.subtleFill
                }

                row.addArrangedSubview(nameLbl)
                row.addArrangedSubview(spacer)
                row.addArrangedSubview(badge)
                driveRowsStack.addArrangedSubview(row)
            }
            rows.append(driveRowsStack)
        } else {
            rows.append(
                makeKeyValueRow(
                    label: "当前凭证状态",
                    value: "尚未登录本机网盘 Cookie，可返回卡包点击任意网盘完成扫码或网页授权后自动同步。"
                )
            )
        }

        root.addArrangedSubview(makeGroupedDetailCard(title: "源配置中心详情", arrangedSubviews: rows))

        let openFullBtn = makeDetailActionButton(
            title: "打开源内完整配置中心（兼容全部原生功能）",
            symbol: "slider.horizontal.3",
            primary: true
        )
        openFullBtn.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            MarcoHaptics.selection()
            self.walletDeck.putBackLiftedCard(animated: false)
            SourceConfigCenterDetailViewController.presentOrPush(from: self, store: self.store, site: status.site)
        }, for: .touchUpInside)
        root.addArrangedSubview(openFullBtn)

        return root
    }

    // MARK: - Subscription & Live Source Actions

    private func openMultiDepotPicker(for sub: SubscriptionEntry) {
        MarcoHaptics.selection()
        walletDeck.putBackLiftedCard(animated: false)
        let picker = MultiDepotPickerViewController(subscription: sub) { [weak self] _ in
            self?.refreshAllUI(refreshSourceCenters: true, animatedDeck: false)
        }
        if let nav = navigationController {
            nav.pushViewController(picker, animated: true)
        } else {
            MultiDepotPickerViewController.presentSheet(from: self, subscription: sub) { [weak self] _ in
                self?.refreshAllUI(refreshSourceCenters: true, animatedDeck: false)
            }
        }
    }

    private func refreshSubscriptionFromQuickAction(_ sub: SubscriptionEntry) {
        showSyncReceiptBanner("正在刷新「\(sub.name)」…")
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            do {
                let updated = try await self.store.refreshSubscription(sub)
                MarcoHaptics.success()
                self.showSyncReceiptBanner("✓ 已刷新「\(updated.name)」：\(updated.siteCount) 站点 / \(updated.liveCount) 直播")
                self.refreshAllUI(refreshSourceCenters: true, animatedDeck: false)
            } catch {
                MarcoHaptics.error()
                self.showMessage(title: "刷新失败", message: error.localizedDescription)
            }
        }
    }

    private func promptRenameSubscription(_ sub: SubscriptionEntry) {
        let alert = UIAlertController(
            title: "修改订阅备注名称",
            message: "自定义此订阅源的展示备注名称（仅用于本机识别，不影响源接口）。",
            preferredStyle: .alert
        )
        alert.addTextField { tf in
            tf.placeholder = "例如：主用4K源、网盘合集"
            tf.text = sub.name
            tf.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self = self else { return }
            let raw = (alert?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty else { return }
            self.store.updateSubscriptionName(raw, for: sub.id)
            MarcoHaptics.success()
            self.showSyncReceiptBanner("✓ 已修改备注为「\(raw)」")
            self.refreshAllUI(refreshSourceCenters: true, animatedDeck: false)
        })
        present(alert, animated: true)
    }

    private func promptEditSubscriptionGroup(_ sub: SubscriptionEntry) {
        let suggested = store.suggestedSubscriptionGroups().prefix(6).joined(separator: " / ")
        let defaultGroup = sub.isEffectivelyPrivate ? "隐私分组" : "默认分组"
        let alert = UIAlertController(
            title: "修改订阅所属分组",
            message: "输入新的分组名称（留空则归入「\(defaultGroup)」）。\n常用分组：\(suggested)",
            preferredStyle: .alert
        )
        alert.addTextField { tf in
            tf.placeholder = "例如：4K片源、网盘源、动漫番剧"
            tf.text = sub.group
            tf.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self = self else { return }
            let raw = (alert?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let nextGroup = raw.isEmpty ? defaultGroup : raw
            self.store.updateSubscriptionGroup(nextGroup, for: sub.id)
            MarcoHaptics.success()
            self.showSyncReceiptBanner("✓ 已切换分组为「\(nextGroup)」")
            self.refreshAllUI(refreshSourceCenters: false, animatedDeck: false)
        })
        present(alert, animated: true)
    }

    private func confirmDeleteSubscription(_ sub: SubscriptionEntry) {
        let alert = UIAlertController(
            title: "删除订阅源",
            message: "确定删除「\(sub.name)」及其包含的站点配置？",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            self.walletDeck.putBackLiftedCard(animated: false)
            self.store.storage.removeSubscription(id: sub.id)
            self.store.reloadConfig()
            if !sub.isEffectivelyPrivate {
                self.store.scheduleAutoSyncIfEnabled(delaySeconds: 2.5)
            }
            MarcoHaptics.success()
            self.refreshAllUI(refreshSourceCenters: true, animatedDeck: false)
        })
        present(alert, animated: true)
    }

    private func confirmDeleteStandaloneLive(_ live: StandaloneLiveSource) {
        let alert = UIAlertController(
            title: "删除独立直播源",
            message: "确定删除「\(live.name)」？",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            self.walletDeck.putBackLiftedCard(animated: false)
            self.store.storage.deleteStandaloneLiveSource(id: live.id)
            self.store.reloadConfig()
            if !live.isPrivate {
                self.store.scheduleAutoSyncIfEnabled(delaySeconds: 2.5)
            }
            MarcoHaptics.success()
            self.refreshAllUI(refreshSourceCenters: false, animatedDeck: false)
        })
        present(alert, animated: true)
    }

    private func promptEditSourceCenterRemark(for status: SourceConfigCenterStatus) {
        MarcoHaptics.selection()
        let subId = status.site.subscriptionId.trimmingCharacters(in: .whitespacesAndNewlines)
        let currentSub = subId.isEmpty ? nil : store.storage.subscriptions().first(where: { $0.id == subId })
        let alert = UIAlertController(
            title: "修改源备注名称",
            message: currentSub != nil
                ? "可同时修改该配置中心卡片的备注名与所属订阅备注名称。"
                : "自定义此源配置中心的展示备注名称（留空恢复默认原名）。",
            preferredStyle: .alert
        )
        alert.addTextField { tf in
            tf.placeholder = "配置中心备注名称（留空恢复原名）"
            tf.text = status.site.name
            tf.clearButtonMode = .whileEditing
        }
        if let sub = currentSub {
            alert.addTextField { tf in
                tf.placeholder = "所属订阅备注名称"
                tf.text = sub.name
                tf.clearButtonMode = .whileEditing
            }
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self = self, let fields = alert?.textFields else { return }
            let siteRemark = fields.indices.contains(0) ? (fields[0].text ?? "") : ""
            self.store.updateSiteRemark(name: siteRemark, group: nil, for: status.site)
            if let sub = currentSub, fields.indices.contains(1) {
                let subRemark = (fields[1].text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !subRemark.isEmpty && subRemark != sub.name {
                    self.store.updateSubscriptionName(subRemark, for: sub.id)
                }
            }
            MarcoHaptics.success()
            self.refreshAllUI(refreshSourceCenters: true, animatedDeck: false)
        })
        present(alert, animated: true)
    }

    // MARK: - Import Subscription & Live Source Prompts

    private func promptAddUrlSubscription() {
        let suggested = store.suggestedSubscriptionGroups().prefix(5).joined(separator: " / ")
        let defaultGroup = store.isPrivacySpaceUnlocked ? "隐私分组" : "默认分组"
        let baseMessage = "输入订阅 URL（支持单仓、多仓 /dc、CatPaw 与 Base64 配置）。\n已有/常用分组：\(suggested)"
        let message = store.isPrivacySpaceUnlocked
            ? "当前处于隐私空间 · 新增片源仅保存在隐私空间内，退出后自动隐藏且绝不云同步。\n\n\(baseMessage)"
            : baseMessage
        let alert = UIAlertController(title: "添加远程订阅源", message: message, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "名称 / 备注（选填）" }
        alert.addTextField {
            $0.placeholder = "https://source.example/config.json"
            $0.keyboardType = .URL
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        }
        alert.addTextField {
            $0.placeholder = "所属分组（留空为「\(defaultGroup)」）"
            $0.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "导入", style: .default) { [weak self, weak alert] _ in
            guard let self = self, let fields = alert?.textFields, fields.count >= 2 else { return }
            let name = fields[0].text ?? ""
            let url = fields[1].text ?? ""
            let rawGroup = fields.count >= 3 ? (fields[2].text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let resolvedGroup = rawGroup.isEmpty ? defaultGroup : rawGroup
            guard !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                do {
                    let saved = try await self.store.addSubscriptionFromUrl(
                        url,
                        name: name,
                        group: resolvedGroup,
                        isPrivate: self.store.isPrivacySpaceUnlocked
                    )
                    self.selectTab(.subscriptions, animated: false)
                    self.refreshAllUI(refreshSourceCenters: true, animatedDeck: true)
                    if !saved.depots.isEmpty {
                        let active = saved.activeDepotName.isEmpty ? "默认仓" : saved.activeDepotName
                        self.showMessage(
                            title: "多仓导入成功",
                            message: "分组：\(saved.group)\n已解析 \(saved.depots.count) 个子仓库，当前默认：\(active)（\(saved.siteCount) 站点 / \(saved.liveCount) 直播）。"
                        )
                    } else {
                        self.showSyncReceiptBanner("✓ 已导入订阅「\(saved.name)」（\(saved.siteCount) 站点）")
                    }
                } catch {
                    self.showMessage(title: "导入失败", message: error.localizedDescription)
                }
            }
        })
        present(alert, animated: true)
    }

    private func promptAddJsonSubscription() {
        let suggested = store.suggestedSubscriptionGroups().prefix(5).joined(separator: " / ")
        let defaultGroup = store.isPrivacySpaceUnlocked ? "隐私分组" : "默认分组"
        let baseMessage = "粘贴完整单仓或多仓 JSON 文本内容。\n已有/常用分组：\(suggested)"
        let message = store.isPrivacySpaceUnlocked
            ? "当前处于隐私空间 · 新增片源仅保存在隐私空间内。\n\n\(baseMessage)"
            : baseMessage
        let alert = UIAlertController(title: "导入本地 JSON 配置", message: message, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "订阅名称 / 备注" }
        alert.addTextField { $0.placeholder = "粘贴 JSON 文本" }
        alert.addTextField {
            $0.placeholder = "所属分组（留空为「\(defaultGroup)」）"
            $0.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self = self, let fields = alert?.textFields, fields.count >= 2 else { return }
            let name = fields[0].text ?? "本地订阅"
            let raw = fields[1].text ?? ""
            let rawGroup = fields.count >= 3 ? (fields[2].text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let resolvedGroup = rawGroup.isEmpty ? defaultGroup : rawGroup
            guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                do {
                    let saved = try await self.store.addSubscriptionFromRawInput(
                        raw,
                        name: name,
                        group: resolvedGroup,
                        isPrivate: self.store.isPrivacySpaceUnlocked
                    )
                    self.selectTab(.subscriptions, animated: false)
                    self.refreshAllUI(refreshSourceCenters: true, animatedDeck: true)
                    self.showSyncReceiptBanner("✓ 已导入本地订阅「\(saved.name)」")
                } catch {
                    self.showMessage(title: "解析失败", message: error.localizedDescription)
                }
            }
        })
        present(alert, animated: true)
    }

    private func promptStandaloneLiveEditor(existing: StandaloneLiveSource?) {
        let baseMsg = "支持填写 M3U / M3U8 / TXT 直播频道列表地址。"
        let alertMsg = store.isPrivacySpaceUnlocked
            ? "当前处于隐私空间 · 直播源仅保存在隐私空间内。\n\n\(baseMsg)"
            : baseMsg
        let alert = UIAlertController(
            title: existing == nil ? "添加独立直播源" : "编辑独立直播源",
            message: alertMsg,
            preferredStyle: .alert
        )
        alert.addTextField {
            $0.placeholder = "直播源名称（例如：客厅电视源）"
            $0.text = existing?.name
        }
        alert.addTextField {
            $0.placeholder = "https://iptv.example/playlist.m3u"
            $0.text = existing?.url
            $0.keyboardType = .URL
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        }
        alert.addTextField {
            $0.placeholder = "自定义台标模板（选填，如 https://logo.example/{name}.png）"
            $0.text = existing?.logoTemplate
            $0.keyboardType = .URL
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self = self, let fields = alert?.textFields, fields.count >= 2 else { return }
            let name = fields[0].text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let url = fields[1].text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let logoTpl = fields.count >= 3 ? (fields[2].text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") : ""
            guard !url.isEmpty || !(existing?.inlineContent.isEmpty ?? true) else { return }
            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            if var updated = existing {
                updated.name = name.isEmpty ? "自建直播源" : name
                updated.url = url
                updated.logoTemplate = logoTpl
                updated.updatedAt = nowMs
                self.store.storage.upsertStandaloneLiveSource(updated)
            } else {
                let created = StandaloneLiveSource(
                    id: UUID().uuidString,
                    name: name.isEmpty ? "自建直播源" : name,
                    url: url,
                    logoTemplate: logoTpl,
                    enabled: true,
                    updatedAt: nowMs,
                    isPrivate: self.store.isPrivacySpaceUnlocked
                )
                self.store.storage.upsertStandaloneLiveSource(created)
            }
            self.store.reloadConfig()
            if !self.store.isPrivacySpaceUnlocked {
                self.store.scheduleAutoSyncIfEnabled(delaySeconds: 2.5)
            }
            MarcoHaptics.success()
            self.selectTab(.live, animated: false)
            self.refreshAllUI(refreshSourceCenters: false, animatedDeck: true)
        })
        present(alert, animated: true)
    }

    private func presentLocalLiveFilePicker() {
        var types: [UTType] = [.plainText, .data, .item]
        for ext in ["m3u", "m3u8"] {
            if let t = UTType(filenameExtension: ext), !types.contains(t) {
                types.append(t)
            }
        }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = true
        present(picker, animated: true)
    }

    public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard !urls.isEmpty else { return }
        let isPriv = store.isPrivacySpaceUnlocked
        Task { [weak self] in
            let loaded: (items: [(name: String, text: String)], lastError: Error?) = await Task.detached(priority: .userInitiated) {
                var out: [(name: String, text: String)] = []
                var err: Error?
                for url in urls {
                    do {
                        let data = try AddResourceLibraryViewController.readSecurityScopedData(
                            from: url,
                            maxBytes: 24 * 1024 * 1024
                        )
                        let text = ConfigDecoder.decodeText(data).trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { continue }
                        let stem = url.deletingPathExtension().lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
                        out.append((name: stem.isEmpty ? "本地直播源" : stem, text: text))
                    } catch {
                        err = error
                    }
                }
                return (out, err)
            }.value

            guard let self = self else { return }
            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            for item in loaded.items {
                let created = StandaloneLiveSource(
                    id: UUID().uuidString,
                    name: item.name,
                    url: "",
                    inlineContent: item.text,
                    enabled: true,
                    updatedAt: nowMs,
                    isPrivate: isPriv
                )
                self.store.storage.upsertStandaloneLiveSource(created)
            }
            if !loaded.items.isEmpty {
                self.store.reloadConfig()
                if !isPriv {
                    self.store.scheduleAutoSyncIfEnabled(delaySeconds: 2.5)
                }
                MarcoHaptics.success()
                self.selectTab(.live, animated: false)
                self.refreshAllUI(refreshSourceCenters: false, animatedDeck: true)
                self.showSyncReceiptBanner("✓ 已导入 \(loaded.items.count) 份本地直播源")
            } else {
                MarcoHaptics.error()
                self.showMessage(
                    title: "读取直播文件失败",
                    message: loaded.lastError?.localizedDescription ?? "所选文件为空或无法读取，请选择有效的 .m3u / .m3u8 / .txt 文件。"
                )
            }
        }
    }

    // MARK: - Management Actions (Contextual Strip & ··· Menu)

    @objc private func openBatchSiteManagerTapped() {
        MarcoHaptics.selection()
        walletDeck.putBackLiftedCard(animated: false)
        let picker = SitePickerViewController(store: store)
        if let nav = navigationController {
            nav.pushViewController(picker, animated: true)
        } else {
            SitePickerViewController.presentSheet(from: self, store: store)
        }
    }

    @objc private func openSpiderGatewayTapped() {
        MarcoHaptics.selection()
        walletDeck.putBackLiftedCard(animated: false)
        let vc = SpiderGatewaySettingsViewController(store: store)
        if let nav = navigationController {
            nav.pushViewController(vc, animated: true)
        } else {
            MarcoModalPresenter.present(
                vc,
                from: self,
                options: MarcoModalOptions(
                    detents: [.large],
                    preferredFormSheetSize: CGSize(width: 540, height: 600),
                    prefersGrabberVisible: true,
                    wrapInNavigationController: true
                )
            )
        }
    }

    @objc private func openRuntimesSheetTapped() {
        MarcoHaptics.selection()
        let vc = SourcesRuntimeStatusSheetController()
        MarcoModalPresenter.present(
            vc,
            from: self,
            options: MarcoModalOptions(
                detents: [.medium],
                preferredFormSheetSize: CGSize(width: 480, height: 390),
                prefersGrabberVisible: true,
                wrapInNavigationController: true
            )
        )
    }

    @objc private func addRemoteLiveTapped() {
        MarcoHaptics.selection()
        promptStandaloneLiveEditor(existing: nil)
    }

    @objc private func importLocalLiveTapped() {
        MarcoHaptics.selection()
        presentLocalLiveFilePicker()
    }

    @objc private func importOuterSettingsTapped(_ sender: UIView) {
        MarcoHaptics.selection()
        store.presentImportOuterSettingsSheet(from: self, sourceView: sender) { [weak self] _ in
            self?.refreshAllUI(refreshSourceCenters: true, animatedDeck: false)
        }
    }

    @objc private func openDrivePriorityTapped() {
        MarcoHaptics.selection()
        IOSDrivePrioritySheetViewController.presentSheet(from: self, store: store)
    }

    @objc private func openLanTransferTapped() {
        MarcoHaptics.selection()
        walletDeck.putBackLiftedCard(animated: false)
        let vc = CloudSyncAndLanSettingsViewController(store: store)
        if let nav = navigationController {
            nav.pushViewController(vc, animated: true)
        } else {
            MarcoModalPresenter.present(
                vc,
                from: self,
                options: MarcoModalOptions(detents: [.large], wrapInNavigationController: true)
            )
        }
    }

    // MARK: - Personal Netdisk Lazy Detail Cards & Auth Flows

    @discardableResult
    private func ensureDriveCard(for provider: NetdiskProvider) -> ExpandableNetdiskCardView {
        if let existing = driveCards[provider] {
            return existing
        }
        let card = ExpandableNetdiskCardView(provider: provider)
        card.onToggleExpand = { [weak self] in
            self?.presentDriveActionPopup(for: provider)
        }
        card.onOpenAppAuth = { [weak self] in self?.launchNativeAppAuth(for: provider) }
        card.onWebAuth = { [weak self] in self?.startWebAuth(for: provider) }
        card.onStartQr = { [weak self] in
            self?.startQrLogin(for: provider, ucMode: .pcCookie, autoOpenNativeApp: false)
        }
        card.onStartUcTvQr = { [weak self] in
            self?.startQrLogin(for: .uc, ucMode: .tvToken, autoOpenNativeApp: false)
        }
        card.onRefreshQr = { [weak self] in
            guard let self = self else { return }
            let mode: UcQrMode = (provider == .uc && self.activeQrProvider == .uc) ? self.activeUcQrMode : .pcCookie
            self.startQrLogin(for: provider, ucMode: mode, autoOpenNativeApp: false)
        }
        card.onCancelQr = { [weak self] in self?.cancelActiveQr() }
        card.onOpenQrApp = { [weak self] in self?.openNativeDriveAppForActiveQr() }
        card.onShareQr = { [weak self] anchor in self?.shareActiveQrImage(from: anchor) }
        card.onBrowse = { [weak self] in self?.openDriveBrowser(for: provider) }
        card.onQuickSync = { [weak self] in self?.syncAllNetdiskCredentialsTapped() }
        card.onLogout = { [weak self] in self?.confirmLogout(for: provider) }
        card.onSaveManual = { [weak self] raw in self?.saveManualCredential(raw, for: provider) }
        driveCards[provider] = card
        return card
    }

    private func presentDriveActionPopup(for provider: NetdiskProvider) {
        if activeTab != .netdisk {
            selectTab(.netdisk, animated: false)
        }
        syncWalletFloatingStageHost()
        if walletDeck.liftCard(withId: provider.rawValue, animated: true) {
            return
        }

        // Fallback modal sheet if deck host bounds are not ready yet.
        if let active = activeDriveSheet, active.presentingViewController != nil {
            if activeSheetProvider == provider { return }
            active.dismiss(animated: false) { [weak self] in
                self?.presentDriveActionPopup(for: provider)
            }
            return
        }

        expandedProviders.insert(provider)
        let card = ensureDriveCard(for: provider)
        refreshCard(for: provider)

        let sheet = NetdiskDriveActionSheetViewController(
            provider: provider,
            cardView: card,
            onDismissed: { [weak self] in
                guard let self = self else { return }
                if self.activeSheetProvider == provider {
                    self.activeSheetProvider = nil
                    self.activeDriveSheet = nil
                }
                if self.activeQrProvider == provider {
                    self.cancelActiveQr()
                }
                self.refreshAllUI(refreshSourceCenters: true, animatedDeck: false)
            }
        )
        activeDriveSheet = sheet
        activeSheetProvider = provider
        let options = MarcoModalOptions(
            detents: [.medium, .large],
            preferredFormSheetSize: CGSize(width: 460, height: 560),
            prefersGrabberVisible: true,
            wrapInNavigationController: false
        )
        MarcoModalPresenter.present(sheet, from: self, options: options)
    }

    private func snapshotDriveCredential(for provider: NetdiskProvider) -> DriveCredentialSnapshot {
        let cred = store.storage.netdiskCredential(for: provider.rawValue)
        let loggedIn = !cred.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let usable: Bool
        if provider == .uc && loggedIn {
            let dual = NetdiskService.parseUcDualCredential(cred)
            usable = dual.hasPcCookie || dual.hasTvToken || NetdiskSessionValidator.isUsable(driveKey: provider.rawValue, credential: cred)
        } else {
            usable = loggedIn && NetdiskSessionValidator.isUsable(driveKey: provider.rawValue, credential: cred)
        }
        return DriveCredentialSnapshot(credential: cred, isLoggedIn: loggedIn, isUsable: usable)
    }

    private func snapshotDriveCredentials(for providers: [NetdiskProvider]) -> [NetdiskProvider: DriveCredentialSnapshot] {
        var snapshots: [NetdiskProvider: DriveCredentialSnapshot] = [:]
        snapshots.reserveCapacity(providers.count)
        for provider in providers {
            snapshots[provider] = snapshotDriveCredential(for: provider)
        }
        return snapshots
    }

    private func refreshCard(
        for provider: NetdiskProvider,
        snapshot: DriveCredentialSnapshot? = nil
    ) {
        guard let card = driveCards[provider] else { return }
        let resolved: DriveCredentialSnapshot
        if let provided = snapshot {
            resolved = provided
        } else {
            let fresh = snapshotDriveCredential(for: provider)
            lastDriveSnapshots[provider] = fresh
            resolved = fresh
        }
        let summary = buildAccountSummary(
            provider: provider,
            credential: resolved.credential,
            isLoggedIn: resolved.isLoggedIn,
            isUsable: resolved.isUsable
        )

        card.update(
            isLoggedIn: resolved.isLoggedIn,
            isUsable: resolved.isUsable,
            accountSummary: summary,
            expanded: expandedProviders.contains(provider),
            existingCredential: resolved.credential,
            validationNote: feedbackByProvider[provider]
        )

        if activeQrProvider != provider {
            card.updateQrState(active: false, loading: false, qrImage: nil, statusText: "", canOpenApp: false)
        }
        if walletDeck.liftedCardId == provider.rawValue {
            walletDeck.refreshFloatingCardLayout(animated: true)
        }
    }

    private func buildAccountSummary(
        provider: NetdiskProvider,
        credential: String,
        isLoggedIn: Bool,
        isUsable: Bool
    ) -> String {
        guard isLoggedIn else {
            let supportsApp = NetdiskService.supportsNativeAppLaunch(driveKey: provider.rawValue)
            let brand = NetdiskBrandStyle.style(for: provider)
            if supportsApp && brand.supportsNativeQr {
                return "未授权 · 支持 App 授权、扫码、网页登录或手动粘贴"
            }
            if supportsApp {
                return "未授权 · 支持 App 授权、网页登录或手动粘贴凭证"
            }
            return "未授权 · 支持网页授权自动捕获或手动粘贴凭证"
        }
        let meta = extractCredentialMetadata(credential)
        var parts: [String] = []
        if let nick = meta.nickname, !nick.isEmpty {
            parts.append("账号：\(nick)")
        }
        if let vip = meta.vipBadge, !vip.isEmpty {
            parts.append(vip)
        }
        if parts.isEmpty {
            parts.append(isUsable ? "会话凭证有效 · 已接入全片源网盘解析" : "凭证格式待重新校验，建议重新授权")
        } else {
            parts.append(isUsable ? "会话有效" : "待校验")
        }
        return parts.joined(separator: " · ")
    }

    private func extractCredentialMetadata(_ raw: String) -> (nickname: String?, vipBadge: String?) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"),
              let data = trimmed.data(using: .utf8),
              let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else {
            return (nil, nil)
        }
        let nickname = (dict["nickname"] as? String)
            ?? (dict["userName"] as? String)
            ?? (dict["username"] as? String)
            ?? (dict["nick_name"] as? String)
        let memberType = (dict["memberType"] as? String) ?? (dict["member_type"] as? String) ?? ""
        let isVip = (dict["isVip"] as? Bool) ?? (dict["vip"] as? Bool) ?? !memberType.isEmpty
        let vipBadge: String? = {
            if !memberType.isEmpty { return memberType.uppercased() }
            return isVip ? "VIP 会员" : nil
        }()
        return (nickname, vipBadge)
    }

    private func formatSyncReceipt(_ report: NetdiskSyncAuditReport) -> String {
        "已同步 \(report.loggedInDriveCount) 个已登录网盘凭证至 \(report.matchedSiteCount) 个订阅源站点与本地沙盒（\(report.syncedFileCount) 份配置文件），旧无凭证详情缓存已清空。"
    }

    private func showSyncReceiptBanner(_ message: String) {
        receiptHideWorkItem?.cancel()
        syncReceiptLabel.text = message
        if syncReceiptBanner.isHidden {
            UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                self.syncReceiptBanner.isHidden = false
                self.view.layoutIfNeeded()
            }
        }
        let work = DispatchWorkItem { [weak self] in
            self?.dismissSyncReceiptBanner()
        }
        receiptHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5, execute: work)
    }

    @objc private func dismissSyncReceiptBanner() {
        receiptHideWorkItem?.cancel()
        guard !syncReceiptBanner.isHidden else { return }
        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
            self.syncReceiptBanner.isHidden = true
            self.view.layoutIfNeeded()
        }
    }

    @objc private func syncAllNetdiskCredentialsTapped() {
        MarcoHaptics.selection()
        syncAllButton.isEnabled = false
        syncAllButton.setTitle(" 同步中…", for: .normal)
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            defer {
                self.syncAllButton.isEnabled = true
                self.syncAllButton.setTitle(" 一键同步", for: .normal)
            }
            let report = await self.store.syncAllNetdiskCredentialsAndWait()
            MarcoHaptics.success()
            let message = self.formatSyncReceipt(report)
            self.showSyncReceiptBanner(message)
            self.refreshAllUI(refreshSourceCenters: true, animatedDeck: false)

            let alert = UIAlertController(title: "凭证同步完成", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "好", style: .default))
            self.presentationAnchorForDriveActions.present(alert, animated: true)
        }
    }

    @objc private func validateAllAccountsTapped() {
        MarcoHaptics.selection()
        validateAllButton.isEnabled = false
        validateAllButton.setTitle(" 校验中…", for: .normal)
        Task { [weak self] in
            guard let self = self else { return }
            defer {
                self.validateAllButton.isEnabled = true
                self.validateAllButton.setTitle(" 校验会话", for: .normal)
            }
            for provider in Self.displayProviders {
                let cred = self.store.storage.netdiskCredential(for: provider.rawValue)
                guard !cred.isEmpty else { continue }
                if provider == .quark {
                    do {
                        let refreshed = try await self.store.netdiskService.validateQuarkSessionCookie(cred)
                        try? self.store.storage.setNetdiskCredential(refreshed, for: provider.rawValue)
                        self.feedbackByProvider[provider] = ("夸克云端会话验证通过，已刷新最新凭据", false)
                    } catch {
                        self.feedbackByProvider[provider] = (error.localizedDescription, true)
                    }
                } else if provider == .uc {
                    let dual = NetdiskService.parseUcDualCredential(cred)
                    if dual.isDualReady {
                        self.feedbackByProvider[provider] = ("UC 双凭据原画有效（PC Cookie + TV 原画 Token 均已就绪）", false)
                    } else if dual.hasPcCookie {
                        self.feedbackByProvider[provider] = ("UC PC Cookie 有效（可补扫② TV 原画 Token 解锁免会员满速原画）", false)
                    } else if dual.hasTvToken {
                        self.feedbackByProvider[provider] = ("UC TV 原画 Token 有效（可补扫① 网页 Cookie 支持分享转存）", false)
                    } else {
                        let ok = NetdiskSessionValidator.isUsable(driveKey: provider.rawValue, credential: cred)
                        self.feedbackByProvider[provider] = ok
                            ? ("\(provider.displayName)本地凭证结构完整有效", false)
                            : ("\(provider.displayName)凭证无效或已失效，请重新登录", true)
                    }
                } else {
                    let ok = NetdiskSessionValidator.isUsable(driveKey: provider.rawValue, credential: cred)
                    self.feedbackByProvider[provider] = ok
                        ? ("\(provider.displayName)本地凭证结构完整有效", false)
                        : ("\(provider.displayName)凭证无效或已失效，请重新登录", true)
                }
            }
            self.syncAllCredentialsAfterMutation(receiptPrefix: "会话校验完成")
        }
    }

    private func startWebAuth(for provider: NetdiskProvider) {
        cancelActiveQr()
        guard let kind = NetdiskDriveKind(identifier: provider.rawValue) else { return }
        NetdiskWebAuthViewController.present(from: presentationAnchorForDriveActions, drive: kind) { [weak self] result in
            guard let self = self, let result = result else { return }
            switch result {
            case .credential(let raw):
                self.saveManualCredential(raw, for: provider)
            case .bizExt(let biz):
                if let rt = NetdiskService.extractAliRefreshTokenFromBizExt(biz) {
                    self.saveManualCredential("ali_token=\(rt)", for: provider)
                } else {
                    self.feedbackByProvider[provider] = ("未能从阿里云盘网页回调解析令牌，请改用扫码登录", true)
                    self.refreshCard(for: provider)
                }
            case .openScanApp:
                self.launchNativeAppAuth(for: provider)
            }
        }
    }

    private func launchNativeAppAuth(for provider: NetdiskProvider) {
        let brand = NetdiskBrandStyle.style(for: provider)
        if brand.supportsNativeQr {
            expandedProviders.insert(provider)
            if activeQrProvider == provider, activeQrSession != nil, !(provider == .uc && activeUcQrMode == .tvToken) {
                refreshCard(for: provider)
                openNativeDriveAppForActiveQr()
                pollActiveQrSessionNow()
                return
            }
            startQrLogin(for: provider, ucMode: .pcCookie, autoOpenNativeApp: true)
            return
        }

        let isPad = traitCollection.userInterfaceIdiom == .pad
        let webUrl = NetdiskService.buildNativeWebAuthUrl(driveKey: provider.rawValue)
        let links = NetdiskService.buildNativeAppDeepLinks(
            driveKey: provider.rawValue,
            qrContent: webUrl,
            isTablet: isPad
        )
        openFirstSupportedDeepLink(links)
        feedbackByProvider[provider] = ("已尝试唤起 \(provider.displayName) 客户端，若未自动回调可使用「网页登录」完成授权", false)
        refreshCard(for: provider)
    }

    private static func resolveQrImage(for qrUrl: String, size: CGSize) -> UIImage? {
        let trimmed = qrUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("data:image/"),
           let commaRange = trimmed.range(of: ",")
        {
            let b64Payload = String(trimmed[commaRange.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let pngData = Data(base64Encoded: b64Payload, options: .ignoreUnknownCharacters),
               let decodedImage = UIImage(data: pngData)
            {
                return decodedImage
            }
        }
        return MarcoQrCodeGenerator.image(for: trimmed, size: size)
    }

    private func startQrLogin(
        for provider: NetdiskProvider,
        ucMode: UcQrMode = .pcCookie,
        autoOpenNativeApp: Bool = false
    ) {
        cancelActiveQr()
        expandedProviders.insert(provider)
        let resolvedUcMode: UcQrMode = (provider == .uc) ? ucMode : .pcCookie
        activeQrProvider = provider
        activeUcQrMode = resolvedUcMode
        activeQrSession = nil
        activeQrImage = nil

        let loadingText: String = {
            if provider == .uc && resolvedUcMode == .tvToken {
                return "正在连接 UC TV 开放平台生成原画授权二维码…"
            }
            if autoOpenNativeApp {
                return "正在创建 \(provider.displayName) 授权会话并唤起客户端…"
            }
            if provider == .uc {
                return "正在连接 UC 网盘生成扫码①（网页 Cookie）二维码…"
            }
            return "正在连接 \(provider.displayName) 生成登录二维码…"
        }()

        let card = driveCards[provider]
        card?.updateQrState(
            active: true,
            loading: true,
            qrImage: nil,
            statusText: loadingText,
            canOpenApp: false
        )
        refreshCard(for: provider)

        qrPollTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let session: NetdiskQrSession
                if provider == .uc && resolvedUcMode == .tvToken {
                    let existingDual = NetdiskService.parseUcDualCredential(
                        self.store.storage.netdiskCredential(for: "uc")
                    )
                    session = try await self.store.netdiskService.startUcTvQrSession(
                        existingDeviceId: existingDual.tvDeviceId.isEmpty ? nil : existingDual.tvDeviceId
                    )
                } else {
                    session = try await self.store.netdiskService.startQrSession(driveKey: provider.rawValue)
                }
                guard !Task.isCancelled, self.activeQrProvider == provider else { return }
                let img = Self.resolveQrImage(for: session.qrUrl, size: CGSize(width: 240, height: 240))
                let isDataImageQr = session.qrUrl.trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                    .hasPrefix("data:image/")
                let isPad = self.traitCollection.userInterfaceIdiom == .pad
                let deepLinks: [String] = isDataImageQr
                    ? []
                    : NetdiskService.buildNativeAppDeepLinks(
                        driveKey: provider.rawValue,
                        qrContent: session.qrUrl,
                        isTablet: isPad
                    )
                let hint: String = {
                    if provider == .uc && resolvedUcMode == .tvToken {
                        return "请使用手机 UC 网盘 App 扫描此 TV 原画二维码，授权后自动解锁免会员满速原画"
                    }
                    return NetdiskDriveInfo.info(for: provider.rawValue)?.appHint ?? "请使用对应网盘 App 扫码确认登录"
                }()

                self.activeQrSession = session
                self.activeQrImage = img
                self.driveCards[provider]?.updateQrState(
                    active: true,
                    loading: false,
                    qrImage: img,
                    statusText: (autoOpenNativeApp && !deepLinks.isEmpty)
                        ? "正在唤起 \(provider.displayName) App，授权确认后返回 Marco Movie 即自动完成"
                        : hint,
                    canOpenApp: !deepLinks.isEmpty
                )
                if self.walletDeck.liftedCardId == provider.rawValue {
                    self.walletDeck.refreshFloatingCardLayout(animated: true)
                }

                if autoOpenNativeApp && !deepLinks.isEmpty {
                    self.openNativeDriveAppForActiveQr()
                }

                for _ in 0..<75 {
                    try? await Task.sleep(nanoseconds: 2_500_000_000)
                    guard !Task.isCancelled, self.activeQrProvider == provider, self.activeQrSession?.token == session.token else { return }
                    let poll: NetdiskPollResult
                    if provider == .uc && resolvedUcMode == .tvToken {
                        do {
                            poll = try await self.store.netdiskService.pollUcTvQrSession(session)
                        } catch {
                            poll = NetdiskPollResult(state: .error, message: "TV 扫码状态检查失败：\(error.localizedDescription)")
                        }
                    } else {
                        poll = await self.store.netdiskService.pollQrSession(session)
                    }
                    guard !Task.isCancelled, self.activeQrProvider == provider, self.activeQrSession?.token == session.token else { return }

                    let shouldStop = self.applyQrPollResult(poll, for: provider, session: session, canOpenApp: !deepLinks.isEmpty)
                    if shouldStop { return }
                }
            } catch {
                guard !Task.isCancelled, self.activeQrProvider == provider else { return }
                self.driveCards[provider]?.updateQrState(
                    active: true,
                    loading: false,
                    qrImage: nil,
                    statusText: "二维码获取失败：\(error.localizedDescription)",
                    canOpenApp: false
                )
                if self.walletDeck.liftedCardId == provider.rawValue {
                    self.walletDeck.refreshFloatingCardLayout(animated: true)
                }
            }
        }
    }

    public func pollActiveQrSessionNow() {
        guard let provider = activeQrProvider,
              let session = activeQrSession,
              !isImmediateQrPollInFlight
        else {
            return
        }
        isImmediateQrPollInFlight = true
        let modeForPoll = activeUcQrMode
        let isDataImageQr = session.qrUrl.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .hasPrefix("data:image/")
        let isPad = traitCollection.userInterfaceIdiom == .pad
        let canOpenApp = isDataImageQr
            ? false
            : !NetdiskService.buildNativeAppDeepLinks(
                driveKey: provider.rawValue,
                qrContent: session.qrUrl,
                isTablet: isPad
            ).isEmpty

        immediateQrPollTask?.cancel()
        immediateQrPollTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            defer { self.isImmediateQrPollInFlight = false }
            let poll: NetdiskPollResult
            if provider == .uc && modeForPoll == .tvToken {
                do {
                    poll = try await self.store.netdiskService.pollUcTvQrSession(session)
                } catch {
                    poll = NetdiskPollResult(state: .error, message: "TV 扫码状态检查失败：\(error.localizedDescription)")
                }
            } else {
                poll = await self.store.netdiskService.pollQrSession(session)
            }
            guard !Task.isCancelled,
                  self.activeQrProvider == provider,
                  self.activeQrSession?.token == session.token
            else {
                return
            }
            _ = self.applyQrPollResult(poll, for: provider, session: session, canOpenApp: canOpenApp)
        }
    }

    @discardableResult
    private func applyQrPollResult(
        _ poll: NetdiskPollResult,
        for provider: NetdiskProvider,
        session: NetdiskQrSession,
        canOpenApp: Bool
    ) -> Bool {
        guard activeQrProvider == provider, activeQrSession?.token == session.token else {
            return true
        }
        driveCards[provider]?.updateQrState(
            active: true,
            loading: false,
            qrImage: activeQrImage,
            statusText: poll.message,
            canOpenApp: canOpenApp
        )

        if poll.state == .confirmed && !poll.credential.isEmpty {
            do {
                let credentialToStore: String
                let feedbackText: String
                if provider == .uc {
                    let existingRaw = store.storage.netdiskCredential(for: "uc")
                    if activeUcQrMode == .tvToken {
                        let parsed = NetdiskService.parseUcDualCredential(poll.credential)
                        credentialToStore = NetdiskService.mergeUcDualCredential(
                            existing: existingRaw,
                            tvAccessToken: parsed.tvAccessToken.isEmpty ? nil : parsed.tvAccessToken,
                            tvRefreshToken: parsed.tvRefreshToken.isEmpty ? nil : parsed.tvRefreshToken,
                            tvDeviceId: parsed.tvDeviceId.isEmpty ? nil : parsed.tvDeviceId,
                            tvExpiresAtMs: parsed.tvExpiresAtMs > 0 ? parsed.tvExpiresAtMs : nil,
                            tvRawTokenJson: parsed.tvRawTokenJson.isEmpty ? nil : parsed.tvRawTokenJson
                        )
                        let afterDual = NetdiskService.parseUcDualCredential(credentialToStore)
                        feedbackText = afterDual.isDualReady
                            ? "UC TV 原画 Token 已保存，双凭据原画已就绪（免会员满速原画）"
                            : "UC TV 原画 Token 已保存，可继续扫码①网页 Cookie 支持分享转存"
                    } else {
                        let normalized = NetdiskSessionValidator.normalizeCredential(
                            driveKey: provider.rawValue,
                            rawCredential: poll.credential
                        )
                        credentialToStore = NetdiskService.mergeUcDualCredential(
                            existing: existingRaw,
                            pcCookie: normalized
                        )
                        let afterDual = NetdiskService.parseUcDualCredential(credentialToStore)
                        feedbackText = afterDual.isDualReady
                            ? "UC 网页 Cookie 已更新，双凭据原画已就绪（免会员满速原画）"
                            : "UC 网页 Cookie 授权成功，可继续点击「扫码② TV原画」解锁免会员满速原画"
                    }
                } else {
                    credentialToStore = NetdiskSessionValidator.normalizeCredential(
                        driveKey: provider.rawValue,
                        rawCredential: poll.credential
                    )
                    feedbackText = "\(provider.displayName)授权成功，凭证已安全存入钥匙串并同步至全部订阅源"
                }

                try store.storage.setNetdiskCredential(credentialToStore, for: provider.rawValue)
                MarcoHaptics.success()
                feedbackByProvider[provider] = (feedbackText, false)
                cancelActiveQr()
                syncAllCredentialsAfterMutation(receiptPrefix: "\(provider.displayName)授权成功")
                if autoOpenBrowserOnLogin, !didAutoOpenBrowserAfterLogin, initialDriveFilter == provider {
                    didAutoOpenBrowserAfterLogin = true
                    openDriveBrowser(for: provider)
                }
            } catch {
                feedbackByProvider[provider] = ("凭据保存失败：\(error.localizedDescription)", true)
                refreshCard(for: provider)
            }
            return true
        }
        if poll.state == .expired {
            qrPollTask?.cancel()
            qrPollTask = nil
            return true
        }
        return false
    }

    private func cancelActiveQr() {
        qrPollTask?.cancel()
        qrPollTask = nil
        immediateQrPollTask?.cancel()
        immediateQrPollTask = nil
        isImmediateQrPollInFlight = false
        let prev = activeQrProvider
        if let prev {
            driveCards[prev]?.updateQrState(active: false, loading: false, qrImage: nil, statusText: "", canOpenApp: false)
        }
        activeQrProvider = nil
        activeUcQrMode = .pcCookie
        activeQrSession = nil
        activeQrImage = nil
        if let prev, walletDeck.liftedCardId == prev.rawValue {
            walletDeck.refreshFloatingCardLayout(animated: true)
        }
    }

    private func openNativeDriveAppForActiveQr() {
        guard let provider = activeQrProvider, let session = activeQrSession else { return }
        let isPad = traitCollection.userInterfaceIdiom == .pad
        let links = NetdiskService.buildNativeAppDeepLinks(
            driveKey: provider.rawValue,
            qrContent: session.qrUrl,
            isTablet: isPad
        )
        openFirstSupportedDeepLink(links)
    }

    private func openFirstSupportedDeepLink(_ links: [String]) {
        for raw in links {
            if let url = URL(string: raw), UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
                return
            }
        }
        if let first = links.first, let url = URL(string: first) {
            UIApplication.shared.open(url)
        }
    }

    private func shareActiveQrImage(from anchor: UIView) {
        guard let img = activeQrImage else { return }
        let activity = UIActivityViewController(activityItems: [img], applicationActivities: nil)
        if let pop = activity.popoverPresentationController {
            pop.sourceView = anchor
            pop.sourceRect = anchor.bounds
        }
        presentationAnchorForDriveActions.present(activity, animated: true)
    }

    private func saveManualCredential(_ rawInput: String, for provider: NetdiskProvider) {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            feedbackByProvider[provider] = ("请输入有效的 Cookie 或 Refresh Token", true)
            refreshCard(for: provider)
            return
        }

        driveCards[provider]?.setSavingManual(true)
        Task { [weak self] in
            guard let self = self else { return }
            defer { self.driveCards[provider]?.setSavingManual(false) }

            do {
                let credentialToStore: String
                if provider == .uc {
                    let existingRaw = self.store.storage.netdiskCredential(for: "uc")
                    let incomingDual = NetdiskService.parseUcDualCredential(trimmed)
                    if incomingDual.hasTvToken {
                        credentialToStore = NetdiskService.mergeUcDualCredential(
                            existing: existingRaw,
                            pcCookie: incomingDual.hasPcCookie ? incomingDual.pcCookie : nil,
                            tvAccessToken: incomingDual.tvAccessToken.isEmpty ? nil : incomingDual.tvAccessToken,
                            tvRefreshToken: incomingDual.tvRefreshToken.isEmpty ? nil : incomingDual.tvRefreshToken,
                            tvDeviceId: incomingDual.tvDeviceId.isEmpty ? nil : incomingDual.tvDeviceId,
                            tvExpiresAtMs: incomingDual.tvExpiresAtMs > 0 ? incomingDual.tvExpiresAtMs : nil,
                            tvRawTokenJson: incomingDual.tvRawTokenJson.isEmpty ? nil : incomingDual.tvRawTokenJson
                        )
                    } else {
                        let normalized = NetdiskSessionValidator.normalizeCredential(
                            driveKey: provider.rawValue,
                            rawCredential: trimmed
                        )
                        guard NetdiskSessionValidator.isUsable(driveKey: provider.rawValue, credential: normalized) else {
                            throw MarcoError.invalidFormat("凭据格式不符合 \(provider.displayName) 要求，请检查后重试")
                        }
                        credentialToStore = NetdiskService.mergeUcDualCredential(
                            existing: existingRaw,
                            pcCookie: normalized
                        )
                    }
                } else {
                    var normalized = NetdiskSessionValidator.normalizeCredential(
                        driveKey: provider.rawValue,
                        rawCredential: trimmed
                    )
                    if provider == .quark {
                        normalized = try await self.store.netdiskService.validateQuarkSessionCookie(normalized)
                    } else if !NetdiskSessionValidator.isUsable(driveKey: provider.rawValue, credential: normalized) {
                        throw MarcoError.invalidFormat("凭据格式不符合 \(provider.displayName) 要求，请检查后重试")
                    }
                    credentialToStore = normalized
                }
                try self.store.storage.setNetdiskCredential(credentialToStore, for: provider.rawValue)
                MarcoHaptics.success()
                self.feedbackByProvider[provider] = ("验证通过并已加密保存，已同步至全部订阅源", false)
                self.syncAllCredentialsAfterMutation()
                if self.autoOpenBrowserOnLogin, !self.didAutoOpenBrowserAfterLogin, self.initialDriveFilter == provider {
                    self.didAutoOpenBrowserAfterLogin = true
                    self.openDriveBrowser(for: provider)
                }
            } catch {
                MarcoHaptics.error()
                self.feedbackByProvider[provider] = (error.localizedDescription, true)
                self.refreshCard(for: provider)
            }
        }
    }

    private func openDriveBrowser(for provider: NetdiskProvider) {
        walletDeck.putBackLiftedCard(animated: false)
        let pushBlock = { [weak self] in
            guard let self = self else { return }
            let browser = NetdiskAndMediaBrowserViewController(
                mode: .personalNetdisk(
                    provider: provider,
                    folderId: provider.rootFolderId,
                    driveId: "",
                    title: provider.displayName
                )
            )
            if let nav = self.navigationController {
                nav.pushViewController(browser, animated: true)
            } else {
                MarcoModalPresenter.present(
                    browser,
                    from: self,
                    options: MarcoModalOptions(detents: [.large], wrapInNavigationController: true)
                )
            }
        }
        if let sheet = activeDriveSheet, sheet.presentingViewController != nil {
            activeDriveSheet = nil
            activeSheetProvider = nil
            sheet.dismiss(animated: true, completion: pushBlock)
        } else {
            pushBlock()
        }
    }

    private func confirmLogout(for provider: NetdiskProvider) {
        let alert = UIAlertController(
            title: "退出 \(provider.displayName)",
            message: "将从本机 Keychain 清除该网盘的授权凭证，确认退出？",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "退出登录", style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            if self.activeQrProvider == provider {
                self.cancelActiveQr()
            }
            try? self.store.storage.removeNetdiskCredential(for: provider.rawValue)
            self.feedbackByProvider[provider] = ("已清除本地授权凭证并刷新订阅源配置", false)
            self.syncAllCredentialsAfterMutation()
        })
        presentationAnchorForDriveActions.present(alert, animated: true)
    }

    @discardableResult
    private func syncAllCredentialsAfterMutation(receiptPrefix: String? = nil) -> NetdiskSyncAuditReport {
        let report = store.syncAllNetdiskCredentials()
        let receipt = formatSyncReceipt(report)
        let bannerText = (receiptPrefix?.isEmpty == false) ? "\(receiptPrefix!) · \(receipt)" : receipt
        showSyncReceiptBanner(bannerText)
        refreshAllUI(refreshSourceCenters: true, animatedDeck: false)
        return report
    }

    private func showMessage(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好的", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - Per-Source Config Center Detail View Controller (各订阅源独立配置中心)

/// Dedicated configuration & Cookie-sync verification screen for a single source-bundled
/// Config Center (e.g. `配置中心`, `csp_Wexconfig`, `csp_Config`, `csp_MyDrive`, CatPaw
/// `/api/baseset`, Python/JS `config_center`). Replaces the erroneous drama detail route
/// and lets users inspect whether every netdisk Cookie has synced to this source, trigger
/// immediate sync, jump directly to any drive's login panel, and interact with this source's
/// own config center items natively.
public final class SourceConfigCenterDetailViewController: UIViewController {
    private let store: AppStateStore
    private var site: CmsSite

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private var contentLeadingConstraint: NSLayoutConstraint?
    private var contentTrailingConstraint: NSLayoutConstraint?

    // 1. Source Overview & Sync CTA Card (high-contrast opaque cardSurface)
    private let headerCard = UIView()
    private let titleLabel = UILabel()
    private let badgeRow = UIStackView()
    private let kindBadgeLabel = UILabel()
    private let syncStatusBadgeLabel = UILabel()
    private let subscriptionLabel = UILabel()
    private let mechanismLabel = UILabel()
    private let apiLabel = UILabel()
    private let syncSourceButton = UIButton(type: .system)
    private let openGlobalNetdiskButton = UIButton(type: .system)
    private let syncReceiptBanner = UIView()
    private let syncReceiptLabel = UILabel()

    // 2. Per-Source Netdisk Cookie Sync Matrix (11 Drives)
    private let matrixCard = UIView()
    private let matrixTitleLabel = UILabel()
    private let matrixSubtitleLabel = UILabel()
    private let matrixStack = UIStackView()

    // 3. Source's Own Live Config Center Items & Interactive Categories
    private let liveItemsCard = UIView()
    private let liveItemsTitleLabel = UILabel()
    private let liveItemsRefreshButton = UIButton(type: .system)
    private let liveItemsSpinner = UIActivityIndicatorView(style: .medium)
    private let liveCategoriesScroll = UIScrollView()
    private let liveCategoriesStack = UIStackView()
    private let liveItemsStatusLabel = UILabel()
    private let liveItemsStack = UIStackView()

    // 4. Sandbox & Effective `ext` Verification Card
    private let diagnosticsCard = UIView()
    private let sandboxFilesLabel = UILabel()
    private let extPreviewLabel = UILabel()
    private let copyExtButton = UIButton(type: .system)

    private var currentStatus: SourceConfigCenterStatus?
    private var liveCategories: [CmsCategory] = []
    private var selectedLiveCategoryId: String = ""
    private var liveItems: [CmsVideo] = []
    private var liveLoadTask: Task<Void, Never>?
    private var liveActionTask: Task<Void, Never>?
    private var auditLoadTask: Task<Void, Never>?
    private var auditLoadGeneration: UInt64 = 0
    private var hasAppearedOnce = false

    public init(store: AppStateStore = .shared, site: CmsSite) {
        self.store = store
        self.site = site
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        auditLoadTask?.cancel()
        liveLoadTask?.cancel()
        liveActionTask?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    /// Presents or pushes the dedicated per-source Config Center cleanly from any screen.
    public static func presentOrPush(
        from presenter: UIViewController,
        store: AppStateStore = .shared,
        site: CmsSite
    ) {
        let vc = SourceConfigCenterDetailViewController(store: store, site: site)
        if let nav = presenter.navigationController {
            nav.pushViewController(vc, animated: true)
            return
        }
        vc.navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "完成",
            style: .done,
            target: vc,
            action: #selector(closeSheetTapped)
        )
        let options = MarcoModalOptions(
            detents: [.large],
            preferredFormSheetSize: CGSize(width: 580, height: 680),
            prefersGrabberVisible: true,
            wrapInNavigationController: true
        )
        MarcoModalPresenter.present(vc, from: presenter, options: options)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = site.name.isEmpty ? "源配置中心" : site.name
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = MarcoColors.canvasBackground

        let allDrivesItem = UIBarButtonItem(
            title: "全部网盘",
            style: .plain,
            target: self,
            action: #selector(openGlobalConfigCenterTapped)
        )
        let editRemarkItem = UIBarButtonItem(
            title: "改备注",
            style: .plain,
            target: self,
            action: #selector(editSourceRemarkTapped)
        )
        editRemarkItem.accessibilityIdentifier = "marco.source_config_center.edit_remark"
        navigationItem.rightBarButtonItems = [allDrivesItem, editRemarkItem]

        setupLayout()
        buildHeaderCard()
        buildCookieMatrixCard()
        buildLiveItemsCard()
        buildDiagnosticsCard()
        titleLabel.text = site.name.isEmpty ? "源配置中心" : site.name
        apiLabel.text = "API：\(site.api.isEmpty ? site.key : site.api)"
        refreshAuditUI()
        loadLiveSourceConfigItems()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStateChanged),
            name: .marcoStateDidChange,
            object: nil
        )
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if hasAppearedOnce {
            refreshAuditUI()
        } else {
            hasAppearedOnce = true
        }
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateHorizontalMargins()
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard isViewLoaded else { return }
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            updateHorizontalMargins()
        }
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            headerCard.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            openGlobalNetdiskButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            matrixCard.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            liveItemsCard.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            diagnosticsCard.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            syncReceiptBanner.applyHairlineBorder(color: MarcoColors.success.withAlphaComponent(0.36))
            if let status = currentStatus {
                applyAuditStatus(status)
            }
            renderLiveItems()
        }
    }

    @objc private func closeSheetTapped() {
        auditLoadTask?.cancel()
        liveLoadTask?.cancel()
        liveActionTask?.cancel()
        dismiss(animated: true)
    }

    @objc private func handleStateChanged() {
        refreshAuditUI()
    }

    private func updateHorizontalMargins() {
        let width = view.bounds.width
        guard width > 0 else { return }
        let sideMargin: CGFloat
        if width > 860 {
            sideMargin = max(24, floor((width - 720) * 0.5))
        } else {
            sideMargin = traitCollection.horizontalSizeClass == .regular ? 24 : 16
        }
        if contentLeadingConstraint?.constant != sideMargin {
            contentLeadingConstraint?.constant = sideMargin
            contentTrailingConstraint?.constant = -sideMargin
        }
    }

    // MARK: - View Construction

    private func setupLayout() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        scrollView.contentInset.bottom = 28
        scrollView.verticalScrollIndicatorInsets.bottom = 28
        view.addSubview(scrollView)

        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.axis = .vertical
        contentStack.spacing = 14
        contentStack.alignment = .fill
        scrollView.addSubview(contentStack)

        let guide = view.safeAreaLayoutGuide
        let initialMargin: CGFloat = traitCollection.horizontalSizeClass == .regular ? 24 : 16
        let leadingC = contentStack.leadingAnchor.constraint(
            equalTo: scrollView.contentLayoutGuide.leadingAnchor,
            constant: initialMargin
        )
        let trailingC = contentStack.trailingAnchor.constraint(
            equalTo: scrollView.contentLayoutGuide.trailingAnchor,
            constant: -initialMargin
        )
        contentLeadingConstraint = leadingC
        contentTrailingConstraint = trailingC

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: guide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 14),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            leadingC,
            trailingC,
        ])
    }

    private func buildHeaderCard() {
        headerCard.translatesAutoresizingMaskIntoConstraints = false
        headerCard.accessibilityIdentifier = "marco.source_config_center.header_card"
        headerCard.backgroundColor = MarcoColors.cardSurface
        headerCard.applyContinuousCorners(MarcoRadii.card)
        headerCard.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        contentStack.addArrangedSubview(headerCard)

        let vStack = UIStackView()
        vStack.translatesAutoresizingMaskIntoConstraints = false
        vStack.axis = .vertical
        vStack.spacing = 9
        headerCard.addSubview(vStack)

        titleLabel.font = MarcoTypography.sectionHeader
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 2

        badgeRow.axis = .horizontal
        badgeRow.alignment = .center
        badgeRow.spacing = 8

        kindBadgeLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .semibold)
        kindBadgeLabel.textColor = MarcoColors.accentTint
        kindBadgeLabel.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.14)
        kindBadgeLabel.layer.cornerRadius = 7
        kindBadgeLabel.clipsToBounds = true
        kindBadgeLabel.setContentHuggingPriority(.required, for: .horizontal)

        syncStatusBadgeLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .semibold)
        syncStatusBadgeLabel.layer.cornerRadius = 7
        syncStatusBadgeLabel.clipsToBounds = true
        syncStatusBadgeLabel.setContentHuggingPriority(.required, for: .horizontal)

        let badgeSpacer = UIView()
        badgeSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        badgeRow.addArrangedSubview(kindBadgeLabel)
        badgeRow.addArrangedSubview(syncStatusBadgeLabel)
        badgeRow.addArrangedSubview(badgeSpacer)

        subscriptionLabel.font = MarcoTypography.cardSubtitle
        subscriptionLabel.textColor = MarcoColors.primaryText
        subscriptionLabel.numberOfLines = 0

        mechanismLabel.font = MarcoTypography.caption
        mechanismLabel.textColor = ConfigCenterViewController.highContrastBodyInk
        mechanismLabel.numberOfLines = 0

        apiLabel.font = UIFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        apiLabel.textColor = ConfigCenterViewController.highContrastBodyInk
        apiLabel.numberOfLines = 2
        apiLabel.lineBreakMode = .byTruncatingMiddle

        syncSourceButton.translatesAutoresizingMaskIntoConstraints = false
        syncSourceButton.accessibilityIdentifier = "marco.source_config_center.sync_button"
        syncSourceButton.setTitle(" 立即同步网盘 Cookie 到此源", for: .normal)
        syncSourceButton.setTitleColor(.white, for: .normal)
        syncSourceButton.tintColor = .white
        syncSourceButton.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        syncSourceButton.setImage(
            MarcoSymbols.image("arrow.triangle.2.circlepath", pointSize: 14, weight: .semibold, hierarchicalColor: .white),
            for: .normal
        )
        syncSourceButton.backgroundColor = MarcoColors.accentTint
        syncSourceButton.applyContinuousCorners(11)
        syncSourceButton.contentEdgeInsets = UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
        syncSourceButton.heightAnchor.constraint(equalToConstant: 42).isActive = true
        syncSourceButton.addTarget(self, action: #selector(syncThisSourceTapped), for: .touchUpInside)

        openGlobalNetdiskButton.translatesAutoresizingMaskIntoConstraints = false
        openGlobalNetdiskButton.setTitle(" 前往网盘登录与扫码授权中心", for: .normal)
        openGlobalNetdiskButton.setTitleColor(MarcoColors.primaryText, for: .normal)
        openGlobalNetdiskButton.tintColor = MarcoColors.primaryText
        openGlobalNetdiskButton.titleLabel?.font = UIFont.systemFont(ofSize: 13.5, weight: .semibold)
        openGlobalNetdiskButton.setImage(
            MarcoSymbols.image("externaldrive.fill.badge.icloud", pointSize: 13.5, weight: .semibold, hierarchicalColor: MarcoColors.accentTint),
            for: .normal
        )
        openGlobalNetdiskButton.backgroundColor = ConfigCenterViewController.secondaryPillFillColor
        openGlobalNetdiskButton.applyContinuousCorners(11)
        openGlobalNetdiskButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        openGlobalNetdiskButton.contentEdgeInsets = UIEdgeInsets(top: 9, left: 14, bottom: 9, right: 14)
        openGlobalNetdiskButton.heightAnchor.constraint(equalToConstant: 38).isActive = true
        openGlobalNetdiskButton.addTarget(self, action: #selector(openGlobalConfigCenterTapped), for: .touchUpInside)

        syncReceiptBanner.translatesAutoresizingMaskIntoConstraints = false
        syncReceiptBanner.backgroundColor = MarcoColors.success.withAlphaComponent(0.13)
        syncReceiptBanner.applyContinuousCorners(10)
        syncReceiptBanner.applyHairlineBorder(color: MarcoColors.success.withAlphaComponent(0.36))
        syncReceiptBanner.isHidden = true

        syncReceiptLabel.translatesAutoresizingMaskIntoConstraints = false
        syncReceiptLabel.font = MarcoTypography.caption
        syncReceiptLabel.textColor = MarcoColors.primaryText
        syncReceiptLabel.numberOfLines = 0
        syncReceiptBanner.addSubview(syncReceiptLabel)

        NSLayoutConstraint.activate([
            syncReceiptLabel.topAnchor.constraint(equalTo: syncReceiptBanner.topAnchor, constant: 8),
            syncReceiptLabel.leadingAnchor.constraint(equalTo: syncReceiptBanner.leadingAnchor, constant: 10),
            syncReceiptLabel.trailingAnchor.constraint(equalTo: syncReceiptBanner.trailingAnchor, constant: -10),
            syncReceiptLabel.bottomAnchor.constraint(equalTo: syncReceiptBanner.bottomAnchor, constant: -8),
        ])

        vStack.addArrangedSubview(titleLabel)
        vStack.addArrangedSubview(badgeRow)
        vStack.addArrangedSubview(subscriptionLabel)
        vStack.addArrangedSubview(mechanismLabel)
        vStack.addArrangedSubview(apiLabel)
        vStack.addArrangedSubview(syncSourceButton)
        vStack.addArrangedSubview(openGlobalNetdiskButton)
        vStack.addArrangedSubview(syncReceiptBanner)

        NSLayoutConstraint.activate([
            vStack.topAnchor.constraint(equalTo: headerCard.topAnchor, constant: 14),
            vStack.leadingAnchor.constraint(equalTo: headerCard.leadingAnchor, constant: 14),
            vStack.trailingAnchor.constraint(equalTo: headerCard.trailingAnchor, constant: -14),
            vStack.bottomAnchor.constraint(equalTo: headerCard.bottomAnchor, constant: -14),
        ])
    }

    private func buildCookieMatrixCard() {
        matrixCard.translatesAutoresizingMaskIntoConstraints = false
        matrixCard.accessibilityIdentifier = "marco.source_config_center.cookie_matrix"
        matrixCard.backgroundColor = MarcoColors.cardSurface
        matrixCard.applyContinuousCorners(MarcoRadii.card)
        matrixCard.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        contentStack.addArrangedSubview(matrixCard)

        let outer = UIStackView()
        outer.translatesAutoresizingMaskIntoConstraints = false
        outer.axis = .vertical
        outer.spacing = 10
        matrixCard.addSubview(outer)

        matrixTitleLabel.font = MarcoTypography.cardTitle
        matrixTitleLabel.textColor = MarcoColors.primaryText
        matrixTitleLabel.text = "各网盘 Cookie 同步核验（11 大网盘）"

        matrixSubtitleLabel.font = MarcoTypography.caption
        matrixSubtitleLabel.textColor = MarcoColors.secondaryText
        matrixSubtitleLabel.numberOfLines = 0
        matrixSubtitleLabel.text = "点击任意网盘可直接前往登录 / 更新 Cookie，返回后自动重新核验此源同步状态"

        matrixStack.axis = .vertical
        matrixStack.spacing = 7
        matrixStack.alignment = .fill

        outer.addArrangedSubview(matrixTitleLabel)
        outer.addArrangedSubview(matrixSubtitleLabel)
        outer.addArrangedSubview(matrixStack)

        NSLayoutConstraint.activate([
            outer.topAnchor.constraint(equalTo: matrixCard.topAnchor, constant: 14),
            outer.leadingAnchor.constraint(equalTo: matrixCard.leadingAnchor, constant: 14),
            outer.trailingAnchor.constraint(equalTo: matrixCard.trailingAnchor, constant: -14),
            outer.bottomAnchor.constraint(equalTo: matrixCard.bottomAnchor, constant: -14),
        ])
    }

    private func buildLiveItemsCard() {
        liveItemsCard.translatesAutoresizingMaskIntoConstraints = false
        liveItemsCard.accessibilityIdentifier = "marco.source_config_center.live_items"
        liveItemsCard.backgroundColor = MarcoColors.cardSurface
        liveItemsCard.applyContinuousCorners(MarcoRadii.card)
        liveItemsCard.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        contentStack.addArrangedSubview(liveItemsCard)

        let outer = UIStackView()
        outer.translatesAutoresizingMaskIntoConstraints = false
        outer.axis = .vertical
        outer.spacing = 10
        liveItemsCard.addSubview(outer)

        let headerRow = UIStackView()
        headerRow.axis = .horizontal
        headerRow.alignment = .center
        headerRow.spacing = 8

        liveItemsTitleLabel.font = MarcoTypography.cardTitle
        liveItemsTitleLabel.textColor = MarcoColors.primaryText
        liveItemsTitleLabel.text = "此源自带配置项"

        liveItemsSpinner.hidesWhenStopped = true

        liveItemsRefreshButton.setTitle("刷新", for: .normal)
        liveItemsRefreshButton.titleLabel?.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        liveItemsRefreshButton.setTitleColor(MarcoColors.accentTint, for: .normal)
        liveItemsRefreshButton.setContentHuggingPriority(.required, for: .horizontal)
        liveItemsRefreshButton.addTarget(self, action: #selector(refreshLiveItemsTapped), for: .touchUpInside)

        headerRow.addArrangedSubview(liveItemsTitleLabel)
        headerRow.addArrangedSubview(liveItemsSpinner)
        headerRow.addArrangedSubview(liveItemsRefreshButton)

        liveCategoriesScroll.translatesAutoresizingMaskIntoConstraints = false
        liveCategoriesScroll.showsHorizontalScrollIndicator = false
        liveCategoriesScroll.showsVerticalScrollIndicator = false
        liveCategoriesScroll.alwaysBounceHorizontal = true
        liveCategoriesScroll.isHidden = true
        liveCategoriesScroll.heightAnchor.constraint(equalToConstant: 34).isActive = true

        liveCategoriesStack.translatesAutoresizingMaskIntoConstraints = false
        liveCategoriesStack.axis = .horizontal
        liveCategoriesStack.spacing = 7
        liveCategoriesStack.alignment = .center
        liveCategoriesScroll.addSubview(liveCategoriesStack)
        NSLayoutConstraint.activate([
            liveCategoriesStack.topAnchor.constraint(equalTo: liveCategoriesScroll.contentLayoutGuide.topAnchor),
            liveCategoriesStack.bottomAnchor.constraint(equalTo: liveCategoriesScroll.contentLayoutGuide.bottomAnchor),
            liveCategoriesStack.leadingAnchor.constraint(equalTo: liveCategoriesScroll.contentLayoutGuide.leadingAnchor),
            liveCategoriesStack.trailingAnchor.constraint(equalTo: liveCategoriesScroll.contentLayoutGuide.trailingAnchor),
            liveCategoriesStack.heightAnchor.constraint(equalTo: liveCategoriesScroll.frameLayoutGuide.heightAnchor),
        ])

        liveItemsStatusLabel.font = MarcoTypography.caption
        liveItemsStatusLabel.textColor = MarcoColors.secondaryText
        liveItemsStatusLabel.numberOfLines = 0
        liveItemsStatusLabel.text = "正在读取该源的配置中心菜单项…"

        liveItemsStack.axis = .vertical
        liveItemsStack.spacing = 7
        liveItemsStack.alignment = .fill

        outer.addArrangedSubview(headerRow)
        outer.addArrangedSubview(liveCategoriesScroll)
        outer.addArrangedSubview(liveItemsStatusLabel)
        outer.addArrangedSubview(liveItemsStack)

        NSLayoutConstraint.activate([
            outer.topAnchor.constraint(equalTo: liveItemsCard.topAnchor, constant: 14),
            outer.leadingAnchor.constraint(equalTo: liveItemsCard.leadingAnchor, constant: 14),
            outer.trailingAnchor.constraint(equalTo: liveItemsCard.trailingAnchor, constant: -14),
            outer.bottomAnchor.constraint(equalTo: liveItemsCard.bottomAnchor, constant: -14),
        ])
    }

    private func buildDiagnosticsCard() {
        diagnosticsCard.translatesAutoresizingMaskIntoConstraints = false
        diagnosticsCard.backgroundColor = MarcoColors.cardSurface
        diagnosticsCard.applyContinuousCorners(MarcoRadii.card)
        diagnosticsCard.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        contentStack.addArrangedSubview(diagnosticsCard)

        let outer = UIStackView()
        outer.translatesAutoresizingMaskIntoConstraints = false
        outer.axis = .vertical
        outer.spacing = 9
        diagnosticsCard.addSubview(outer)

        let titleRow = UIStackView()
        titleRow.axis = .horizontal
        titleRow.alignment = .center
        titleRow.spacing = 8

        let diagTitle = UILabel()
        diagTitle.font = MarcoTypography.cardTitle
        diagTitle.textColor = MarcoColors.primaryText
        diagTitle.text = "沙盒配置与注入参数核验"

        copyExtButton.setTitle("复制脱敏预览", for: .normal)
        copyExtButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        copyExtButton.setTitleColor(MarcoColors.accentTint, for: .normal)
        copyExtButton.setContentHuggingPriority(.required, for: .horizontal)
        copyExtButton.addTarget(self, action: #selector(copyExtPreviewTapped), for: .touchUpInside)

        titleRow.addArrangedSubview(diagTitle)
        titleRow.addArrangedSubview(copyExtButton)

        sandboxFilesLabel.font = MarcoTypography.caption
        sandboxFilesLabel.textColor = MarcoColors.secondaryText
        sandboxFilesLabel.numberOfLines = 0

        let previewBox = UIView()
        previewBox.backgroundColor = MarcoColors.subtleFill
        previewBox.applyContinuousCorners(10)

        extPreviewLabel.translatesAutoresizingMaskIntoConstraints = false
        extPreviewLabel.font = UIFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        extPreviewLabel.textColor = MarcoColors.primaryText
        extPreviewLabel.numberOfLines = 0
        previewBox.addSubview(extPreviewLabel)

        NSLayoutConstraint.activate([
            extPreviewLabel.topAnchor.constraint(equalTo: previewBox.topAnchor, constant: 10),
            extPreviewLabel.leadingAnchor.constraint(equalTo: previewBox.leadingAnchor, constant: 10),
            extPreviewLabel.trailingAnchor.constraint(equalTo: previewBox.trailingAnchor, constant: -10),
            extPreviewLabel.bottomAnchor.constraint(equalTo: previewBox.bottomAnchor, constant: -10),
        ])

        outer.addArrangedSubview(titleRow)
        outer.addArrangedSubview(sandboxFilesLabel)
        outer.addArrangedSubview(previewBox)

        NSLayoutConstraint.activate([
            outer.topAnchor.constraint(equalTo: diagnosticsCard.topAnchor, constant: 14),
            outer.leadingAnchor.constraint(equalTo: diagnosticsCard.leadingAnchor, constant: 14),
            outer.trailingAnchor.constraint(equalTo: diagnosticsCard.trailingAnchor, constant: -14),
            outer.bottomAnchor.constraint(equalTo: diagnosticsCard.bottomAnchor, constant: -14),
        ])
    }

    // MARK: - Refresh Audit & Live Items

    private func refreshAuditUI() {
        auditLoadTask?.cancel()
        auditLoadGeneration &+= 1
        let generation = auditLoadGeneration

        // Re-resolve latest site definition from merged config so injected `ext` reflects recent syncs
        if let latest = store.config.sites.first(where: { $0.key == site.key }) {
            site = latest
        }
        let targetSite = site
        let subs = store.storage.subscriptions()
        let storageRef = store.storage

        auditLoadTask = Task { @MainActor [weak self] in
            let status = await Task.detached(priority: .userInitiated) {
                NetdiskCredentialSyncBridge.inspectSourceConfigCenter(
                    targetSite,
                    subscriptions: subs,
                    storage: storageRef
                )
            }.value
            guard let self = self, !Task.isCancelled, self.auditLoadGeneration == generation else { return }
            self.applyAuditStatus(status)
        }
    }

    @discardableResult
    private func refreshAuditUIAndWait() async -> SourceConfigCenterStatus? {
        auditLoadTask?.cancel()
        auditLoadGeneration &+= 1
        let generation = auditLoadGeneration

        if let latest = store.config.sites.first(where: { $0.key == site.key }) {
            site = latest
        }
        let targetSite = site
        let subs = store.storage.subscriptions()
        let storageRef = store.storage

        let status = await Task.detached(priority: .userInitiated) {
            NetdiskCredentialSyncBridge.inspectSourceConfigCenter(
                targetSite,
                subscriptions: subs,
                storage: storageRef
            )
        }.value
        guard !Task.isCancelled else { return nil }
        if auditLoadGeneration == generation {
            applyAuditStatus(status)
            return status
        }
        if let latestTask = auditLoadTask {
            await latestTask.value
        }
        return currentStatus ?? status
    }

    private func applyAuditStatus(_ status: SourceConfigCenterStatus) {
        currentStatus = status

        titleLabel.text = status.site.name.isEmpty ? status.kind.displayTitle : status.site.name
        kindBadgeLabel.text = "  \(status.kind.badgeTitle)  "
        let (pillText, pillFg, pillBg) = ConfigCenterViewController.syncSummaryPillStyle(for: status)
        syncStatusBadgeLabel.text = "  \(pillText)  "
        syncStatusBadgeLabel.textColor = pillFg
        syncStatusBadgeLabel.backgroundColor = pillBg

        subscriptionLabel.text = "所属订阅：\(status.subscriptionName) · \(status.kind.displayTitle)"
        mechanismLabel.text = "同步链路：\(status.syncMechanismSummary)"
        apiLabel.text = "API：\(status.site.api.isEmpty ? status.site.key : status.site.api)"

        // Populate 11-drive Cookie matrix (logged-in / synced drives first for instant readability)
        for sub in matrixStack.arrangedSubviews {
            matrixStack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }
        let sortedEntries = status.driveEntries.sorted { lhs, rhs in
            let lScore = lhs.isLoggedInGlobally ? 2 : (lhs.isSyncedToSource ? 1 : 0)
            let rScore = rhs.isLoggedInGlobally ? 2 : (rhs.isSyncedToSource ? 1 : 0)
            if lScore != rScore { return lScore > rScore }
            return false
        }
        for entry in sortedEntries {
            matrixStack.addArrangedSubview(makeDriveSyncRow(entry))
        }

        if status.verifiedSandboxFiles.isEmpty {
            sandboxFilesLabel.text = "已核验沙盒文件：暂未检测到已写入的沙盒配置文件（点击上方「立即同步网盘 Cookie 到此源」可写入）"
        } else {
            sandboxFilesLabel.text = "已核验沙盒文件：\(status.verifiedSandboxFiles.joined(separator: " · "))"
        }
        extPreviewLabel.text = status.maskedExtPreview
    }

    private func makeDriveSyncRow(_ entry: SourceDriveCookieSyncEntry) -> UIControl {
        let row = UIControl()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.backgroundColor = MarcoColors.subtleFill
        row.applyContinuousCorners(11)
        row.applyHairlineBorder(color: MarcoColors.hairlineBorder)

        let hStack = UIStackView()
        hStack.translatesAutoresizingMaskIntoConstraints = false
        hStack.axis = .horizontal
        hStack.alignment = .center
        hStack.spacing = 10
        hStack.isUserInteractionEnabled = false
        row.addSubview(hStack)

        let brand = NetdiskBrandStyle.style(for: entry.provider)
        let dot = UIView()
        dot.translatesAutoresizingMaskIntoConstraints = false
        dot.backgroundColor = entry.isSyncedToSource ? brand.colorStart : brand.colorStart.withAlphaComponent(0.35)
        dot.layer.cornerRadius = 6
        dot.widthAnchor.constraint(equalToConstant: 12).isActive = true
        dot.heightAnchor.constraint(equalToConstant: 12).isActive = true

        let textStack = UIStackView()
        textStack.axis = .vertical
        textStack.spacing = 3

        let topRow = UIStackView()
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = 6

        let nameLabel = UILabel()
        nameLabel.text = entry.provider.displayName
        nameLabel.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        nameLabel.textColor = entry.isLoggedInGlobally || entry.isSyncedToSource
            ? MarcoColors.primaryText
            : MarcoColors.secondaryText

        let statusPill = UILabel()
        statusPill.font = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        statusPill.layer.cornerRadius = 6
        statusPill.clipsToBounds = true
        statusPill.setContentHuggingPriority(.required, for: .horizontal)
        statusPill.setContentCompressionResistancePriority(.required, for: .horizontal)

        switch entry.channel {
        case .sandboxAndExt, .sandboxFile, .extInjected, .virtualLocalConfig:
            statusPill.text = "  ✓ \(entry.channel.shortLabel)  "
            statusPill.textColor = MarcoColors.success
            statusPill.backgroundColor = MarcoColors.success.withAlphaComponent(0.15)
        case .extEmbedded:
            statusPill.text = "  \(entry.channel.shortLabel)  "
            statusPill.textColor = MarcoColors.accentTint
            statusPill.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.14)
        case .pendingSync:
            statusPill.text = "  \(entry.channel.shortLabel)  "
            statusPill.textColor = UIColor.systemOrange
            statusPill.backgroundColor = UIColor.systemOrange.withAlphaComponent(0.16)
        case .notLoggedIn:
            statusPill.text = "  未登录  "
            statusPill.textColor = MarcoColors.secondaryText
            statusPill.backgroundColor = MarcoColors.cardSurface
        }

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        topRow.addArrangedSubview(nameLabel)
        topRow.addArrangedSubview(statusPill)
        topRow.addArrangedSubview(spacer)

        let detailLabel = UILabel()
        detailLabel.font = MarcoTypography.caption
        detailLabel.textColor = MarcoColors.secondaryText
        detailLabel.numberOfLines = 2
        if entry.channel == .notLoggedIn {
            detailLabel.text = "未登录 · 轻点前往扫码或网页登录，登录后自动同步到此源"
        } else {
            detailLabel.text = "\(entry.channel.detailLabel) · \(entry.sourceTargetHint) · \(entry.maskedPreview)"
        }

        textStack.addArrangedSubview(topRow)
        textStack.addArrangedSubview(detailLabel)

        let chevron = UIImageView(image: MarcoSymbols.image(
            "chevron.right",
            pointSize: 12,
            weight: .semibold,
            hierarchicalColor: MarcoColors.secondaryText
        ))
        chevron.contentMode = .scaleAspectFit
        chevron.setContentHuggingPriority(.required, for: .horizontal)

        hStack.addArrangedSubview(dot)
        hStack.addArrangedSubview(textStack)
        hStack.addArrangedSubview(chevron)

        NSLayoutConstraint.activate([
            hStack.topAnchor.constraint(equalTo: row.topAnchor, constant: 10),
            hStack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 12),
            hStack.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -12),
            hStack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -10),
        ])

        row.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            MarcoHaptics.selection()
            self.openGlobalConfigCenter(focusing: entry.provider)
        }, for: .touchUpInside)

        return row
    }

    private func loadLiveSourceConfigItems(categoryId: String? = nil) {
        liveLoadTask?.cancel()
        liveItemsSpinner.startAnimating()
        liveItemsStatusLabel.isHidden = false
        liveItemsStatusLabel.text = categoryId == nil ? "正在读取该源配置中心菜单项…" : "正在切换该源配置分类…"
        let targetSite = site
        let client = store.cmsClient
        let storage = store.storage

        liveLoadTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            defer { self.liveItemsSpinner.stopAnimating() }
            do {
                if let explicitCat = categoryId, !explicitCat.isEmpty {
                    let listing = try await marcoWithHardTimeout(
                        seconds: 6.0,
                        timeoutError: MarcoError.networkFailure("读取源配置分类超时")
                    ) {
                        try await client.fetchCategory(
                            site: targetSite,
                            categoryId: explicitCat,
                            page: 1,
                            filters: [:],
                            storage: storage
                        )
                    }
                    guard !Task.isCancelled else { return }
                    self.selectedLiveCategoryId = explicitCat
                    self.liveItems = listing.videos
                    self.renderLiveCategoryTabs()
                    self.renderLiveItems()
                    return
                }

                let payload = try await marcoWithHardTimeout(
                    seconds: 6.0,
                    timeoutError: MarcoError.networkFailure("读取源配置项超时")
                ) {
                    try await client.fetchHome(site: targetSite, storage: storage)
                }
                guard !Task.isCancelled else { return }
                self.liveCategories = payload.categories
                if !payload.listing.videos.isEmpty {
                    self.selectedLiveCategoryId = ""
                    self.liveItems = payload.listing.videos
                    self.renderLiveCategoryTabs()
                    self.renderLiveItems()
                    return
                }
                // Many TVBox / WEX / Python config centers place all items inside their first category tab
                if let firstCat = payload.categories.first {
                    self.selectedLiveCategoryId = firstCat.id
                    self.renderLiveCategoryTabs()
                    let listing = try await marcoWithHardTimeout(
                        seconds: 6.0,
                        timeoutError: MarcoError.networkFailure("读取源配置分类超时")
                    ) {
                        try await client.fetchCategory(
                            site: targetSite,
                            categoryId: firstCat.id,
                            page: 1,
                            filters: [:],
                            storage: storage
                        )
                    }
                    guard !Task.isCancelled else { return }
                    self.liveItems = listing.videos
                    self.renderLiveItems()
                } else {
                    self.selectedLiveCategoryId = ""
                    self.liveItems = []
                    self.renderLiveCategoryTabs()
                    self.renderLiveItems()
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.liveItems = []
                self.renderLiveCategoryTabs()
                self.renderLiveItems(fallbackNote: "该源未返回在线配置菜单，已由原生配置中心接管网盘 Cookie 与沙盒同步。")
            }
        }
    }

    private func renderLiveCategoryTabs() {
        for sub in liveCategoriesStack.arrangedSubviews {
            liveCategoriesStack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }
        guard !liveCategories.isEmpty else {
            liveCategoriesScroll.isHidden = true
            return
        }
        liveCategoriesScroll.isHidden = false

        func makeCatPill(title: String, catId: String) -> UIButton {
            let isSelected = (selectedLiveCategoryId == catId)
            let btn = UIButton(type: .system)
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.setTitle(title, for: .normal)
            btn.titleLabel?.font = UIFont.systemFont(ofSize: 12.5, weight: isSelected ? .bold : .semibold)
            btn.setTitleColor(isSelected ? .white : MarcoColors.primaryText, for: .normal)
            btn.backgroundColor = isSelected ? MarcoColors.accentTint : MarcoColors.subtleFill
            btn.applyContinuousCorners(14)
            if !isSelected {
                btn.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            }
            btn.contentEdgeInsets = UIEdgeInsets(top: 5, left: 11, bottom: 5, right: 11)
            btn.heightAnchor.constraint(equalToConstant: 29).isActive = true
            btn.addAction(UIAction { [weak self] _ in
                guard let self = self else { return }
                MarcoHaptics.selection()
                if catId.isEmpty {
                    self.loadLiveSourceConfigItems(categoryId: nil)
                } else {
                    self.loadLiveSourceConfigItems(categoryId: catId)
                }
            }, for: .touchUpInside)
            return btn
        }

        if selectedLiveCategoryId.isEmpty && !liveItems.isEmpty {
            liveCategoriesStack.addArrangedSubview(makeCatPill(title: "推荐配置", catId: ""))
        }
        for cat in liveCategories {
            liveCategoriesStack.addArrangedSubview(makeCatPill(title: cat.name, catId: cat.id))
        }
    }

    private func renderLiveItems(fallbackNote: String? = nil) {
        for sub in liveItemsStack.arrangedSubviews {
            liveItemsStack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }
        guard !liveItems.isEmpty else {
            liveItemsStatusLabel.isHidden = false
            liveItemsStatusLabel.text = fallbackNote ?? "此源未提供额外菜单项，上方 11 大网盘 Cookie 同步状态已生效。"
            return
        }
        liveItemsStatusLabel.isHidden = false
        liveItemsStatusLabel.text = "共检测到 \(liveItems.count) 个源配置项 · 点击直接以原生配置交互方式执行"

        let statusByDrive: [NetdiskProvider: SourceDriveCookieSyncEntry] = {
            guard let entries = currentStatus?.driveEntries else { return [:] }
            return Dictionary(uniqueKeysWithValues: entries.map { ($0.provider, $0) })
        }()

        for item in liveItems {
            let row = UIControl()
            row.translatesAutoresizingMaskIntoConstraints = false
            row.backgroundColor = MarcoColors.subtleFill
            row.applyContinuousCorners(11)
            row.applyHairlineBorder(color: MarcoColors.hairlineBorder)

            let hStack = UIStackView()
            hStack.translatesAutoresizingMaskIntoConstraints = false
            hStack.axis = .horizontal
            hStack.alignment = .center
            hStack.spacing = 10
            hStack.isUserInteractionEnabled = false
            row.addSubview(hStack)

            let matchedProvider = NetdiskCredentialSyncBridge.detectDriveProvider(
                forConfigItemTitle: item.title,
                id: item.id,
                description: item.description
            )
            let isJsonAction = Self.parseConfigActionJson(item.id) != nil

            let iconName: String = {
                if matchedProvider != nil { return "key.fill" }
                if isJsonAction { return "wand.and.stars" }
                return "slider.horizontal.3"
            }()
            let icon = UIImageView(image: MarcoSymbols.image(
                iconName,
                pointSize: 15,
                weight: .semibold,
                hierarchicalColor: MarcoColors.accentTint
            ))
            icon.contentMode = .scaleAspectFit
            icon.setContentHuggingPriority(.required, for: .horizontal)

            let textStack = UIStackView()
            textStack.axis = .vertical
            textStack.spacing = 3

            let titleLbl = UILabel()
            titleLbl.text = item.title
            titleLbl.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
            titleLbl.textColor = MarcoColors.primaryText
            titleLbl.numberOfLines = 1

            let subLbl = UILabel()
            subLbl.font = MarcoTypography.caption
            subLbl.textColor = MarcoColors.secondaryText
            subLbl.numberOfLines = 2
            if let provider = matchedProvider, let entry = statusByDrive[provider] {
                let stateText = entry.isSyncedToSource
                    ? "✓ \(provider.displayName)已同步（\(entry.channel.shortLabel)）"
                    : (entry.isLoggedInGlobally ? "\(provider.displayName)待同步 · 点击立即处理" : "\(provider.displayName)未登录 · 点击前往授权")
                subLbl.text = stateText
                subLbl.textColor = entry.isSyncedToSource ? MarcoColors.success : MarcoColors.secondaryText
            } else {
                let parts = [item.remarks, item.description]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                subLbl.text = parts.isEmpty
                    ? (isJsonAction ? "交互式配置项 · 点击弹出输入/选择窗口" : "源内置配置项 · 点击读取该项可执行配置")
                    : parts.joined(separator: " · ")
            }

            textStack.addArrangedSubview(titleLbl)
            textStack.addArrangedSubview(subLbl)

            let chevron = UIImageView(image: MarcoSymbols.image(
                "chevron.right",
                pointSize: 12,
                weight: .semibold,
                hierarchicalColor: MarcoColors.secondaryText
            ))
            chevron.contentMode = .scaleAspectFit
            chevron.setContentHuggingPriority(.required, for: .horizontal)

            hStack.addArrangedSubview(icon)
            hStack.addArrangedSubview(textStack)
            hStack.addArrangedSubview(chevron)

            NSLayoutConstraint.activate([
                hStack.topAnchor.constraint(equalTo: row.topAnchor, constant: 10),
                hStack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 12),
                hStack.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -12),
                hStack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -10),
            ])

            row.addAction(UIAction { [weak self] _ in
                self?.handleTapConfigItem(item, matchedProvider: matchedProvider, sourceView: row)
            }, for: .touchUpInside)

            liveItemsStack.addArrangedSubview(row)
        }
    }

    // MARK: - Actions

    @objc private func syncThisSourceTapped() {
        MarcoHaptics.selection()
        syncSourceButton.isEnabled = false
        syncSourceButton.setTitle(" 正在写入沙盒与刷新此源…", for: .normal)
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            defer {
                self.syncSourceButton.isEnabled = true
                self.syncSourceButton.setTitle(" 立即同步网盘 Cookie 到此源", for: .normal)
            }
            let report = await self.store.syncAllNetdiskCredentialsAndWait()
            MarcoHaptics.success()
            let latestStatus = await self.refreshAuditUIAndWait() ?? self.currentStatus
            self.renderLiveItems()
            if let status = latestStatus {
                self.syncReceiptLabel.text = "同步完成：\(status.syncedDriveCount)/\(status.loggedInDriveCount) 个已登录网盘已核验同步至此源（共写入 \(report.syncedFileCount) 份本地配置）。"
                self.syncReceiptBanner.isHidden = false
            }
        }
    }

    @objc private func editSourceRemarkTapped() {
        MarcoHaptics.selection()
        let subId = site.subscriptionId.trimmingCharacters(in: .whitespacesAndNewlines)
        let currentSub = subId.isEmpty ? nil : store.storage.subscriptions().first(where: { $0.id == subId })
        let alert = UIAlertController(
            title: "修改源备注名称",
            message: currentSub != nil
                ? "可同时修改当前配置中心与所属订阅的备注名称。"
                : "自定义此源配置中心的展示备注名称（留空恢复默认原名）。",
            preferredStyle: .alert
        )
        alert.addTextField { [weak self] tf in
            tf.placeholder = "配置中心备注名称（留空恢复原名）"
            tf.text = self?.site.name
            tf.clearButtonMode = .whileEditing
        }
        if let sub = currentSub {
            alert.addTextField { tf in
                tf.placeholder = "所属订阅备注名称"
                tf.text = sub.name
                tf.clearButtonMode = .whileEditing
            }
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self = self, let fields = alert?.textFields else { return }
            let siteRemark = fields.indices.contains(0) ? (fields[0].text ?? "") : ""
            self.store.updateSiteRemark(name: siteRemark, group: nil, for: self.site)
            if let sub = currentSub, fields.indices.contains(1) {
                let subRemark = (fields[1].text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !subRemark.isEmpty && subRemark != sub.name {
                    self.store.updateSubscriptionName(subRemark, for: sub.id)
                }
            }
            if let refreshed = self.store.config.sites.first(where: { $0.key == self.site.key }) {
                self.site = refreshed
            }
            let displayTitle = self.site.name.isEmpty ? "源配置中心" : self.site.name
            self.navigationItem.title = displayTitle
            self.titleLabel.text = displayTitle
            MarcoHaptics.success()
            self.refreshAuditUI()
        })
        present(alert, animated: true)
    }

    @objc private func openGlobalConfigCenterTapped() {
        MarcoHaptics.selection()
        openGlobalConfigCenter(focusing: nil)
    }

    private func openGlobalConfigCenter(focusing provider: NetdiskProvider?) {
        if let nav = navigationController {
            if let existing = nav.viewControllers.first(where: { $0 is ConfigCenterViewController }) as? ConfigCenterViewController,
               provider == nil
            {
                nav.popToViewController(existing, animated: true)
                return
            }
            if let provider = provider {
                ConfigCenterViewController.presentSheet(
                    from: self,
                    store: store,
                    initialDriveFilter: provider
                )
                return
            }
            let vc = ConfigCenterViewController(store: store, initialDriveFilter: nil)
            nav.pushViewController(vc, animated: true)
        } else {
            ConfigCenterViewController.presentSheet(
                from: self,
                store: store,
                initialDriveFilter: provider
            )
        }
    }

    @objc private func refreshLiveItemsTapped() {
        MarcoHaptics.selection()
        loadLiveSourceConfigItems(categoryId: selectedLiveCategoryId.isEmpty ? nil : selectedLiveCategoryId)
    }

    @objc private func copyExtPreviewTapped() {
        MarcoHaptics.success()
        UIPasteboard.general.string = currentStatus?.maskedExtPreview ?? ""
        syncReceiptLabel.text = "已复制此源脱敏后的配置参数预览。"
        syncReceiptBanner.isHidden = false
    }

    private static func parseConfigActionJson(_ raw: String) -> [String: Any]? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"), trimmed.hasSuffix("}"),
              let data = trimmed.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return nil
        }
        if dict["actionId"] != nil || dict["type"] != nil || dict["option"] != nil || dict["msg"] != nil {
            return dict
        }
        return nil
    }

    private static func firstHttpUrl(in candidates: [String]) -> URL? {
        for raw in candidates {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if let direct = URL(string: trimmed),
               let scheme = direct.scheme?.lowercased(),
               scheme == "http" || scheme == "https",
               direct.host != nil
            {
                return direct
            }
        }
        return nil
    }

    private func handleTapConfigItem(
        _ item: CmsVideo,
        matchedProvider: NetdiskProvider?,
        sourceView: UIView? = nil
    ) {
        MarcoHaptics.selection()
        if let provider = matchedProvider {
            openGlobalConfigCenter(focusing: provider)
            return
        }

        // 1. Handle TVBox / WEX / CatVod interactive JSON Action items directly
        if let actionDict = Self.parseConfigActionJson(item.id) {
            presentInteractiveActionDialog(title: item.title, actionDict: actionDict, sourceView: sourceView)
            return
        }

        // 2. Direct HTTP/HTTPS local or remote web configuration URL
        if let webUrl = Self.firstHttpUrl(in: [item.id, item.description]) {
            let alert = UIAlertController(
                title: item.title,
                message: "检测到该源提供网页配置面板：\n\(webUrl.absoluteString)",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "在浏览器打开配置", style: .default) { _ in
                UIApplication.shared.open(webUrl)
            })
            alert.addAction(UIAlertAction(title: "复制链接", style: .default) { [weak self] _ in
                UIPasteboard.general.string = webUrl.absoluteString
                self?.showInlineActionReceipt("已复制源配置链接")
            })
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            present(alert, animated: true)
            return
        }

        let combined = "\(item.title) \(item.remarks) \(item.description)".lowercased()
        if combined.contains("排序") || combined.contains("优先") {
            IOSDrivePrioritySheetViewController.presentSheet(from: self, store: store)
            return
        }
        if combined.contains("快传") || combined.contains("局域网") || combined.contains("推送") || combined.contains("lan") {
            let vc = CloudSyncAndLanSettingsViewController(store: store)
            if let nav = navigationController {
                nav.pushViewController(vc, animated: true)
            } else {
                MarcoModalPresenter.present(
                    vc,
                    from: self,
                    options: MarcoModalOptions(detents: [.large], wrapInNavigationController: true)
                )
            }
            return
        }

        // 3. Query `fetchDetail` on the source to expose interactive config lines / episodes / switches
        guard !item.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            presentConfigInfoFallbackAlert(for: item)
            return
        }

        liveActionTask?.cancel()
        liveItemsSpinner.startAnimating()
        let targetSite = site
        let client = store.cmsClient
        let storage = store.storage
        liveActionTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            defer { self.liveItemsSpinner.stopAnimating() }
            do {
                let detailed = try await marcoWithHardTimeout(
                    seconds: 5.5,
                    timeoutError: MarcoError.networkFailure("读取源配置详情超时")
                ) {
                    try await client.fetchDetail(site: targetSite, video: item, storage: storage, forceRefresh: true)
                }
                guard !Task.isCancelled else { return }
                let allOptions: [(lineName: String, episode: CmsEpisode)] = detailed.lines.flatMap { line in
                    line.episodes.map { (line.name, $0) }
                }
                if !allOptions.isEmpty {
                    self.presentSourceConfigOptionsSheet(
                        title: detailed.title.isEmpty ? item.title : detailed.title,
                        subtitle: detailed.description.isEmpty ? item.description : detailed.description,
                        options: allOptions,
                        sourceView: sourceView
                    )
                    return
                }
                self.presentConfigInfoFallbackAlert(for: detailed)
            } catch {
                guard !Task.isCancelled else { return }
                self.presentConfigInfoFallbackAlert(for: item)
            }
        }
    }

    private func presentSourceConfigOptionsSheet(
        title: String,
        subtitle: String,
        options: [(lineName: String, episode: CmsEpisode)],
        sourceView: UIView?
    ) {
        let cleanMsg = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let sheet = UIAlertController(
            title: title,
            message: cleanMsg.isEmpty ? "选择要执行的源配置操作" : String(cleanMsg.prefix(220)),
            preferredStyle: .actionSheet
        )
        let showLinePrefix = Set(options.map(\.lineName)).count > 1
        for pair in options.prefix(24) {
            let label = showLinePrefix && !pair.lineName.isEmpty
                ? "[\(pair.lineName)] \(pair.episode.name)"
                : pair.episode.name
            sheet.addAction(UIAlertAction(title: label, style: .default) { [weak self] _ in
                self?.executeSourceConfigOption(lineName: pair.lineName, episode: pair.episode, sourceView: sourceView)
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = sourceView ?? view
            pop.sourceRect = sourceView?.bounds ?? CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func executeSourceConfigOption(lineName: String, episode: CmsEpisode, sourceView: UIView?) {
        if let actionDict = Self.parseConfigActionJson(episode.url) {
            presentInteractiveActionDialog(title: episode.name, actionDict: actionDict, sourceView: sourceView)
            return
        }
        if let webUrl = Self.firstHttpUrl(in: [episode.url]) {
            UIApplication.shared.open(webUrl)
            showInlineActionReceipt("已打开源配置页面：\(episode.name)")
            return
        }
        liveActionTask?.cancel()
        liveItemsSpinner.startAnimating()
        let targetSite = site
        let client = store.cmsClient
        let storage = store.storage
        liveActionTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            defer { self.liveItemsSpinner.stopAnimating() }
            do {
                let resolved = try await marcoWithHardTimeout(
                    seconds: 6.0,
                    timeoutError: MarcoError.networkFailure("执行源配置项超时")
                ) {
                    try await client.resolvePlayableStream(
                        site: targetSite,
                        lineName: lineName,
                        episode: episode,
                        storage: storage
                    )
                }
                guard !Task.isCancelled else { return }
                MarcoHaptics.success()
                let resolvedUrlText = !resolved.originalUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? resolved.originalUrl
                    : resolved.playableUrl.absoluteString
                if let webUrl = Self.firstHttpUrl(in: [resolvedUrlText, resolved.playableUrl.absoluteString]),
                   resolvedUrlText.lowercased().contains("config") || resolvedUrlText.lowercased().contains("127.0.0.1") || resolvedUrlText.lowercased().contains("localhost")
                {
                    let alert = UIAlertController(
                        title: episode.name,
                        message: "源返回了配置地址：\n\(webUrl.absoluteString)",
                        preferredStyle: .alert
                    )
                    alert.addAction(UIAlertAction(title: "浏览器打开", style: .default) { _ in
                        UIApplication.shared.open(webUrl)
                    })
                    alert.addAction(UIAlertAction(title: "好", style: .cancel))
                    self.present(alert, animated: true)
                } else {
                    self.showInlineActionReceipt("已执行配置「\(episode.name)」")
                }
                self.refreshAuditUI()
                self.loadLiveSourceConfigItems(categoryId: self.selectedLiveCategoryId.isEmpty ? nil : self.selectedLiveCategoryId)
            } catch {
                guard !Task.isCancelled else { return }
                let msg = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                self.showInlineActionReceipt("「\(episode.name)」执行完成" + (msg.isEmpty ? "" : "（\(msg)）"))
                self.refreshAuditUI()
            }
        }
    }

    private func presentInteractiveActionDialog(
        title: String,
        actionDict: [String: Any],
        sourceView: UIView?
    ) {
        let actionType = (actionDict["type"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let dialogTitle = (actionDict["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? title
        let msg = (actionDict["msg"] as? String) ?? (actionDict["tip"] as? String) ?? (actionDict["desc"] as? String) ?? ""

        // Menu action with selectable option array
        if let options = actionDict["option"] as? [[String: Any]], !options.isEmpty {
            let sheet = UIAlertController(
                title: dialogTitle,
                message: msg.isEmpty ? "请选择配置项" : msg,
                preferredStyle: .actionSheet
            )
            for opt in options.prefix(20) {
                let optName = (opt["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "选项"
                let optAction = (opt["action"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                sheet.addAction(UIAlertAction(title: optName, style: .default) { [weak self] _ in
                    self?.submitInteractiveActionPayload(actionId: optAction.isEmpty ? optName : optAction, value: optName)
                })
            }
            sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
            if let pop = sheet.popoverPresentationController {
                pop.sourceView = sourceView ?? view
                pop.sourceRect = sourceView?.bounds ?? CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            }
            present(sheet, animated: true)
            return
        }

        // Message / help notice
        if actionType == "msg" || actionType == "help" || (actionType.isEmpty && !msg.isEmpty && actionDict["actionId"] == nil) {
            let alert = UIAlertController(title: dialogTitle, message: msg, preferredStyle: .alert)
            if !msg.isEmpty {
                alert.addAction(UIAlertAction(title: "复制内容", style: .default) { [weak self] _ in
                    UIPasteboard.general.string = msg
                    self?.showInlineActionReceipt("已复制配置说明内容")
                })
            }
            alert.addAction(UIAlertAction(title: "好", style: .cancel))
            present(alert, animated: true)
            return
        }

        // Single-field or multi-field text input config
        let actionId = (actionDict["actionId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? title
        let alert = UIAlertController(
            title: dialogTitle,
            message: msg.isEmpty ? "输入参数后将直接提交至此源配置中心" : msg,
            preferredStyle: .alert
        )
        if let inputs = actionDict["input"] as? [[String: Any]], !inputs.isEmpty {
            for field in inputs.prefix(4) {
                alert.addTextField { tf in
                    tf.placeholder = (field["tip"] as? String) ?? (field["name"] as? String) ?? "请输入参数"
                    tf.text = (field["value"] as? String) ?? ""
                    tf.autocorrectionType = .no
                    tf.autocapitalizationType = .none
                }
            }
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            alert.addAction(UIAlertAction(title: "提交保存", style: .default) { [weak self] _ in
                var payloadDict: [String: String] = [:]
                for (idx, field) in inputs.prefix(4).enumerated() {
                    let key = (field["id"] as? String) ?? (field["name"] as? String) ?? "field_\(idx)"
                    payloadDict[key] = alert.textFields?[idx].text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                }
                let encoded: String = {
                    if let data = try? JSONSerialization.data(withJSONObject: payloadDict),
                       let str = String(data: data, encoding: .utf8)
                    {
                        return str
                    }
                    return payloadDict.values.joined(separator: "|")
                }()
                self?.submitInteractiveActionPayload(actionId: actionId, value: encoded)
            })
        } else {
            let initVal = (actionDict["value"] as? String) ?? (actionDict["initValue"] as? String) ?? ""
            let placeholder = (actionDict["tip"] as? String) ?? (actionDict["hint"] as? String) ?? "请输入配置值…"
            alert.addTextField { tf in
                tf.text = initVal
                tf.placeholder = placeholder
                tf.autocorrectionType = .no
                tf.autocapitalizationType = .none
            }
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            alert.addAction(UIAlertAction(title: "提交保存", style: .default) { [weak self] _ in
                let value = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                self?.submitInteractiveActionPayload(actionId: actionId, value: value)
            })
        }
        present(alert, animated: true)
    }

    private func submitInteractiveActionPayload(actionId: String, value: String) {
        liveActionTask?.cancel()
        liveItemsSpinner.startAnimating()
        let targetSite = site
        let client = store.cmsClient
        let storage = store.storage
        let syntheticEpisode = CmsEpisode(name: actionId, url: "\(actionId)$\(value)")
        liveActionTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            defer { self.liveItemsSpinner.stopAnimating() }
            _ = try? await marcoWithHardTimeout(
                seconds: 5.0,
                timeoutError: MarcoError.networkFailure("提交源配置超时")
            ) {
                try await client.resolvePlayableStream(
                    site: targetSite,
                    lineName: actionId,
                    episode: syntheticEpisode,
                    storage: storage
                )
            }
            guard !Task.isCancelled else { return }
            MarcoHaptics.success()
            self.showInlineActionReceipt("已向源配置中心提交「\(actionId)」")
            self.refreshAuditUI()
            self.loadLiveSourceConfigItems(categoryId: self.selectedLiveCategoryId.isEmpty ? nil : self.selectedLiveCategoryId)
        }
    }

    private func showInlineActionReceipt(_ message: String) {
        syncReceiptLabel.text = message
        syncReceiptBanner.isHidden = false
    }

    private func presentConfigInfoFallbackAlert(for item: CmsVideo) {
        var lines: [String] = []
        if !item.remarks.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("说明：\(item.remarks)")
        }
        if !item.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append(item.description)
        }
        if !item.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("配置标识：\(item.id)")
        }
        lines.append("提示：网盘账号与 Cookie 统一由配置中心加密保存并自动同步至此源。")

        let alert = UIAlertController(
            title: item.title,
            message: lines.joined(separator: "\n"),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "前往网盘卡包", style: .default) { [weak self] _ in
            self?.openGlobalConfigCenter(focusing: nil)
        })
        alert.addAction(UIAlertAction(title: "立即同步 Cookie", style: .default) { [weak self] _ in
            self?.syncThisSourceTapped()
        })
        alert.addAction(UIAlertAction(title: "关闭", style: .cancel))
        present(alert, animated: true)
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}


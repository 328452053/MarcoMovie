// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Redesigned Subscription, Live Source Wallet & Spider Gateway Settings

import MarcoIOSCore
import UIKit
import UniformTypeIdentifiers

// MARK: - 1. 订阅与片源管理（卡包式重设计）

/// Redesigned Subscription & Source Management center:
/// - Top-right navigation bar action for **添加资源库** (`AddResourceLibraryViewController`).
/// - Compact 2-tile quick-entry bar: **片源与线路批量管理** + **蜘蛛网关入口** (pushes `SpiderGatewaySettingsViewController`).
/// - Middle **订阅源卡包** (`MarcoWalletCardStackView`) with fan/stack toggle, URL/JSON import, and tap-to-lift detail sheet.
/// - Middle **直播源卡包** (`MarcoWalletCardStackView`) displaying both standalone and subscription-bundled live sources with full management.
/// - Bottom **2×2 本机脚本与解码运行时** visual mini-cards (QuickJS / CatPaw Node / CPython 3 / libmpv).
public final class SourcesSettingsViewController: UIViewController, UIDocumentPickerDelegate {
    private let store: AppStateStore

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private var contentLeadingConstraint: NSLayoutConstraint?
    private var contentTrailingConstraint: NSLayoutConstraint?

    // Privacy banner
    private let privacyBanner = UIView()
    private let privacyBannerLabel = UILabel()

    // Quick Action 2-Tile Strip
    private let quickTilesRow = UIStackView()
    private let batchSitesTile = SourcesQuickActionTileView()
    private let spiderGatewayTile = SourcesQuickActionTileView()

    // Subscription Wallet Deck Section
    private let subscriptionsContainer = UIView()
    private let subscriptionsCountBadge = UILabel()
    private let subscriptionsImportButton = UIButton(type: .system)
    private let subscriptionsDeckToggleButton = UIButton(type: .system)
    private let subscriptionsWalletDeck = MarcoWalletCardStackView()

    // Live Sources Wallet Deck Section
    private let liveSourcesContainer = UIView()
    private let liveSourcesCountBadge = UILabel()
    private let liveSourcesAddButton = UIButton(type: .system)
    private let liveDeckToggleButton = UIButton(type: .system)
    private let liveSourcesWalletDeck = MarcoWalletCardStackView()

    // Runtime Mini-Cards Section (2x2 Grid)
    private let runtimesContainer = UIView()
    private let runtimesSummaryBadge = UILabel()
    private var runtimeCardViews: [SourcesRuntimeMiniCardView] = []

    // Backing Data
    private var subscriptions: [SubscriptionEntry] = []
    private var standaloneLives: [StandaloneLiveSource] = []
    private var bundledLives: [LiveSource] = []

    /// Exposed for simulator QA verifying floating Apple Wallet lift/put-back interactions.
    public var subscriptionsWalletDeckForTesting: MarcoWalletCardStackView { subscriptionsWalletDeck }
    public var liveSourcesWalletDeckForTesting: MarcoWalletCardStackView { liveSourcesWalletDeck }

    public init(store: AppStateStore = .shared) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
        self.title = "订阅与片源管理"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func syncWalletFloatingStageHost() {
        let host = navigationController?.view ?? view
        subscriptionsWalletDeck.floatingStageHostView = host
        liveSourcesWalletDeck.floatingStageHostView = host
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "订阅与片源管理"
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = MarcoColors.canvasBackground

        configureNavigationItems()
        setupScrollLayout()
        buildPrivacyBanner()
        buildQuickActionTiles()
        buildSubscriptionsWalletSection()
        buildLiveSourcesWalletSection()
        buildRuntimesGridSection()

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(handleStateOrPrivacyChanged), name: .marcoPrivacyDidChange, object: nil)
        nc.addObserver(self, selector: #selector(handleStateOrPrivacyChanged), name: .marcoStateDidChange, object: nil)
        nc.addObserver(self, selector: #selector(handleStateOrPrivacyChanged), name: .marcoSiteDidChange, object: nil)

        reloadAllData()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        syncWalletFloatingStageHost()
        reloadAllData()
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            subscriptionsWalletDeck.putBackLiftedCard(animated: false)
            liveSourcesWalletDeck.putBackLiftedCard(animated: false)
        }
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        syncWalletFloatingStageHost()
        updateHorizontalMargins()
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard isViewLoaded else { return }
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            updateHorizontalMargins()
        }
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            subscriptionsContainer.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            liveSourcesContainer.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            runtimesContainer.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            privacyBanner.applyHairlineBorder(color: MarcoColors.ratingGold.withAlphaComponent(0.45))
            batchSitesTile.refreshBorderForTraitChange()
            spiderGatewayTile.refreshBorderForTraitChange()
            for card in runtimeCardViews {
                card.refreshBorderForTraitChange()
            }
        }
    }

    @objc private func handleStateOrPrivacyChanged() {
        reloadAllData()
    }

    // MARK: - Navigation Bar ("添加资源库" in Top-Right)

    private func configureNavigationItems() {
        let addLibBtn = UIButton(type: .system)
        addLibBtn.accessibilityIdentifier = "marco.settings.sources.add_resource_library"
        addLibBtn.setTitle(" 添加资源库", for: .normal)
        addLibBtn.setTitleColor(MarcoColors.accentTint, for: .normal)
        addLibBtn.tintColor = MarcoColors.accentTint
        addLibBtn.titleLabel?.font = UIFont.systemFont(ofSize: 13.5, weight: .semibold)
        addLibBtn.setImage(
            MarcoSymbols.image("plus.circle.fill", pointSize: 14, weight: .semibold, hierarchicalColor: MarcoColors.accentTint),
            for: .normal
        )
        addLibBtn.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.12)
        addLibBtn.applyContinuousCorners(15)
        addLibBtn.contentEdgeInsets = UIEdgeInsets(top: 6, left: 10, bottom: 6, right: 11)
        addLibBtn.addTarget(self, action: #selector(addResourceLibraryTapped), for: .touchUpInside)
        navigationItem.rightBarButtonItem = UIBarButtonItem(customView: addLibBtn)
    }

    @objc private func addResourceLibraryTapped() {
        MarcoHaptics.selection()
        AddResourceLibraryViewController.presentSheet(from: self, store: store)
    }

    // MARK: - Layout & Section Construction

    private func setupScrollLayout() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        scrollView.keyboardDismissMode = .interactive
        scrollView.contentInset.bottom = 32
        scrollView.verticalScrollIndicatorInsets.bottom = 32
        view.addSubview(scrollView)

        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.axis = .vertical
        contentStack.spacing = 16
        contentStack.alignment = .fill
        scrollView.addSubview(contentStack)

        let guide = view.safeAreaLayoutGuide
        let initialMargin: CGFloat = traitCollection.horizontalSizeClass == .regular ? 24 : 16
        let lead = contentStack.leadingAnchor.constraint(
            equalTo: scrollView.contentLayoutGuide.leadingAnchor,
            constant: initialMargin
        )
        let trail = contentStack.trailingAnchor.constraint(
            equalTo: scrollView.contentLayoutGuide.trailingAnchor,
            constant: -initialMargin
        )
        contentLeadingConstraint = lead
        contentTrailingConstraint = trail

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: guide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 14),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            lead,
            trail,
        ])
    }

    private func updateHorizontalMargins() {
        let width = view.bounds.width
        guard width > 0 else { return }
        let sideMargin: CGFloat
        if width > 900 {
            sideMargin = max(28, floor((width - 760) * 0.5))
        } else {
            sideMargin = traitCollection.horizontalSizeClass == .regular ? 24 : 16
        }
        if contentLeadingConstraint?.constant != sideMargin {
            contentLeadingConstraint?.constant = sideMargin
            contentTrailingConstraint?.constant = -sideMargin
        }
    }

    private func buildPrivacyBanner() {
        privacyBanner.translatesAutoresizingMaskIntoConstraints = false
        privacyBanner.backgroundColor = MarcoColors.ratingGold.withAlphaComponent(0.12)
        privacyBanner.applyContinuousCorners(MarcoRadii.card)
        privacyBanner.applyHairlineBorder(color: MarcoColors.ratingGold.withAlphaComponent(0.45))
        privacyBanner.isHidden = true

        let row = UIStackView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
        privacyBanner.addSubview(row)

        let icon = UIImageView(image: MarcoSymbols.image(
            "lock.shield.fill",
            pointSize: 16,
            weight: .semibold,
            hierarchicalColor: MarcoColors.ratingGold
        ))
        icon.setContentHuggingPriority(.required, for: .horizontal)

        privacyBannerLabel.font = MarcoTypography.caption
        privacyBannerLabel.textColor = MarcoColors.primaryText
        privacyBannerLabel.numberOfLines = 0
        privacyBannerLabel.text = "隐私空间独立片源模式 · 新增的订阅与直播源仅保存在隐私空间内，锁定后自动隐藏且绝不云同步。"

        row.addArrangedSubview(icon)
        row.addArrangedSubview(privacyBannerLabel)

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: privacyBanner.topAnchor, constant: 10),
            row.leadingAnchor.constraint(equalTo: privacyBanner.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: privacyBanner.trailingAnchor, constant: -12),
            row.bottomAnchor.constraint(equalTo: privacyBanner.bottomAnchor, constant: -10),
        ])
        contentStack.addArrangedSubview(privacyBanner)
    }

    private func buildQuickActionTiles() {
        quickTilesRow.axis = .horizontal
        quickTilesRow.spacing = 12
        quickTilesRow.distribution = .fillEqually
        quickTilesRow.alignment = .fill

        batchSitesTile.accessibilityIdentifier = "marco.settings.sources.batch_site_manager"
        batchSitesTile.addTarget(self, action: #selector(openBatchSiteManagerTapped), for: .touchUpInside)

        spiderGatewayTile.accessibilityIdentifier = "marco.settings.sources.spider_gateway_entry"
        spiderGatewayTile.addTarget(self, action: #selector(openSpiderGatewayTapped), for: .touchUpInside)

        quickTilesRow.addArrangedSubview(batchSitesTile)
        quickTilesRow.addArrangedSubview(spiderGatewayTile)
        contentStack.addArrangedSubview(quickTilesRow)
    }

    private func buildSubscriptionsWalletSection() {
        subscriptionsContainer.translatesAutoresizingMaskIntoConstraints = false
        subscriptionsContainer.accessibilityIdentifier = "marco.settings.sources.subscriptions_section"
        subscriptionsContainer.backgroundColor = MarcoColors.cardSurface
        subscriptionsContainer.applyContinuousCorners(MarcoRadii.card)
        subscriptionsContainer.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        contentStack.addArrangedSubview(subscriptionsContainer)

        let outer = UIStackView()
        outer.translatesAutoresizingMaskIntoConstraints = false
        outer.axis = .vertical
        outer.spacing = 12
        subscriptionsContainer.addSubview(outer)

        let headerRow = makeWalletHeaderRow(
            symbol: "rectangle.stack.fill",
            badgeColor: UIColor(red: 0.06, green: 0.48, blue: 0.92, alpha: 1.0),
            title: "订阅源卡包",
            countBadge: subscriptionsCountBadge,
            primaryButton: subscriptionsImportButton,
            primaryTitle: "导入",
            primarySymbol: "plus",
            primaryAction: #selector(importSubscriptionTapped(_:)),
            deckToggleButton: subscriptionsDeckToggleButton,
            deckToggleAction: #selector(toggleSubscriptionsDeckTapped)
        )
        subscriptionsImportButton.accessibilityIdentifier = "marco.settings.sources.import_subscription_button"
        subscriptionsDeckToggleButton.accessibilityIdentifier = "marco.settings.sources.subscriptions_deck_toggle"

        let hintLabel = UILabel()
        hintLabel.text = "悬浮堆叠收纳 · 点击任意订阅卡片使其上浮管理分组、多仓、刷新与停用，点空白处放回"
        hintLabel.font = MarcoTypography.caption
        hintLabel.textColor = MarcoColors.secondaryText
        hintLabel.numberOfLines = 0

        subscriptionsWalletDeck.accessibilityIdentifier = "marco.settings.sources.subscriptions_wallet"
        subscriptionsWalletDeck.collapsedPeekHeight = 54
        subscriptionsWalletDeck.frontCardHeight = 128
        subscriptionsWalletDeck.fannedCardSpacing = 12
        subscriptionsWalletDeck.floatingStageHostView = navigationController?.view ?? view

        outer.addArrangedSubview(headerRow)
        outer.addArrangedSubview(hintLabel)
        outer.addArrangedSubview(subscriptionsWalletDeck)

        NSLayoutConstraint.activate([
            outer.topAnchor.constraint(equalTo: subscriptionsContainer.topAnchor, constant: 14),
            outer.leadingAnchor.constraint(equalTo: subscriptionsContainer.leadingAnchor, constant: 14),
            outer.trailingAnchor.constraint(equalTo: subscriptionsContainer.trailingAnchor, constant: -14),
            outer.bottomAnchor.constraint(equalTo: subscriptionsContainer.bottomAnchor, constant: -16),
        ])
    }

    private func buildLiveSourcesWalletSection() {
        liveSourcesContainer.translatesAutoresizingMaskIntoConstraints = false
        liveSourcesContainer.accessibilityIdentifier = "marco.settings.sources.live_sources_section"
        liveSourcesContainer.backgroundColor = MarcoColors.cardSurface
        liveSourcesContainer.applyContinuousCorners(MarcoRadii.card)
        liveSourcesContainer.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        contentStack.addArrangedSubview(liveSourcesContainer)

        let outer = UIStackView()
        outer.translatesAutoresizingMaskIntoConstraints = false
        outer.axis = .vertical
        outer.spacing = 12
        liveSourcesContainer.addSubview(outer)

        let headerRow = makeWalletHeaderRow(
            symbol: "tv.fill",
            badgeColor: UIColor(red: 0.90, green: 0.34, blue: 0.26, alpha: 1.0),
            title: "直播源卡包",
            countBadge: liveSourcesCountBadge,
            primaryButton: liveSourcesAddButton,
            primaryTitle: "添加",
            primarySymbol: "plus",
            primaryAction: #selector(addLiveSourceTapped(_:)),
            deckToggleButton: liveDeckToggleButton,
            deckToggleAction: #selector(toggleLiveDeckTapped)
        )
        liveSourcesAddButton.accessibilityIdentifier = "marco.settings.sources.add_live_source_button"
        liveDeckToggleButton.accessibilityIdentifier = "marco.settings.sources.live_deck_toggle"

        let hintLabel = UILabel()
        hintLabel.text = "统一收纳独立与订阅内置直播源 · 点击任意卡片上浮查看详情或编辑，点空白处放回"
        hintLabel.font = MarcoTypography.caption
        hintLabel.textColor = MarcoColors.secondaryText
        hintLabel.numberOfLines = 0

        liveSourcesWalletDeck.accessibilityIdentifier = "marco.settings.sources.live_wallet"
        liveSourcesWalletDeck.collapsedPeekHeight = 54
        liveSourcesWalletDeck.frontCardHeight = 128
        liveSourcesWalletDeck.fannedCardSpacing = 12
        liveSourcesWalletDeck.floatingStageHostView = navigationController?.view ?? view

        outer.addArrangedSubview(headerRow)
        outer.addArrangedSubview(hintLabel)
        outer.addArrangedSubview(liveSourcesWalletDeck)

        NSLayoutConstraint.activate([
            outer.topAnchor.constraint(equalTo: liveSourcesContainer.topAnchor, constant: 14),
            outer.leadingAnchor.constraint(equalTo: liveSourcesContainer.leadingAnchor, constant: 14),
            outer.trailingAnchor.constraint(equalTo: liveSourcesContainer.trailingAnchor, constant: -14),
            outer.bottomAnchor.constraint(equalTo: liveSourcesContainer.bottomAnchor, constant: -16),
        ])
    }

    private func buildRuntimesGridSection() {
        runtimesContainer.translatesAutoresizingMaskIntoConstraints = false
        runtimesContainer.accessibilityIdentifier = "marco.settings.sources.runtimes_section"
        runtimesContainer.backgroundColor = MarcoColors.cardSurface
        runtimesContainer.applyContinuousCorners(MarcoRadii.card)
        runtimesContainer.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        contentStack.addArrangedSubview(runtimesContainer)

        let outer = UIStackView()
        outer.translatesAutoresizingMaskIntoConstraints = false
        outer.axis = .vertical
        outer.spacing = 12
        runtimesContainer.addSubview(outer)

        let headerRow = UIStackView()
        headerRow.axis = .horizontal
        headerRow.alignment = .center
        headerRow.spacing = 8

        let iconBadge = makeSectionIconBadge(
            symbol: "cpu",
            color: UIColor(red: 0.42, green: 0.34, blue: 0.88, alpha: 1.0)
        )

        let titleLabel = UILabel()
        titleLabel.text = "本机脚本与解码运行时"
        titleLabel.font = MarcoTypography.cardTitle
        titleLabel.textColor = MarcoColors.primaryText

        runtimesSummaryBadge.font = MarcoTypography.monospacedDigits(size: 11.5, weight: .semibold)
        runtimesSummaryBadge.textColor = MarcoColors.success
        runtimesSummaryBadge.backgroundColor = MarcoColors.success.withAlphaComponent(0.14)
        runtimesSummaryBadge.applyContinuousCorners(9)
        runtimesSummaryBadge.setContentHuggingPriority(.required, for: .horizontal)

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        headerRow.addArrangedSubview(iconBadge)
        headerRow.addArrangedSubview(titleLabel)
        headerRow.addArrangedSubview(spacer)
        headerRow.addArrangedSubview(runtimesSummaryBadge)

        let gridStack = UIStackView()
        gridStack.axis = .vertical
        gridStack.spacing = 10

        let specs: [SourcesRuntimeCardSpec] = [
            SourcesRuntimeCardSpec(
                id: "quickjs",
                name: "QuickJS",
                role: "DRPY2 / JS 源",
                symbol: "bolt.fill",
                tint: UIColor(red: 0.94, green: 0.56, blue: 0.14, alpha: 1.0),
                isReady: MarcoBuildCapabilities.hasQuickJS,
                statusText: "已内置",
                detailNote: "内置轻量原生 JavaScript 引擎，离线解析 DRPY2 / CatVod JS 规则源，无需依赖外部服务。"
            ),
            SourcesRuntimeCardSpec(
                id: "catpaw",
                name: "CatPaw Node",
                role: "Node.js 扩展源",
                symbol: "hexagon.fill",
                tint: UIColor(red: 0.14, green: 0.68, blue: 0.44, alpha: 1.0),
                isReady: MarcoBuildCapabilities.hasCatpaw,
                statusText: MarcoBuildCapabilities.hasCatpaw ? "已嵌入" : "轻量模式",
                detailNote: MarcoBuildCapabilities.hasCatpaw
                    ? "完整版 NodeMobile 运行时已嵌入，支持直接运行 CatPaw / OpenJS 全特性节点脚本源。"
                    : "当前为轻量模拟器构建模式，真机完整版已自动嵌入 NodeMobile 运行时。"
            ),
            SourcesRuntimeCardSpec(
                id: "cpython",
                name: "CPython 3",
                role: "Python 爬虫源",
                symbol: "chevron.left.forwardslash.chevron.right",
                tint: UIColor(red: 0.16, green: 0.52, blue: 0.92, alpha: 1.0),
                isReady: MarcoBuildCapabilities.hasCPython,
                statusText: MarcoBuildCapabilities.hasCPython ? "已嵌入" : "轻量模式",
                detailNote: MarcoBuildCapabilities.hasCPython
                    ? "原生 CPython 3 嵌入式框架已就绪，可直接在本机执行 TVBox Python 源与网盘配置中心脚本。"
                    : "当前为轻量模拟器构建模式，真机完整版已自动嵌入 Python.framework。"
            ),
            SourcesRuntimeCardSpec(
                id: "libmpv",
                name: "libmpv",
                role: "全能软硬解内核",
                symbol: "play.rectangle.fill",
                tint: UIColor(red: 0.56, green: 0.34, blue: 0.88, alpha: 1.0),
                isReady: MarcoBuildCapabilities.hasMpv,
                statusText: MarcoBuildCapabilities.hasMpv ? "已嵌入" : "轻量模式",
                detailNote: MarcoBuildCapabilities.hasMpv
                    ? "全能 libmpv + FFmpeg 播放内核已嵌入，支持 MKV / 蓝光原盘 / ASS 特效字幕 / HDR 映射与 Anime4K。"
                    : "当前为轻量模拟器构建模式，真机完整版已自动嵌入 Mpv.framework。"
            ),
        ]

        let readyCount = specs.filter(\.isReady).count
        runtimesSummaryBadge.text = "  \(readyCount)/\(specs.count) 就绪  "

        runtimeCardViews = specs.map { spec in
            let card = SourcesRuntimeMiniCardView()
            card.accessibilityIdentifier = "marco.settings.sources.runtime.\(spec.id)"
            card.configure(with: spec)
            card.onTap = { [weak self] in
                MarcoHaptics.selection()
                self?.showMessage(title: "\(spec.name)（\(spec.statusText)）", message: spec.detailNote)
            }
            return card
        }

        let row1 = UIStackView(arrangedSubviews: Array(runtimeCardViews.prefix(2)))
        row1.axis = .horizontal
        row1.spacing = 10
        row1.distribution = .fillEqually

        let row2 = UIStackView(arrangedSubviews: Array(runtimeCardViews.dropFirst(2)))
        row2.axis = .horizontal
        row2.spacing = 10
        row2.distribution = .fillEqually

        gridStack.addArrangedSubview(row1)
        gridStack.addArrangedSubview(row2)

        outer.addArrangedSubview(headerRow)
        outer.addArrangedSubview(gridStack)

        NSLayoutConstraint.activate([
            outer.topAnchor.constraint(equalTo: runtimesContainer.topAnchor, constant: 14),
            outer.leadingAnchor.constraint(equalTo: runtimesContainer.leadingAnchor, constant: 14),
            outer.trailingAnchor.constraint(equalTo: runtimesContainer.trailingAnchor, constant: -14),
            outer.bottomAnchor.constraint(equalTo: runtimesContainer.bottomAnchor, constant: -14),
        ])
    }

    private func makeSectionIconBadge(symbol: String, color: UIColor) -> UIView {
        let badge = UIView()
        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.backgroundColor = color.withAlphaComponent(0.15)
        badge.applyContinuousCorners(9)

        let icon = UIImageView(image: MarcoSymbols.image(
            symbol,
            pointSize: 13.5,
            weight: .semibold,
            hierarchicalColor: color
        ))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.contentMode = .scaleAspectFit
        badge.addSubview(icon)

        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 28),
            badge.heightAnchor.constraint(equalToConstant: 28),
            icon.centerXAnchor.constraint(equalTo: badge.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: badge.centerYAnchor),
        ])
        return badge
    }

    private func makeWalletHeaderRow(
        symbol: String,
        badgeColor: UIColor,
        title: String,
        countBadge: UILabel,
        primaryButton: UIButton,
        primaryTitle: String,
        primarySymbol: String,
        primaryAction: Selector,
        deckToggleButton: UIButton,
        deckToggleAction: Selector
    ) -> UIStackView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 7

        let iconBadge = makeSectionIconBadge(symbol: symbol, color: badgeColor)

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = MarcoTypography.cardTitle
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)

        countBadge.font = MarcoTypography.monospacedDigits(size: 11.5, weight: .semibold)
        countBadge.textColor = badgeColor
        countBadge.backgroundColor = badgeColor.withAlphaComponent(0.14)
        countBadge.applyContinuousCorners(8)
        countBadge.setContentHuggingPriority(.required, for: .horizontal)

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        deckToggleButton.setTitle("展开卡包", for: .normal)
        deckToggleButton.setTitleColor(MarcoColors.secondaryText, for: .normal)
        deckToggleButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        deckToggleButton.backgroundColor = MarcoColors.subtleFill
        deckToggleButton.applyContinuousCorners(12)
        deckToggleButton.contentEdgeInsets = UIEdgeInsets(top: 5, left: 9, bottom: 5, right: 9)
        deckToggleButton.addTarget(self, action: deckToggleAction, for: .touchUpInside)

        primaryButton.setTitle(" \(primaryTitle)", for: .normal)
        primaryButton.setTitleColor(.white, for: .normal)
        primaryButton.tintColor = .white
        primaryButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        primaryButton.setImage(
            MarcoSymbols.image(primarySymbol, pointSize: 11, weight: .bold, hierarchicalColor: .white),
            for: .normal
        )
        primaryButton.backgroundColor = MarcoColors.accentTint
        primaryButton.applyContinuousCorners(12)
        primaryButton.contentEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 11)
        primaryButton.addTarget(self, action: primaryAction, for: .touchUpInside)

        row.addArrangedSubview(iconBadge)
        row.addArrangedSubview(titleLabel)
        row.addArrangedSubview(countBadge)
        row.addArrangedSubview(spacer)
        row.addArrangedSubview(deckToggleButton)
        row.addArrangedSubview(primaryButton)
        return row
    }

    // MARK: - Data Refresh & Wallet Card Rendering

    private func reloadAllData() {
        let isPriv = store.isPrivacySpaceUnlocked
        privacyBanner.isHidden = !isPriv

        subscriptions = store.storage.subscriptions().filter {
            $0.isEffectivelyPrivate == isPriv
        }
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

        refreshQuickActionTiles()
        refreshSubscriptionsWalletDeck()
        refreshLiveSourcesWalletDeck()
    }

    private func refreshQuickActionTiles() {
        let availableSites = store.visibleAvailableSites()
        let isPriv = store.isPrivacySpaceUnlocked
        let totalScopedSites = max(
            availableSites.count,
            store.config.sites.filter { $0.isEffectivelyPrivate == isPriv }.count
        )
        batchSitesTile.configure(
            symbol: "slider.horizontal.3",
            tint: UIColor(red: 0.06, green: 0.48, blue: 0.92, alpha: 1.0),
            title: "片源与线路",
            subtitle: totalScopedSites == 0 ? "批量开关 / 置顶 / 恢复" : "\(availableSites.count)/\(totalScopedSites) 线路可用",
            statusText: totalScopedSites == 0 ? "管理" : "\(availableSites.count) 站",
            statusColor: MarcoColors.accentTint
        )

        let gw = store.storage.spiderGatewayConfig()
        let gwHasUrl = !gw.normalizedBaseUrl.isEmpty
        let gwStatusText: String
        let gwStatusColor: UIColor
        if gw.enabled && gwHasUrl {
            gwStatusText = "已启用"
            gwStatusColor = MarcoColors.success
        } else if gwHasUrl {
            gwStatusText = "已配置"
            gwStatusColor = MarcoColors.accentTint
        } else {
            gwStatusText = "未配置"
            gwStatusColor = MarcoColors.secondaryText
        }
        let gwHostSubtitle: String = {
            if let url = URL(string: gw.normalizedBaseUrl), let host = url.host, !host.isEmpty {
                return host
            }
            return "Android JAR 转发网关"
        }()
        spiderGatewayTile.configure(
            symbol: "network",
            tint: UIColor(red: 0.46, green: 0.34, blue: 0.88, alpha: 1.0),
            title: "蜘蛛网关",
            subtitle: gwHostSubtitle,
            statusText: gwStatusText,
            statusColor: gwStatusColor
        )
    }

    private static let subscriptionPalettes: [(UIColor, UIColor)] = [
        (UIColor(red: 0.08, green: 0.34, blue: 0.72, alpha: 1.0), UIColor(red: 0.14, green: 0.56, blue: 0.90, alpha: 1.0)),
        (UIColor(red: 0.24, green: 0.22, blue: 0.66, alpha: 1.0), UIColor(red: 0.44, green: 0.34, blue: 0.86, alpha: 1.0)),
        (UIColor(red: 0.06, green: 0.46, blue: 0.44, alpha: 1.0), UIColor(red: 0.12, green: 0.66, blue: 0.56, alpha: 1.0)),
        (UIColor(red: 0.14, green: 0.26, blue: 0.44, alpha: 1.0), UIColor(red: 0.26, green: 0.44, blue: 0.64, alpha: 1.0)),
        (UIColor(red: 0.48, green: 0.20, blue: 0.58, alpha: 1.0), UIColor(red: 0.74, green: 0.30, blue: 0.66, alpha: 1.0)),
        (UIColor(red: 0.62, green: 0.34, blue: 0.12, alpha: 1.0), UIColor(red: 0.84, green: 0.52, blue: 0.18, alpha: 1.0)),
    ]

    private static let livePalettes: [(UIColor, UIColor)] = [
        (UIColor(red: 0.78, green: 0.20, blue: 0.24, alpha: 1.0), UIColor(red: 0.94, green: 0.38, blue: 0.30, alpha: 1.0)),
        (UIColor(red: 0.68, green: 0.24, blue: 0.46, alpha: 1.0), UIColor(red: 0.88, green: 0.36, blue: 0.58, alpha: 1.0)),
        (UIColor(red: 0.10, green: 0.50, blue: 0.60, alpha: 1.0), UIColor(red: 0.18, green: 0.70, blue: 0.76, alpha: 1.0)),
        (UIColor(red: 0.74, green: 0.40, blue: 0.10, alpha: 1.0), UIColor(red: 0.92, green: 0.58, blue: 0.18, alpha: 1.0)),
        (UIColor(red: 0.16, green: 0.54, blue: 0.34, alpha: 1.0), UIColor(red: 0.26, green: 0.74, blue: 0.48, alpha: 1.0)),
    ]

    private func refreshSubscriptionsWalletDeck() {
        subscriptionsCountBadge.text = "  \(subscriptions.count)  "
        subscriptionsDeckToggleButton.isHidden = subscriptions.count <= 1
        subscriptionsDeckToggleButton.setTitle(
            subscriptionsWalletDeck.isFanned ? "收起堆叠" : "展开卡包",
            for: .normal
        )

        let specs: [MarcoWalletCardSpec] = subscriptions.enumerated().map { idx, sub in
            let palette: (UIColor, UIColor) = sub.enabled
                ? Self.subscriptionPalettes[idx % Self.subscriptionPalettes.count]
                : (UIColor(red: 0.28, green: 0.30, blue: 0.35, alpha: 1.0), UIColor(red: 0.38, green: 0.41, blue: 0.47, alpha: 1.0))

            let resolvedGroup = sub.group.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? (sub.isEffectivelyPrivate ? "隐私分组" : "默认分组")
                : sub.group.trimmingCharacters(in: .whitespacesAndNewlines)

            let tag: String = {
                if !sub.depots.isEmpty {
                    return "\(resolvedGroup) · \(sub.depots.count)仓"
                }
                return resolvedGroup
            }()

            let statusText = sub.enabled
                ? "\(sub.siteCount) 站 · \(sub.liveCount) 播"
                : "已停用"
            let statusBg = sub.enabled
                ? UIColor.white.withAlphaComponent(0.22)
                : UIColor.black.withAlphaComponent(0.28)

            let subtitle: String = {
                if !sub.depots.isEmpty {
                    let active = sub.activeDepotName.isEmpty ? "默认子仓" : sub.activeDepotName
                    return "当前子仓：\(active)"
                }
                return sub.enabled ? "已启用 · 轻点上浮管理分组、刷新或停用" : "已停用 · 轻点上浮恢复启用或删除"
            }()

            let footer: String = {
                if !sub.warehouseUrl.isEmpty { return sub.warehouseUrl }
                if !sub.url.isEmpty { return sub.url }
                return "本地 JSON 导入配置"
            }()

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
                symbolName: !sub.depots.isEmpty ? "shippingbox.fill" : "globe",
                watermarkSymbolName: !sub.depots.isEmpty ? "shippingbox.fill" : "film.fill",
                accessibilityIdentifier: "marco.settings.sources.sub_card.\(idx)",
                expandedBodyBuilder: { [weak self] in
                    guard let self = self else { return UIView() }
                    return self.buildFloatingSubscriptionBody(for: sub)
                },
                onTap: {}
            )
        }

        subscriptionsWalletDeck.setCards(
            specs,
            emptyState: (
                icon: "rectangle.stack.fill",
                title: "暂未导入任何订阅源",
                subtitle: "支持 TVBox / CatVod 单仓、多仓 URL 与本地 JSON 配置，轻点此处立即导入",
                onTap: { [weak self] in
                    guard let self = self else { return }
                    self.importSubscriptionTapped(self.subscriptionsImportButton)
                }
            )
        )
    }

    private func refreshLiveSourcesWalletDeck() {
        let totalCount = standaloneLives.count + bundledLives.count
        liveSourcesCountBadge.text = "  \(totalCount)  "
        liveDeckToggleButton.isHidden = totalCount <= 1
        liveDeckToggleButton.setTitle(
            liveSourcesWalletDeck.isFanned ? "收起堆叠" : "展开卡包",
            for: .normal
        )

        var specs: [MarcoWalletCardSpec] = []
        var paletteIdx = 0

        for live in standaloneLives {
            let palette: (UIColor, UIColor) = live.enabled
                ? Self.livePalettes[paletteIdx % Self.livePalettes.count]
                : (UIColor(red: 0.30, green: 0.31, blue: 0.36, alpha: 1.0), UIColor(red: 0.40, green: 0.42, blue: 0.48, alpha: 1.0))
            paletteIdx += 1

            let isLocalInline = live.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let subtitle = isLocalInline
                ? "本地文件导入 · \(live.logoTemplate.isEmpty ? "默认台标" : "自定义台标")"
                : (live.logoTemplate.isEmpty ? "远程 M3U / TXT 直播源" : "自定义台标模板已配置")
            let footer = isLocalInline ? "内联直播列表（\(max(1, live.inlineContent.count / 1024)) KB）" : live.url

            specs.append(
                MarcoWalletCardSpec(
                    id: "live_standalone_\(live.id)",
                    title: live.name.isEmpty ? "独立直播源" : live.name,
                    tag: live.isPrivate ? "隐私独立" : "独立直播",
                    subtitle: subtitle,
                    footerText: footer,
                    statusText: live.enabled ? "已启用" : "已停用",
                    statusTint: .white,
                    statusBackground: live.enabled ? UIColor.white.withAlphaComponent(0.22) : UIColor.black.withAlphaComponent(0.28),
                    gradientStart: palette.0,
                    gradientEnd: palette.1,
                    symbolName: "antenna.radiowaves.left.and.right",
                    watermarkSymbolName: "tv.fill",
                    accessibilityIdentifier: "marco.settings.sources.live_card.standalone.\(live.id)",
                    expandedBodyBuilder: { [weak self] in
                        guard let self = self else { return UIView() }
                        return self.buildFloatingStandaloneLiveBody(for: live)
                    },
                    onTap: {}
                )
            )
        }

        let subNameById = Dictionary(uniqueKeysWithValues: subscriptions.map { ($0.id, $0.name) })
        for (idx, live) in bundledLives.enumerated() {
            let palette = Self.livePalettes[paletteIdx % Self.livePalettes.count]
            paletteIdx += 1

            let ownerName = subNameById[live.subscriptionId] ?? (live.origin.isEmpty ? "订阅内置" : live.origin)
            let isInline = live.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let subtitle = "来自订阅：\(ownerName)"
            let footer = isInline ? "订阅内嵌直播源" : live.url

            specs.append(
                MarcoWalletCardSpec(
                    id: "live_bundled_\(idx)_\(live.id)",
                    title: live.name.isEmpty ? "订阅直播源" : live.name,
                    tag: "订阅内置",
                    subtitle: subtitle,
                    footerText: footer,
                    statusText: live.group.isEmpty ? "生效中" : live.group,
                    statusTint: .white,
                    statusBackground: UIColor.white.withAlphaComponent(0.20),
                    gradientStart: palette.0,
                    gradientEnd: palette.1,
                    symbolName: "tv.fill",
                    watermarkSymbolName: "play.tv.fill",
                    accessibilityIdentifier: "marco.settings.sources.live_card.bundled.\(idx)",
                    expandedBodyBuilder: { [weak self] in
                        guard let self = self else { return UIView() }
                        return self.buildFloatingBundledLiveBody(for: live, ownerName: ownerName)
                    },
                    onTap: {}
                )
            )
        }

        liveSourcesWalletDeck.setCards(
            specs,
            emptyState: (
                icon: "tv.fill",
                title: "暂无直播源",
                subtitle: "支持导入远程 M3U / M3U8 / TXT 地址或本地直播文件，订阅自带直播源也会自动汇聚于此",
                onTap: { [weak self] in
                    guard let self = self else { return }
                    self.addLiveSourceTapped(self.liveSourcesAddButton)
                }
            )
        )
    }

    // MARK: - Floating Wallet Card Inline Bodies

    private func makeFloatingStatTile(value: String, label: String) -> (container: UIView, valueLabel: UILabel) {
        let box = UIView()
        box.backgroundColor = MarcoColors.subtleFill
        box.applyContinuousCorners(11)

        let v = UIStackView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.axis = .vertical
        v.alignment = .center
        v.spacing = 2
        box.addSubview(v)

        let valLbl = UILabel()
        valLbl.text = value
        valLbl.font = MarcoTypography.monospacedDigits(size: 16, weight: .bold)
        valLbl.textColor = MarcoColors.primaryText

        let capLbl = UILabel()
        capLbl.text = label
        capLbl.font = UIFont.systemFont(ofSize: 11, weight: .medium)
        capLbl.textColor = MarcoColors.secondaryText
        capLbl.lineBreakMode = .byTruncatingTail

        v.addArrangedSubview(valLbl)
        v.addArrangedSubview(capLbl)

        NSLayoutConstraint.activate([
            v.topAnchor.constraint(equalTo: box.topAnchor, constant: 9),
            v.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 6),
            v.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -6),
            v.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -9),
        ])
        return (box, valLbl)
    }

    private enum FloatingCardButtonStyle { case primary, secondary, destructive }

    private func makeFloatingActionButton(
        title: String,
        symbol: String,
        style: FloatingCardButtonStyle
    ) -> UIButton {
        let btn = UIButton(type: .system)
        let fg: UIColor
        let bg: UIColor
        switch style {
        case .primary:
            fg = .white
            bg = MarcoColors.accentTint
        case .secondary:
            fg = MarcoColors.primaryText
            bg = MarcoColors.cardSurface
        case .destructive:
            fg = MarcoColors.destructive
            bg = MarcoColors.destructive.withAlphaComponent(0.11)
        }
        btn.setTitle(" \(title)", for: .normal)
        btn.setTitleColor(fg, for: .normal)
        btn.tintColor = fg
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        btn.titleLabel?.adjustsFontSizeToFitWidth = true
        btn.titleLabel?.minimumScaleFactor = 0.85
        btn.setImage(MarcoSymbols.image(symbol, pointSize: 13.5, weight: .semibold, hierarchicalColor: fg), for: .normal)
        btn.backgroundColor = bg
        btn.applyContinuousCorners(12)
        if style == .secondary {
            btn.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        }
        btn.heightAnchor.constraint(equalToConstant: 42).isActive = true
        return btn
    }

    private func buildFloatingSubscriptionBody(for initialSub: SubscriptionEntry) -> UIView {
        var currentSub = initialSub

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .fill

        // 1. Visual summary card
        let infoCard = UIView()
        infoCard.backgroundColor = MarcoColors.cardSurface
        infoCard.applyContinuousCorners(14)
        infoCard.applyHairlineBorder(color: MarcoColors.hairlineBorder)

        let infoStack = UIStackView()
        infoStack.translatesAutoresizingMaskIntoConstraints = false
        infoStack.axis = .vertical
        infoStack.spacing = 9
        infoCard.addSubview(infoStack)

        let siteTile = makeFloatingStatTile(value: "\(currentSub.siteCount)", label: "影视站点")
        let liveTile = makeFloatingStatTile(value: "\(currentSub.liveCount)", label: "内置直播")
        let depotTile = makeFloatingStatTile(
            value: currentSub.depots.isEmpty ? "单仓" : "\(currentSub.depots.count) 仓",
            label: currentSub.activeDepotName.isEmpty ? "仓库模式" : currentSub.activeDepotName
        )

        let metricRow = UIStackView(arrangedSubviews: [siteTile.container, liveTile.container, depotTile.container])
        metricRow.axis = .horizontal
        metricRow.spacing = 8
        metricRow.distribution = .fillEqually

        let urlLabel = UILabel()
        let displayUrl = !currentSub.warehouseUrl.isEmpty
            ? currentSub.warehouseUrl
            : (currentSub.url.isEmpty ? "本地 JSON 文本导入" : currentSub.url)
        urlLabel.text = displayUrl
        urlLabel.font = UIFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
        urlLabel.textColor = MarcoColors.secondaryText
        urlLabel.numberOfLines = 2
        urlLabel.lineBreakMode = .byTruncatingMiddle

        let toggleRow = UIStackView()
        toggleRow.axis = .horizontal
        toggleRow.alignment = .center
        toggleRow.spacing = 10

        let toggleTitle = UILabel()
        toggleTitle.text = "启用此订阅源"
        toggleTitle.font = MarcoTypography.cardTitle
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
                self.reloadAllData()
            }
        }, for: .valueChanged)

        toggleRow.addArrangedSubview(toggleTitle)
        toggleRow.addArrangedSubview(enableSwitch)

        infoStack.addArrangedSubview(metricRow)
        infoStack.addArrangedSubview(urlLabel)
        infoStack.addArrangedSubview(toggleRow)

        NSLayoutConstraint.activate([
            infoStack.topAnchor.constraint(equalTo: infoCard.topAnchor, constant: 12),
            infoStack.leadingAnchor.constraint(equalTo: infoCard.leadingAnchor, constant: 12),
            infoStack.trailingAnchor.constraint(equalTo: infoCard.trailingAnchor, constant: -12),
            infoStack.bottomAnchor.constraint(equalTo: infoCard.bottomAnchor, constant: -12),
        ])
        stack.addArrangedSubview(infoCard)

        let statusBanner = UILabel()
        statusBanner.font = MarcoTypography.caption
        statusBanner.textColor = MarcoColors.success
        statusBanner.numberOfLines = 0
        statusBanner.isHidden = true
        stack.addArrangedSubview(statusBanner)

        // 2. Multi-depot switch button
        if !currentSub.depots.isEmpty {
            let depotBtn = makeFloatingActionButton(
                title: "切换 / 合并子仓库（共 \(currentSub.depots.count) 个）",
                symbol: "shippingbox.fill",
                style: .primary
            )
            depotBtn.addAction(UIAction { [weak self] _ in
                guard let self = self else { return }
                MarcoHaptics.selection()
                self.subscriptionsWalletDeck.putBackLiftedCard(animated: false)
                let picker = MultiDepotPickerViewController(subscription: currentSub) { [weak self] _ in
                    self?.reloadAllData()
                }
                if let nav = self.navigationController {
                    nav.pushViewController(picker, animated: true)
                } else {
                    MultiDepotPickerViewController.presentSheet(from: self, subscription: currentSub) { [weak self] _ in
                        self?.reloadAllData()
                    }
                }
            }, for: .touchUpInside)
            stack.addArrangedSubview(depotBtn)
        }

        // 3. Remote refresh & copy URL buttons
        let hasRemoteUrl = !currentSub.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !currentSub.warehouseUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasRemoteUrl {
            let refreshBtn = makeFloatingActionButton(
                title: "立即刷新更新订阅",
                symbol: "arrow.clockwise",
                style: currentSub.depots.isEmpty ? .primary : .secondary
            )
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.translatesAutoresizingMaskIntoConstraints = false
            spinner.hidesWhenStopped = true
            refreshBtn.addSubview(spinner)
            NSLayoutConstraint.activate([
                spinner.trailingAnchor.constraint(equalTo: refreshBtn.trailingAnchor, constant: -14),
                spinner.centerYAnchor.constraint(equalTo: refreshBtn.centerYAnchor),
            ])
            refreshBtn.addAction(UIAction { [weak self, weak refreshBtn, weak spinner, weak statusBanner] _ in
                guard let self = self else { return }
                MarcoHaptics.selection()
                refreshBtn?.isEnabled = false
                spinner?.startAnimating()
                let target = currentSub
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    defer {
                        refreshBtn?.isEnabled = true
                        spinner?.stopAnimating()
                    }
                    do {
                        let updated = try await self.store.refreshSubscription(target)
                        currentSub = updated
                        siteTile.valueLabel.text = "\(updated.siteCount)"
                        liveTile.valueLabel.text = "\(updated.liveCount)"
                        MarcoHaptics.success()
                        statusBanner?.textColor = MarcoColors.success
                        statusBanner?.text = "✓ 已刷新：\(updated.siteCount) 个站点 / \(updated.liveCount) 个直播源"
                        statusBanner?.isHidden = false
                        self.reloadAllData()
                        self.subscriptionsWalletDeck.refreshFloatingCardLayout(animated: true)
                    } catch {
                        MarcoHaptics.error()
                        statusBanner?.textColor = MarcoColors.destructive
                        statusBanner?.text = "刷新失败：\(error.localizedDescription)"
                        statusBanner?.isHidden = false
                        self.subscriptionsWalletDeck.refreshFloatingCardLayout(animated: true)
                    }
                }
            }, for: .touchUpInside)
            stack.addArrangedSubview(refreshBtn)

            let copyBtn = makeFloatingActionButton(title: "复制订阅地址", symbol: "doc.on.doc", style: .secondary)
            copyBtn.addAction(UIAction { [weak self, weak statusBanner] _ in
                let value = !currentSub.warehouseUrl.isEmpty ? currentSub.warehouseUrl : currentSub.url
                guard !value.isEmpty else { return }
                UIPasteboard.general.string = value
                MarcoHaptics.success()
                statusBanner?.textColor = MarcoColors.success
                statusBanner?.text = "✓ 已复制订阅地址到剪贴板"
                statusBanner?.isHidden = false
                self?.subscriptionsWalletDeck.refreshFloatingCardLayout(animated: true)
            }, for: .touchUpInside)
            stack.addArrangedSubview(copyBtn)
        }

        // 4. Edit subscription remark name & group row
        let remarkBtn = makeFloatingActionButton(
            title: "修改备注名称",
            symbol: "pencil",
            style: .secondary
        )
        remarkBtn.accessibilityIdentifier = "marco.settings.sources.sub_floating.edit_remark"
        remarkBtn.addAction(UIAction { [weak self, weak statusBanner] _ in
            guard let self = self else { return }
            MarcoHaptics.selection()
            let alert = UIAlertController(
                title: "修改订阅备注名称",
                message: "自定义此订阅源的展示备注名称（仅用于本机识别，不会影响源接口）。",
                preferredStyle: .alert
            )
            alert.addTextField { tf in
                tf.placeholder = "例如：主用4K源、网盘合集"
                tf.text = currentSub.name
                tf.clearButtonMode = .whileEditing
            }
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
                guard let self = self else { return }
                let raw = (alert?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !raw.isEmpty else { return }
                self.store.updateSubscriptionName(raw, for: currentSub.id)
                currentSub.name = raw
                MarcoHaptics.success()
                statusBanner?.textColor = MarcoColors.success
                statusBanner?.text = "✓ 已修改备注为「\(raw)」"
                statusBanner?.isHidden = false
                self.reloadAllData()
                self.subscriptionsWalletDeck.refreshFloatingCardLayout(animated: true)
            })
            self.present(alert, animated: true)
        }, for: .touchUpInside)

        let resolvedGroup = currentSub.group.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (currentSub.isEffectivelyPrivate ? "隐私分组" : "默认分组")
            : currentSub.group.trimmingCharacters(in: .whitespacesAndNewlines)
        let groupBtn = makeFloatingActionButton(
            title: "分组：\(resolvedGroup)",
            symbol: "folder.fill",
            style: .secondary
        )
        groupBtn.accessibilityIdentifier = "marco.settings.sources.sub_floating.edit_group"
        groupBtn.addAction(UIAction { [weak self, weak groupBtn, weak statusBanner] _ in
            guard let self = self else { return }
            MarcoHaptics.selection()
            let suggested = self.store.suggestedSubscriptionGroups().prefix(6).joined(separator: " / ")
            let defaultGroup = currentSub.isEffectivelyPrivate ? "隐私分组" : "默认分组"
            let alert = UIAlertController(
                title: "修改订阅所属分组",
                message: "输入新的分组名称（留空则归入「\(defaultGroup)」）。\n常用分组：\(suggested)",
                preferredStyle: .alert
            )
            alert.addTextField { tf in
                tf.placeholder = "例如：4K片源、网盘源、动漫番剧"
                tf.text = currentSub.group
                tf.clearButtonMode = .whileEditing
            }
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
                guard let self = self else { return }
                let raw = (alert?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let nextGroup = raw.isEmpty ? defaultGroup : raw
                self.store.updateSubscriptionGroup(nextGroup, for: currentSub.id)
                currentSub.group = nextGroup
                groupBtn?.setTitle(" 分组：\(nextGroup)", for: .normal)
                MarcoHaptics.success()
                statusBanner?.textColor = MarcoColors.success
                statusBanner?.text = "✓ 已切换分组为「\(nextGroup)」"
                statusBanner?.isHidden = false
                self.reloadAllData()
                self.subscriptionsWalletDeck.refreshFloatingCardLayout(animated: true)
            })
            self.present(alert, animated: true)
        }, for: .touchUpInside)

        let metaEditRow = UIStackView(arrangedSubviews: [remarkBtn, groupBtn])
        metaEditRow.axis = .horizontal
        metaEditRow.spacing = 8
        metaEditRow.distribution = .fillEqually
        stack.addArrangedSubview(metaEditRow)

        // 5. Delete button
        let deleteBtn = makeFloatingActionButton(title: "删除此订阅源", symbol: "trash", style: .destructive)
        deleteBtn.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            let alert = UIAlertController(
                title: "删除订阅源",
                message: "确定删除「\(currentSub.name)」及其包含的站点配置？",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
                guard let self = self else { return }
                self.subscriptionsWalletDeck.putBackLiftedCard(animated: false)
                self.store.storage.removeSubscription(id: currentSub.id)
                self.store.reloadConfig()
                if !currentSub.isEffectivelyPrivate {
                    self.store.scheduleAutoSyncIfEnabled(delaySeconds: 2.5)
                }
                self.reloadAllData()
            })
            self.present(alert, animated: true)
        }, for: .touchUpInside)
        stack.addArrangedSubview(deleteBtn)

        return stack
    }

    private func buildFloatingStandaloneLiveBody(for initialLive: StandaloneLiveSource) -> UIView {
        var currentLive = initialLive

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .fill

        let card = UIView()
        card.backgroundColor = MarcoColors.cardSurface
        card.applyContinuousCorners(14)
        card.applyHairlineBorder(color: MarcoColors.hairlineBorder)

        let cardStack = UIStackView()
        cardStack.translatesAutoresizingMaskIntoConstraints = false
        cardStack.axis = .vertical
        cardStack.spacing = 9
        card.addSubview(cardStack)

        let typeLabel = UILabel()
        typeLabel.text = currentLive.url.isEmpty ? "来源类型：本地文件导入（M3U / TXT）" : "来源类型：独立远程直播源"
        typeLabel.font = MarcoTypography.cardTitle
        typeLabel.textColor = MarcoColors.primaryText

        let addrLabel = UILabel()
        addrLabel.text = currentLive.url.isEmpty
            ? "内联直播列表（约 \(max(1, currentLive.inlineContent.count / 1024)) KB）"
            : currentLive.url
        addrLabel.font = UIFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
        addrLabel.textColor = MarcoColors.secondaryText
        addrLabel.numberOfLines = 3
        addrLabel.lineBreakMode = .byTruncatingMiddle

        let toggleRow = UIStackView()
        toggleRow.axis = .horizontal
        toggleRow.alignment = .center
        let toggleLbl = UILabel()
        toggleLbl.text = "在直播频道中启用"
        toggleLbl.font = MarcoTypography.body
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
            self.reloadAllData()
        }, for: .valueChanged)
        toggleRow.addArrangedSubview(toggleLbl)
        toggleRow.addArrangedSubview(sw)

        cardStack.addArrangedSubview(typeLabel)
        cardStack.addArrangedSubview(addrLabel)
        if !currentLive.logoTemplate.isEmpty {
            let logoLbl = UILabel()
            logoLbl.text = "台标模板：\(currentLive.logoTemplate)"
            logoLbl.font = MarcoTypography.caption
            logoLbl.textColor = MarcoColors.secondaryText
            logoLbl.numberOfLines = 2
            cardStack.addArrangedSubview(logoLbl)
        }
        cardStack.addArrangedSubview(toggleRow)

        NSLayoutConstraint.activate([
            cardStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            cardStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            cardStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            cardStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
        ])
        stack.addArrangedSubview(card)

        let statusBanner = UILabel()
        statusBanner.font = MarcoTypography.caption
        statusBanner.textColor = MarcoColors.success
        statusBanner.numberOfLines = 0
        statusBanner.isHidden = true
        stack.addArrangedSubview(statusBanner)

        let editBtn = makeFloatingActionButton(title: "编辑名称 / 地址 / 台标模板", symbol: "pencil", style: .primary)
        editBtn.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            MarcoHaptics.selection()
            self.liveSourcesWalletDeck.putBackLiftedCard(animated: false)
            self.promptStandaloneLiveEditor(existing: currentLive)
        }, for: .touchUpInside)
        stack.addArrangedSubview(editBtn)

        if !currentLive.url.isEmpty {
            let copyBtn = makeFloatingActionButton(title: "复制直播源地址", symbol: "doc.on.doc", style: .secondary)
            copyBtn.addAction(UIAction { [weak self, weak statusBanner] _ in
                UIPasteboard.general.string = currentLive.url
                MarcoHaptics.success()
                statusBanner?.text = "✓ 已复制直播源地址到剪贴板"
                statusBanner?.isHidden = false
                self?.liveSourcesWalletDeck.refreshFloatingCardLayout(animated: true)
            }, for: .touchUpInside)
            stack.addArrangedSubview(copyBtn)
        }

        let delBtn = makeFloatingActionButton(title: "删除独立直播源", symbol: "trash", style: .destructive)
        delBtn.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            let alert = UIAlertController(
                title: "删除独立直播源",
                message: "确定删除「\(currentLive.name)」？",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
                guard let self = self else { return }
                self.liveSourcesWalletDeck.putBackLiftedCard(animated: false)
                self.store.storage.deleteStandaloneLiveSource(id: currentLive.id)
                self.store.reloadConfig()
                if !currentLive.isPrivate {
                    self.store.scheduleAutoSyncIfEnabled(delaySeconds: 2.5)
                }
                self.reloadAllData()
            })
            self.present(alert, animated: true)
        }, for: .touchUpInside)
        stack.addArrangedSubview(delBtn)

        return stack
    }

    private func buildFloatingBundledLiveBody(for live: LiveSource, ownerName: String) -> UIView {
        let ownerSub = subscriptions.first(where: { $0.id == live.subscriptionId })

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .fill

        let card = UIView()
        card.backgroundColor = MarcoColors.cardSurface
        card.applyContinuousCorners(14)
        card.applyHairlineBorder(color: MarcoColors.hairlineBorder)

        let cardStack = UIStackView()
        cardStack.translatesAutoresizingMaskIntoConstraints = false
        cardStack.axis = .vertical
        cardStack.spacing = 8
        card.addSubview(cardStack)

        let ownerLabel = UILabel()
        ownerLabel.text = "所属订阅：\(ownerName)"
        ownerLabel.font = MarcoTypography.cardTitle
        ownerLabel.textColor = MarcoColors.primaryText

        let addrLabel = UILabel()
        addrLabel.text = live.url.isEmpty ? "此直播源以订阅内嵌形式提供" : live.url
        addrLabel.font = UIFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
        addrLabel.textColor = MarcoColors.secondaryText
        addrLabel.numberOfLines = 3
        addrLabel.lineBreakMode = .byTruncatingMiddle

        let tipLabel = UILabel()
        tipLabel.text = "订阅内置直播源随对应订阅自动更新与开关，如需独立停用或替换可在所属订阅卡片中操作。"
        tipLabel.font = MarcoTypography.caption
        tipLabel.textColor = MarcoColors.secondaryText
        tipLabel.numberOfLines = 0

        cardStack.addArrangedSubview(ownerLabel)
        cardStack.addArrangedSubview(addrLabel)
        cardStack.addArrangedSubview(tipLabel)

        NSLayoutConstraint.activate([
            cardStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            cardStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            cardStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            cardStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
        ])
        stack.addArrangedSubview(card)

        let statusBanner = UILabel()
        statusBanner.font = MarcoTypography.caption
        statusBanner.textColor = MarcoColors.success
        statusBanner.numberOfLines = 0
        statusBanner.isHidden = true
        stack.addArrangedSubview(statusBanner)

        if !live.url.isEmpty {
            let copyBtn = makeFloatingActionButton(title: "复制直播源地址", symbol: "doc.on.doc", style: .primary)
            copyBtn.addAction(UIAction { [weak self, weak statusBanner] _ in
                UIPasteboard.general.string = live.url
                MarcoHaptics.success()
                statusBanner?.text = "✓ 已复制直播源地址到剪贴板"
                statusBanner?.isHidden = false
                self?.liveSourcesWalletDeck.refreshFloatingCardLayout(animated: true)
            }, for: .touchUpInside)
            stack.addArrangedSubview(copyBtn)
        }

        if let sub = ownerSub {
            let manageOwnerBtn = makeFloatingActionButton(
                title: "管理所属订阅「\(sub.name)」",
                symbol: "rectangle.stack",
                style: .secondary
            )
            manageOwnerBtn.addAction(UIAction { [weak self] _ in
                guard let self = self else { return }
                MarcoHaptics.selection()
                self.liveSourcesWalletDeck.putBackLiftedCard(animated: false)
                self.syncWalletFloatingStageHost()
                if !self.subscriptionsWalletDeck.liftCard(withId: "sub_\(sub.id)", animated: true) {
                    self.presentSubscriptionDetailSheet(for: sub)
                }
            }, for: .touchUpInside)
            stack.addArrangedSubview(manageOwnerBtn)
        }

        return stack
    }

    // MARK: - Actions

    @objc private func openBatchSiteManagerTapped() {
        MarcoHaptics.selection()
        let picker = SitePickerViewController(store: store)
        if let nav = navigationController {
            nav.pushViewController(picker, animated: true)
        } else {
            SitePickerViewController.presentSheet(from: self, store: store)
        }
    }

    @objc private func openSpiderGatewayTapped() {
        MarcoHaptics.selection()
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

    @objc private func toggleSubscriptionsDeckTapped() {
        MarcoHaptics.selection()
        let next = !subscriptionsWalletDeck.isFanned
        subscriptionsWalletDeck.setFanned(next, animated: true)
        subscriptionsDeckToggleButton.setTitle(next ? "收起堆叠" : "展开卡包", for: .normal)
    }

    @objc private func toggleLiveDeckTapped() {
        MarcoHaptics.selection()
        let next = !liveSourcesWalletDeck.isFanned
        liveSourcesWalletDeck.setFanned(next, animated: true)
        liveDeckToggleButton.setTitle(next ? "收起堆叠" : "展开卡包", for: .normal)
    }

    @objc private func importSubscriptionTapped(_ sender: UIView) {
        MarcoHaptics.selection()
        let sheet = UIAlertController(
            title: "导入订阅源",
            message: store.isPrivacySpaceUnlocked ? "当前处于隐私空间，导入内容仅存于隐私空间内。" : "选择订阅源导入方式",
            preferredStyle: .actionSheet
        )
        anchorPopover(sheet.popoverPresentationController, to: sender)
        sheet.addAction(UIAlertAction(title: "添加远程 URL 订阅（支持多仓 / Base64）", style: .default) { [weak self] _ in
            self?.promptAddUrlSubscription()
        })
        sheet.addAction(UIAlertAction(title: "粘贴本地 JSON 文本配置", style: .default) { [weak self] _ in
            self?.promptAddJsonSubscription()
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(sheet, animated: true)
    }

    @objc private func addLiveSourceTapped(_ sender: UIView) {
        MarcoHaptics.selection()
        let sheet = UIAlertController(
            title: "添加直播源",
            message: store.isPrivacySpaceUnlocked ? "当前处于隐私空间，新增直播源仅存于隐私空间内。" : "支持远程 M3U / M3U8 / TXT 地址或本地文件导入",
            preferredStyle: .actionSheet
        )
        anchorPopover(sheet.popoverPresentationController, to: sender)
        sheet.addAction(UIAlertAction(title: "填写远程直播源地址（M3U / TXT）", style: .default) { [weak self] _ in
            self?.promptStandaloneLiveEditor(existing: nil)
        })
        sheet.addAction(UIAlertAction(title: "从本地文件导入（.m3u / .m3u8 / .txt）", style: .default) { [weak self] _ in
            self?.presentLocalLiveFilePicker()
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(sheet, animated: true)
    }

    // MARK: - Card Tap Detail Sheets

    private func presentSubscriptionDetailSheet(for sub: SubscriptionEntry) {
        let sheetVC = SubscriptionCardDetailSheetController(
            store: store,
            subscription: sub,
            onMutated: { [weak self] in
                self?.reloadAllData()
            }
        )
        MarcoModalPresenter.present(
            sheetVC,
            from: self,
            options: MarcoModalOptions(
                detents: [.medium, .large],
                preferredFormSheetSize: CGSize(width: 500, height: 500),
                prefersGrabberVisible: true,
                wrapInNavigationController: true
            )
        )
    }

    private func presentStandaloneLiveDetailSheet(for live: StandaloneLiveSource) {
        let sheetVC = LiveSourceCardDetailSheetController(
            store: store,
            mode: .standalone(live),
            onEditStandalone: { [weak self] target in
                self?.promptStandaloneLiveEditor(existing: target)
            },
            onMutated: { [weak self] in
                self?.reloadAllData()
            }
        )
        MarcoModalPresenter.present(
            sheetVC,
            from: self,
            options: MarcoModalOptions(
                detents: [.medium, .large],
                preferredFormSheetSize: CGSize(width: 480, height: 460),
                prefersGrabberVisible: true,
                wrapInNavigationController: true
            )
        )
    }

    private func presentBundledLiveDetailSheet(for live: LiveSource, ownerName: String) {
        let ownerSub = subscriptions.first(where: { $0.id == live.subscriptionId })
        let sheetVC = LiveSourceCardDetailSheetController(
            store: store,
            mode: .bundled(live, ownerName: ownerName, ownerSubscription: ownerSub),
            onEditStandalone: nil,
            onOpenOwnerSubscription: { [weak self] sub in
                self?.presentSubscriptionDetailSheet(for: sub)
            },
            onMutated: { [weak self] in
                self?.reloadAllData()
            }
        )
        MarcoModalPresenter.present(
            sheetVC,
            from: self,
            options: MarcoModalOptions(
                detents: [.medium],
                preferredFormSheetSize: CGSize(width: 480, height: 400),
                prefersGrabberVisible: true,
                wrapInNavigationController: true
            )
        )
    }

    // MARK: - Subscription Import Prompts

    private func promptAddUrlSubscription() {
        let suggested = store.suggestedSubscriptionGroups().prefix(5).joined(separator: " / ")
        let defaultGroup = store.isPrivacySpaceUnlocked ? "隐私分组" : "默认分组"
        let baseMessage = "输入订阅 URL（支持单仓、多仓 /dc、CatPaw 与 Base64 配置）。\n已有/常用分组：\(suggested)"
        let message = store.isPrivacySpaceUnlocked
            ? "当前处于隐私空间 · 新增片源仅保存在隐私空间内，退出后自动隐藏且绝不云同步。\n\n\(baseMessage)"
            : baseMessage
        let alert = UIAlertController(
            title: "添加远程订阅源",
            message: message,
            preferredStyle: .alert
        )
        alert.addTextField { $0.placeholder = "名称（选填）" }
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
            Task { [weak self] in
                guard let self = self else { return }
                do {
                    let saved = try await self.store.addSubscriptionFromUrl(
                        url,
                        name: name,
                        group: resolvedGroup,
                        isPrivate: self.store.isPrivacySpaceUnlocked
                    )
                    self.reloadAllData()
                    if !saved.depots.isEmpty {
                        let active = saved.activeDepotName.isEmpty ? "默认仓" : saved.activeDepotName
                        self.showMessage(
                            title: "多仓导入成功",
                            message: "分组：\(saved.group)\n已解析 \(saved.depots.count) 个子仓库，当前默认：\(active)（\(saved.siteCount) 站点 / \(saved.liveCount) 直播）。"
                        )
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
            ? "当前处于隐私空间 · 新增片源仅保存在隐私空间内，退出后自动隐藏且绝不云同步。\n\n\(baseMessage)"
            : baseMessage
        let alert = UIAlertController(title: "导入本地 JSON 配置", message: message, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "订阅名称" }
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
            Task { [weak self] in
                guard let self = self else { return }
                do {
                    let saved = try await self.store.addSubscriptionFromRawInput(
                        raw,
                        name: name,
                        group: resolvedGroup,
                        isPrivate: self.store.isPrivacySpaceUnlocked
                    )
                    self.reloadAllData()
                    if !saved.depots.isEmpty {
                        let active = saved.activeDepotName.isEmpty ? "默认仓" : saved.activeDepotName
                        self.showMessage(title: "多仓导入成功", message: "分组：\(saved.group)\n已解析 \(saved.depots.count) 个子仓库，当前默认：\(active)。")
                    }
                } catch {
                    self.showMessage(title: "解析失败", message: error.localizedDescription)
                }
            }
        })
        present(alert, animated: true)
    }

    // MARK: - Live Source Editor & Local Document Picker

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
            self.reloadAllData()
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
                self.reloadAllData()
            } else {
                MarcoHaptics.error()
                self.showMessage(
                    title: "读取直播文件失败",
                    message: loaded.lastError?.localizedDescription ?? "所选文件为空或无法读取，请选择有效的 .m3u / .m3u8 / .txt 文件。"
                )
            }
        }
    }

    private func anchorPopover(_ popover: UIPopoverPresentationController?, to sourceView: UIView?) {
        guard let popover = popover else { return }
        let anchor = sourceView ?? view
        popover.sourceView = anchor
        popover.sourceRect = anchor?.bounds ?? CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        popover.permittedArrowDirections = [.up, .down]
    }

    private func showMessage(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好的", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - Quick Action Visual Tile (片源与线路 / 蜘蛛网关)

private final class SourcesQuickActionTileView: UIControl {
    private let cardSurface = UIView()
    private let iconBadge = UIView()
    private let iconView = UIImageView()
    private let statusPill = UILabel()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let chevronView = UIImageView()

    override init(frame: CGRect) {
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

        cardSurface.translatesAutoresizingMaskIntoConstraints = false
        cardSurface.isUserInteractionEnabled = false
        cardSurface.backgroundColor = MarcoColors.cardSurface
        cardSurface.applyContinuousCorners(MarcoRadii.card)
        cardSurface.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        addSubview(cardSurface)

        iconBadge.translatesAutoresizingMaskIntoConstraints = false
        iconBadge.applyContinuousCorners(10)
        cardSurface.addSubview(iconBadge)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconBadge.addSubview(iconView)

        statusPill.translatesAutoresizingMaskIntoConstraints = false
        statusPill.font = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        statusPill.textAlignment = .center
        statusPill.applyContinuousCorners(8)
        statusPill.setContentHuggingPriority(.required, for: .horizontal)
        cardSurface.addSubview(statusPill)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 14.5, weight: .semibold)
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 1
        cardSurface.addSubview(titleLabel)

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = MarcoTypography.caption
        subtitleLabel.textColor = MarcoColors.secondaryText
        subtitleLabel.numberOfLines = 1
        subtitleLabel.lineBreakMode = .byTruncatingMiddle
        cardSurface.addSubview(subtitleLabel)

        chevronView.translatesAutoresizingMaskIntoConstraints = false
        chevronView.contentMode = .scaleAspectFit
        chevronView.image = MarcoSymbols.image(
            "chevron.right",
            pointSize: 11,
            weight: .semibold,
            hierarchicalColor: MarcoColors.tertiaryText
        )
        cardSurface.addSubview(chevronView)

        NSLayoutConstraint.activate([
            cardSurface.topAnchor.constraint(equalTo: topAnchor),
            cardSurface.leadingAnchor.constraint(equalTo: leadingAnchor),
            cardSurface.trailingAnchor.constraint(equalTo: trailingAnchor),
            cardSurface.bottomAnchor.constraint(equalTo: bottomAnchor),

            iconBadge.topAnchor.constraint(equalTo: cardSurface.topAnchor, constant: 12),
            iconBadge.leadingAnchor.constraint(equalTo: cardSurface.leadingAnchor, constant: 12),
            iconBadge.widthAnchor.constraint(equalToConstant: 32),
            iconBadge.heightAnchor.constraint(equalToConstant: 32),

            iconView.centerXAnchor.constraint(equalTo: iconBadge.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBadge.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 16),
            iconView.heightAnchor.constraint(equalToConstant: 16),

            statusPill.centerYAnchor.constraint(equalTo: iconBadge.centerYAnchor),
            statusPill.trailingAnchor.constraint(equalTo: cardSurface.trailingAnchor, constant: -12),
            statusPill.heightAnchor.constraint(equalToConstant: 20),

            titleLabel.topAnchor.constraint(equalTo: iconBadge.bottomAnchor, constant: 10),
            titleLabel.leadingAnchor.constraint(equalTo: cardSurface.leadingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevronView.leadingAnchor, constant: -6),

            chevronView.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            chevronView.trailingAnchor.constraint(equalTo: cardSurface.trailingAnchor, constant: -12),
            chevronView.widthAnchor.constraint(equalToConstant: 10),
            chevronView.heightAnchor.constraint(equalToConstant: 10),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            subtitleLabel.leadingAnchor.constraint(equalTo: cardSurface.leadingAnchor, constant: 12),
            subtitleLabel.trailingAnchor.constraint(equalTo: cardSurface.trailingAnchor, constant: -12),
            subtitleLabel.bottomAnchor.constraint(equalTo: cardSurface.bottomAnchor, constant: -12),
        ])
    }

    func configure(
        symbol: String,
        tint: UIColor,
        title: String,
        subtitle: String,
        statusText: String,
        statusColor: UIColor
    ) {
        iconBadge.backgroundColor = tint.withAlphaComponent(0.15)
        iconView.image = MarcoSymbols.image(symbol, pointSize: 15, weight: .semibold, hierarchicalColor: tint)
        titleLabel.text = title
        subtitleLabel.text = subtitle
        statusPill.text = "  \(statusText)  "
        statusPill.textColor = statusColor
        statusPill.backgroundColor = statusColor.withAlphaComponent(0.14)
    }

    func refreshBorderForTraitChange() {
        cardSurface.applyHairlineBorder(color: MarcoColors.hairlineBorder)
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.16, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.975, y: 0.975) : .identity
                self.cardSurface.alpha = self.isHighlighted ? 0.88 : 1.0
            }
        }
    }
}

// MARK: - Built-in Runtime Graphic Mini-Card

private struct SourcesRuntimeCardSpec {
    let id: String
    let name: String
    let role: String
    let symbol: String
    let tint: UIColor
    let isReady: Bool
    let statusText: String
    let detailNote: String
}

private final class SourcesRuntimeMiniCardView: UIControl {
    var onTap: (() -> Void)?

    private let surface = UIView()
    private let iconBadge = UIView()
    private let iconView = UIImageView()
    private let statusDot = UIView()
    private let statusLabel = UILabel()
    private let nameLabel = UILabel()
    private let roleLabel = UILabel()

    override init(frame: CGRect) {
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

        surface.translatesAutoresizingMaskIntoConstraints = false
        surface.isUserInteractionEnabled = false
        surface.backgroundColor = MarcoColors.subtleFill
        surface.applyContinuousCorners(14)
        surface.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        addSubview(surface)

        iconBadge.translatesAutoresizingMaskIntoConstraints = false
        iconBadge.applyContinuousCorners(9)
        surface.addSubview(iconBadge)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconBadge.addSubview(iconView)

        statusDot.translatesAutoresizingMaskIntoConstraints = false
        statusDot.layer.cornerRadius = 3.5
        surface.addSubview(statusDot)

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        statusLabel.setContentHuggingPriority(.required, for: .horizontal)
        surface.addSubview(statusLabel)

        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .bold)
        nameLabel.textColor = MarcoColors.primaryText
        nameLabel.numberOfLines = 1
        surface.addSubview(nameLabel)

        roleLabel.translatesAutoresizingMaskIntoConstraints = false
        roleLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .regular)
        roleLabel.textColor = MarcoColors.secondaryText
        roleLabel.numberOfLines = 1
        roleLabel.lineBreakMode = .byTruncatingTail
        surface.addSubview(roleLabel)

        NSLayoutConstraint.activate([
            surface.topAnchor.constraint(equalTo: topAnchor),
            surface.leadingAnchor.constraint(equalTo: leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: trailingAnchor),
            surface.bottomAnchor.constraint(equalTo: bottomAnchor),

            iconBadge.topAnchor.constraint(equalTo: surface.topAnchor, constant: 10),
            iconBadge.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: 10),
            iconBadge.widthAnchor.constraint(equalToConstant: 28),
            iconBadge.heightAnchor.constraint(equalToConstant: 28),

            iconView.centerXAnchor.constraint(equalTo: iconBadge.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBadge.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 14),
            iconView.heightAnchor.constraint(equalToConstant: 14),

            statusLabel.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -10),
            statusLabel.centerYAnchor.constraint(equalTo: iconBadge.centerYAnchor),

            statusDot.trailingAnchor.constraint(equalTo: statusLabel.leadingAnchor, constant: -5),
            statusDot.centerYAnchor.constraint(equalTo: statusLabel.centerYAnchor),
            statusDot.widthAnchor.constraint(equalToConstant: 7),
            statusDot.heightAnchor.constraint(equalToConstant: 7),

            nameLabel.topAnchor.constraint(equalTo: iconBadge.bottomAnchor, constant: 9),
            nameLabel.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: 10),
            nameLabel.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -10),

            roleLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),
            roleLabel.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: 10),
            roleLabel.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -10),
            roleLabel.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -10),
        ])

        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
    }

    func configure(with spec: SourcesRuntimeCardSpec) {
        iconBadge.backgroundColor = spec.tint.withAlphaComponent(0.16)
        iconView.image = MarcoSymbols.image(spec.symbol, pointSize: 13.5, weight: .semibold, hierarchicalColor: spec.tint)
        statusDot.backgroundColor = spec.isReady ? MarcoColors.success : MarcoColors.secondaryText
        statusLabel.text = spec.statusText
        statusLabel.textColor = spec.isReady ? MarcoColors.success : MarcoColors.secondaryText
        nameLabel.text = spec.name
        roleLabel.text = spec.role
    }

    func refreshBorderForTraitChange() {
        surface.applyHairlineBorder(color: MarcoColors.hairlineBorder)
    }

    @objc private func handleTap() {
        onTap?()
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.14) {
                self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.97, y: 0.97) : .identity
            }
        }
    }
}

// MARK: - Subscription Card Tap Detail Modal Sheet

private final class SubscriptionCardDetailSheetController: UIViewController {
    private let store: AppStateStore
    private var subscription: SubscriptionEntry
    private let onMutated: () -> Void

    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let enableSwitch = UISwitch()
    private let statusBanner = UILabel()
    private let refreshButton = UIButton(type: .system)
    private let refreshSpinner = UIActivityIndicatorView(style: .medium)

    init(
        store: AppStateStore,
        subscription: SubscriptionEntry,
        onMutated: @escaping () -> Void
    ) {
        self.store = store
        self.subscription = subscription
        self.onMutated = onMutated
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = subscription.name.isEmpty ? "订阅详情" : subscription.name
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = MarcoColors.canvasBackground

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "完成",
            style: .done,
            target: self,
            action: #selector(closeTapped)
        )

        setupContent()
    }

    private func setupContent() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 14
        scrollView.addSubview(stack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
        ])

        // 1. Visual summary card
        let infoCard = UIView()
        infoCard.backgroundColor = MarcoColors.cardSurface
        infoCard.applyContinuousCorners(MarcoRadii.card)
        infoCard.applyHairlineBorder(color: MarcoColors.hairlineBorder)

        let infoStack = UIStackView()
        infoStack.translatesAutoresizingMaskIntoConstraints = false
        infoStack.axis = .vertical
        infoStack.spacing = 8
        infoCard.addSubview(infoStack)

        let metricRow = UIStackView()
        metricRow.axis = .horizontal
        metricRow.spacing = 8
        metricRow.distribution = .fillEqually
        metricRow.addArrangedSubview(makeMiniStatTile(value: "\(subscription.siteCount)", label: "影视站点"))
        metricRow.addArrangedSubview(makeMiniStatTile(value: "\(subscription.liveCount)", label: "内置直播"))
        metricRow.addArrangedSubview(makeMiniStatTile(
            value: subscription.depots.isEmpty ? "单仓" : "\(subscription.depots.count) 仓",
            label: subscription.activeDepotName.isEmpty ? "仓库模式" : subscription.activeDepotName
        ))

        let urlLabel = UILabel()
        let displayUrl = !subscription.warehouseUrl.isEmpty
            ? subscription.warehouseUrl
            : (subscription.url.isEmpty ? "本地 JSON 文本导入" : subscription.url)
        urlLabel.text = displayUrl
        urlLabel.font = UIFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
        urlLabel.textColor = MarcoColors.secondaryText
        urlLabel.numberOfLines = 2
        urlLabel.lineBreakMode = .byTruncatingMiddle

        let toggleRow = UIStackView()
        toggleRow.axis = .horizontal
        toggleRow.alignment = .center
        toggleRow.spacing = 10

        let toggleTitle = UILabel()
        toggleTitle.text = "启用此订阅源"
        toggleTitle.font = MarcoTypography.cardTitle
        toggleTitle.textColor = MarcoColors.primaryText

        enableSwitch.isOn = subscription.enabled
        enableSwitch.onTintColor = MarcoColors.accentTint
        enableSwitch.addTarget(self, action: #selector(toggleEnabledChanged(_:)), for: .valueChanged)

        toggleRow.addArrangedSubview(toggleTitle)
        toggleRow.addArrangedSubview(enableSwitch)

        infoStack.addArrangedSubview(metricRow)
        infoStack.addArrangedSubview(urlLabel)
        infoStack.addArrangedSubview(toggleRow)

        NSLayoutConstraint.activate([
            infoStack.topAnchor.constraint(equalTo: infoCard.topAnchor, constant: 14),
            infoStack.leadingAnchor.constraint(equalTo: infoCard.leadingAnchor, constant: 14),
            infoStack.trailingAnchor.constraint(equalTo: infoCard.trailingAnchor, constant: -14),
            infoStack.bottomAnchor.constraint(equalTo: infoCard.bottomAnchor, constant: -14),
        ])
        stack.addArrangedSubview(infoCard)

        statusBanner.font = MarcoTypography.caption
        statusBanner.textColor = MarcoColors.success
        statusBanner.numberOfLines = 0
        statusBanner.isHidden = true
        stack.addArrangedSubview(statusBanner)

        // 2. Action Buttons
        if !subscription.depots.isEmpty {
            let depotBtn = makeActionButton(
                title: "切换 / 合并子仓库（共 \(subscription.depots.count) 个）",
                symbol: "shippingbox.fill",
                style: .primary
            )
            depotBtn.addTarget(self, action: #selector(openDepotPickerTapped), for: .touchUpInside)
            stack.addArrangedSubview(depotBtn)
        }

        let hasRemoteUrl = !subscription.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !subscription.warehouseUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        if hasRemoteUrl {
            configureActionButton(
                refreshButton,
                title: "立即刷新更新订阅",
                symbol: "arrow.clockwise",
                style: subscription.depots.isEmpty ? .primary : .secondary
            )
            refreshButton.addTarget(self, action: #selector(refreshTapped), for: .touchUpInside)

            refreshSpinner.translatesAutoresizingMaskIntoConstraints = false
            refreshSpinner.hidesWhenStopped = true
            refreshButton.addSubview(refreshSpinner)
            NSLayoutConstraint.activate([
                refreshSpinner.trailingAnchor.constraint(equalTo: refreshButton.trailingAnchor, constant: -14),
                refreshSpinner.centerYAnchor.constraint(equalTo: refreshButton.centerYAnchor),
            ])
            stack.addArrangedSubview(refreshButton)

            let copyBtn = makeActionButton(title: "复制订阅地址", symbol: "doc.on.doc", style: .secondary)
            copyBtn.addTarget(self, action: #selector(copyUrlTapped), for: .touchUpInside)
            stack.addArrangedSubview(copyBtn)
        }

        let remarkBtn = makeActionButton(title: "修改备注名称", symbol: "pencil", style: .secondary)
        remarkBtn.accessibilityIdentifier = "marco.settings.sources.sub_detail.edit_remark"
        remarkBtn.addTarget(self, action: #selector(editRemarkTapped), for: .touchUpInside)
        stack.addArrangedSubview(remarkBtn)

        let currentGroup = subscription.group.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (subscription.isEffectivelyPrivate ? "隐私分组" : "默认分组")
            : subscription.group.trimmingCharacters(in: .whitespacesAndNewlines)
        let groupBtn = makeActionButton(title: "修改所属分组（\(currentGroup)）", symbol: "folder.fill", style: .secondary)
        groupBtn.accessibilityIdentifier = "marco.settings.sources.sub_detail.edit_group"
        groupBtn.addTarget(self, action: #selector(editGroupTapped), for: .touchUpInside)
        stack.addArrangedSubview(groupBtn)

        let deleteBtn = makeActionButton(title: "删除此订阅源", symbol: "trash", style: .destructive)
        deleteBtn.addTarget(self, action: #selector(deleteTapped), for: .touchUpInside)
        stack.addArrangedSubview(deleteBtn)
    }

    @objc private func editRemarkTapped() {
        MarcoHaptics.selection()
        let alert = UIAlertController(
            title: "修改订阅备注名称",
            message: "自定义此订阅源的展示备注名称（仅用于本机识别）。",
            preferredStyle: .alert
        )
        alert.addTextField { [weak self] tf in
            tf.placeholder = "例如：主用4K源、网盘合集"
            tf.text = self?.subscription.name
            tf.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self = self else { return }
            let raw = (alert?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty else { return }
            self.store.updateSubscriptionName(raw, for: self.subscription.id)
            self.subscription.name = raw
            self.navigationItem.title = raw
            MarcoHaptics.success()
            self.statusBanner.text = "✓ 已修改备注为「\(raw)」"
            self.statusBanner.textColor = MarcoColors.success
            self.statusBanner.isHidden = false
            self.onMutated()
        })
        present(alert, animated: true)
    }

    @objc private func editGroupTapped() {
        MarcoHaptics.selection()
        let suggested = store.suggestedSubscriptionGroups().prefix(6).joined(separator: " / ")
        let defaultGroup = subscription.isEffectivelyPrivate ? "隐私分组" : "默认分组"
        let alert = UIAlertController(
            title: "修改订阅所属分组",
            message: "输入新的分组名称（留空则归入「\(defaultGroup)」）。\n常用分组：\(suggested)",
            preferredStyle: .alert
        )
        alert.addTextField { [weak self] tf in
            tf.placeholder = "例如：4K片源、网盘源、动漫番剧"
            tf.text = self?.subscription.group
            tf.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self = self else { return }
            let raw = (alert?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let resolved = raw.isEmpty ? defaultGroup : raw
            self.store.updateSubscriptionGroup(resolved, for: self.subscription.id)
            self.subscription.group = resolved
            self.statusBanner.text = "✓ 已切换分组为「\(resolved)」"
            self.statusBanner.textColor = MarcoColors.success
            self.statusBanner.isHidden = false
            self.onMutated()
        })
        present(alert, animated: true)
    }

    private func makeMiniStatTile(value: String, label: String) -> UIView {
        let box = UIView()
        box.backgroundColor = MarcoColors.subtleFill
        box.applyContinuousCorners(11)

        let v = UIStackView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.axis = .vertical
        v.alignment = .center
        v.spacing = 2
        box.addSubview(v)

        let valLbl = UILabel()
        valLbl.text = value
        valLbl.font = MarcoTypography.monospacedDigits(size: 16, weight: .bold)
        valLbl.textColor = MarcoColors.primaryText

        let capLbl = UILabel()
        capLbl.text = label
        capLbl.font = UIFont.systemFont(ofSize: 11, weight: .medium)
        capLbl.textColor = MarcoColors.secondaryText
        capLbl.lineBreakMode = .byTruncatingTail

        v.addArrangedSubview(valLbl)
        v.addArrangedSubview(capLbl)

        NSLayoutConstraint.activate([
            v.topAnchor.constraint(equalTo: box.topAnchor, constant: 9),
            v.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 6),
            v.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -6),
            v.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -9),
        ])
        return box
    }

    private enum ActionButtonStyle { case primary, secondary, destructive }

    private func makeActionButton(title: String, symbol: String, style: ActionButtonStyle) -> UIButton {
        let btn = UIButton(type: .system)
        configureActionButton(btn, title: title, symbol: symbol, style: style)
        return btn
    }

    private func configureActionButton(_ btn: UIButton, title: String, symbol: String, style: ActionButtonStyle) {
        let fg: UIColor
        let bg: UIColor
        switch style {
        case .primary:
            fg = .white
            bg = MarcoColors.accentTint
        case .secondary:
            fg = MarcoColors.primaryText
            bg = MarcoColors.cardSurface
        case .destructive:
            fg = MarcoColors.destructive
            bg = MarcoColors.destructive.withAlphaComponent(0.11)
        }
        btn.setTitle(" \(title)", for: .normal)
        btn.setTitleColor(fg, for: .normal)
        btn.tintColor = fg
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 14.5, weight: .semibold)
        btn.setImage(MarcoSymbols.image(symbol, pointSize: 14, weight: .semibold, hierarchicalColor: fg), for: .normal)
        btn.backgroundColor = bg
        btn.applyContinuousCorners(12)
        if style == .secondary {
            btn.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        }
        btn.heightAnchor.constraint(equalToConstant: 44).isActive = true
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }

    @objc private func toggleEnabledChanged(_ sender: UISwitch) {
        MarcoHaptics.selection()
        var all = store.storage.subscriptions()
        if let idx = all.firstIndex(where: { $0.id == subscription.id }) {
            all[idx].enabled = sender.isOn
            subscription.enabled = sender.isOn
            store.storage.saveSubscriptions(all)
            store.reloadConfig()
            if !subscription.isEffectivelyPrivate {
                store.scheduleAutoSyncIfEnabled(delaySeconds: 2.5)
            }
            onMutated()
        }
    }

    @objc private func openDepotPickerTapped() {
        MarcoHaptics.selection()
        let picker = MultiDepotPickerViewController(subscription: subscription) { [weak self] _ in
            guard let self = self else { return }
            self.onMutated()
        }
        if let nav = navigationController {
            nav.pushViewController(picker, animated: true)
        } else {
            MultiDepotPickerViewController.presentSheet(from: self, subscription: subscription) { [weak self] _ in
                self?.onMutated()
            }
        }
    }

    @objc private func refreshTapped() {
        MarcoHaptics.selection()
        refreshButton.isEnabled = false
        refreshSpinner.startAnimating()
        let target = subscription
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            defer {
                self.refreshButton.isEnabled = true
                self.refreshSpinner.stopAnimating()
            }
            do {
                let updated = try await self.store.refreshSubscription(target)
                self.subscription = updated
                MarcoHaptics.success()
                self.statusBanner.textColor = MarcoColors.success
                self.statusBanner.text = "已刷新：\(updated.siteCount) 个站点 / \(updated.liveCount) 个直播源"
                self.statusBanner.isHidden = false
                self.onMutated()
            } catch {
                MarcoHaptics.error()
                self.statusBanner.textColor = MarcoColors.destructive
                self.statusBanner.text = "刷新失败：\(error.localizedDescription)"
                self.statusBanner.isHidden = false
            }
        }
    }

    @objc private func copyUrlTapped() {
        let value = !subscription.warehouseUrl.isEmpty ? subscription.warehouseUrl : subscription.url
        guard !value.isEmpty else { return }
        UIPasteboard.general.string = value
        MarcoHaptics.success()
        statusBanner.textColor = MarcoColors.success
        statusBanner.text = "已复制订阅地址到剪贴板"
        statusBanner.isHidden = false
    }

    @objc private func deleteTapped() {
        let alert = UIAlertController(
            title: "删除订阅源",
            message: "确定删除「\(subscription.name)」及其包含的站点配置？",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            self.store.storage.removeSubscription(id: self.subscription.id)
            self.store.reloadConfig()
            if !self.subscription.isEffectivelyPrivate {
                self.store.scheduleAutoSyncIfEnabled(delaySeconds: 2.5)
            }
            self.onMutated()
            self.dismiss(animated: true)
        })
        present(alert, animated: true)
    }
}

// MARK: - Live Source Card Tap Detail Modal Sheet

private final class LiveSourceCardDetailSheetController: UIViewController {
    enum Mode {
        case standalone(StandaloneLiveSource)
        case bundled(LiveSource, ownerName: String, ownerSubscription: SubscriptionEntry?)
    }

    private let store: AppStateStore
    private var mode: Mode
    private let onEditStandalone: ((StandaloneLiveSource) -> Void)?
    private let onOpenOwnerSubscription: ((SubscriptionEntry) -> Void)?
    private let onMutated: () -> Void

    private let statusBanner = UILabel()

    init(
        store: AppStateStore,
        mode: Mode,
        onEditStandalone: ((StandaloneLiveSource) -> Void)? = nil,
        onOpenOwnerSubscription: ((SubscriptionEntry) -> Void)? = nil,
        onMutated: @escaping () -> Void
    ) {
        self.store = store
        self.mode = mode
        self.onEditStandalone = onEditStandalone
        self.onOpenOwnerSubscription = onOpenOwnerSubscription
        self.onMutated = onMutated
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        switch mode {
        case .standalone(let src):
            navigationItem.title = src.name.isEmpty ? "独立直播源" : src.name
        case .bundled(let src, _, _):
            navigationItem.title = src.name.isEmpty ? "订阅直播源" : src.name
        }
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = MarcoColors.canvasBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "完成",
            style: .done,
            target: self,
            action: #selector(closeTapped)
        )
        setupUI()
    }

    private func setupUI() {
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)

        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 14
        scroll.addSubview(stack)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            scroll.contentLayoutGuide.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),

            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
        ])

        let card = UIView()
        card.backgroundColor = MarcoColors.cardSurface
        card.applyContinuousCorners(MarcoRadii.card)
        card.applyHairlineBorder(color: MarcoColors.hairlineBorder)

        let cardStack = UIStackView()
        cardStack.translatesAutoresizingMaskIntoConstraints = false
        cardStack.axis = .vertical
        cardStack.spacing = 10
        card.addSubview(cardStack)

        NSLayoutConstraint.activate([
            cardStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            cardStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            cardStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            cardStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14),
        ])

        switch mode {
        case .standalone(let src):
            let typeLabel = UILabel()
            typeLabel.text = src.url.isEmpty ? "来源类型：本地文件导入（M3U / TXT）" : "来源类型：独立远程直播源"
            typeLabel.font = MarcoTypography.cardTitle
            typeLabel.textColor = MarcoColors.primaryText

            let addrLabel = UILabel()
            addrLabel.text = src.url.isEmpty ? "内联直播列表（约 \(max(1, src.inlineContent.count / 1024)) KB）" : src.url
            addrLabel.font = UIFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
            addrLabel.textColor = MarcoColors.secondaryText
            addrLabel.numberOfLines = 3
            addrLabel.lineBreakMode = .byTruncatingMiddle

            let toggleRow = UIStackView()
            toggleRow.axis = .horizontal
            toggleRow.alignment = .center
            let toggleLbl = UILabel()
            toggleLbl.text = "在直播频道中启用"
            toggleLbl.font = MarcoTypography.body
            toggleLbl.textColor = MarcoColors.primaryText
            let sw = UISwitch()
            sw.isOn = src.enabled
            sw.onTintColor = MarcoColors.accentTint
            sw.addAction(UIAction { [weak self, weak sw] _ in
                guard let self = self, let sw = sw else { return }
                MarcoHaptics.selection()
                var updated = src
                updated.enabled = sw.isOn
                updated.updatedAt = Int64(Date().timeIntervalSince1970 * 1000)
                self.mode = .standalone(updated)
                self.store.storage.upsertStandaloneLiveSource(updated)
                self.store.reloadConfig()
                self.onMutated()
            }, for: .valueChanged)
            toggleRow.addArrangedSubview(toggleLbl)
            toggleRow.addArrangedSubview(sw)

            cardStack.addArrangedSubview(typeLabel)
            cardStack.addArrangedSubview(addrLabel)
            if !src.logoTemplate.isEmpty {
                let logoLbl = UILabel()
                logoLbl.text = "台标模板：\(src.logoTemplate)"
                logoLbl.font = MarcoTypography.caption
                logoLbl.textColor = MarcoColors.secondaryText
                logoLbl.numberOfLines = 2
                cardStack.addArrangedSubview(logoLbl)
            }
            cardStack.addArrangedSubview(toggleRow)
            stack.addArrangedSubview(card)

            statusBanner.font = MarcoTypography.caption
            statusBanner.textColor = MarcoColors.success
            statusBanner.isHidden = true
            stack.addArrangedSubview(statusBanner)

            let editBtn = makeSheetButton(title: "编辑名称 / 地址 / 台标模板", symbol: "pencil", bg: MarcoColors.accentTint, fg: .white)
            editBtn.addTarget(self, action: #selector(editStandaloneTapped), for: .touchUpInside)
            stack.addArrangedSubview(editBtn)

            if !src.url.isEmpty {
                let copyBtn = makeSheetButton(title: "复制直播源地址", symbol: "doc.on.doc", bg: MarcoColors.cardSurface, fg: MarcoColors.primaryText, border: true)
                copyBtn.addTarget(self, action: #selector(copyUrlTapped), for: .touchUpInside)
                stack.addArrangedSubview(copyBtn)
            }

            let delBtn = makeSheetButton(
                title: "删除独立直播源",
                symbol: "trash",
                bg: MarcoColors.destructive.withAlphaComponent(0.11),
                fg: MarcoColors.destructive
            )
            delBtn.addTarget(self, action: #selector(deleteStandaloneTapped), for: .touchUpInside)
            stack.addArrangedSubview(delBtn)

        case .bundled(let src, let ownerName, let ownerSub):
            let ownerLabel = UILabel()
            ownerLabel.text = "所属订阅：\(ownerName)"
            ownerLabel.font = MarcoTypography.cardTitle
            ownerLabel.textColor = MarcoColors.primaryText

            let addrLabel = UILabel()
            addrLabel.text = src.url.isEmpty ? "此直播源以订阅内嵌形式提供" : src.url
            addrLabel.font = UIFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
            addrLabel.textColor = MarcoColors.secondaryText
            addrLabel.numberOfLines = 3
            addrLabel.lineBreakMode = .byTruncatingMiddle

            let tipLabel = UILabel()
            tipLabel.text = "订阅内置直播源随对应订阅自动更新与开关，如需独立停用或替换可在所属订阅中操作。"
            tipLabel.font = MarcoTypography.caption
            tipLabel.textColor = MarcoColors.secondaryText
            tipLabel.numberOfLines = 0

            cardStack.addArrangedSubview(ownerLabel)
            cardStack.addArrangedSubview(addrLabel)
            cardStack.addArrangedSubview(tipLabel)
            stack.addArrangedSubview(card)

            statusBanner.font = MarcoTypography.caption
            statusBanner.textColor = MarcoColors.success
            statusBanner.isHidden = true
            stack.addArrangedSubview(statusBanner)

            if !src.url.isEmpty {
                let copyBtn = makeSheetButton(title: "复制直播源地址", symbol: "doc.on.doc", bg: MarcoColors.accentTint, fg: .white)
                copyBtn.addTarget(self, action: #selector(copyUrlTapped), for: .touchUpInside)
                stack.addArrangedSubview(copyBtn)
            }

            if let sub = ownerSub {
                let manageOwnerBtn = makeSheetButton(
                    title: "管理所属订阅「\(sub.name)」",
                    symbol: "rectangle.stack",
                    bg: MarcoColors.cardSurface,
                    fg: MarcoColors.primaryText,
                    border: true
                )
                manageOwnerBtn.addTarget(self, action: #selector(openOwnerSubTapped), for: .touchUpInside)
                stack.addArrangedSubview(manageOwnerBtn)
            }
        }
    }

    private func makeSheetButton(title: String, symbol: String, bg: UIColor, fg: UIColor, border: Bool = false) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(" \(title)", for: .normal)
        btn.setTitleColor(fg, for: .normal)
        btn.tintColor = fg
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 14.5, weight: .semibold)
        btn.setImage(MarcoSymbols.image(symbol, pointSize: 14, weight: .semibold, hierarchicalColor: fg), for: .normal)
        btn.backgroundColor = bg
        btn.applyContinuousCorners(12)
        if border {
            btn.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        }
        btn.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return btn
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }

    @objc private func editStandaloneTapped() {
        guard case .standalone(let src) = mode else { return }
        dismiss(animated: true) { [onEditStandalone] in
            onEditStandalone?(src)
        }
    }

    @objc private func openOwnerSubTapped() {
        guard case .bundled(_, _, let sub?) = mode else { return }
        dismiss(animated: true) { [onOpenOwnerSubscription] in
            onOpenOwnerSubscription?(sub)
        }
    }

    @objc private func copyUrlTapped() {
        let url: String
        switch mode {
        case .standalone(let src): url = src.url
        case .bundled(let src, _, _): url = src.url
        }
        guard !url.isEmpty else { return }
        UIPasteboard.general.string = url
        MarcoHaptics.success()
        statusBanner.text = "已复制直播源地址到剪贴板"
        statusBanner.isHidden = false
    }

    @objc private func deleteStandaloneTapped() {
        guard case .standalone(let src) = mode else { return }
        let alert = UIAlertController(
            title: "删除独立直播源",
            message: "确定删除「\(src.name)」？",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            self.store.storage.deleteStandaloneLiveSource(id: src.id)
            self.store.reloadConfig()
            if !src.isPrivate {
                self.store.scheduleAutoSyncIfEnabled(delaySeconds: 2.5)
            }
            self.onMutated()
            self.dismiss(animated: true)
        })
        present(alert, animated: true)
    }
}

// MARK: - Dedicated Spider Gateway Configuration Subpage

/// Dedicated subpage for configuring BYO Spider Gateway (Android JAR proxy forwarding),
/// opened from the single Spider Gateway entry tile in `SourcesSettingsViewController`.
public final class SpiderGatewaySettingsViewController: MarcoBaseSettingsTableController {
    private var gatewayHealthNote: String = "点击检测与自建蜘蛛网关的连通性及延迟"
    private var isCheckingGateway = false

    public init(store: AppStateStore = .shared) {
        super.init(pageTitle: "蜘蛛网关配置", store: store)
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tableView.reloadData()
    }

    public override func numberOfSections(in tableView: UITableView) -> Int { 3 }

    public override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return "网关转发开关"
        case 1: return "节点地址与鉴权信息"
        case 2: return "连通性诊断"
        default: return nil
        }
    }

    public override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch section {
        case 0:
            return "开启后，订阅中的 Android JAR 类型片源将自动转发至您自建的蜘蛛网关节点执行解析。"
        case 1:
            return "鉴权密钥 Token 会加密保存在 iOS 钥匙串中，不以明文暴露。"
        default:
            return nil
        }
    }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return 1
        case 1: return 3
        case 2: return 1
        default: return 0
        }
    }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let gw = store.storage.spiderGatewayConfig()
        switch indexPath.section {
        case 0:
            let cell = makeToggleCell(
                title: "启用蜘蛛网关（BYO Spider Gateway）",
                subtitle: gw.enabled && !gw.normalizedBaseUrl.isEmpty ? "当前节点：\(gw.normalizedBaseUrl)" : "未开启转发",
                isOn: gw.enabled
            ) { [weak self] on in
                guard let self = self else { return }
                var next = self.store.storage.spiderGatewayConfig()
                next.enabled = on
                try? self.store.storage.saveSpiderGatewayConfig(next)
                self.tableView.reloadSections(IndexSet(integer: 0), with: .none)
                NotificationCenter.default.post(name: .marcoStateDidChange, object: self.store)
            }
            cell.accessibilityIdentifier = "marco.settings.spider_gateway.enabled"
            return cell

        case 1:
            if indexPath.row == 0 {
                let cell = makeValueCell(
                    title: "网关服务地址",
                    detail: gw.baseUrl.isEmpty ? "未配置" : gw.baseUrl,
                    accessory: .disclosureIndicator
                )
                cell.accessibilityIdentifier = "marco.settings.spider_gateway.base_url"
                return cell
            }
            if indexPath.row == 1 {
                let cell = makeValueCell(
                    title: "鉴权密钥 Token",
                    detail: gw.token.isEmpty ? "未填写" : "已安全保存",
                    accessory: .disclosureIndicator
                )
                cell.accessibilityIdentifier = "marco.settings.spider_gateway.token"
                return cell
            }
            let cell = makeValueCell(
                title: "设备标识名称",
                detail: gw.deviceName.isEmpty ? "默认设备名" : gw.deviceName,
                accessory: .disclosureIndicator
            )
            cell.accessibilityIdentifier = "marco.settings.spider_gateway.device_name"
            return cell

        default:
            let cell = makeSubtitleCell(
                title: isCheckingGateway ? "正在检测蜘蛛网关连通性…" : "立即检测连通性",
                subtitle: gatewayHealthNote,
                accessory: .disclosureIndicator
            )
            cell.accessibilityIdentifier = "marco.settings.spider_gateway.test_health"
            return cell
        }
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch indexPath.section {
        case 1:
            promptConfigureGateway()
        case 2:
            checkSpiderGatewayHealth()
        default:
            break
        }
    }

    private func promptConfigureGateway() {
        let gw = store.storage.spiderGatewayConfig()
        let alert = UIAlertController(
            title: "配置蜘蛛网关",
            message: "输入您自建的网关地址、鉴权 Token 与可选设备标识名。",
            preferredStyle: .alert
        )
        alert.addTextField {
            $0.placeholder = "https://gateway.example"
            $0.text = gw.baseUrl
            $0.keyboardType = .URL
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        }
        alert.addTextField {
            $0.placeholder = "网关密钥 Token（存入钥匙串）"
            $0.text = gw.token
            $0.isSecureTextEntry = true
        }
        alert.addTextField {
            $0.placeholder = "设备标识名称（选填）"
            $0.text = gw.deviceName
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        if !gw.baseUrl.isEmpty || !gw.token.isEmpty {
            alert.addAction(UIAlertAction(title: "清空配置", style: .destructive) { [weak self] _ in
                guard let self = self else { return }
                var cleared = gw
                cleared.enabled = false
                cleared.baseUrl = ""
                cleared.token = ""
                cleared.deviceName = ""
                try? self.store.storage.saveSpiderGatewayConfig(cleared)
                self.tableView.reloadData()
                NotificationCenter.default.post(name: .marcoStateDidChange, object: self.store)
            })
        }
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self = self, let fields = alert?.textFields, fields.count >= 2 else { return }
            var next = gw
            next.baseUrl = fields[0].text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            next.token = fields[1].text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if fields.count >= 3 {
                next.deviceName = fields[2].text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            }
            try? self.store.storage.saveSpiderGatewayConfig(next)
            MarcoHaptics.success()
            self.tableView.reloadData()
            NotificationCenter.default.post(name: .marcoStateDidChange, object: self.store)
        })
        presentAlertSafely(alert)
    }

    private func checkSpiderGatewayHealth() {
        guard !isCheckingGateway else { return }
        let gw = store.storage.spiderGatewayConfig()
        isCheckingGateway = true
        gatewayHealthNote = "正在连接 \(gw.normalizedBaseUrl.isEmpty ? "蜘蛛网关" : gw.normalizedBaseUrl)…"
        tableView.reloadSections(IndexSet(integer: 2), with: .none)

        Task { [weak self] in
            guard let self = self else { return }
            let client = SpiderGatewayClient()
            let health = await client.checkHealth(config: gw)
            self.isCheckingGateway = false
            self.gatewayHealthNote = health.message
            self.tableView.reloadSections(IndexSet(integer: 2), with: .none)
            self.showMessage(
                title: health.ok ? "蜘蛛网关连接正常" : "蜘蛛网关不可用",
                message: health.message
            )
        }
    }
}

// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Unified Subscription / Live / Netdisk Card Wallet Entry, Runtime Status Sheet & Spider Gateway

import MarcoIOSCore
import UIKit

// MARK: - 订阅与片源管理

/// Embeds the same wallet and source actions as the iPad settings detail.
public final class SourcesSettingsViewController: UIViewController {
    private let walletHub: ConfigCenterViewController

    /// Exposed for simulator QA verifying physical card deck, pinch-to-zoom, and 3-way tab switching.
    public var subscriptionsWalletDeckForTesting: MarcoWalletCardStackView { walletHub.subscriptionsWalletDeckForTesting }
    public var liveSourcesWalletDeckForTesting: MarcoWalletCardStackView { walletHub.liveSourcesWalletDeckForTesting }
    public var netdiskWalletDeckForTesting: MarcoWalletCardStackView { walletHub.netdiskWalletDeckForTesting }
    public var activeWalletTabForTesting: MarcoWalletHubTab { walletHub.activeWalletTabForTesting }
    public var floatingTabBarForTesting: MarcoFloatingDeckTabBarView { walletHub.floatingTabBarForTesting }

    public func selectWalletTabForTesting(_ tab: MarcoWalletHubTab, animated: Bool = false) {
        walletHub.selectWalletTabForTesting(tab, animated: animated)
    }

    public init(store: AppStateStore = .shared, initialTab: MarcoWalletHubTab = .subscriptions) {
        self.walletHub = ConfigCenterViewController(store: store, initialTab: initialTab)
        super.init(nibName: nil, bundle: nil)
        self.title = "订阅与片源管理"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = ""
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = MarcoColors.canvasBackground

        addChild(walletHub)
        walletHub.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(walletHub.view)
        NSLayoutConstraint.activate([
            walletHub.view.topAnchor.constraint(equalTo: view.topAnchor),
            walletHub.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            walletHub.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            walletHub.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        walletHub.didMove(toParent: self)
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if let nav = navigationController {
            MarcoInteractivePopCoordinator.install(on: nav)
            if !nav.isNavigationBarHidden {
                nav.setNavigationBarHidden(true, animated: animated)
            }
        }
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            walletHub.subscriptionsWalletDeckForTesting.putBackLiftedCard(animated: false)
        }
        if let nav = navigationController,
           !(nav.topViewController is SourcesSettingsViewController || nav.topViewController is ConfigCenterViewController)
        {
            nav.setNavigationBarHidden(false, animated: animated)
        }
    }
}

// MARK: - Built-in Runtime Graphic Mini-Card Sheet (QuickJS / CatPaw Node / CPython 3 / libmpv)

internal final class SourcesRuntimeStatusSheetController: UIViewController {
    static func presentSheet(from presenter: UIViewController) {
        let vc = SourcesRuntimeStatusSheetController()
        MarcoModalPresenter.present(
            vc,
            from: presenter,
            options: MarcoModalOptions(
                detents: [.medium],
                preferredFormSheetSize: CGSize(width: 480, height: 390),
                prefersGrabberVisible: true,
                wrapInNavigationController: true
            )
        )
    }

    private let containerStack = UIStackView()
    private var runtimeCardViews: [SourcesRuntimeMiniCardView] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "本机脚本与解码运行时"
        view.backgroundColor = MarcoColors.canvasBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "完成",
            style: .done,
            target: self,
            action: #selector(closeTapped)
        )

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

        containerStack.translatesAutoresizingMaskIntoConstraints = false
        containerStack.axis = .vertical
        containerStack.spacing = 14
        containerStack.alignment = .fill
        view.addSubview(containerStack)

        let subtitleLbl = UILabel()
        subtitleLbl.text = "当前设备已就绪 \(readyCount)/\(specs.count) 项原生运行时引擎，点击任意卡片查看说明。"
        subtitleLbl.font = MarcoTypography.caption
        subtitleLbl.textColor = MarcoColors.secondaryText
        subtitleLbl.numberOfLines = 0
        containerStack.addArrangedSubview(subtitleLbl)

        runtimeCardViews = specs.map { spec in
            let card = SourcesRuntimeMiniCardView()
            card.accessibilityIdentifier = "marco.settings.sources.runtime.\(spec.id)"
            card.configure(with: spec)
            card.onTap = { [weak self] in
                MarcoHaptics.selection()
                let alert = UIAlertController(
                    title: "\(spec.name)（\(spec.statusText)）",
                    message: spec.detailNote,
                    preferredStyle: .alert
                )
                alert.addAction(UIAlertAction(title: "好的", style: .default))
                self?.present(alert, animated: true)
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

        containerStack.addArrangedSubview(row1)
        containerStack.addArrangedSubview(row2)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            containerStack.topAnchor.constraint(equalTo: guide.topAnchor, constant: 16),
            containerStack.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 18),
            containerStack.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -18),
        ])
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard isViewLoaded else { return }
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            for card in runtimeCardViews {
                card.refreshBorderForTraitChange()
            }
        }
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }
}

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
        surface.backgroundColor = MarcoColors.cardSurface
        surface.applyContinuousCorners(16)
        surface.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        addSubview(surface)

        iconBadge.translatesAutoresizingMaskIntoConstraints = false
        iconBadge.applyContinuousCorners(10)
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
        nameLabel.font = UIFont.systemFont(ofSize: 14, weight: .bold)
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

            iconBadge.topAnchor.constraint(equalTo: surface.topAnchor, constant: 12),
            iconBadge.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: 12),
            iconBadge.widthAnchor.constraint(equalToConstant: 30),
            iconBadge.heightAnchor.constraint(equalToConstant: 30),

            iconView.centerXAnchor.constraint(equalTo: iconBadge.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBadge.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 15),
            iconView.heightAnchor.constraint(equalToConstant: 15),

            statusLabel.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -12),
            statusLabel.centerYAnchor.constraint(equalTo: iconBadge.centerYAnchor),

            statusDot.trailingAnchor.constraint(equalTo: statusLabel.leadingAnchor, constant: -5),
            statusDot.centerYAnchor.constraint(equalTo: statusLabel.centerYAnchor),
            statusDot.widthAnchor.constraint(equalToConstant: 7),
            statusDot.heightAnchor.constraint(equalToConstant: 7),

            nameLabel.topAnchor.constraint(equalTo: iconBadge.bottomAnchor, constant: 10),
            nameLabel.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -12),

            roleLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),
            roleLabel.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: 12),
            roleLabel.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -12),
            roleLabel.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -12),
        ])

        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
    }

    func configure(with spec: SourcesRuntimeCardSpec) {
        iconBadge.backgroundColor = spec.tint.withAlphaComponent(0.16)
        iconView.image = MarcoSymbols.image(spec.symbol, pointSize: 14, weight: .semibold, hierarchicalColor: spec.tint)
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

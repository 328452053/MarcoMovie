// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Add Resource Library Wizard Sheet (1:1 Port of flutter/lib/ui/add_resource_library_sheet.dart)

import MarcoIOSCore
import UIKit
import UniformTypeIdentifiers

// MARK: - Wizard Tile Specification

private enum ResourceWizardTileId: Hashable {
    case emby
    case jellyfin
    case plex
    case webdav
    case smb
    case alist
    case netdisk(NetdiskProvider)
    case addSubscription
    case lanQrTransfer
    case importLocalFile
}

private struct ResourceWizardTileSpec: Hashable {
    let id: ResourceWizardTileId
    let title: String
    let brand: MarcoResourceBrandIcon
}

private struct ResourceWizardSectionSpec {
    let title: String
    let subtitle: String
    let tiles: [ResourceWizardTileSpec]

    static let allSections: [ResourceWizardSectionSpec] = [
        ResourceWizardSectionSpec(
            title: "媒体服务器",
            subtitle: "直连个人影音库与海报墙",
            tiles: [
                ResourceWizardTileSpec(id: .emby, title: "Emby", brand: .emby),
                ResourceWizardTileSpec(id: .jellyfin, title: "Jellyfin", brand: .jellyfin),
                ResourceWizardTileSpec(id: .plex, title: "Plex", brand: .plex),
            ]
        ),
        ResourceWizardSectionSpec(
            title: "网络存储",
            subtitle: "局域网 NAS 与聚合目录直播",
            tiles: [
                ResourceWizardTileSpec(id: .webdav, title: "WebDAV", brand: .webdav),
                ResourceWizardTileSpec(id: .smb, title: "SMB", brand: .smb),
                ResourceWizardTileSpec(id: .alist, title: "AList", brand: .alist),
            ]
        ),
        ResourceWizardSectionSpec(
            title: "个人网盘（11 大网盘）",
            subtitle: "一次扫码授权 · 支持原画直出与目录浏览",
            tiles: NetdiskProvider.defaultOrder.map { provider in
                ResourceWizardTileSpec(
                    id: .netdisk(provider),
                    title: provider.displayName,
                    brand: MarcoResourceBrandIcon.from(provider: provider)
                )
            }
        ),
        ResourceWizardSectionSpec(
            title: "订阅与本地",
            subtitle: "导入片源订阅、跨端快传或本地文件",
            tiles: [
                ResourceWizardTileSpec(id: .addSubscription, title: "添加片源订阅", brand: .addSubscription),
                ResourceWizardTileSpec(id: .lanQrTransfer, title: "局域网扫码快传", brand: .lanQrTransfer),
                ResourceWizardTileSpec(id: .importLocalFile, title: "导入本地文件", brand: .localDevice),
            ]
        ),
    ]
}

// MARK: - Squircle Icon Tile Cell

private final class ResourceSquircleTileCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "ResourceSquircleTileCell"

    private let squircleView = MarcoGradientSquircleView(cornerRadius: 16, iconSize: 44)
    private let statusBadge = UIImageView()
    private let titleLabel = UILabel()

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
        squircleView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(squircleView)

        statusBadge.translatesAutoresizingMaskIntoConstraints = false
        statusBadge.image = MarcoSymbols.image(
            "checkmark.circle.fill",
            pointSize: 16,
            weight: .bold,
            hierarchicalColor: MarcoColors.success
        )
        statusBadge.backgroundColor = MarcoColors.canvasBackground
        statusBadge.applyContinuousCorners(9)
        statusBadge.isHidden = true
        contentView.addSubview(statusBadge)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = MarcoTypography.caption
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        contentView.addSubview(titleLabel)

        NSLayoutConstraint.activate([
            squircleView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 2),
            squircleView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            squircleView.widthAnchor.constraint(equalToConstant: 64),
            squircleView.heightAnchor.constraint(equalToConstant: 64),

            statusBadge.topAnchor.constraint(equalTo: squircleView.topAnchor, constant: -4),
            statusBadge.trailingAnchor.constraint(equalTo: squircleView.trailingAnchor, constant: 4),
            statusBadge.widthAnchor.constraint(equalToConstant: 18),
            statusBadge.heightAnchor.constraint(equalToConstant: 18),

            titleLabel.topAnchor.constraint(equalTo: squircleView.bottomAnchor, constant: 6),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 2),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -2),
            titleLabel.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor),
        ])
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.14, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                self.squircleView.transform = self.isHighlighted
                    ? CGAffineTransform(scaleX: 0.92, y: 0.92)
                    : .identity
                self.squircleView.alpha = self.isHighlighted ? 0.85 : 1.0
            }
        }
    }

    func configure(spec: ResourceWizardTileSpec, showConnectedBadge: Bool) {
        squircleView.configure(brand: spec.brand, iconSize: 44, cornerRadius: 16)
        titleLabel.text = spec.title
        statusBadge.isHidden = !showConnectedBadge
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: squircleView)))
    }
}

private final class WizardSectionHeaderView: UICollectionReusableView {
    static let reuseIdentifier = "WizardSectionHeaderView"
    static let elementKind = UICollectionView.elementKindSectionHeader

    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = MarcoTypography.bodySemibold
        titleLabel.textColor = MarcoColors.primaryText

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = MarcoTypography.caption
        subtitleLabel.textColor = MarcoColors.secondaryText

        addSubview(titleLabel)
        addSubview(subtitleLabel)
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            subtitleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String, subtitle: String) {
        titleLabel.text = title
        subtitleLabel.text = subtitle
    }
}

// MARK: - Inline Media Server / Network Storage Connection Form

private final class MediaServerConnectionFormViewController: UITableViewController {
    private let store: AppStateStore
    private let kind: MediaLibraryKind
    private let onSaved: () -> Void

    private let nameField = UITextField()
    private let hostUrlField = UITextField()
    private let shareOrPathField = UITextField()
    private let portField = UITextField()
    private let usernameField = UITextField()
    private let secretField = UITextField()
    private var allowInvalidCert = false

    private var isTesting = false
    private var statusMessage: String = ""
    private var statusIsError = false

    init(store: AppStateStore, kind: MediaLibraryKind, onSaved: @escaping () -> Void) {
        self.store = store
        self.kind = kind
        self.onSaved = onSaved
        super.init(style: .insetGrouped)
        self.title = "连接 \(kind.displayName)"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = MarcoColors.canvasBackground
        navigationItem.largeTitleDisplayMode = .never
        tableView.keyboardDismissMode = .interactive

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "保存",
            style: .done,
            target: self,
            action: #selector(saveTapped)
        )

        configureFields()
    }

    private func configureFields() {
        let fields = [nameField, hostUrlField, shareOrPathField, portField, usernameField, secretField]
        for f in fields {
            f.font = MarcoTypography.body
            f.textColor = MarcoColors.primaryText
            f.clearButtonMode = .whileEditing
            f.autocorrectionType = .no
            f.autocapitalizationType = .none
        }

        nameField.placeholder = "显示名称（选填，例如：家庭 \(kind.displayName)）"
        nameField.autocapitalizationType = .sentences

        switch kind {
        case .emby:
            hostUrlField.placeholder = "https://emby.example:8096"
            usernameField.placeholder = "用户名或 UserId"
            secretField.placeholder = "密码或 API Key"
        case .jellyfin:
            hostUrlField.placeholder = "http://jellyfin.example:8096"
            usernameField.placeholder = "用户名或 UserId"
            secretField.placeholder = "API Token 或访问令牌"
        case .plex:
            hostUrlField.placeholder = "http://plex.example:32400"
            usernameField.placeholder = "用户名（选填）"
            secretField.placeholder = "X-Plex-Token"
        case .webdav:
            hostUrlField.placeholder = "https://dav.example:5006/video/"
            usernameField.placeholder = "用户名（匿名访问可留空）"
            secretField.placeholder = "密码或应用专用密码"
        case .alist:
            hostUrlField.placeholder = "http://alist.example:5244"
            shareOrPathField.placeholder = "起始路径（默认 /）"
            usernameField.placeholder = "账号（公开站可留空）"
            secretField.placeholder = "密码或 Token（公开站可留空）"
        case .smb2:
            hostUrlField.placeholder = "主机名或局域网 IP（如 nas.example）"
            shareOrPathField.placeholder = "共享目录名（如 Media）"
            portField.placeholder = "端口（默认 445）"
            portField.keyboardType = .numberPad
            usernameField.placeholder = "SMB 用户名（访客可留空）"
            secretField.placeholder = "SMB 密码（访客可留空）"
        case .local, .personalCloud:
            hostUrlField.placeholder = "路径或标识"
        }

        if kind != .smb2 {
            hostUrlField.keyboardType = .URL
        }
        secretField.isSecureTextEntry = true
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 3 }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return "服务器连接参数"
        case 1: return "安全与证书"
        case 2: return "连通性测试与保存"
        default: return nil
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 2 && !statusMessage.isEmpty {
            return statusMessage
        }
        if section == 1 {
            return "密码与 API Token 将采用 Apple Keychain 加密保存，不以明文写入配置文件。"
        }
        return nil
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0:
            if kind == .smb2 { return 6 }
            if kind == .alist { return 5 }
            return 4
        case 1: return 1
        case 2: return 2
        default: return 0
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            let field: UITextField
            if kind == .smb2 {
                switch indexPath.row {
                case 0: field = nameField
                case 1: field = hostUrlField
                case 2: field = shareOrPathField
                case 3: field = portField
                case 4: field = usernameField
                default: field = secretField
                }
            } else if kind == .alist {
                switch indexPath.row {
                case 0: field = nameField
                case 1: field = hostUrlField
                case 2: field = shareOrPathField
                case 3: field = usernameField
                default: field = secretField
                }
            } else {
                switch indexPath.row {
                case 0: field = nameField
                case 1: field = hostUrlField
                case 2: field = usernameField
                default: field = secretField
                }
            }
            return makeInputCell(field)
        }

        if indexPath.section == 1 {
            let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
            cell.backgroundColor = MarcoColors.cardSurface
            cell.selectionStyle = .none
            cell.textLabel?.text = "允许自签名 HTTPS 证书"
            cell.textLabel?.font = MarcoTypography.cardTitle
            cell.textLabel?.textColor = MarcoColors.primaryText
            cell.detailTextLabel?.text = "连接家庭 NAS / 内网 HTTPS 服务时开启"
            cell.detailTextLabel?.font = MarcoTypography.caption
            cell.detailTextLabel?.textColor = MarcoColors.secondaryText

            let toggle = UISwitch()
            toggle.isOn = allowInvalidCert
            toggle.onTintColor = MarcoColors.accentTint
            toggle.addAction(UIAction { [weak self, weak toggle] _ in
                guard let self = self, let toggle = toggle else { return }
                MarcoHaptics.selection()
                self.allowInvalidCert = toggle.isOn
            }, for: .valueChanged)
            cell.accessoryView = toggle
            return cell
        }

        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.backgroundColor = MarcoColors.cardSurface
        cell.textLabel?.textAlignment = .center
        if indexPath.row == 0 {
            cell.textLabel?.text = isTesting ? "正在测试连通性…" : "测试连通性"
            cell.textLabel?.font = MarcoTypography.bodySemibold
            cell.textLabel?.textColor = statusIsError ? MarcoColors.destructive : MarcoColors.accentTint
        } else {
            cell.textLabel?.text = "保存并添加到资源库"
            cell.textLabel?.font = MarcoTypography.bodySemibold
            cell.textLabel?.textColor = MarcoColors.success
        }
        return cell
    }

    private func makeInputCell(_ field: UITextField) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.backgroundColor = MarcoColors.cardSurface
        cell.selectionStyle = .none
        field.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(field)
        NSLayoutConstraint.activate([
            field.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 10),
            field.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -10),
            field.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16),
            field.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -16),
            field.heightAnchor.constraint(greaterThanOrEqualToConstant: 26),
        ])
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        view.endEditing(true)
        if indexPath.section == 2 {
            if indexPath.row == 0 {
                runConnectivityTest()
            } else {
                saveTapped()
            }
        }
    }

    private func buildValidatedInputs() -> (
        label: String,
        endpoint: String,
        shareOrPath: String,
        port: Int?,
        user: String,
        secret: String
    )? {
        let label = (nameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let endpoint = (hostUrlField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let shareOrPath = (shareOrPathField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let portVal = Int((portField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        let user = (usernameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = (secretField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        guard !endpoint.isEmpty else {
            statusMessage = kind == .smb2 ? "请填写 SMB 主机地址或局域网 IP" : "请填写服务器完整地址（http:// 或 https://）"
            statusIsError = true
            tableView.reloadSections(IndexSet(integer: 2), with: .none)
            return nil
        }
        return (
            label.isEmpty ? kind.displayName : label,
            endpoint,
            shareOrPath,
            portVal,
            user,
            secret
        )
    }

    private func runConnectivityTest() {
        guard !isTesting, let input = buildValidatedInputs() else { return }
        isTesting = true
        statusIsError = false
        statusMessage = "正在尝试连接 \(input.endpoint)…"
        tableView.reloadSections(IndexSet(integer: 2), with: .none)

        let tempKey = "probe_\(UUID().uuidString.prefix(8).lowercased())"
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)

        Task { [weak self] in
            guard let self = self else { return }
            defer {
                self.isTesting = false
                self.tableView.reloadSections(IndexSet(integer: 2), with: .none)
            }

            let site: CmsSite
            let prevEmby = self.store.storage.embyAccounts()
            let prevMedia = self.store.storage.mediaLibraryAccounts()
            var tempMediaAccount: MediaLibraryAccount?

            if self.kind == .emby {
                let acc = EmbyAccount(
                    key: tempKey,
                    label: input.label,
                    baseUrl: input.endpoint,
                    username: input.user,
                    userId: input.user,
                    accessToken: input.secret,
                    allowInvalidCert: self.allowInvalidCert,
                    updatedAt: nowMs
                )
                self.store.storage.upsertEmbyAccount(acc)
                site = CmsSite(key: "emby_\(tempKey)", name: input.label, type: 3, api: "\(ExternalMediaLibraryDispatcher.embyPrefix)\(tempKey)")
            } else {
                let acc = MediaLibraryAccount(
                    kind: self.kind,
                    key: tempKey,
                    label: input.label,
                    baseUrl: self.kind == .smb2 ? "" : input.endpoint,
                    host: self.kind == .smb2 ? input.endpoint : "",
                    port: self.kind == .smb2 ? (input.port ?? 445) : nil,
                    path: self.kind == .alist ? (input.shareOrPath.isEmpty ? "/" : input.shareOrPath) : "",
                    shareName: self.kind == .smb2 ? input.shareOrPath : "",
                    username: input.user,
                    userId: input.user,
                    allowInvalidCert: self.allowInvalidCert,
                    updatedAt: nowMs
                )
                tempMediaAccount = acc
                self.store.storage.upsertMediaLibraryAccount(acc)
                if !input.secret.isEmpty {
                    try? self.store.storage.setMediaLibrarySecret(input.secret, for: acc)
                }
                site = CmsSite(
                    key: "\(self.kind.rawValue)_\(tempKey)",
                    name: input.label,
                    type: 3,
                    api: "\(Self.prefix(for: self.kind))\(tempKey)"
                )
            }

            do {
                let home = try await self.store.cmsClient.fetchHome(site: site, storage: self.store.storage)
                self.statusIsError = false
                self.statusMessage = "连接成功：识别到 \(home.categories.count) 个分区，\(home.listing.videos.count) 项媒体内容。"
                MarcoHaptics.success()
            } catch {
                self.statusIsError = true
                self.statusMessage = "连接失败：\(error.localizedDescription)"
                MarcoHaptics.error()
            }

            // Clean up temporary probe entry so storage remains unmodified until user explicitly saves.
            if self.kind == .emby {
                self.store.storage.saveEmbyAccounts(prevEmby)
            } else {
                if let temp = tempMediaAccount {
                    try? self.store.storage.setMediaLibrarySecret("", for: temp)
                }
                self.store.storage.saveMediaLibraryAccounts(prevMedia)
            }
        }
    }

    @objc private func saveTapped() {
        view.endEditing(true)
        guard let input = buildValidatedInputs() else { return }
        let key = String(UUID().uuidString.prefix(8).lowercased())
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)

        if kind == .emby {
            let acc = EmbyAccount(
                key: key,
                label: input.label,
                baseUrl: input.endpoint,
                username: input.user,
                userId: input.user,
                accessToken: input.secret,
                allowInvalidCert: allowInvalidCert,
                updatedAt: nowMs
            )
            store.storage.upsertEmbyAccount(acc)
        } else {
            let acc = MediaLibraryAccount(
                kind: kind,
                key: key,
                label: input.label,
                baseUrl: kind == .smb2 ? "" : input.endpoint,
                host: kind == .smb2 ? input.endpoint : "",
                port: kind == .smb2 ? (input.port ?? 445) : nil,
                path: kind == .alist ? (input.shareOrPath.isEmpty ? "/" : input.shareOrPath) : "",
                shareName: kind == .smb2 ? input.shareOrPath : "",
                username: input.user,
                userId: input.user,
                allowInvalidCert: allowInvalidCert,
                updatedAt: nowMs
            )
            store.storage.upsertMediaLibraryAccount(acc)
            if !input.secret.isEmpty {
                try? store.storage.setMediaLibrarySecret(input.secret, for: acc)
            }
        }

        MarcoHaptics.success()
        NotificationCenter.default.post(name: .marcoStateDidChange, object: store)
        onSaved()
    }

    private static func prefix(for kind: MediaLibraryKind) -> String {
        switch kind {
        case .emby: return ExternalMediaLibraryDispatcher.embyPrefix
        case .jellyfin: return ExternalMediaLibraryDispatcher.jellyfinPrefix
        case .plex: return ExternalMediaLibraryDispatcher.plexPrefix
        case .webdav: return ExternalMediaLibraryDispatcher.webdavPrefix
        case .alist: return ExternalMediaLibraryDispatcher.alistPrefix
        case .smb2: return ExternalMediaLibraryDispatcher.smbPrefix
        case .local, .personalCloud: return ExternalMediaLibraryDispatcher.localPrefix
        }
    }
}

// MARK: - Inline Subscription Quick Import Form

private final class QuickSubscriptionImportViewController: UITableViewController {
    private let store: AppStateStore
    private let onImported: () -> Void

    private let nameField = UITextField()
    private let urlOrRawTextView = UITextView()
    private var isPrivateSpaceTarget = false
    private var isImporting = false
    private var feedbackText = ""

    init(store: AppStateStore, onImported: @escaping () -> Void) {
        self.store = store
        self.onImported = onImported
        self.isPrivateSpaceTarget = store.isPrivacySpaceUnlocked
        super.init(style: .insetGrouped)
        self.title = "添加片源订阅"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = MarcoColors.canvasBackground
        navigationItem.largeTitleDisplayMode = .never
        tableView.keyboardDismissMode = .interactive

        nameField.placeholder = "订阅名称（选填）"
        nameField.font = MarcoTypography.body
        nameField.textColor = MarcoColors.primaryText
        nameField.clearButtonMode = .whileEditing

        urlOrRawTextView.font = UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        urlOrRawTextView.textColor = MarcoColors.primaryText
        urlOrRawTextView.backgroundColor = .clear
        urlOrRawTextView.autocorrectionType = .no
        urlOrRawTextView.autocapitalizationType = .none

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "导入",
            style: .done,
            target: self,
            action: #selector(importTapped)
        )
        tableView.contentInset.bottom = 24
        tableView.verticalScrollIndicatorInsets.bottom = 24
    }

    @objc func closeModalTapped() {
        dismiss(animated: true)
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        store.isPrivacySpaceUnlocked ? 3 : 2
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return "订阅地址或 JSON 文本（支持单仓 / 多仓 / Base64）"
        case 1: return store.isPrivacySpaceUnlocked ? "隐私隔离选项" : nil
        default: return nil
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 0 {
            return feedbackText.isEmpty ? "支持填写 https:// 订阅地址（如 https://source.example/config.json）或直接粘贴配置文本。" : feedbackText
        }
        return nil
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return 2
        case 1: return 1
        default: return 1
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            cell.backgroundColor = MarcoColors.cardSurface
            cell.selectionStyle = .none
            if indexPath.row == 0 {
                nameField.translatesAutoresizingMaskIntoConstraints = false
                cell.contentView.addSubview(nameField)
                NSLayoutConstraint.activate([
                    nameField.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 10),
                    nameField.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -10),
                    nameField.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16),
                    nameField.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -16),
                ])
            } else {
                urlOrRawTextView.translatesAutoresizingMaskIntoConstraints = false
                cell.contentView.addSubview(urlOrRawTextView)
                NSLayoutConstraint.activate([
                    urlOrRawTextView.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 8),
                    urlOrRawTextView.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -8),
                    urlOrRawTextView.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 12),
                    urlOrRawTextView.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -12),
                    urlOrRawTextView.heightAnchor.constraint(equalToConstant: 120),
                ])
            }
            return cell
        }

        if store.isPrivacySpaceUnlocked && indexPath.section == 1 {
            let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
            cell.backgroundColor = MarcoColors.cardSurface
            cell.selectionStyle = .none
            cell.textLabel?.text = "导入到隐私空间"
            cell.textLabel?.font = MarcoTypography.cardTitle
            cell.textLabel?.textColor = MarcoColors.primaryText
            cell.detailTextLabel?.text = "仅解锁隐私空间后可见，绝不随 WebDAV 公开同步"
            cell.detailTextLabel?.font = MarcoTypography.caption
            cell.detailTextLabel?.textColor = MarcoColors.secondaryText
            cell.detailTextLabel?.numberOfLines = 0
            let toggle = UISwitch()
            toggle.isOn = isPrivateSpaceTarget
            toggle.onTintColor = MarcoColors.accentTint
            toggle.addAction(UIAction { [weak self, weak toggle] _ in
                self?.isPrivateSpaceTarget = toggle?.isOn ?? false
            }, for: .valueChanged)
            cell.accessoryView = toggle
            return cell
        }

        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.backgroundColor = MarcoColors.cardSurface
        cell.textLabel?.text = isImporting ? "正在解析并导入…" : "立即解析导入"
        cell.textLabel?.font = MarcoTypography.bodySemibold
        cell.textLabel?.textColor = MarcoColors.accentTint
        cell.textLabel?.textAlignment = .center
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let actionSection = store.isPrivacySpaceUnlocked ? 2 : 1
        if indexPath.section == actionSection {
            importTapped()
        }
    }

    @objc private func importTapped() {
        view.endEditing(true)
        guard !isImporting else { return }
        let raw = (urlOrRawTextView.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            feedbackText = "请先粘贴订阅 URL 或配置文本。"
            tableView.reloadSections(IndexSet(integer: 0), with: .none)
            return
        }
        let name = (nameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let isPriv = store.isPrivacySpaceUnlocked && isPrivateSpaceTarget

        isImporting = true
        feedbackText = "正在解析订阅配置…"
        tableView.reloadData()

        Task { [weak self] in
            guard let self = self else { return }
            defer {
                self.isImporting = false
                self.tableView.reloadData()
            }
            do {
                let lower = raw.lowercased()
                let isSingleUrl = !raw.contains("\n") && (lower.hasPrefix("http://") || lower.hasPrefix("https://"))
                if isSingleUrl {
                    _ = try await self.store.addSubscriptionFromUrl(raw, name: name, isPrivate: isPriv)
                } else {
                    _ = try await self.store.addSubscriptionFromRawInput(raw, name: name, isPrivate: isPriv)
                }
                MarcoHaptics.success()
                self.onImported()
            } catch {
                MarcoHaptics.error()
                self.feedbackText = "导入失败：\(error.localizedDescription)"
            }
        }
    }
}

// MARK: - Add Resource Library View Controller (Wizard Sheet)

public final class AddResourceLibraryViewController: UIViewController,
    UICollectionViewDataSource,
    UICollectionViewDelegate,
    UIDocumentPickerDelegate {

    private let store: AppStateStore
    private let onLibraryAdded: (() -> Void)?
    private let sections = ResourceWizardSectionSpec.allSections
    private var collectionView: UICollectionView!

    public init(store: AppStateStore = .shared, onLibraryAdded: (() -> Void)? = nil) {
        self.store = store
        self.onLibraryAdded = onLibraryAdded
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public static func presentSheet(from presenter: UIViewController, store: AppStateStore = .shared) {
        let vc = AddResourceLibraryViewController(store: store)
        let options = MarcoModalOptions(
            detents: [.fraction(0.66), .large],
            initialDetent: .fraction(0.66),
            preferredFormSheetSize: CGSize(width: 560, height: 520),
            prefersGrabberVisible: true,
            wrapInNavigationController: true
        )
        MarcoModalPresenter.present(vc, from: presenter, options: options)
    }

    public static func presentSubscriptionImportSheet(
        from presenter: UIViewController,
        store: AppStateStore = .shared,
        onImported: (() -> Void)? = nil
    ) {
        weak var weakVC: QuickSubscriptionImportViewController?
        let vc = QuickSubscriptionImportViewController(store: store) {
            weakVC?.dismiss(animated: true) {
                onImported?()
            }
        }
        weakVC = vc
        vc.navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "关闭",
            style: .plain,
            target: vc,
            action: #selector(QuickSubscriptionImportViewController.closeModalTapped)
        )
        let options = MarcoModalOptions(
            detents: [.medium, .large],
            preferredFormSheetSize: CGSize(width: 540, height: 520),
            prefersGrabberVisible: true,
            wrapInNavigationController: true
        )
        MarcoModalPresenter.present(vc, from: presenter, options: options)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "添加资源库"
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = MarcoColors.canvasBackground

        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "关闭",
            style: .plain,
            target: self,
            action: #selector(closeTapped)
        )

        setupCollectionView()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStateChanged),
            name: .marcoStateDidChange,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }

    @objc private func handleStateChanged() {
        collectionView.reloadData()
    }

    private func setupCollectionView() {
        let layout = UICollectionViewCompositionalLayout { _, env in
            let availW = max(env.container.effectiveContentSize.width - 32, 280)
            let cols: Int
            if availW >= 500 {
                cols = 5
            } else if availW >= 340 {
                cols = 4
            } else {
                cols = 3
            }

            let itemHeight: CGFloat = 102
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
            group.interItemSpacing = .fixed(availW >= 500 ? 10 : 8)

            let section = NSCollectionLayoutSection(group: group)
            section.interGroupSpacing = 10
            section.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 16, bottom: 12, trailing: 16)
            section.boundarySupplementaryItems = [
                NSCollectionLayoutBoundarySupplementaryItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .estimated(42)),
                    elementKind: WizardSectionHeaderView.elementKind,
                    alignment: .top
                ),
            ]
            return section
        }

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.accessibilityIdentifier = "marco.add_resource.collection"
        collectionView.backgroundColor = .clear
        collectionView.contentInset.bottom = 16
        collectionView.verticalScrollIndicatorInsets.bottom = 16
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(ResourceSquircleTileCell.self, forCellWithReuseIdentifier: ResourceSquircleTileCell.reuseIdentifier)
        collectionView.register(
            WizardSectionHeaderView.self,
            forSupplementaryViewOfKind: WizardSectionHeaderView.elementKind,
            withReuseIdentifier: WizardSectionHeaderView.reuseIdentifier
        )
        view.addSubview(collectionView)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    // MARK: - UICollectionViewDataSource

    public func numberOfSections(in collectionView: UICollectionView) -> Int {
        sections.count
    }

    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        sections[section].tiles.count
    }

    public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: ResourceSquircleTileCell.reuseIdentifier,
            for: indexPath
        ) as! ResourceSquircleTileCell
        let spec = sections[indexPath.section].tiles[indexPath.item]
        let connected: Bool = {
            if case .netdisk(let provider) = spec.id {
                return store.storage.isNetdiskLoggedIn(provider.rawValue)
            }
            return false
        }()
        cell.configure(spec: spec, showConnectedBadge: connected)
        return cell
    }

    public func collectionView(
        _ collectionView: UICollectionView,
        viewForSupplementaryElementOfKind kind: String,
        at indexPath: IndexPath
    ) -> UICollectionReusableView {
        let header = collectionView.dequeueReusableSupplementaryView(
            ofKind: kind,
            withReuseIdentifier: WizardSectionHeaderView.reuseIdentifier,
            for: indexPath
        ) as! WizardSectionHeaderView
        let sec = sections[indexPath.section]
        header.configure(title: sec.title, subtitle: sec.subtitle)
        return header
    }

    // MARK: - Tile Routing

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        MarcoHaptics.selection()
        let spec = sections[indexPath.section].tiles[indexPath.item]
        switch spec.id {
        case .emby:
            pushConnectionForm(kind: .emby)
        case .jellyfin:
            pushConnectionForm(kind: .jellyfin)
        case .plex:
            pushConnectionForm(kind: .plex)
        case .webdav:
            pushConnectionForm(kind: .webdav)
        case .smb:
            pushConnectionForm(kind: .smb2)
        case .alist:
            pushConnectionForm(kind: .alist)
        case .netdisk(let provider):
            let center = ConfigCenterViewController(store: store, initialDriveFilter: provider)
            if let nav = navigationController {
                MarcoModalPresenter.expandSheetToLarge(for: self)
                nav.pushViewController(center, animated: true)
            } else {
                ConfigCenterViewController.presentSheet(from: self, store: store, initialDriveFilter: provider)
            }
        case .addSubscription:
            MarcoModalPresenter.expandSheetToLarge(for: self)
            let subVC = QuickSubscriptionImportViewController(store: store) { [weak self] in
                self?.onLibraryAdded?()
                self?.dismiss(animated: true)
            }
            navigationController?.pushViewController(subVC, animated: true)
        case .lanQrTransfer:
            presentLanQrTransferOptions()
        case .importLocalFile:
            presentLocalDocumentPicker()
        }
    }

    private func pushConnectionForm(kind: MediaLibraryKind) {
        MarcoModalPresenter.expandSheetToLarge(for: self)
        let form = MediaServerConnectionFormViewController(store: store, kind: kind) { [weak self] in
            self?.onLibraryAdded?()
            self?.dismiss(animated: true)
        }
        navigationController?.pushViewController(form, animated: true)
    }

    private func presentLanQrTransferOptions() {
        let sheet = UIAlertController(
            title: "局域网扫码快传",
            message: "扫码绑定其他设备的 WebDAV / 订阅配置，或在本机开启局域网接收码。",
            preferredStyle: .actionSheet
        )
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            pop.permittedArrowDirections = []
        }
        sheet.addAction(UIAlertAction(title: "扫描对端设备二维码", style: .default) { [weak self] _ in
            guard let self = self else { return }
            QrScannerViewController.present(
                from: self,
                title: "扫描局域网快传二维码",
                subtitle: "对准电视 / 电脑 / 手机端 Marco Movie 接收码自动同步"
            ) { [weak self] raw in
                guard let self = self,
                      let cleaned = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !cleaned.isEmpty
                else { return }
                self.handleScannedQrPayload(cleaned)
            }
        })
        sheet.addAction(UIAlertAction(title: "开启本机局域网接收码", style: .default) { [weak self] _ in
            guard let self = self else { return }
            MarcoModalPresenter.expandSheetToLarge(for: self)
            let syncVC = CloudSyncAndLanSettingsViewController(store: self.store)
            self.navigationController?.pushViewController(syncVC, animated: true)
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(sheet, animated: true)
    }

    private func handleScannedQrPayload(_ raw: String) {
        Task { [weak self] in
            guard let self = self else { return }
            do {
                if let parsed = WebdavBindCrypto.parseBindQrInput(raw) {
                    let msg = try await self.store.executeBindTarget(parsed)
                    self.onLibraryAdded?()
                    self.showAlert(title: "快传同步完成", message: msg)
                } else if let url = URL(string: raw), url.scheme?.lowercased() == "marcomovie",
                          let msg = try await self.store.handleDeepLink(url)
                {
                    self.onLibraryAdded?()
                    self.showAlert(title: "绑定完成", message: msg)
                } else if raw.lowercased().hasPrefix("http://") || raw.lowercased().hasPrefix("https://") {
                    _ = try await self.store.addSubscriptionFromUrl(raw, isPrivate: self.store.isPrivacySpaceUnlocked)
                    self.onLibraryAdded?()
                    self.showAlert(title: "订阅导入成功", message: "已从二维码导入片源订阅。")
                } else {
                    self.showAlert(title: "已读取二维码", message: raw)
                }
            } catch {
                self.showAlert(title: "扫码同步失败", message: error.localizedDescription)
            }
        }
    }

    private func presentLocalDocumentPicker() {
        let contentTypes: [UTType] = [.json, .plainText, .folder, .item]
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: contentTypes, asCopy: false)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        present(picker, animated: true)
    }

    public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        let secured = url.startAccessingSecurityScopedResource()
        defer { if secured { url.stopAccessingSecurityScopedResource() } }

        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            let acc = MediaLibraryAccount(
                kind: .local,
                key: String(UUID().uuidString.prefix(8).lowercased()),
                label: url.lastPathComponent.isEmpty ? "本地文件夹" : url.lastPathComponent,
                path: url.path,
                updatedAt: Int64(Date().timeIntervalSince1970 * 1000)
            )
            store.storage.upsertMediaLibraryAccount(acc)
            NotificationCenter.default.post(name: .marcoStateDidChange, object: store)
            onLibraryAdded?()
            dismiss(animated: true)
            return
        }

        do {
            let data = try Data(contentsOf: url)
            let text = ConfigDecoder.decodeText(data)
            let fileName = url.deletingPathExtension().lastPathComponent
            let ext = url.pathExtension.lowercased()

            if ext == "m3u" || ext == "m3u8" || text.hasPrefix("#EXTM3U") || text.contains(",#genre#") {
                var lives = store.storage.standaloneLiveSources()
                lives.append(StandaloneLiveSource(
                    id: UUID().uuidString,
                    name: fileName.isEmpty ? "本地直播列表" : fileName,
                    url: "",
                    inlineContent: text,
                    enabled: true,
                    updatedAt: Int64(Date().timeIntervalSince1970 * 1000)
                ))
                store.storage.saveStandaloneLiveSources(lives)
                store.reloadConfig()
                onLibraryAdded?()
                showAlert(title: "本地直播列表已导入", message: "已导入「\(fileName)」，可在电视直播页查看。")
                return
            }

            Task { [weak self] in
                guard let self = self else { return }
                do {
                    if BackupCodec.isBackupPayload(text) {
                        _ = try self.store.storage.importBackupJson(text)
                        self.store.reloadConfig()
                        self.onLibraryAdded?()
                        self.showAlert(title: "备份已恢复", message: "已从本地文件恢复订阅、收藏与观看历史。")
                    } else {
                        _ = try await self.store.addSubscriptionFromRawInput(
                            text,
                            name: fileName.isEmpty ? "本地配置" : fileName,
                            isPrivate: self.store.isPrivacySpaceUnlocked
                        )
                        self.onLibraryAdded?()
                        self.showAlert(title: "本地配置导入成功", message: "已解析并添加「\(fileName)」。")
                    }
                } catch {
                    self.showAlert(title: "文件导入失败", message: error.localizedDescription)
                }
            }
        } catch {
            showAlert(title: "无法读取文件", message: error.localizedDescription)
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好的", style: .default))
        present(alert, animated: true)
    }
}

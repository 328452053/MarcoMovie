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

// MARK: - Golden Privacy Space Notice Banner Helper

private let kMarcoPrivacyOnlyAddingNotice = "当前处于隐私空间 · 新增片源仅保存在隐私空间内，退出后自动隐藏且绝不云同步"

private func makeGoldenPrivacyLockBannerView(message: String = kMarcoPrivacyOnlyAddingNotice) -> UIView {
    let card = UIView()
    card.translatesAutoresizingMaskIntoConstraints = false
    card.backgroundColor = MarcoColors.ratingGold.withAlphaComponent(0.13)
    card.applyContinuousCorners(12)
    card.applyHairlineBorder(color: MarcoColors.ratingGold.withAlphaComponent(0.45))

    let icon = UIImageView(image: MarcoSymbols.image(
        "lock.fill",
        pointSize: 15,
        weight: .semibold,
        hierarchicalColor: MarcoColors.ratingGold
    ))
    icon.translatesAutoresizingMaskIntoConstraints = false
    icon.contentMode = .scaleAspectFit
    icon.setContentHuggingPriority(.required, for: .horizontal)

    let label = UILabel()
    label.translatesAutoresizingMaskIntoConstraints = false
    label.text = message
    label.font = MarcoTypography.caption
    label.textColor = MarcoColors.ratingGold
    label.numberOfLines = 0

    card.addSubview(icon)
    card.addSubview(label)
    NSLayoutConstraint.activate([
        icon.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
        icon.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
        icon.widthAnchor.constraint(equalToConstant: 16),
        icon.heightAnchor.constraint(equalToConstant: 16),

        label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
        label.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
        label.topAnchor.constraint(equalTo: card.topAnchor, constant: 9),
        label.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -9),
    ])
    return card
}

// MARK: - Inline Media Server / Network Storage Connection Form

final class MediaServerConnectionFormViewController: UITableViewController {
    private let store: AppStateStore
    private let kind: MediaLibraryKind
    private let editingEmby: EmbyAccount?
    private let editingMediaAccount: MediaLibraryAccount?
    private let onSaved: () -> Void

    private let nameField = UITextField()
    private let hostUrlField = UITextField()
    private let shareOrPathField = UITextField()
    private let portField = UITextField()
    private let usernameField = UITextField()
    private let secretField = UITextField()
    private var allowInvalidCert = false
    private var lastBannerWidth: CGFloat = 0

    private var isTesting = false
    private var isSaving = false
    private var statusMessage: String = ""
    private var statusIsError = false

    private var isEditingExisting: Bool {
        editingEmby != nil || editingMediaAccount != nil
    }

    private var targetIsPrivate: Bool {
        editingEmby?.isPrivate ?? editingMediaAccount?.isPrivate ?? store.isPrivacySpaceUnlocked
    }

    init(
        store: AppStateStore,
        kind: MediaLibraryKind,
        editingEmby: EmbyAccount? = nil,
        editingMediaAccount: MediaLibraryAccount? = nil,
        onSaved: @escaping () -> Void
    ) {
        self.store = store
        self.kind = kind
        self.editingEmby = editingEmby
        self.editingMediaAccount = editingMediaAccount
        self.onSaved = onSaved
        super.init(style: .insetGrouped)
        self.title = (editingEmby != nil || editingMediaAccount != nil)
            ? "编辑 \(kind.displayName)"
            : "连接 \(kind.displayName)"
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
        prefillExistingAccountIfNeeded()
        updatePrivacyHeaderBanner(force: true)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = tableView.bounds.width
        if targetIsPrivate && w > 0 && abs(w - lastBannerWidth) > 0.5 {
            updatePrivacyHeaderBanner(force: false)
        }
    }

    private func updatePrivacyHeaderBanner(force: Bool) {
        guard targetIsPrivate else {
            tableView.tableHeaderView = nil
            lastBannerWidth = 0
            return
        }
        let targetWidth = max(tableView.bounds.width, 320)
        if !force && tableView.tableHeaderView != nil && abs(targetWidth - lastBannerWidth) <= 0.5 {
            return
        }
        lastBannerWidth = targetWidth
        let wrapper = UIView(frame: CGRect(x: 0, y: 0, width: targetWidth, height: 64))
        wrapper.backgroundColor = .clear
        let banner = makeGoldenPrivacyLockBannerView()
        wrapper.addSubview(banner)
        NSLayoutConstraint.activate([
            banner.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: 10),
            banner.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 16),
            banner.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -16),
            banner.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -2),
        ])
        let fitted = wrapper.systemLayoutSizeFitting(
            CGSize(width: targetWidth, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        wrapper.frame = CGRect(x: 0, y: 0, width: targetWidth, height: ceil(fitted.height))
        tableView.tableHeaderView = wrapper
    }

    @objc func closeModalTapped() {
        dismiss(animated: true)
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
            usernameField.placeholder = "Emby 用户名（或 UserId）"
            secretField.placeholder = isEditingExisting
                ? "留空保持原凭证，或输入新密码 / API Token"
                : "登录密码（或 API Token）"
        case .jellyfin:
            hostUrlField.placeholder = "http://jellyfin.example:8096"
            usernameField.placeholder = "Jellyfin 用户名（或 UserId）"
            secretField.placeholder = isEditingExisting
                ? "留空保持原凭证，或输入新密码 / API Token"
                : "登录密码（或 API Token）"
        case .plex:
            hostUrlField.placeholder = "http://plex.example:32400"
            usernameField.placeholder = "用户名（选填）"
            secretField.placeholder = isEditingExisting
                ? "留空保持原 X-Plex-Token"
                : "X-Plex-Token"
        case .webdav:
            hostUrlField.placeholder = "https://dav.example:5006/video/"
            usernameField.placeholder = "用户名（匿名访问可留空）"
            secretField.placeholder = isEditingExisting
                ? "留空保持原密码，或输入新密码"
                : "密码或应用专用密码"
        case .alist:
            hostUrlField.placeholder = "http://alist.example:5244"
            shareOrPathField.placeholder = "起始路径（默认 /）"
            usernameField.placeholder = "账号（公开站可留空）"
            secretField.placeholder = isEditingExisting
                ? "留空保持原密码/Token，或输入新凭证"
                : "密码或 Token（公开站可留空）"
        case .smb2:
            hostUrlField.placeholder = "主机名或局域网 IP（如 nas.example）"
            shareOrPathField.placeholder = "共享目录名（如 Media）"
            portField.placeholder = "端口（默认 445）"
            portField.keyboardType = .numberPad
            usernameField.placeholder = "SMB 用户名（访客可留空）"
            secretField.placeholder = isEditingExisting
                ? "留空保持原密码，或输入新密码"
                : "SMB 密码（访客可留空）"
        case .local, .personalCloud:
            hostUrlField.placeholder = "路径或标识"
        }

        if kind != .smb2 {
            hostUrlField.keyboardType = .URL
        }
        secretField.isSecureTextEntry = true
    }

    private func prefillExistingAccountIfNeeded() {
        if let emby = editingEmby {
            nameField.text = emby.label
            hostUrlField.text = emby.baseUrl
            usernameField.text = emby.username.isEmpty ? emby.userId : emby.username
            allowInvalidCert = emby.allowInvalidCert
        } else if let acc = editingMediaAccount {
            nameField.text = acc.label
            hostUrlField.text = kind == .smb2 ? acc.host : acc.baseUrl
            shareOrPathField.text = kind == .smb2 ? acc.shareName : acc.path
            if let port = acc.port, port > 0 {
                portField.text = String(port)
            }
            usernameField.text = acc.username.isEmpty ? acc.userId : acc.username
            allowInvalidCert = acc.allowInvalidCert
        }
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
            if kind == .emby || kind == .jellyfin {
                return "支持直接使用账号 + 密码登录（自动通过 /Users/AuthenticateByName 获取访问令牌），或直接填写 UserId + API Token；凭证均存入 Apple Keychain 加密保护。"
            }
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
            let defaultSaveTitle = isEditingExisting ? "保存修改" : "保存并添加到资源库"
            cell.textLabel?.text = isSaving ? "正在验证并保存…" : defaultSaveTitle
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
        rawName: String,
        label: String,
        endpoint: String,
        shareOrPath: String,
        port: Int?,
        user: String,
        secret: String
    )? {
        let rawName = (nameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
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
            rawName,
            rawName.isEmpty ? kind.displayName : rawName,
            endpoint,
            shareOrPath,
            portVal,
            user,
            secret
        )
    }

    private func existingPersistedSecret() -> String {
        if let emby = editingEmby {
            let inline = emby.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
            if !inline.isEmpty { return inline }
            return store.storage.embyAccessToken(forAccountId: emby.id)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        if let acc = editingMediaAccount {
            return store.storage.mediaLibrarySecret(for: acc)
        }
        return ""
    }

    private func runConnectivityTest() {
        guard !isTesting, !isSaving, let input = buildValidatedInputs() else { return }
        isTesting = true
        statusIsError = false
        statusMessage = "正在尝试连接 \(input.endpoint)…"
        tableView.reloadSections(IndexSet(integer: 2), with: .none)

        let effectiveSecret = input.secret.isEmpty ? existingPersistedSecret() : input.secret
        let probeUser: String = {
            if input.secret.isEmpty, let emby = editingEmby, !emby.userId.isEmpty {
                return emby.userId
            }
            if input.secret.isEmpty, let acc = editingMediaAccount, kind == .jellyfin, !acc.userId.isEmpty {
                return acc.userId
            }
            return input.user
        }()

        Task { [weak self] in
            guard let self = self else { return }
            let start = Date()
            defer {
                self.isTesting = false
                self.tableView.reloadSections(IndexSet(integer: 2), with: .none)
            }
            do {
                let message = try await ExternalMediaLibraryDispatcher.testConnectivity(
                    kind: self.kind,
                    hostUrl: input.endpoint,
                    username: probeUser,
                    secret: effectiveSecret,
                    shareName: self.kind == .smb2 ? input.shareOrPath : "",
                    rootPath: self.kind == .alist
                        ? (input.shareOrPath.isEmpty ? "/" : input.shareOrPath)
                        : (self.editingMediaAccount?.path ?? "/"),
                    port: input.port ?? 445,
                    allowInvalidCert: self.allowInvalidCert
                )
                let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
                self.statusIsError = false
                self.statusMessage = "\(message)（\(ms) ms）"
                MarcoHaptics.success()
            } catch {
                self.statusIsError = true
                self.statusMessage = "连接失败：\(error.localizedDescription)"
                MarcoHaptics.error()
            }
        }
    }

    @objc private func saveTapped() {
        view.endEditing(true)
        guard !isSaving, !isTesting, let input = buildValidatedInputs() else { return }

        isSaving = true
        statusIsError = false
        navigationItem.rightBarButtonItem?.isEnabled = false
        if kind == .emby || kind == .jellyfin || (kind == .alist && !input.user.isEmpty && !input.secret.isEmpty) {
            statusMessage = "正在通过服务端认证获取访问令牌…"
        } else {
            statusMessage = "正在保存配置…"
        }
        tableView.reloadSections(IndexSet(integer: 2), with: .none)

        Task { [weak self] in
            guard let self = self else { return }
            defer {
                self.isSaving = false
                self.navigationItem.rightBarButtonItem?.isEnabled = true
                self.tableView.reloadSections(IndexSet(integer: 2), with: .none)
            }

            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)

            do {
                switch self.kind {
                case .emby, .jellyfin:
                    let isJellyfin = (self.kind == .jellyfin)
                    var resolvedUserId = self.editingEmby?.userId ?? self.editingMediaAccount?.userId ?? input.user
                    var resolvedToken = input.secret.isEmpty ? self.existingPersistedSecret() : input.secret
                    var resolvedLabel = input.label

                    if !input.user.isEmpty && !input.secret.isEmpty {
                        do {
                            let auth = try await ExternalMediaLibraryDispatcher.authenticateEmbyOrJellyfin(
                                baseUrl: input.endpoint,
                                username: input.user,
                                password: input.secret,
                                isJellyfin: isJellyfin,
                                allowInvalidCert: self.allowInvalidCert
                            )
                            resolvedUserId = auth.userId
                            resolvedToken = auth.accessToken
                            if input.rawName.isEmpty, let srvName = auth.serverName, !srvName.isEmpty {
                                resolvedLabel = srvName
                            }
                        } catch let authErr {
                            // Fallback: caller may have supplied an existing (userId, API Token) pair directly.
                            do {
                                _ = try await ExternalMediaLibraryDispatcher.testConnectivity(
                                    kind: self.kind,
                                    hostUrl: input.endpoint,
                                    username: input.user,
                                    secret: input.secret,
                                    allowInvalidCert: self.allowInvalidCert
                                )
                                resolvedUserId = input.user
                                resolvedToken = input.secret
                            } catch {
                                throw authErr
                            }
                        }
                    }

                    let isPriv = self.targetIsPrivate
                    if !isJellyfin {
                        let key = self.editingEmby?.key ?? String(UUID().uuidString.prefix(8).lowercased())
                        let acc = EmbyAccount(
                            key: key,
                            label: resolvedLabel,
                            baseUrl: input.endpoint,
                            username: input.user,
                            userId: resolvedUserId,
                            accessToken: "",
                            allowCloudSync: isPriv ? false : (self.editingEmby?.allowCloudSync ?? true),
                            allowInvalidCert: self.allowInvalidCert,
                            updatedAt: nowMs,
                            isPrivate: isPriv
                        )
                        self.store.storage.upsertEmbyAccount(acc)
                        self.store.storage.setEmbyAccessToken(resolvedToken, forAccountId: acc.id)
                    } else {
                        let key = self.editingMediaAccount?.key ?? String(UUID().uuidString.prefix(8).lowercased())
                        let acc = MediaLibraryAccount(
                            kind: .jellyfin,
                            key: key,
                            label: resolvedLabel,
                            baseUrl: input.endpoint,
                            username: input.user,
                            userId: resolvedUserId,
                            allowInvalidCert: self.allowInvalidCert,
                            allowCloudSync: isPriv ? false : (self.editingMediaAccount?.allowCloudSync ?? false),
                            updatedAt: nowMs,
                            isPrivate: isPriv
                        )
                        self.store.storage.upsertMediaLibraryAccount(acc)
                        if !resolvedToken.isEmpty {
                            try? self.store.storage.setMediaLibrarySecret(resolvedToken, for: acc)
                        }
                    }

                case .alist:
                    let isPriv = self.targetIsPrivate
                    let key = self.editingMediaAccount?.key ?? String(UUID().uuidString.prefix(8).lowercased())
                    var resolvedToken = input.secret.isEmpty ? self.existingPersistedSecret() : input.secret
                    if !input.user.isEmpty && !input.secret.isEmpty {
                        resolvedToken = try await ExternalMediaLibraryDispatcher.authenticateAList(
                            baseUrl: input.endpoint,
                            username: input.user,
                            password: input.secret,
                            allowInvalidCert: self.allowInvalidCert
                        )
                    }
                    let acc = MediaLibraryAccount(
                        kind: .alist,
                        key: key,
                        label: input.label,
                        baseUrl: input.endpoint,
                        path: input.shareOrPath.isEmpty ? "/" : input.shareOrPath,
                        username: input.user,
                        allowInvalidCert: self.allowInvalidCert,
                        allowCloudSync: isPriv ? false : (self.editingMediaAccount?.allowCloudSync ?? false),
                        updatedAt: nowMs,
                        isPrivate: isPriv
                    )
                    self.store.storage.upsertMediaLibraryAccount(acc)
                    if !resolvedToken.isEmpty {
                        try? self.store.storage.setMediaLibrarySecret(resolvedToken, for: acc)
                    }

                case .plex, .webdav, .smb2, .local, .personalCloud:
                    let isPriv = self.targetIsPrivate
                    let key = self.editingMediaAccount?.key ?? String(UUID().uuidString.prefix(8).lowercased())
                    let preservedPath = self.editingMediaAccount?.path ?? ""
                    let acc = MediaLibraryAccount(
                        kind: self.kind,
                        key: key,
                        label: input.label,
                        baseUrl: self.kind == .smb2 ? "" : input.endpoint,
                        host: self.kind == .smb2 ? input.endpoint : "",
                        port: self.kind == .smb2 ? (input.port ?? 445) : nil,
                        path: self.kind == .local ? input.endpoint : preservedPath,
                        shareName: self.kind == .smb2 ? input.shareOrPath : "",
                        username: input.user,
                        userId: input.user,
                        allowInvalidCert: self.allowInvalidCert,
                        allowCloudSync: isPriv ? false : (self.editingMediaAccount?.allowCloudSync ?? false),
                        updatedAt: nowMs,
                        isPrivate: isPriv
                    )
                    self.store.storage.upsertMediaLibraryAccount(acc)
                    if !input.secret.isEmpty {
                        try? self.store.storage.setMediaLibrarySecret(input.secret, for: acc)
                    }
                }

                self.store.reloadConfig()
                NotificationCenter.default.post(name: .marcoStateDidChange, object: self.store)
                MarcoHaptics.success()
                self.onSaved()
            } catch {
                self.statusIsError = true
                self.statusMessage = "保存失败：\(error.localizedDescription)"
                MarcoHaptics.error()
            }
        }
    }

    static func prefix(for kind: MediaLibraryKind) -> String {
        switch kind {
        case .emby: return ExternalMediaLibraryDispatcher.embyPrefix
        case .jellyfin: return ExternalMediaLibraryDispatcher.jellyfinPrefix
        case .plex: return ExternalMediaLibraryDispatcher.plexPrefix
        case .webdav: return ExternalMediaLibraryDispatcher.webdavPrefix
        case .alist: return ExternalMediaLibraryDispatcher.alistPrefix
        case .smb2: return ExternalMediaLibraryDispatcher.smbPrefix
        case .local: return ExternalMediaLibraryDispatcher.localPrefix
        case .personalCloud: return ExternalMediaLibraryDispatcher.cloudPrefix
        }
    }
}

// MARK: - Inline Subscription Quick Import Form

private final class QuickSubscriptionImportViewController: UITableViewController {
    private let store: AppStateStore
    private let onImported: () -> Void

    private let nameField = UITextField()
    private let urlOrRawTextView = UITextView()
    private var isImporting = false
    private var feedbackText = ""

    init(store: AppStateStore, onImported: @escaping () -> Void) {
        self.store = store
        self.onImported = onImported
        super.init(style: .insetGrouped)
        self.title = "添加片源订阅"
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
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePrivacyDidChange),
            name: .marcoPrivacyDidChange,
            object: nil
        )
    }

    @objc private func handlePrivacyDidChange() {
        tableView.reloadData()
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
        case 1: return store.isPrivacySpaceUnlocked ? "隐私空间强制隔离" : nil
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
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            cell.backgroundColor = .clear
            cell.selectionStyle = .none
            let banner = makeGoldenPrivacyLockBannerView()
            cell.contentView.addSubview(banner)
            NSLayoutConstraint.activate([
                banner.topAnchor.constraint(equalTo: cell.contentView.topAnchor),
                banner.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor),
                banner.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor),
                banner.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor),
            ])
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
        let isPriv = store.isPrivacySpaceUnlocked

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
    private let privacyBannerContainer = UIView()
    private var collectionView: UICollectionView!
    private var collectionTopToBannerConstraint: NSLayoutConstraint?
    private var collectionTopToViewConstraint: NSLayoutConstraint?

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

    public static func presentEditSheet(
        from presenter: UIViewController,
        store: AppStateStore = .shared,
        emby: EmbyAccount,
        onSaved: (() -> Void)? = nil
    ) {
        weak var weakForm: MediaServerConnectionFormViewController?
        let form = MediaServerConnectionFormViewController(
            store: store,
            kind: .emby,
            editingEmby: emby
        ) {
            weakForm?.dismiss(animated: true) {
                onSaved?()
            }
        }
        weakForm = form
        form.navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "取消",
            style: .plain,
            target: form,
            action: #selector(MediaServerConnectionFormViewController.closeModalTapped)
        )
        let options = MarcoModalOptions(
            detents: [.large],
            preferredFormSheetSize: CGSize(width: 540, height: 540),
            prefersGrabberVisible: true,
            wrapInNavigationController: true
        )
        MarcoModalPresenter.present(form, from: presenter, options: options)
    }

    public static func presentEditSheet(
        from presenter: UIViewController,
        store: AppStateStore = .shared,
        mediaAccount: MediaLibraryAccount,
        onSaved: (() -> Void)? = nil
    ) {
        weak var weakForm: MediaServerConnectionFormViewController?
        let form = MediaServerConnectionFormViewController(
            store: store,
            kind: mediaAccount.kind,
            editingMediaAccount: mediaAccount
        ) {
            weakForm?.dismiss(animated: true) {
                onSaved?()
            }
        }
        weakForm = form
        form.navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "取消",
            style: .plain,
            target: form,
            action: #selector(MediaServerConnectionFormViewController.closeModalTapped)
        )
        let options = MarcoModalOptions(
            detents: [.large],
            preferredFormSheetSize: CGSize(width: 540, height: 540),
            prefersGrabberVisible: true,
            wrapInNavigationController: true
        )
        MarcoModalPresenter.present(form, from: presenter, options: options)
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
        updatePrivacyBannerVisibility()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStateChanged),
            name: .marcoStateDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStateChanged),
            name: .marcoPrivacyDidChange,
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
        updatePrivacyBannerVisibility()
        collectionView.reloadData()
    }

    private func updatePrivacyBannerVisibility() {
        let unlocked = store.isPrivacySpaceUnlocked
        privacyBannerContainer.isHidden = !unlocked
        collectionTopToBannerConstraint?.isActive = unlocked
        collectionTopToViewConstraint?.isActive = !unlocked
    }

    private func setupCollectionView() {
        privacyBannerContainer.translatesAutoresizingMaskIntoConstraints = false
        let banner = makeGoldenPrivacyLockBannerView()
        privacyBannerContainer.addSubview(banner)
        NSLayoutConstraint.activate([
            banner.topAnchor.constraint(equalTo: privacyBannerContainer.topAnchor, constant: 8),
            banner.leadingAnchor.constraint(equalTo: privacyBannerContainer.leadingAnchor, constant: 16),
            banner.trailingAnchor.constraint(equalTo: privacyBannerContainer.trailingAnchor, constant: -16),
            banner.bottomAnchor.constraint(equalTo: privacyBannerContainer.bottomAnchor, constant: -4),
        ])
        view.addSubview(privacyBannerContainer)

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

        let guide = view.safeAreaLayoutGuide
        collectionTopToBannerConstraint = collectionView.topAnchor.constraint(equalTo: privacyBannerContainer.bottomAnchor)
        collectionTopToViewConstraint = collectionView.topAnchor.constraint(equalTo: view.topAnchor)

        NSLayoutConstraint.activate([
            privacyBannerContainer.topAnchor.constraint(equalTo: guide.topAnchor),
            privacyBannerContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            privacyBannerContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),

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
                    let msg = self.store.isPrivacySpaceUnlocked
                        ? "已从二维码导入片源订阅至隐私空间（退出后自动隐藏且绝不云同步）。"
                        : "已从二维码导入片源订阅。"
                    self.showAlert(title: "订阅导入成功", message: msg)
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

        let isPriv = store.isPrivacySpaceUnlocked
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            let acc = MediaLibraryAccount(
                kind: .local,
                key: String(UUID().uuidString.prefix(8).lowercased()),
                label: url.lastPathComponent.isEmpty ? "本地文件夹" : url.lastPathComponent,
                path: url.path,
                allowCloudSync: false,
                updatedAt: Int64(Date().timeIntervalSince1970 * 1000),
                isPrivate: isPriv
            )
            store.storage.upsertMediaLibraryAccount(acc)
            store.reloadConfig()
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
                let entry = StandaloneLiveSource(
                    id: UUID().uuidString,
                    name: fileName.isEmpty ? "本地直播列表" : fileName,
                    url: "",
                    inlineContent: text,
                    enabled: true,
                    updatedAt: Int64(Date().timeIntervalSince1970 * 1000),
                    isPrivate: isPriv
                )
                store.storage.upsertStandaloneLiveSource(entry)
                store.reloadConfig()
                onLibraryAdded?()
                let msg = isPriv
                    ? "已将「\(fileName)」导入隐私空间独立直播列表（退出后自动隐藏）。"
                    : "已导入「\(fileName)」，可在电视直播页查看。"
                showAlert(title: "本地直播列表已导入", message: msg)
                return
            }

            Task { [weak self] in
                guard let self = self else { return }
                do {
                    if BackupCodec.isBackupPayload(text) {
                        if self.store.isPrivacySpaceUnlocked {
                            self.showAlert(
                                title: "公开备份仅适用于外部正常空间",
                                message: "当前处于隐私空间，公开备份文件仅能恢复至外部正常空间。如需将外部设置同步到隐私空间，请使用「一键读取外部空间设置」。"
                            )
                            return
                        }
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
                        let msg = self.store.isPrivacySpaceUnlocked
                            ? "已解析并添加「\(fileName)」至隐私空间。"
                            : "已解析并添加「\(fileName)」。"
                        self.showAlert(title: "本地配置导入成功", message: msg)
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

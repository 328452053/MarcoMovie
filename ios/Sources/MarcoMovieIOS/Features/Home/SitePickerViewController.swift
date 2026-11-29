// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Searchable Grouped Site Picker with Star-Pinning & 9 Capability Badges

import MarcoIOSCore
import UIKit

// MARK: - Capability Badge Descriptor

private struct SiteCapabilityBadge {
    let title: String
    let color: UIColor

    /// Resolves one of the 9 canonical runtime capability badges (`原生`, `网盘`, `JS`, `Python`, `规则`, `CatPaw`, `网关`, `媒体库`, `受限`).
    static func resolve(for site: CmsSite) -> SiteCapabilityBadge {
        if !site.supported {
            return SiteCapabilityBadge(
                title: "受限",
                color: MarcoColors.destructive
            )
        }
        if site.isExternalMediaLibrary {
            return SiteCapabilityBadge(
                title: "媒体库",
                color: UIColor(red: 0.369, green: 0.361, blue: 0.902, alpha: 1.0)
            )
        }
        if site.isCatPaw {
            return SiteCapabilityBadge(
                title: "CatPaw",
                color: UIColor(red: 0.196, green: 0.678, blue: 0.902, alpha: 1.0)
            )
        }
        if site.isPythonSource {
            return SiteCapabilityBadge(
                title: "Python",
                color: UIColor(red: 0.000, green: 0.620, blue: 0.569, alpha: 1.0)
            )
        }
        if site.isCspRuleEngine {
            return SiteCapabilityBadge(
                title: "规则",
                color: UIColor(red: 0.686, green: 0.322, blue: 0.871, alpha: 1.0)
            )
        }
        if site.isWoggNetdiskSource || site.isNetdiskSite {
            return SiteCapabilityBadge(
                title: "网盘",
                color: UIColor(red: 0.188, green: 0.820, blue: 0.345, alpha: 1.0)
            )
        }
        if site.hasQuickJsAdapter {
            return SiteCapabilityBadge(
                title: "JS",
                color: UIColor(red: 1.000, green: 0.624, blue: 0.039, alpha: 1.0)
            )
        }
        if SpiderPluginRegistry.shared.canGatewayHandle(site) {
            return SiteCapabilityBadge(
                title: "网关",
                color: UIColor(red: 0.353, green: 0.784, blue: 0.980, alpha: 1.0)
            )
        }
        return SiteCapabilityBadge(
            title: "原生",
            color: MarcoColors.accentTint
        )
    }
}

// MARK: - Site Picker Row Cell (Enabled Sites)

private final class SitePickerRowCell: UITableViewCell {
    static let reuseIdentifier = "SitePickerRowCell"

    private let checkView = UIImageView()
    private let textStack = UIStackView()
    private let nameRow = UIStackView()
    private let nameLabel = UILabel()
    private let privateLockView = UIImageView()
    private let badgeContainer = UIView()
    private let badgeLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let pinButton = UIButton(type: .system)
    private let enableSwitch = UISwitch()

    var onTogglePin: (() -> Void)?
    var onToggleEnabled: ((Bool) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = MarcoColors.cardSurface
        selectionStyle = .default

        checkView.translatesAutoresizingMaskIntoConstraints = false
        checkView.contentMode = .scaleAspectFit
        contentView.addSubview(checkView)

        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.axis = .vertical
        textStack.spacing = 3
        textStack.alignment = .leading
        contentView.addSubview(textStack)

        nameRow.axis = .horizontal
        nameRow.spacing = 6
        nameRow.alignment = .center

        nameLabel.font = MarcoTypography.cardTitle
        nameLabel.textColor = MarcoColors.primaryText
        nameLabel.numberOfLines = 1
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        privateLockView.image = MarcoSymbols.image("lock.fill", pointSize: 11, weight: .semibold, hierarchicalColor: MarcoColors.ratingGold)
        privateLockView.contentMode = .scaleAspectFit
        privateLockView.isHidden = true

        badgeContainer.translatesAutoresizingMaskIntoConstraints = false
        badgeContainer.applyContinuousCorners(6)
        badgeContainer.setContentHuggingPriority(.required, for: .horizontal)
        badgeContainer.setContentCompressionResistancePriority(.required, for: .horizontal)

        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        badgeLabel.font = UIFont.systemFont(ofSize: 10.5, weight: .bold)
        badgeLabel.numberOfLines = 1
        badgeContainer.addSubview(badgeLabel)

        nameRow.addArrangedSubview(nameLabel)
        nameRow.addArrangedSubview(privateLockView)
        nameRow.addArrangedSubview(badgeContainer)

        subtitleLabel.font = MarcoTypography.caption
        subtitleLabel.textColor = MarcoColors.secondaryText
        subtitleLabel.numberOfLines = 1
        subtitleLabel.lineBreakMode = .byTruncatingTail

        textStack.addArrangedSubview(nameRow)
        textStack.addArrangedSubview(subtitleLabel)

        pinButton.translatesAutoresizingMaskIntoConstraints = false
        pinButton.addTarget(self, action: #selector(handlePinTapped), for: .touchUpInside)
        pinButton.accessibilityLabel = "置顶"
        pinButton.accessibilityIdentifier = "marco.sitepicker.pin_button"
        contentView.addSubview(pinButton)

        enableSwitch.translatesAutoresizingMaskIntoConstraints = false
        enableSwitch.onTintColor = MarcoColors.accentTint
        enableSwitch.transform = CGAffineTransform(scaleX: 0.76, y: 0.76)
        enableSwitch.accessibilityLabel = "启停片源"
        enableSwitch.accessibilityIdentifier = "marco.sitepicker.enable_switch"
        enableSwitch.addTarget(self, action: #selector(handleSwitchChanged), for: .valueChanged)
        contentView.addSubview(enableSwitch)

        NSLayoutConstraint.activate([
            checkView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            checkView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            checkView.widthAnchor.constraint(equalToConstant: 20),
            checkView.heightAnchor.constraint(equalToConstant: 20),

            textStack.leadingAnchor.constraint(equalTo: checkView.trailingAnchor, constant: 10),
            textStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            textStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: pinButton.leadingAnchor, constant: -6),

            badgeLabel.topAnchor.constraint(equalTo: badgeContainer.topAnchor, constant: 2.5),
            badgeLabel.bottomAnchor.constraint(equalTo: badgeContainer.bottomAnchor, constant: -2.5),
            badgeLabel.leadingAnchor.constraint(equalTo: badgeContainer.leadingAnchor, constant: 6),
            badgeLabel.trailingAnchor.constraint(equalTo: badgeContainer.trailingAnchor, constant: -6),

            pinButton.trailingAnchor.constraint(equalTo: enableSwitch.leadingAnchor, constant: -2),
            pinButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            pinButton.widthAnchor.constraint(equalToConstant: 34),
            pinButton.heightAnchor.constraint(equalToConstant: 36),

            enableSwitch.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10),
            enableSwitch.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
        ])
    }

    func configure(site: CmsSite, isSelected: Bool, isPinned: Bool) {
        let badge = SiteCapabilityBadge.resolve(for: site)
        nameLabel.text = site.name
        nameLabel.textColor = site.supported ? MarcoColors.primaryText : MarcoColors.secondaryText
        privateLockView.isHidden = !site.isEffectivelyPrivate

        badgeLabel.text = badge.title
        badgeLabel.textColor = badge.color
        badgeContainer.backgroundColor = badge.color.withAlphaComponent(0.15)

        if !site.supported {
            subtitleLabel.text = site.unsupportedReason
            subtitleLabel.textColor = MarcoColors.destructive.withAlphaComponent(0.85)
        } else {
            var parts: [String] = []
            if !site.group.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                parts.append(site.group)
            }
            if site.searchable {
                parts.append("可聚合搜索")
            }
            subtitleLabel.text = parts.isEmpty ? "正常可用" : parts.joined(separator: " · ")
            subtitleLabel.textColor = MarcoColors.secondaryText
        }

        if isSelected {
            checkView.image = MarcoSymbols.image("checkmark.circle.fill", pointSize: 18, weight: .semibold, hierarchicalColor: MarcoColors.accentTint)
            checkView.tintColor = MarcoColors.accentTint
        } else if !site.supported {
            checkView.image = MarcoSymbols.image("exclamationmark.circle", pointSize: 17, weight: .regular, hierarchicalColor: MarcoColors.tertiaryText)
            checkView.tintColor = MarcoColors.tertiaryText
        } else {
            checkView.image = MarcoSymbols.image("circle", pointSize: 17, weight: .regular, hierarchicalColor: MarcoColors.tertiaryText)
            checkView.tintColor = MarcoColors.tertiaryText
        }

        let pinImg = MarcoSymbols.image(
            isPinned ? "pin.fill" : "pin",
            pointSize: 15,
            weight: .medium,
            hierarchicalColor: isPinned ? MarcoColors.ratingGold : MarcoColors.tertiaryText
        )
        pinButton.setImage(pinImg, for: .normal)
        pinButton.tintColor = isPinned ? MarcoColors.ratingGold : MarcoColors.tertiaryText
        pinButton.accessibilityLabel = isPinned ? "取消置顶" : "置顶"

        enableSwitch.setOn(true, animated: false)
    }

    @objc private func handlePinTapped() {
        MarcoHaptics.selection()
        onTogglePin?()
    }

    @objc private func handleSwitchChanged() {
        MarcoHaptics.selection()
        onToggleEnabled?(enableSwitch.isOn)
    }
}

// MARK: - Disabled Site Row Cell

private final class DisabledSiteRowCell: UITableViewCell {
    static let reuseIdentifier = "DisabledSiteRowCell"

    private let iconView = UIImageView()
    private let textStack = UIStackView()
    private let nameRow = UIStackView()
    private let nameLabel = UILabel()
    private let badgeContainer = UIView()
    private let badgeLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let reenableButton = UIButton(type: .system)

    var onReenableTapped: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = MarcoColors.cardSurface
        selectionStyle = .default

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconView.image = MarcoSymbols.image(
            "eye.slash",
            pointSize: 16,
            weight: .medium,
            hierarchicalColor: MarcoColors.tertiaryText
        )
        iconView.tintColor = MarcoColors.tertiaryText
        contentView.addSubview(iconView)

        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.axis = .vertical
        textStack.spacing = 3
        textStack.alignment = .leading
        contentView.addSubview(textStack)

        nameRow.axis = .horizontal
        nameRow.spacing = 6
        nameRow.alignment = .center

        nameLabel.font = MarcoTypography.cardTitle
        nameLabel.textColor = MarcoColors.secondaryText
        nameLabel.numberOfLines = 1
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        badgeContainer.translatesAutoresizingMaskIntoConstraints = false
        badgeContainer.backgroundColor = MarcoColors.subtleFill
        badgeContainer.applyContinuousCorners(6)
        badgeContainer.setContentHuggingPriority(.required, for: .horizontal)
        badgeContainer.setContentCompressionResistancePriority(.required, for: .horizontal)

        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        badgeLabel.text = "已停用"
        badgeLabel.font = UIFont.systemFont(ofSize: 10.5, weight: .bold)
        badgeLabel.textColor = MarcoColors.secondaryText
        badgeLabel.numberOfLines = 1
        badgeContainer.addSubview(badgeLabel)

        nameRow.addArrangedSubview(nameLabel)
        nameRow.addArrangedSubview(badgeContainer)

        subtitleLabel.font = MarcoTypography.caption
        subtitleLabel.textColor = MarcoColors.tertiaryText
        subtitleLabel.numberOfLines = 1
        subtitleLabel.lineBreakMode = .byTruncatingTail

        textStack.addArrangedSubview(nameRow)
        textStack.addArrangedSubview(subtitleLabel)

        reenableButton.translatesAutoresizingMaskIntoConstraints = false
        reenableButton.setTitle("重新启用", for: .normal)
        reenableButton.setTitleColor(.white, for: .normal)
        reenableButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        reenableButton.backgroundColor = MarcoColors.accentTint
        reenableButton.contentEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)
        reenableButton.applyContinuousCorners(13)
        reenableButton.setContentHuggingPriority(.required, for: .horizontal)
        reenableButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        reenableButton.accessibilityIdentifier = "marco.sitepicker.reenable_button"
        reenableButton.addTarget(self, action: #selector(handleReenableTapped), for: .touchUpInside)
        contentView.addSubview(reenableButton)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            iconView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 20),
            iconView.heightAnchor.constraint(equalToConstant: 20),

            textStack.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            textStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            textStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: reenableButton.leadingAnchor, constant: -10),

            badgeLabel.topAnchor.constraint(equalTo: badgeContainer.topAnchor, constant: 2.5),
            badgeLabel.bottomAnchor.constraint(equalTo: badgeContainer.bottomAnchor, constant: -2.5),
            badgeLabel.leadingAnchor.constraint(equalTo: badgeContainer.leadingAnchor, constant: 6),
            badgeLabel.trailingAnchor.constraint(equalTo: badgeContainer.trailingAnchor, constant: -6),

            reenableButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
            reenableButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            reenableButton.heightAnchor.constraint(equalToConstant: 28),
        ])
    }

    func configure(name: String, subtitle: String) {
        nameLabel.text = name
        subtitleLabel.text = subtitle
    }

    @objc private func handleReenableTapped() {
        MarcoHaptics.selection()
        onReenableTapped?()
    }
}

// MARK: - Group Pill Cell

private final class SiteGroupChipCell: UICollectionViewCell {
    static let reuseIdentifier = "SiteGroupChipCell"

    private let pill = UIView()
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        pill.translatesAutoresizingMaskIntoConstraints = false
        pill.applyContinuousCorners(15)
        contentView.addSubview(pill)

        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        label.textAlignment = .center
        pill.addSubview(label)

        NSLayoutConstraint.activate([
            pill.topAnchor.constraint(equalTo: contentView.topAnchor),
            pill.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            pill.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            pill.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            label.topAnchor.constraint(equalTo: pill.topAnchor, constant: 6),
            label.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -6),
            label.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -12),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String, selected: Bool) {
        label.text = title
        if selected {
            pill.backgroundColor = MarcoColors.accentTint
            label.textColor = .white
            pill.layer.borderWidth = 0
        } else {
            pill.backgroundColor = MarcoColors.subtleFill
            label.textColor = MarcoColors.primaryText
            pill.applyHairlineBorder()
        }
    }
}

// MARK: - Site Picker View Controller (源管理)

/// Searchable grouped source management modal (`源管理`) supporting instant search,
/// pin-to-top (`storage.pickerSiteOrder()`), inline enable/disable (`siteOverrides.hidden`),
/// `"仅看可用"` toggle, and 9 runtime capability badges (`原生`, `网盘`, `JS`, `Python`, `规则`, `CatPaw`, `网关`, `媒体库`, `受限`).
public final class SitePickerViewController: UIViewController,
    UISearchBarDelegate,
    UITableViewDataSource,
    UITableViewDelegate,
    UICollectionViewDataSource,
    UICollectionViewDelegate
{
    private enum StatusFilter: Int {
        case all = 0
        case enabled = 1
        case disabled = 2
    }

    private struct DisabledSiteEntry {
        let key: String
        let overrideKeys: [String]
        let name: String
        let group: String
        let supported: Bool
        let unsupportedReason: String
        let isPrivate: Bool
    }

    private enum SiteRowItem {
        case enabled(CmsSite)
        case disabled(DisabledSiteEntry)
    }

    private struct SiteSection {
        let title: String
        let items: [SiteRowItem]
    }

    private let store: AppStateStore
    private let onSelected: ((CmsSite) -> Void)?

    private var searchQuery: String = ""
    private var statusFilter: StatusFilter = .all
    private var selectedGroup: String = "全部"
    private var onlyAvailable: Bool = false
    private var showHiddenUtilitySites: Bool = false

    private var groupTitles: [(name: String, count: Int)] = []
    private var sections: [SiteSection] = []
    private var pinnedKeySet = Set<String>()

    private let searchBar = UISearchBar()
    private let statusSegmentedControl = UISegmentedControl(items: ["全部", "已启用", "已停用"])
    private let controlBar = UIView()
    private let onlyAvailableLabel = UILabel()
    private let onlyAvailableSwitch = UISwitch()
    private let utilityToggleButton = UIButton(type: .system)
    private var groupCollectionView: UICollectionView!
    private var controlBarHeightConstraint: NSLayoutConstraint!
    private var groupCollectionHeightConstraint: NSLayoutConstraint!
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)

    public init(store: AppStateStore = .shared, onSelected: ((CmsSite) -> Void)? = nil) {
        self.store = store
        self.onSelected = onSelected
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public static func presentSheet(
        from presenter: UIViewController,
        store: AppStateStore = .shared,
        onSelected: ((CmsSite) -> Void)? = nil
    ) {
        let picker = SitePickerViewController(store: store, onSelected: onSelected)
        MarcoModalPresenter.present(
            picker,
            from: presenter,
            options: MarcoModalOptions(
                detents: [.medium, .large],
                preferredFormSheetSize: CGSize(width: 580, height: 660),
                prefersGrabberVisible: true,
                preferredCornerRadius: MarcoRadii.sheet,
                wrapInNavigationController: true
            )
        )
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MarcoColors.canvasBackground
        setupNavigationBar()
        setupHierarchy()
        rebuildData()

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

    private func setupNavigationBar() {
        navigationItem.title = "源管理"
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "关闭",
            style: .plain,
            target: self,
            action: #selector(handleClose)
        )
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "+ 导入订阅",
            style: .plain,
            target: self,
            action: #selector(handleOpenSubscriptionImport)
        )
    }

    private func setupHierarchy() {
        searchBar.translatesAutoresizingMaskIntoConstraints = false
        searchBar.searchBarStyle = .minimal
        searchBar.placeholder = "搜索片源名称、分组或引擎"
        searchBar.delegate = self
        view.addSubview(searchBar)

        statusSegmentedControl.translatesAutoresizingMaskIntoConstraints = false
        statusSegmentedControl.selectedSegmentIndex = StatusFilter.all.rawValue
        statusSegmentedControl.accessibilityIdentifier = "marco.sitepicker.status_segment"
        statusSegmentedControl.addTarget(self, action: #selector(handleStatusFilterChanged), for: .valueChanged)
        view.addSubview(statusSegmentedControl)

        controlBar.translatesAutoresizingMaskIntoConstraints = false
        controlBar.clipsToBounds = true
        view.addSubview(controlBar)

        onlyAvailableLabel.translatesAutoresizingMaskIntoConstraints = false
        onlyAvailableLabel.text = "仅看可用"
        onlyAvailableLabel.font = MarcoTypography.cardTitle
        onlyAvailableLabel.textColor = MarcoColors.primaryText
        onlyAvailableLabel.setContentHuggingPriority(.required, for: .horizontal)
        onlyAvailableLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        controlBar.addSubview(onlyAvailableLabel)

        onlyAvailableSwitch.translatesAutoresizingMaskIntoConstraints = false
        onlyAvailableSwitch.onTintColor = MarcoColors.accentTint
        onlyAvailableSwitch.transform = CGAffineTransform(scaleX: 0.84, y: 0.84)
        onlyAvailableSwitch.setContentHuggingPriority(.required, for: .horizontal)
        onlyAvailableSwitch.setContentCompressionResistancePriority(.required, for: .horizontal)
        onlyAvailableSwitch.addTarget(self, action: #selector(handleOnlyAvailableChanged), for: .valueChanged)
        controlBar.addSubview(onlyAvailableSwitch)

        utilityToggleButton.translatesAutoresizingMaskIntoConstraints = false
        utilityToggleButton.titleLabel?.font = MarcoTypography.caption
        utilityToggleButton.titleLabel?.lineBreakMode = .byTruncatingTail
        utilityToggleButton.titleLabel?.adjustsFontSizeToFitWidth = true
        utilityToggleButton.titleLabel?.minimumScaleFactor = 0.85
        utilityToggleButton.contentHorizontalAlignment = .trailing
        utilityToggleButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        utilityToggleButton.setTitleColor(MarcoColors.secondaryText, for: .normal)
        utilityToggleButton.addTarget(self, action: #selector(handleToggleUtilitySites), for: .touchUpInside)
        controlBar.addSubview(utilityToggleButton)

        let groupFlow = UICollectionViewFlowLayout()
        groupFlow.scrollDirection = .horizontal
        groupFlow.estimatedItemSize = UICollectionViewFlowLayout.automaticSize
        groupFlow.minimumInteritemSpacing = 8
        groupFlow.sectionInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)

        groupCollectionView = UICollectionView(frame: .zero, collectionViewLayout: groupFlow)
        groupCollectionView.translatesAutoresizingMaskIntoConstraints = false
        groupCollectionView.backgroundColor = .clear
        groupCollectionView.showsHorizontalScrollIndicator = false
        groupCollectionView.dataSource = self
        groupCollectionView.delegate = self
        groupCollectionView.register(SiteGroupChipCell.self, forCellWithReuseIdentifier: SiteGroupChipCell.reuseIdentifier)
        view.addSubview(groupCollectionView)

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.keyboardDismissMode = .onDrag
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 58
        if #available(iOS 15.0, *) {
            tableView.sectionHeaderTopPadding = 8
        }
        tableView.register(SitePickerRowCell.self, forCellReuseIdentifier: SitePickerRowCell.reuseIdentifier)
        tableView.register(DisabledSiteRowCell.self, forCellReuseIdentifier: DisabledSiteRowCell.reuseIdentifier)
        view.addSubview(tableView)

        controlBarHeightConstraint = controlBar.heightAnchor.constraint(equalToConstant: 34)
        groupCollectionHeightConstraint = groupCollectionView.heightAnchor.constraint(equalToConstant: 34)

        NSLayoutConstraint.activate([
            searchBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),

            statusSegmentedControl.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 4),
            statusSegmentedControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            statusSegmentedControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            statusSegmentedControl.heightAnchor.constraint(equalToConstant: 30),

            controlBar.topAnchor.constraint(equalTo: statusSegmentedControl.bottomAnchor, constant: 6),
            controlBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            controlBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            controlBarHeightConstraint,

            onlyAvailableLabel.leadingAnchor.constraint(equalTo: controlBar.leadingAnchor),
            onlyAvailableLabel.centerYAnchor.constraint(equalTo: controlBar.centerYAnchor),

            onlyAvailableSwitch.leadingAnchor.constraint(equalTo: onlyAvailableLabel.trailingAnchor, constant: 8),
            onlyAvailableSwitch.centerYAnchor.constraint(equalTo: controlBar.centerYAnchor),

            utilityToggleButton.leadingAnchor.constraint(greaterThanOrEqualTo: onlyAvailableSwitch.trailingAnchor, constant: 10),
            utilityToggleButton.trailingAnchor.constraint(equalTo: controlBar.trailingAnchor),
            utilityToggleButton.centerYAnchor.constraint(equalTo: controlBar.centerYAnchor),

            groupCollectionView.topAnchor.constraint(equalTo: controlBar.bottomAnchor, constant: 4),
            groupCollectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            groupCollectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            groupCollectionHeightConstraint,

            tableView.topAnchor.constraint(equalTo: groupCollectionView.bottomAnchor, constant: 6),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    // MARK: - Data Computation

    private func resolveEnabledAndDisabledPools(
        inPrivacy: Bool,
        defaultGroupName: String
    ) -> (enabled: [CmsSite], disabled: [DisabledSiteEntry]) {
        let overrides = store.storage.siteOverrides()
        let hiddenOverrides = overrides.filter { $0.value.hidden == true }

        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            let demoSites = SimulatorDemoFixtures.sites
            var enabledDemo: [CmsSite] = []
            var disabledDemo: [DisabledSiteEntry] = []
            for site in demoSites {
                if hiddenOverrides[site.key]?.hidden == true {
                    let grp = site.group.trimmingCharacters(in: .whitespacesAndNewlines)
                    disabledDemo.append(
                        DisabledSiteEntry(
                            key: site.key,
                            overrideKeys: [site.key],
                            name: site.name,
                            group: grp.isEmpty ? defaultGroupName : grp,
                            supported: site.supported,
                            unsupportedReason: site.unsupportedReason,
                            isPrivate: site.isEffectivelyPrivate
                        )
                    )
                } else {
                    enabledDemo.append(site)
                }
            }
            return (enabledDemo, disabledDemo)
        }
        #endif

        let enabledSites = store.config.sites.filter { site in
            inPrivacy ? true : !site.isEffectivelyPrivate
        }

        guard !hiddenOverrides.isEmpty else {
            return (enabledSites, [])
        }

        let enabledKeys = Set(store.config.sites.map(\.key))
        var disabledList: [DisabledSiteEntry] = []
        var seenDisabledKeys = Set<String>()
        var matchedOverrideKeys = Set<String>()

        for owner in store.config.siteOwners {
            guard owner.isEnabled,
                  (inPrivacy || !owner.isPrivate),
                  !enabledKeys.contains(owner.canonicalKey)
            else { continue }

            let matchingKeys = matchingHiddenKeys(for: owner, in: hiddenOverrides)
            guard !matchingKeys.isEmpty, seenDisabledKeys.insert(owner.canonicalKey).inserted else { continue }
            matchedOverrideKeys.formUnion(matchingKeys)

            let displayName = owner.siteName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? owner.rawKey
                : owner.siteName
            let displayGroup = owner.subscriptionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? defaultGroupName
                : owner.subscriptionName
            disabledList.append(
                DisabledSiteEntry(
                    key: owner.canonicalKey,
                    overrideKeys: matchingKeys,
                    name: displayName,
                    group: displayGroup,
                    supported: owner.isSupported,
                    unsupportedReason: owner.unsupportedReason,
                    isPrivate: owner.isPrivate
                )
            )
        }

        for (rawKey, ov) in hiddenOverrides where !matchedOverrideKeys.contains(rawKey) {
            let isPriv = (ov.isPrivate == true) || store.config.isPrivateSiteKey(rawKey)
            guard inPrivacy || !isPriv else { continue }
            guard seenDisabledKeys.insert(rawKey).inserted else { continue }
            let name = (ov.name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                ? ov.name!
                : rawKey
            let grp = (ov.group?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                ? ov.group!
                : defaultGroupName
            disabledList.append(
                DisabledSiteEntry(
                    key: rawKey,
                    overrideKeys: [rawKey],
                    name: name,
                    group: grp,
                    supported: true,
                    unsupportedReason: "",
                    isPrivate: isPriv
                )
            )
        }

        return (enabledSites, disabledList)
    }

    private func matchingHiddenKeys(
        for owner: SiteOwnershipRecord,
        in hiddenOverrides: [String: SiteOverride]
    ) -> [String] {
        var matches: [String] = []
        let scoped = owner.subscriptionId.isEmpty
            ? ""
            : CmsSite.canonicalScopedKey(rawKey: owner.rawKey, subscriptionId: owner.subscriptionId)
        let suffixed = owner.subscriptionId.isEmpty ? "" : "\(owner.rawKey)_\(owner.subscriptionId)"

        for key in hiddenOverrides.keys {
            let clean = key.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean == owner.canonicalKey || clean == owner.rawKey {
                matches.append(key)
                continue
            }
            if !scoped.isEmpty && (clean == scoped || clean == suffixed) {
                matches.append(key)
                continue
            }
            if clean.hasPrefix("["),
               let data = clean.data(using: .utf8),
               let arr = (try? JSONSerialization.jsonObject(with: data)) as? [String],
               arr.count == 3
            {
                let subId = arr[0]
                let siteKey = arr[1]
                let subOk = subId.isEmpty || subId == owner.subscriptionId
                let keyOk = siteKey == owner.canonicalKey
                    || siteKey == owner.rawKey
                    || (!suffixed.isEmpty && siteKey == suffixed)
                if subOk && keyOk {
                    matches.append(key)
                }
            }
        }
        return matches
    }

    private func rebuildData() {
        let inPrivacy = store.isPrivacySpaceUnlocked
        let defaultGroupName = inPrivacy ? "隐私分组" : "默认分组"
        let activeKey = store.activeSite?.key ?? ""
        let pools = resolveEnabledAndDisabledPools(inPrivacy: inPrivacy, defaultGroupName: defaultGroupName)
        let rawPool = pools.enabled
        let allDisabled = pools.disabled

        let hasRegularSites = rawPool.contains { !$0.isPickerHiddenUtilitySite && !$0.isBannerNoticeSite }
        let hiddenUtilityCount = rawPool.filter { $0.isPickerHiddenUtilitySite || $0.isBannerNoticeSite }.count

        let visiblePool: [CmsSite]
        if showHiddenUtilitySites || !hasRegularSites {
            visiblePool = rawPool
        } else {
            visiblePool = rawPool.filter { site in
                site.key == activeKey || (!site.isPickerHiddenUtilitySite && !site.isBannerNoticeSite)
            }
        }

        navigationItem.title = "源管理"

        let disabledTitle = allDisabled.isEmpty ? "已停用" : "已停用 (\(allDisabled.count))"
        statusSegmentedControl.setTitle("全部", forSegmentAt: StatusFilter.all.rawValue)
        statusSegmentedControl.setTitle("已启用", forSegmentAt: StatusFilter.enabled.rawValue)
        statusSegmentedControl.setTitle(disabledTitle, forSegmentAt: StatusFilter.disabled.rawValue)

        let hideEnabledControls = (statusFilter == .disabled)
        controlBar.isHidden = hideEnabledControls
        controlBarHeightConstraint.constant = hideEnabledControls ? 0 : 34
        groupCollectionView.isHidden = hideEnabledControls
        groupCollectionHeightConstraint.constant = hideEnabledControls ? 0 : 34

        utilityToggleButton.isHidden = (hiddenUtilityCount == 0)
        utilityToggleButton.setTitle(
            showHiddenUtilitySites ? "隐藏公告/工具源 (\(hiddenUtilityCount))" : "显示公告/工具源 (\(hiddenUtilityCount))",
            for: .normal
        )

        // Compute groups
        var countsByGroup: [String: Int] = ["全部": visiblePool.count]
        var orderedGroups: [String] = ["全部"]
        for site in visiblePool {
            let grp = site.group.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? defaultGroupName
                : site.group.trimmingCharacters(in: .whitespacesAndNewlines)
            if countsByGroup[grp] == nil {
                orderedGroups.append(grp)
            }
            countsByGroup[grp, default: 0] += 1
        }
        if !orderedGroups.contains(selectedGroup) {
            selectedGroup = "全部"
        }
        groupTitles = orderedGroups.map { ($0, countsByGroup[$0] ?? 0) }

        // Pinned keys from storage.pickerSiteOrder()
        let storedOrder = store.storage.pickerSiteOrder()
        pinnedKeySet = Set(storedOrder)

        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var nextSections: [SiteSection] = []

        if statusFilter != .disabled {
            let filtered = visiblePool.filter { site in
                if onlyAvailable && !site.supported { return false }
                let grp = site.group.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? defaultGroupName
                    : site.group.trimmingCharacters(in: .whitespacesAndNewlines)
                if selectedGroup != "全部" && grp != selectedGroup { return false }
                guard !query.isEmpty else { return true }
                let badgeTitle = SiteCapabilityBadge.resolve(for: site).title.lowercased()
                return site.name.lowercased().contains(query)
                    || grp.lowercased().contains(query)
                    || site.api.lowercased().contains(query)
                    || badgeTitle.contains(query)
            }

            var pinnedSites: [CmsSite] = []
            var availableByGroup: [String: [CmsSite]] = [:]
            var availableGroupOrder: [String] = []
            var restrictedSites: [CmsSite] = []

            for site in filtered {
                if pinnedKeySet.contains(site.key) {
                    pinnedSites.append(site)
                    continue
                }
                if !site.supported {
                    restrictedSites.append(site)
                    continue
                }
                let grp = site.group.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? defaultGroupName
                    : site.group.trimmingCharacters(in: .whitespacesAndNewlines)
                if availableByGroup[grp] == nil {
                    availableGroupOrder.append(grp)
                }
                availableByGroup[grp, default: []].append(site)
            }

            let orderIndex = Dictionary(uniqueKeysWithValues: storedOrder.enumerated().map { ($1, $0) })
            pinnedSites.sort { (orderIndex[$0.key] ?? Int.max) < (orderIndex[$1.key] ?? Int.max) }

            if !pinnedSites.isEmpty {
                nextSections.append(
                    SiteSection(
                        title: "已置顶 (\(pinnedSites.count))",
                        items: pinnedSites.map { .enabled($0) }
                    )
                )
            }
            for grp in availableGroupOrder {
                if let list = availableByGroup[grp], !list.isEmpty {
                    nextSections.append(
                        SiteSection(
                            title: "\(grp) (\(list.count))",
                            items: list.map { .enabled($0) }
                        )
                    )
                }
            }
            if !restrictedSites.isEmpty {
                nextSections.append(
                    SiteSection(
                        title: "受限 / 待适配 (\(restrictedSites.count))",
                        items: restrictedSites.map { .enabled($0) }
                    )
                )
            }
        }

        if statusFilter != .enabled {
            let filteredDisabled = allDisabled.filter { entry in
                guard !query.isEmpty else { return true }
                return entry.name.lowercased().contains(query)
                    || entry.group.lowercased().contains(query)
                    || entry.key.lowercased().contains(query)
            }
            if !filteredDisabled.isEmpty {
                nextSections.append(
                    SiteSection(
                        title: "已停用站点 (\(filteredDisabled.count))",
                        items: filteredDisabled.map { .disabled($0) }
                    )
                )
            }
        }

        sections = nextSections
        groupCollectionView.reloadData()
        tableView.reloadData()
        updateEmptyState()
    }

    private func updateEmptyState() {
        guard sections.isEmpty else {
            tableView.backgroundView = nil
            return
        }
        let container = UIView()
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            label.text = "未找到匹配「\(searchQuery)」的片源"
        } else if statusFilter == .disabled {
            label.text = "暂无已停用的片源站点"
        } else {
            label.text = "暂无可切换片源，请先导入订阅配置"
        }
        label.font = MarcoTypography.body
        label.textColor = MarcoColors.secondaryText
        label.textAlignment = .center
        label.numberOfLines = 0
        container.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: container.centerYAnchor, constant: -24),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: container.leadingAnchor, constant: 28),
            label.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -28),
        ])
        tableView.backgroundView = container
    }

    // MARK: - Pinning & Enable/Disable Overrides

    private func togglePin(for site: CmsSite) {
        var order = store.storage.pickerSiteOrder()
        if let idx = order.firstIndex(of: site.key) {
            order.remove(at: idx)
        } else {
            order.insert(site.key, at: 0)
        }
        store.storage.savePickerSiteOrder(order)
        store.reloadConfig()
        rebuildData()
    }

    private func setPreferredSite(_ site: CmsSite) {
        store.storage.updatePreferences { prefs in
            prefs.preferredSiteKey = site.key
        }
        MarcoHaptics.success()
    }

    private func disableSite(_ site: CmsSite) {
        var overrides = store.storage.siteOverrides()
        var ov = overrides[site.key] ?? SiteOverride()
        ov.hidden = true
        overrides[site.key] = ov
        store.storage.saveSiteOverrides(overrides)
        store.reloadConfig()
        rebuildData()
    }

    private func enableDisabledSite(_ entry: DisabledSiteEntry) {
        var overrides = store.storage.siteOverrides()
        var keysToClear = Set(entry.overrideKeys)
        keysToClear.insert(entry.key)
        for key in keysToClear {
            if var ov = overrides[key] {
                ov.hidden = nil
                if ov.isEmpty {
                    overrides.removeValue(forKey: key)
                } else {
                    overrides[key] = ov
                }
            }
        }
        store.storage.saveSiteOverrides(overrides)
        store.reloadConfig()
        rebuildData()
        MarcoHaptics.success()
    }

    // MARK: - Actions

    @objc private func handleClose() {
        dismiss(animated: true)
    }

    @objc private func handleOpenSubscriptionImport() {
        let host = presentingViewController
        dismiss(animated: true) { [store] in
            if let host = host {
                AddResourceLibraryViewController.presentSubscriptionImportSheet(from: host, store: store)
            }
        }
    }

    @objc private func handleStatusFilterChanged() {
        MarcoHaptics.selection()
        statusFilter = StatusFilter(rawValue: statusSegmentedControl.selectedSegmentIndex) ?? .all
        rebuildData()
    }

    @objc private func handleOnlyAvailableChanged() {
        MarcoHaptics.selection()
        onlyAvailable = onlyAvailableSwitch.isOn
        rebuildData()
    }

    @objc private func handleToggleUtilitySites() {
        MarcoHaptics.selection()
        showHiddenUtilitySites.toggle()
        rebuildData()
    }

    @objc private func handleStateChanged() {
        rebuildData()
    }

    // MARK: - UISearchBarDelegate

    public func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        searchQuery = searchText
        rebuildData()
    }

    public func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
    }

    // MARK: - Group CollectionView

    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        groupTitles.count
    }

    public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: SiteGroupChipCell.reuseIdentifier,
            for: indexPath
        ) as! SiteGroupChipCell
        let entry = groupTitles[indexPath.item]
        cell.configure(title: "\(entry.name) (\(entry.count))", selected: entry.name == selectedGroup)
        return cell
    }

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard indexPath.item < groupTitles.count else { return }
        MarcoHaptics.selection()
        selectedGroup = groupTitles[indexPath.item].name
        rebuildData()
    }

    // MARK: - TableView DataSource & Delegate

    public func numberOfSections(in tableView: UITableView) -> Int {
        sections.count
    }

    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections[section].items.count
    }

    public func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        sections[section].title
    }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let item = sections[indexPath.section].items[indexPath.row]
        switch item {
        case .enabled(let site):
            let cell = tableView.dequeueReusableCell(
                withIdentifier: SitePickerRowCell.reuseIdentifier,
                for: indexPath
            ) as! SitePickerRowCell
            let isSelected = (site.key == store.activeSite?.key)
            let isPinned = pinnedKeySet.contains(site.key)
            cell.configure(site: site, isSelected: isSelected, isPinned: isPinned)
            cell.onTogglePin = { [weak self] in
                self?.togglePin(for: site)
            }
            cell.onToggleEnabled = { [weak self] isEnabled in
                guard !isEnabled else { return }
                self?.disableSite(site)
            }
            return cell

        case .disabled(let entry):
            let cell = tableView.dequeueReusableCell(
                withIdentifier: DisabledSiteRowCell.reuseIdentifier,
                for: indexPath
            ) as! DisabledSiteRowCell
            var parts: [String] = []
            if !entry.group.isEmpty { parts.append(entry.group) }
            if !entry.supported && !entry.unsupportedReason.isEmpty {
                parts.append(entry.unsupportedReason)
            } else {
                parts.append("点击右侧重新启用")
            }
            cell.configure(name: entry.name, subtitle: parts.joined(separator: " · "))
            cell.onReenableTapped = { [weak self] in
                self?.enableDisabledSite(entry)
            }
            return cell
        }
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let item = sections[indexPath.section].items[indexPath.row]
        switch item {
        case .enabled(let site):
            guard site.supported else {
                MarcoHaptics.warning()
                let alert = UIAlertController(
                    title: "\(site.name) 暂不可用",
                    message: site.unsupportedReason,
                    preferredStyle: .alert
                )
                alert.addAction(UIAlertAction(title: "知道了", style: .default))
                present(alert, animated: true)
                return
            }
            MarcoHaptics.selection()
            store.selectSite(site)
            dismiss(animated: true) { [onSelected] in
                onSelected?(site)
            }

        case .disabled(let entry):
            enableDisabledSite(entry)
        }
    }

    public func tableView(
        _ tableView: UITableView,
        leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        let item = sections[indexPath.section].items[indexPath.row]
        guard case .enabled(let site) = item else { return nil }
        let isPinned = pinnedKeySet.contains(site.key)
        let pinAction = UIContextualAction(
            style: .normal,
            title: isPinned ? "取消置顶" : "置顶"
        ) { [weak self] _, _, done in
            self?.togglePin(for: site)
            done(true)
        }
        pinAction.backgroundColor = isPinned ? MarcoColors.secondaryText : MarcoColors.ratingGold
        pinAction.image = UIImage(systemName: isPinned ? "pin.slash" : "pin.fill")
        let cfg = UISwipeActionsConfiguration(actions: [pinAction])
        cfg.performsFirstActionWithFullSwipe = true
        return cfg
    }

    public func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        let item = sections[indexPath.section].items[indexPath.row]
        switch item {
        case .enabled(let site):
            let disableAction = UIContextualAction(style: .destructive, title: "停用") { [weak self] _, _, done in
                self?.disableSite(site)
                done(true)
            }
            disableAction.image = UIImage(systemName: "eye.slash")
            let cfg = UISwipeActionsConfiguration(actions: [disableAction])
            cfg.performsFirstActionWithFullSwipe = false
            return cfg

        case .disabled(let entry):
            let enableAction = UIContextualAction(style: .normal, title: "重新启用") { [weak self] _, _, done in
                self?.enableDisabledSite(entry)
                done(true)
            }
            enableAction.backgroundColor = MarcoColors.accentTint
            enableAction.image = UIImage(systemName: "eye")
            let cfg = UISwipeActionsConfiguration(actions: [enableAction])
            cfg.performsFirstActionWithFullSwipe = true
            return cfg
        }
    }

    public func tableView(
        _ tableView: UITableView,
        contextMenuConfigurationForRowAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        let item = sections[indexPath.section].items[indexPath.row]
        switch item {
        case .enabled(let site):
            let isPinned = pinnedKeySet.contains(site.key)
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                let pinAction = UIAction(
                    title: isPinned ? "取消置顶" : "置顶",
                    image: UIImage(systemName: isPinned ? "pin.slash" : "pin.fill")
                ) { _ in
                    self?.togglePin(for: site)
                }
                let defaultAction = UIAction(
                    title: "设为默认启动片源",
                    image: UIImage(systemName: "checkmark.seal")
                ) { _ in
                    self?.setPreferredSite(site)
                }
                let disableAction = UIAction(
                    title: "停用此片源",
                    image: UIImage(systemName: "eye.slash"),
                    attributes: .destructive
                ) { _ in
                    self?.disableSite(site)
                }
                return UIMenu(title: site.name, children: [pinAction, defaultAction, disableAction])
            }

        case .disabled(let entry):
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                let enableAction = UIAction(
                    title: "重新启用",
                    image: UIImage(systemName: "eye")
                ) { _ in
                    self?.enableDisabledSite(entry)
                }
                return UIMenu(title: entry.name, children: [enableAction])
            }
        }
    }
}

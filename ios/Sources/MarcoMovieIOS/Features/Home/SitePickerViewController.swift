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

// MARK: - Site Picker Row Cell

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
    private let starButton = UIButton(type: .system)

    var onTogglePin: (() -> Void)?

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

        starButton.translatesAutoresizingMaskIntoConstraints = false
        starButton.addTarget(self, action: #selector(handleStarTapped), for: .touchUpInside)
        starButton.accessibilityLabel = "置顶片源"
        contentView.addSubview(starButton)

        NSLayoutConstraint.activate([
            checkView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            checkView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            checkView.widthAnchor.constraint(equalToConstant: 20),
            checkView.heightAnchor.constraint(equalToConstant: 20),

            textStack.leadingAnchor.constraint(equalTo: checkView.trailingAnchor, constant: 12),
            textStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            textStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: starButton.leadingAnchor, constant: -8),

            badgeLabel.topAnchor.constraint(equalTo: badgeContainer.topAnchor, constant: 2.5),
            badgeLabel.bottomAnchor.constraint(equalTo: badgeContainer.bottomAnchor, constant: -2.5),
            badgeLabel.leadingAnchor.constraint(equalTo: badgeContainer.leadingAnchor, constant: 6),
            badgeLabel.trailingAnchor.constraint(equalTo: badgeContainer.trailingAnchor, constant: -6),

            starButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10),
            starButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            starButton.widthAnchor.constraint(equalToConstant: 40),
            starButton.heightAnchor.constraint(equalToConstant: 40),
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

        let starImg = MarcoSymbols.image(
            isPinned ? "star.fill" : "star",
            pointSize: 16,
            weight: .medium,
            hierarchicalColor: isPinned ? MarcoColors.ratingGold : MarcoColors.tertiaryText
        )
        starButton.setImage(starImg, for: .normal)
        starButton.tintColor = isPinned ? MarcoColors.ratingGold : MarcoColors.tertiaryText
        starButton.accessibilityLabel = isPinned ? "取消置顶" : "置顶片源"
    }

    @objc private func handleStarTapped() {
        MarcoHaptics.selection()
        onTogglePin?()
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

// MARK: - Site Picker View Controller

/// Searchable grouped site picker modal hiding utility/banner notice sites by default,
/// with `"仅看可用"` toggle, star-pinning (`storage.pickerSiteOrder()` / `siteOverrides`),
/// and 9 runtime capability badges (`原生`, `网盘`, `JS`, `Python`, `规则`, `CatPaw`, `网关`, `媒体库`, `受限`).
public final class SitePickerViewController: UIViewController,
    UISearchBarDelegate,
    UITableViewDataSource,
    UITableViewDelegate,
    UICollectionViewDataSource,
    UICollectionViewDelegate
{
    private struct SiteSection {
        let title: String
        let sites: [CmsSite]
    }

    private let store: AppStateStore
    private let onSelected: ((CmsSite) -> Void)?

    private var searchQuery: String = ""
    private var selectedGroup: String = "全部"
    private var onlyAvailable: Bool = false
    private var showHiddenUtilitySites: Bool = false

    private var groupTitles: [(name: String, count: Int)] = []
    private var sections: [SiteSection] = []
    private var pinnedKeySet = Set<String>()

    private let searchBar = UISearchBar()
    private let controlBar = UIView()
    private let onlyAvailableLabel = UILabel()
    private let onlyAvailableSwitch = UISwitch()
    private let utilityToggleButton = UIButton(type: .system)
    private var groupCollectionView: UICollectionView!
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

        controlBar.translatesAutoresizingMaskIntoConstraints = false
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
        onlyAvailableSwitch.transform = CGAffineTransform(scaleX: 0.86, y: 0.86)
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
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            searchBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),

            controlBar.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 2),
            controlBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            controlBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            controlBar.heightAnchor.constraint(equalToConstant: 36),

            onlyAvailableLabel.leadingAnchor.constraint(equalTo: controlBar.leadingAnchor),
            onlyAvailableLabel.centerYAnchor.constraint(equalTo: controlBar.centerYAnchor),

            onlyAvailableSwitch.leadingAnchor.constraint(equalTo: onlyAvailableLabel.trailingAnchor, constant: 8),
            onlyAvailableSwitch.centerYAnchor.constraint(equalTo: controlBar.centerYAnchor),

            utilityToggleButton.leadingAnchor.constraint(greaterThanOrEqualTo: onlyAvailableSwitch.trailingAnchor, constant: 10),
            utilityToggleButton.trailingAnchor.constraint(equalTo: controlBar.trailingAnchor),
            utilityToggleButton.centerYAnchor.constraint(equalTo: controlBar.centerYAnchor),

            groupCollectionView.topAnchor.constraint(equalTo: controlBar.bottomAnchor, constant: 6),
            groupCollectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            groupCollectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            groupCollectionView.heightAnchor.constraint(equalToConstant: 34),

            tableView.topAnchor.constraint(equalTo: groupCollectionView.bottomAnchor, constant: 6),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    // MARK: - Data Computation

    private func rawSitesPool() -> [CmsSite] {
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            return SimulatorDemoFixtures.sites
        }
        #endif
        let inPrivacy = store.isPrivacySpaceUnlocked
        return store.config.sites.filter { site in
            inPrivacy ? true : !site.isEffectivelyPrivate
        }
    }

    private func rebuildData() {
        let inPrivacy = store.isPrivacySpaceUnlocked
        let defaultGroupName = inPrivacy ? "隐私分组" : "默认分组"
        let activeKey = store.activeSite?.key ?? ""
        let rawPool = rawSitesPool()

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

        utilityToggleButton.isHidden = (hiddenUtilityCount == 0)
        utilityToggleButton.setTitle(
            showHiddenUtilitySites ? "隐藏公告/工具源 (\(hiddenUtilityCount))" : "显示公告/工具源 (\(hiddenUtilityCount))",
            for: .normal
        )

        let totalCount = visiblePool.count
        let availableCount = visiblePool.filter(\.supported).count
        let prefix = inPrivacy ? "切换隐私片源" : "切换片源"
        navigationItem.title = "\(prefix) (\(availableCount)/\(totalCount))"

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

        // Filter by group, availability & search
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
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

        // Partition into pinned, grouped available, and restricted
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

        // Keep pinned sites in exact pickerSiteOrder rank
        let orderIndex = Dictionary(uniqueKeysWithValues: storedOrder.enumerated().map { ($1, $0) })
        pinnedSites.sort { (orderIndex[$0.key] ?? Int.max) < (orderIndex[$1.key] ?? Int.max) }

        var nextSections: [SiteSection] = []
        if !pinnedSites.isEmpty {
            nextSections.append(SiteSection(title: "已置顶 (\(pinnedSites.count))", sites: pinnedSites))
        }
        for grp in availableGroupOrder {
            if let list = availableByGroup[grp], !list.isEmpty {
                nextSections.append(SiteSection(title: "\(grp) (\(list.count))", sites: list))
            }
        }
        if !restrictedSites.isEmpty {
            nextSections.append(SiteSection(title: "受限 / 待适配 (\(restrictedSites.count))", sites: restrictedSites))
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
        label.text = searchQuery.isEmpty ? "暂无可切换片源，请先导入订阅配置" : "未找到匹配「\(searchQuery)」的片源"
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

    // MARK: - Pinning & Overrides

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

    private func hideSite(_ site: CmsSite) {
        var overrides = store.storage.siteOverrides()
        var ov = overrides[site.key] ?? SiteOverride()
        ov.hidden = true
        overrides[site.key] = ov
        store.storage.saveSiteOverrides(overrides)
        store.reloadConfig()
        rebuildData()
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
        sections[section].sites.count
    }

    public func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        sections[section].title
    }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: SitePickerRowCell.reuseIdentifier, for: indexPath) as! SitePickerRowCell
        let site = sections[indexPath.section].sites[indexPath.row]
        let isSelected = (site.key == store.activeSite?.key)
        let isPinned = pinnedKeySet.contains(site.key)
        cell.configure(site: site, isSelected: isSelected, isPinned: isPinned)
        cell.onTogglePin = { [weak self] in
            self?.togglePin(for: site)
        }
        return cell
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let site = sections[indexPath.section].sites[indexPath.row]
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
    }

    public func tableView(
        _ tableView: UITableView,
        contextMenuConfigurationForRowAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        let site = sections[indexPath.section].sites[indexPath.row]
        let isPinned = pinnedKeySet.contains(site.key)
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let pinAction = UIAction(
                title: isPinned ? "取消置顶" : "置顶片源",
                image: UIImage(systemName: isPinned ? "star.slash" : "star.fill")
            ) { _ in
                self?.togglePin(for: site)
            }
            let defaultAction = UIAction(
                title: "设为默认启动片源",
                image: UIImage(systemName: "checkmark.seal")
            ) { _ in
                self?.setPreferredSite(site)
            }
            let hideAction = UIAction(
                title: "隐藏此片源",
                image: UIImage(systemName: "eye.slash"),
                attributes: .destructive
            ) { _ in
                self?.hideSite(site)
            }
            return UIMenu(title: site.name, children: [pinAction, defaultAction, hideAction])
        }
    }
}

// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Reorderable Home Sections Visibility & Order Customizer

import MarcoIOSCore
import UIKit

// MARK: - Section Metadata Descriptor

private struct HomeSectionDescriptor {
    let id: String
    let title: String
    let subtitle: String
    let symbolName: String
    let badgeColor: UIColor

    static let catalog: [HomeSectionDescriptor] = [
        HomeSectionDescriptor(
            id: "watch_history",
            title: "继续观看",
            subtitle: "最近观看进度与续播卡片",
            symbolName: "clock.fill",
            badgeColor: UIColor(red: 0.04, green: 0.48, blue: 0.92, alpha: 1.0)
        ),
        HomeSectionDescriptor(
            id: "disc_widescreen_radar",
            title: "光影风向标",
            subtitle: "16:9 横版宽银幕热点剧影推荐",
            symbolName: "film.fill",
            badgeColor: UIColor(red: 0.34, green: 0.34, blue: 0.84, alpha: 1.0)
        ),
        HomeSectionDescriptor(
            id: "disc_editorial_picks",
            title: "月度策划",
            subtitle: "精选主题合集大卡（剧集 / 综艺 / 口碑）",
            symbolName: "sparkles",
            badgeColor: UIColor(red: 0.14, green: 0.62, blue: 0.64, alpha: 1.0)
        ),
        HomeSectionDescriptor(
            id: "disc_hot_stream",
            title: "热播剧影榜",
            subtitle: "2:3 竖版精排热播榜单",
            symbolName: "flame.fill",
            badgeColor: UIColor(red: 0.92, green: 0.48, blue: 0.12, alpha: 1.0)
        ),
        HomeSectionDescriptor(
            id: "disc_mood_capsules",
            title: "灵感片单",
            subtitle: "斜叠迷你影票情绪与题材分组",
            symbolName: "square.stack.fill",
            badgeColor: UIColor(red: 0.88, green: 0.24, blue: 0.48, alpha: 1.0)
        ),
        HomeSectionDescriptor(
            id: "disc_studio_galleries",
            title: "影业档案室",
            subtitle: "品牌厂牌与工作室经典折扇卡",
            symbolName: "rectangle.stack.fill",
            badgeColor: UIColor(red: 0.54, green: 0.34, blue: 0.86, alpha: 1.0)
        ),
        HomeSectionDescriptor(
            id: "disc_poster_mosaics",
            title: "口碑典藏馆",
            subtitle: "三排交错海报墙马赛克专题",
            symbolName: "square.grid.3x2.fill",
            badgeColor: UIColor(red: 0.16, green: 0.64, blue: 0.38, alpha: 1.0)
        ),
        HomeSectionDescriptor(
            id: "source_updates",
            title: "片源最新更新",
            subtitle: "当前已选片源的最新片库与分类筛选栏",
            symbolName: "square.3.stack.3d",
            badgeColor: UIColor(red: 0.84, green: 0.24, blue: 0.28, alpha: 1.0)
        ),
    ]

    static let byId: [String: HomeSectionDescriptor] = Dictionary(
        uniqueKeysWithValues: catalog.map { ($0.id, $0) }
    )

    static func descriptor(for id: String) -> HomeSectionDescriptor {
        byId[id] ?? HomeSectionDescriptor(
            id: id,
            title: id,
            subtitle: "首页内容模块",
            symbolName: "square.grid.2x2.fill",
            badgeColor: MarcoColors.accentTint
        )
    }
}

// MARK: - Section Row Cell with Icon Badge & Visibility Switch

private final class HomeSectionOrderCell: UITableViewCell {
    static let reuseIdentifier = "HomeSectionOrderCell"

    private let iconBadge = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let toggleSwitch = UISwitch()
    private var onToggle: ((Bool) -> Void)?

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
        selectionStyle = .none

        iconBadge.translatesAutoresizingMaskIntoConstraints = false
        iconBadge.applyContinuousCorners(8)
        contentView.addSubview(iconBadge)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconBadge.addSubview(iconView)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = MarcoTypography.cardTitle
        titleLabel.textColor = MarcoColors.primaryText
        contentView.addSubview(titleLabel)

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = MarcoTypography.caption
        subtitleLabel.textColor = MarcoColors.secondaryText
        subtitleLabel.numberOfLines = 2
        contentView.addSubview(subtitleLabel)

        toggleSwitch.translatesAutoresizingMaskIntoConstraints = false
        toggleSwitch.onTintColor = MarcoColors.accentTint
        toggleSwitch.addTarget(self, action: #selector(handleSwitchChanged), for: .valueChanged)
        contentView.addSubview(toggleSwitch)

        NSLayoutConstraint.activate([
            iconBadge.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            iconBadge.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            iconBadge.widthAnchor.constraint(equalToConstant: 30),
            iconBadge.heightAnchor.constraint(equalToConstant: 30),

            iconView.centerXAnchor.constraint(equalTo: iconBadge.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBadge.centerYAnchor),

            toggleSwitch.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10),
            toggleSwitch.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),

            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            titleLabel.leadingAnchor.constraint(equalTo: iconBadge.trailingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: toggleSwitch.leadingAnchor, constant: -10),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: toggleSwitch.leadingAnchor, constant: -10),
            subtitleLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
        ])
    }

    func configure(descriptor: HomeSectionDescriptor, isVisible: Bool, onToggle: @escaping (Bool) -> Void) {
        self.onToggle = onToggle
        iconBadge.backgroundColor = descriptor.badgeColor
        iconView.image = MarcoSymbols.image(
            descriptor.symbolName,
            pointSize: 14,
            weight: .semibold,
            hierarchicalColor: .white
        )
        titleLabel.text = descriptor.title
        subtitleLabel.text = descriptor.subtitle
        toggleSwitch.isOn = isVisible
        titleLabel.alpha = isVisible ? 1.0 : 0.55
        subtitleLabel.alpha = isVisible ? 1.0 : 0.55
        iconBadge.alpha = isVisible ? 1.0 : 0.45
    }

    @objc private func handleSwitchChanged() {
        MarcoHaptics.selection()
        let on = toggleSwitch.isOn
        titleLabel.alpha = on ? 1.0 : 0.55
        subtitleLabel.alpha = on ? 1.0 : 0.55
        iconBadge.alpha = on ? 1.0 : 0.45
        onToggle?(on)
    }
}

// MARK: - Home Sections Order View Controller

/// Reorderable & toggleable editor for `PlaybackPreferences.homeSectionOrder`,
/// `homeSectionHidden`, and `showHeroBanner` with immediate `.marcoStateDidChange` sync.
public final class HomeSectionsOrderViewController: UITableViewController {
    private let store: AppStateStore
    private var orderedIds: [String] = []
    private var hiddenSet: Set<String> = []
    private var showHeroBanner: Bool = true

    public init(store: AppStateStore = .shared) {
        self.store = store
        super.init(style: .insetGrouped)
        self.title = "首页板块排序"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public static func presentSheet(from presenter: UIViewController, store: AppStateStore = .shared) {
        let vc = HomeSectionsOrderViewController(store: store)
        vc.navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "完成",
            style: .done,
            target: vc,
            action: #selector(closePresentedSheet)
        )
        let options = MarcoModalOptions(
            detents: [.large],
            preferredFormSheetSize: CGSize(width: 520, height: 640),
            wrapInNavigationController: true
        )
        MarcoModalPresenter.present(vc, from: presenter, options: options)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "首页板块排序"
        navigationItem.largeTitleDisplayMode = .never
        tableView.backgroundColor = MarcoColors.canvasBackground
        tableView.contentInset.bottom = 24
        tableView.verticalScrollIndicatorInsets.bottom = 24
        tableView.register(HomeSectionOrderCell.self, forCellReuseIdentifier: HomeSectionOrderCell.reuseIdentifier)
        tableView.isEditing = true
        tableView.allowsSelectionDuringEditing = true

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "恢复默认",
            style: .plain,
            target: self,
            action: #selector(resetToDefaultsTapped)
        )

        loadFromPreferences()
    }

    @objc private func closePresentedSheet() {
        dismiss(animated: true)
    }

    private func loadFromPreferences() {
        let prefs = store.storage.preferences()
        let defaults = PlaybackPreferences.defaultHomeSectionOrder
        var merged: [String] = []
        var seen = Set<String>()
        for id in prefs.homeSectionOrder where defaults.contains(id) && seen.insert(id).inserted {
            merged.append(id)
        }
        for id in defaults where seen.insert(id).inserted {
            merged.append(id)
        }
        orderedIds = merged
        hiddenSet = Set(prefs.homeSectionHidden)
        showHeroBanner = prefs.showHeroBanner
        tableView.reloadData()
    }

    private func persistChanges() {
        let discoveryIds: Set<String> = [
            "disc_widescreen_radar",
            "disc_editorial_picks",
            "disc_hot_stream",
            "disc_mood_capsules",
            "disc_studio_galleries",
            "disc_poster_mosaics",
        ]
        let anyDiscoveryVisible = discoveryIds.contains { !hiddenSet.contains($0) }
        let historyVisible = !hiddenSet.contains("watch_history")

        store.storage.updatePreferences { prefs in
            prefs.homeSectionOrder = orderedIds
            prefs.homeSectionHidden = Array(hiddenSet).sorted()
            prefs.showHeroBanner = showHeroBanner
            prefs.showContinueWatching = historyVisible
            prefs.showCuratedDiscovery = anyDiscoveryVisible
        }
        NotificationCenter.default.post(name: .marcoStateDidChange, object: store)
    }

    @objc private func resetToDefaultsTapped() {
        MarcoHaptics.medium()
        orderedIds = PlaybackPreferences.defaultHomeSectionOrder
        hiddenSet = []
        showHeroBanner = true
        persistChanges()
        tableView.reloadData()
    }

    // MARK: - UITableViewDataSource

    public override func numberOfSections(in tableView: UITableView) -> Int { 3 }

    public override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return "顶部影院焦点"
        case 1: return "首页板块开关与顺序（按住右侧三横线拖动排序）"
        case 2: return nil
        default: return nil
        }
    }

    public override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch section {
        case 0: return "控制首页顶部全幅高清焦点海报横幅的展示状态。"
        case 1: return "可单独开关每个板块并自由调整上下顺序，修改将实时同步至首页。"
        default: return nil
        }
    }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return 1
        case 1: return orderedIds.count
        case 2: return 1
        default: return 0
        }
    }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch indexPath.section {
        case 0:
            let cell = tableView.dequeueReusableCell(
                withIdentifier: HomeSectionOrderCell.reuseIdentifier,
                for: indexPath
            ) as! HomeSectionOrderCell
            let heroDesc = HomeSectionDescriptor(
                id: "hero_banner",
                title: "沉浸首推海报",
                subtitle: "顶部高清影院横幅与环境光晕",
                symbolName: "star.fill",
                badgeColor: UIColor(red: 0.94, green: 0.56, blue: 0.14, alpha: 1.0)
            )
            cell.configure(descriptor: heroDesc, isVisible: showHeroBanner) { [weak self] on in
                self?.showHeroBanner = on
                self?.persistChanges()
            }
            return cell

        case 1:
            let cell = tableView.dequeueReusableCell(
                withIdentifier: HomeSectionOrderCell.reuseIdentifier,
                for: indexPath
            ) as! HomeSectionOrderCell
            let id = orderedIds[indexPath.row]
            let desc = HomeSectionDescriptor.descriptor(for: id)
            let isVisible = !hiddenSet.contains(id)
            cell.configure(descriptor: desc, isVisible: isVisible) { [weak self] on in
                guard let self = self else { return }
                if on {
                    self.hiddenSet.remove(id)
                } else {
                    self.hiddenSet.insert(id)
                }
                self.persistChanges()
            }
            return cell

        default:
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            cell.backgroundColor = MarcoColors.cardSurface
            cell.textLabel?.text = "恢复默认顺序"
            cell.textLabel?.font = MarcoTypography.bodySemibold
            cell.textLabel?.textColor = MarcoColors.accentTint
            cell.textLabel?.textAlignment = .center
            return cell
        }
    }

    // MARK: - Reordering & Selection

    public override func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        indexPath.section == 1
    }

    public override func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool {
        indexPath.section == 1
    }

    public override func tableView(_ tableView: UITableView, editingStyleForRowAt indexPath: IndexPath) -> UITableViewCell.EditingStyle {
        .none
    }

    public override func tableView(_ tableView: UITableView, shouldIndentWhileEditingRowAt indexPath: IndexPath) -> Bool {
        false
    }

    public override func tableView(
        _ tableView: UITableView,
        targetIndexPathForMoveFromRowAt sourceIndexPath: IndexPath,
        toProposedIndexPath proposedDestinationIndexPath: IndexPath
    ) -> IndexPath {
        if proposedDestinationIndexPath.section < 1 {
            return IndexPath(row: 0, section: 1)
        }
        if proposedDestinationIndexPath.section > 1 {
            return IndexPath(row: max(0, orderedIds.count - 1), section: 1)
        }
        return proposedDestinationIndexPath
    }

    public override func tableView(
        _ tableView: UITableView,
        moveRowAt sourceIndexPath: IndexPath,
        to destinationIndexPath: IndexPath
    ) {
        guard sourceIndexPath.section == 1,
              destinationIndexPath.section == 1,
              sourceIndexPath.row < orderedIds.count,
              destinationIndexPath.row < orderedIds.count
        else { return }
        let moved = orderedIds.remove(at: sourceIndexPath.row)
        orderedIds.insert(moved, at: destinationIndexPath.row)
        MarcoHaptics.selection()
        persistChanges()
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 2 {
            resetToDefaultsTapped()
        }
    }
}

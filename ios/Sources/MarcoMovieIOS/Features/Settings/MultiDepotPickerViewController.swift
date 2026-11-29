// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Full Searchable Multi-Depot Switcher & Multi-Merge Sheet (Supports 24–256+ Sub-Depots)

import MarcoIOSCore
import UIKit

/// Native iOS / iPadOS multi-depot warehouse browser supporting unlimited sub-depots,
/// instant search filtering, single-tap switching, multi-depot merge, and warehouse directory refresh.
public final class MultiDepotPickerViewController: MarcoBaseSettingsTableController, UISearchResultsUpdating {
    private var subscription: SubscriptionEntry
    private var searchQuery: String = ""
    private var isMultiSelectMode: Bool = false
    private var selectedUrls = Set<String>()
    private var busyDepotUrl: String?
    private var isBusyGlobal: Bool = false
    private var mergeProgressText: String?
    private var activeTask: Task<Void, Never>?
    private let dismissOnSwitch: Bool
    private let onDepotUpdated: ((SubscriptionEntry) -> Void)?

    private let searchController = UISearchController(searchResultsController: nil)

    public init(
        subscription: SubscriptionEntry,
        dismissOnSwitch: Bool = false,
        onDepotUpdated: ((SubscriptionEntry) -> Void)? = nil
    ) {
        self.subscription = subscription
        self.dismissOnSwitch = dismissOnSwitch
        self.onDepotUpdated = onDepotUpdated
        super.init(pageTitle: "切换子仓库")
    }

    deinit {
        activeTask?.cancel()
    }

    /// Presents the picker in an adaptive iPad `.formSheet` or iPhone iOS 15+ detent sheet
    /// (falling back to `.pageSheet` on iOS 14) with synchronized theme and sheet radii.
    public static func presentSheet(
        from presenter: UIViewController,
        subscription: SubscriptionEntry,
        onUpdated: ((SubscriptionEntry) -> Void)? = nil
    ) {
        let picker = MultiDepotPickerViewController(
            subscription: subscription,
            dismissOnSwitch: true,
            onDepotUpdated: onUpdated
        )
        let host = MarcoModalPresenter.topPresenter(from: presenter)
        let nav = UINavigationController(rootViewController: picker)
        nav.overrideUserInterfaceStyle = MarcoThemeManager.shared.currentInterfaceStyle

        let isPadRegular = UIDevice.current.userInterfaceIdiom == .pad
            && host.traitCollection.horizontalSizeClass == .regular
        if isPadRegular {
            nav.modalPresentationStyle = .formSheet
            nav.preferredContentSize = CGSize(width: 580, height: 660)
            picker.preferredContentSize = CGSize(width: 580, height: 660)
        } else {
            nav.modalPresentationStyle = .pageSheet
            if #available(iOS 15.0, *), let sheet = nav.sheetPresentationController {
                sheet.detents = [.medium(), .large()]
                sheet.prefersGrabberVisible = true
                sheet.preferredCornerRadius = MarcoRadii.sheet
                sheet.selectedDetentIdentifier = .large
            }
        }
        host.present(nav, animated: true)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = MarcoThemeManager.shared.currentInterfaceStyle
        searchController.searchResultsUpdater = self
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = "搜索子仓库名称或地址（共 \(subscription.depots.count) 个）"
        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true

        rebuildNavBarItems()
    }

    private var filteredDepots: [CmsDepot] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return subscription.depots }
        return subscription.depots.filter {
            $0.name.lowercased().contains(q) || $0.url.lowercased().contains(q)
        }
    }

    private var selectAllTargetDepots: [CmsDepot] {
        let filtered = filteredDepots
        return filtered.isEmpty ? subscription.depots : filtered
    }

    private var areAllTargetDepotsSelected: Bool {
        let targets = selectAllTargetDepots
        guard !targets.isEmpty else { return false }
        let targetUrls = Set(targets.map(\.url))
        return targetUrls.isSubset(of: selectedUrls)
    }

    private func isActiveDepot(_ depot: CmsDepot) -> Bool {
        let activeUrl = subscription.activeDepotUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !activeUrl.isEmpty && depot.url == activeUrl {
            return true
        }
        let activeName = subscription.activeDepotName.trimmingCharacters(in: .whitespacesAndNewlines)
        return !activeName.isEmpty && depot.name == activeName
    }

    private func rebuildNavBarItems() {
        if presentingViewController != nil && navigationController?.viewControllers.first === self {
            let leftItem = UIBarButtonItem(
                title: isMultiSelectMode ? "取消多选" : "关闭",
                style: .plain,
                target: self,
                action: #selector(handleLeftBarTapped)
            )
            leftItem.isEnabled = !isBusyGlobal || !isMultiSelectMode
            navigationItem.leftBarButtonItem = leftItem
        } else if isMultiSelectMode {
            let cancelMulti = UIBarButtonItem(
                title: "取消多选",
                style: .plain,
                target: self,
                action: #selector(handleLeftBarTapped)
            )
            cancelMulti.isEnabled = !isBusyGlobal
            navigationItem.leftBarButtonItem = cancelMulti
        } else {
            navigationItem.leftBarButtonItem = nil
        }

        if isMultiSelectMode {
            let mergeBtn = UIBarButtonItem(
                title: selectedUrls.isEmpty ? "合并已选" : "合并已选 (\(selectedUrls.count))",
                style: .done,
                target: self,
                action: #selector(handleConfirmMerge)
            )
            mergeBtn.isEnabled = !isBusyGlobal && selectedUrls.count >= 2

            let toggleAllBtn = UIBarButtonItem(
                title: areAllTargetDepotsSelected ? "取消全选" : "全选",
                style: .plain,
                target: self,
                action: #selector(handleToggleSelectAll)
            )
            toggleAllBtn.accessibilityIdentifier = "marco.multidepot.toggle_select_all_button"
            toggleAllBtn.isEnabled = !isBusyGlobal && !selectAllTargetDepots.isEmpty

            navigationItem.rightBarButtonItems = [mergeBtn, toggleAllBtn]
        } else {
            var items: [UIBarButtonItem] = []
            if subscription.depots.count >= 2 {
                let multiBtn = UIBarButtonItem(
                    title: "多选合并",
                    style: .plain,
                    target: self,
                    action: #selector(handleEnterMultiSelect)
                )
                multiBtn.isEnabled = !isBusyGlobal && busyDepotUrl == nil
                items.append(multiBtn)
            }
            if !subscription.warehouseUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let refreshBtn = UIBarButtonItem(
                    image: MarcoSymbols.image("arrow.clockwise", pointSize: 15, weight: .medium),
                    style: .plain,
                    target: self,
                    action: #selector(handleRefreshDirectory)
                )
                refreshBtn.accessibilityLabel = "刷新多仓目录"
                refreshBtn.isEnabled = !isBusyGlobal && busyDepotUrl == nil
                items.append(refreshBtn)
            }
            navigationItem.rightBarButtonItems = items
        }
    }

    private func syncSubscriptionFromStore() {
        if let latest = AppStateStore.shared.storage.subscriptions().first(where: { $0.id == subscription.id }) {
            subscription = latest
        }
        searchController.searchBar.placeholder = "搜索子仓库名称或地址（共 \(subscription.depots.count) 个）"
        rebuildNavBarItems()
        tableView.reloadData()
    }

    private func summarySubtitleText() -> String {
        let activeText = subscription.activeDepotName.isEmpty ? "默认仓库" : subscription.activeDepotName
        let whText = subscription.warehouseUrl.isEmpty ? subscription.url : subscription.warehouseUrl
        let statusPrefix: String
        if isBusyGlobal, let progress = mergeProgressText, !progress.isEmpty {
            statusPrefix = progress
        } else if isBusyGlobal {
            statusPrefix = "正在同步多仓…"
        } else {
            statusPrefix = "当前：\(activeText)（\(subscription.siteCount) 站点 / \(subscription.liveCount) 直播）"
        }
        return "\(statusPrefix)\n\(whText)"
    }

    private func updateSummaryProgressRowInPlace() {
        let summaryIndexPath = IndexPath(row: 0, section: 0)
        if let cell = tableView.cellForRow(at: summaryIndexPath) {
            cell.detailTextLabel?.text = summarySubtitleText()
            cell.detailTextLabel?.textColor = isBusyGlobal ? MarcoColors.accentTint : MarcoColors.secondaryText
        }
    }

    // MARK: - Actions

    @objc private func handleLeftBarTapped() {
        if isMultiSelectMode {
            guard !isBusyGlobal else { return }
            isMultiSelectMode = false
            selectedUrls.removeAll()
            rebuildNavBarItems()
            tableView.reloadData()
            return
        }
        dismiss(animated: true)
    }

    @objc private func handleEnterMultiSelect() {
        guard !isBusyGlobal && busyDepotUrl == nil else { return }
        MarcoHaptics.selection()
        isMultiSelectMode = true
        selectedUrls.removeAll()
        if let active = subscription.depots.first(where: { isActiveDepot($0) }) {
            selectedUrls.insert(active.url)
        }
        rebuildNavBarItems()
        tableView.reloadData()
    }

    @objc private func handleToggleSelectAll() {
        guard !isBusyGlobal else { return }
        MarcoHaptics.selection()
        let targetUrls = Set(selectAllTargetDepots.map(\.url))
        if targetUrls.isSubset(of: selectedUrls) {
            selectedUrls.subtract(targetUrls)
        } else {
            selectedUrls.formUnion(targetUrls)
        }
        rebuildNavBarItems()
        tableView.reloadSections(IndexSet(integer: 1), with: .none)
    }

    @objc private func handleMergeAllDepots() {
        guard !isBusyGlobal && busyDepotUrl == nil else { return }
        let allDepots = subscription.depots
        guard allDepots.count >= 2 else { return }
        executeDepotMerge(allDepots, isMergeAll: true)
    }

    @objc private func handleRefreshDirectory() {
        guard !isBusyGlobal && busyDepotUrl == nil else { return }
        MarcoHaptics.selection()
        isBusyGlobal = true
        mergeProgressText = "正在刷新多仓目录…"
        rebuildNavBarItems()
        tableView.reloadSections(IndexSet(integer: 0), with: .none)

        activeTask?.cancel()
        activeTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let updated = try await AppStateStore.shared.refreshSubscription(self.subscription)
                self.subscription = updated
                self.isBusyGlobal = false
                self.mergeProgressText = nil
                self.syncSubscriptionFromStore()
                self.onDepotUpdated?(updated)
                MarcoHaptics.success()
            } catch {
                guard !Task.isCancelled else { return }
                self.isBusyGlobal = false
                self.mergeProgressText = nil
                self.rebuildNavBarItems()
                self.tableView.reloadData()
                self.showMessage(title: "刷新多仓失败", message: error.localizedDescription)
            }
        }
    }

    @objc private func handleConfirmMerge() {
        guard !isBusyGlobal && busyDepotUrl == nil else { return }
        let chosen = subscription.depots.filter { selectedUrls.contains($0.url) }
        guard chosen.count >= 2 else {
            showMessage(title: "请至少选择 2 个子仓库", message: "勾选 2 个及以上子仓库即可合并并自动按仓库分组。")
            return
        }
        executeDepotMerge(chosen, isMergeAll: false)
    }

    private func executeDepotMerge(_ depots: [CmsDepot], isMergeAll: Bool) {
        guard !isBusyGlobal && busyDepotUrl == nil else { return }
        let requestedCount = depots.count
        MarcoHaptics.medium()
        isBusyGlobal = true
        mergeProgressText = "正在并发合并子仓（0/\(requestedCount)）…"
        rebuildNavBarItems()
        tableView.reloadData()

        activeTask?.cancel()
        activeTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let updated = try await AppStateStore.shared.mergeDepots(
                    depots,
                    for: self.subscription
                ) { [weak self] done, total, name in
                    Task { @MainActor [weak self] in
                        guard let self = self, self.isBusyGlobal else { return }
                        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        let suffix = cleanName.isEmpty ? "" : "：\(cleanName)"
                        self.mergeProgressText = "正在并发合并子仓（\(done)/\(total)）\(suffix)…"
                        self.updateSummaryProgressRowInPlace()
                    }
                }
                self.subscription = updated
                self.isBusyGlobal = false
                self.mergeProgressText = nil
                self.isMultiSelectMode = false
                self.selectedUrls.removeAll()
                self.syncSubscriptionFromStore()
                self.onDepotUpdated?(updated)
                MarcoHaptics.success()

                let activeSummary = updated.activeDepotName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "合并线路"
                    : updated.activeDepotName
                let receiptTitle = isMergeAll ? "一键全选合并完成" : "多仓合并完成"
                let receiptMessage = "已并发处理 \(requestedCount) 个子仓库（失效或超时子仓已自动跳过）。\n当前线路：\(activeSummary)\n共聚合 \(updated.siteCount) 个站点 / \(updated.liveCount) 条直播源，并已按仓库自动分组。"
                let alert = UIAlertController(title: receiptTitle, message: receiptMessage, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "好的", style: .default) { [weak self] _ in
                    guard let self = self, self.dismissOnSwitch else { return }
                    self.dismiss(animated: true)
                })
                self.present(alert, animated: true)
            } catch {
                guard !Task.isCancelled else { return }
                self.isBusyGlobal = false
                self.mergeProgressText = nil
                self.rebuildNavBarItems()
                self.tableView.reloadData()
                self.showMessage(title: "合并子仓库失败", message: error.localizedDescription)
            }
        }
    }

    private func switchToDepot(_ depot: CmsDepot) {
        guard !isBusyGlobal && busyDepotUrl == nil else { return }
        MarcoHaptics.selection()
        busyDepotUrl = depot.url
        rebuildNavBarItems()
        tableView.reloadData()

        activeTask?.cancel()
        activeTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let updated = try await AppStateStore.shared.switchDepot(depot, for: self.subscription)
                self.subscription = updated
                self.busyDepotUrl = nil
                self.syncSubscriptionFromStore()
                self.onDepotUpdated?(updated)
                MarcoHaptics.success()
                if self.dismissOnSwitch {
                    self.dismiss(animated: true)
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.busyDepotUrl = nil
                self.rebuildNavBarItems()
                self.tableView.reloadData()
                self.showMessage(
                    title: "切换子仓库失败",
                    message: "「\(depot.name)」暂不可用，已保留当前线路。\n原因：\(error.localizedDescription)"
                )
            }
        }
    }

    // MARK: - UISearchResultsUpdating

    public func updateSearchResults(for searchController: UISearchController) {
        searchQuery = searchController.searchBar.text ?? ""
        if isMultiSelectMode {
            rebuildNavBarItems()
        }
        tableView.reloadSections(IndexSet(integer: 1), with: .none)
    }

    // MARK: - UITableViewDataSource & Delegate

    public override func numberOfSections(in tableView: UITableView) -> Int { 2 }

    public override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        if section == 0 {
            return "多仓订阅信息"
        }
        let filtered = filteredDepots
        if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return isMultiSelectMode
                ? "勾选 2 个及以上子仓库合并（共 \(filtered.count) 个）"
                : "全部子仓库（共 \(filtered.count) 个）"
        }
        return "搜索结果（\(filtered.count) / \(subscription.depots.count)）"
    }

    public override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 1 {
            return "若某个上游子仓库临时失效或超时，系统会自动跳过并保留可用线路，您可以随时切换其他子仓库、点击「一键全选合并」或使用「多选合并」。"
        }
        return nil
    }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if section == 0 {
            return subscription.depots.count >= 2 ? 2 : 1
        }
        return max(filteredDepots.count, 1)
    }

    private func makeMergeAllActionCell() -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.backgroundColor = MarcoColors.cardSurface
        cell.selectionStyle = .none

        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.accessibilityIdentifier = "marco.multidepot.merge_all_button"
        let title = isBusyGlobal
            ? "正在并发合并（共 \(subscription.depots.count) 仓）…"
            : "一键全选合并（共 \(subscription.depots.count) 仓）"
        button.setTitle(title, for: .normal)
        button.setImage(
            MarcoSymbols.image("square.stack.3d.up.fill", pointSize: 15, weight: .semibold, hierarchicalColor: .white),
            for: .normal
        )
        button.titleLabel?.font = MarcoTypography.bodySemibold
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.85
        button.tintColor = .white
        button.setTitleColor(.white, for: .normal)
        button.setTitleColor(UIColor.white.withAlphaComponent(0.75), for: .disabled)
        button.imageEdgeInsets = UIEdgeInsets(top: 0, left: -4, bottom: 0, right: 4)
        button.contentEdgeInsets = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
        button.applyContinuousCorners(MarcoRadii.poster)
        let enabled = !isBusyGlobal && busyDepotUrl == nil
        button.isEnabled = enabled
        button.backgroundColor = enabled
            ? MarcoColors.accentTint
            : MarcoColors.accentTint.withAlphaComponent(0.50)
        button.addTarget(self, action: #selector(handleMergeAllDepots), for: .touchUpInside)

        cell.contentView.addSubview(button)
        NSLayoutConstraint.activate([
            button.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 10),
            button.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -10),
            button.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 14),
            button.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -14),
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 46),
        ])
        return cell
    }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            if indexPath.row == 1 && subscription.depots.count >= 2 {
                return makeMergeAllActionCell()
            }
            let cell = makeSubtitleCell(
                title: "\(subscription.name) · \(subscription.depots.count) 仓",
                subtitle: summarySubtitleText()
            )
            cell.detailTextLabel?.numberOfLines = 4
            cell.detailTextLabel?.textColor = isBusyGlobal ? MarcoColors.accentTint : MarcoColors.secondaryText
            cell.selectionStyle = .none
            if isBusyGlobal {
                let spinner = UIActivityIndicatorView(style: .medium)
                spinner.startAnimating()
                cell.accessoryView = spinner
            }
            return cell
        }

        let depots = filteredDepots
        if depots.isEmpty {
            let empty = makeValueCell(title: "未找到匹配的子仓库")
            empty.textLabel?.textColor = MarcoColors.secondaryText
            empty.selectionStyle = .none
            return empty
        }

        let depot = depots[indexPath.row]
        let isActive = isActiveDepot(depot)
        let isLoadingThis = (busyDepotUrl == depot.url)
        let cell = makeSubtitleCell(
            title: depot.name,
            subtitle: depot.url
        )
        cell.detailTextLabel?.numberOfLines = 1
        cell.detailTextLabel?.lineBreakMode = .byTruncatingMiddle

        if isLoadingThis {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.startAnimating()
            cell.accessoryView = spinner
            cell.textLabel?.textColor = MarcoColors.accentTint
        } else if isMultiSelectMode {
            let checked = selectedUrls.contains(depot.url)
            let symbol = checked ? "checkmark.circle.fill" : "circle"
            let color = checked ? MarcoColors.accentTint : MarcoColors.tertiaryText
            cell.imageView?.image = MarcoSymbols.image(symbol, pointSize: 20, weight: .medium, hierarchicalColor: color)
            cell.accessoryType = .none
        } else {
            cell.imageView?.image = nil
            cell.accessoryType = isActive ? .checkmark : .none
            cell.tintColor = MarcoColors.accentTint
            if isActive {
                cell.textLabel?.textColor = MarcoColors.accentTint
            }
        }
        return cell
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.section == 1 else { return }
        let depots = filteredDepots
        guard indexPath.row < depots.count else { return }
        let depot = depots[indexPath.row]

        if isMultiSelectMode {
            guard !isBusyGlobal else { return }
            MarcoHaptics.selection()
            if selectedUrls.contains(depot.url) {
                selectedUrls.remove(depot.url)
            } else {
                selectedUrls.insert(depot.url)
            }
            rebuildNavBarItems()
            tableView.reloadRows(at: [indexPath], with: .none)
            return
        }

        switchToDepot(depot)
    }
}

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

    /// Presents the picker in an adaptive iOS 15+ detent sheet (or standard modal on iOS 14)
    /// directly from Home or iPad Sidebar.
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
        let nav = UINavigationController(rootViewController: picker)
        nav.modalPresentationStyle = .pageSheet
        if #available(iOS 15.0, *), let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
            sheet.selectedDetentIdentifier = .large
        }
        presenter.present(nav, animated: true)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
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
            navigationItem.leftBarButtonItem = UIBarButtonItem(
                title: isMultiSelectMode ? "取消多选" : "关闭",
                style: .plain,
                target: self,
                action: #selector(handleLeftBarTapped)
            )
        } else if isMultiSelectMode {
            navigationItem.leftBarButtonItem = UIBarButtonItem(
                title: "取消多选",
                style: .plain,
                target: self,
                action: #selector(handleLeftBarTapped)
            )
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
            navigationItem.rightBarButtonItems = [mergeBtn]
        } else {
            var items: [UIBarButtonItem] = []
            if subscription.depots.count >= 2 {
                let multiBtn = UIBarButtonItem(
                    title: "多选合并",
                    style: .plain,
                    target: self,
                    action: #selector(handleEnterMultiSelect)
                )
                multiBtn.isEnabled = !isBusyGlobal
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
                refreshBtn.isEnabled = !isBusyGlobal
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

    // MARK: - Actions

    @objc private func handleLeftBarTapped() {
        if isMultiSelectMode {
            isMultiSelectMode = false
            selectedUrls.removeAll()
            rebuildNavBarItems()
            tableView.reloadData()
            return
        }
        dismiss(animated: true)
    }

    @objc private func handleEnterMultiSelect() {
        MarcoHaptics.selection()
        isMultiSelectMode = true
        selectedUrls.removeAll()
        if let active = subscription.depots.first(where: { isActiveDepot($0) }) {
            selectedUrls.insert(active.url)
        }
        rebuildNavBarItems()
        tableView.reloadData()
    }

    @objc private func handleRefreshDirectory() {
        guard !isBusyGlobal else { return }
        MarcoHaptics.selection()
        isBusyGlobal = true
        rebuildNavBarItems()
        tableView.reloadSections(IndexSet(integer: 0), with: .none)

        Task { [weak self] in
            guard let self = self else { return }
            do {
                let updated = try await AppStateStore.shared.refreshSubscription(self.subscription)
                self.subscription = updated
                self.isBusyGlobal = false
                self.syncSubscriptionFromStore()
                self.onDepotUpdated?(updated)
                MarcoHaptics.success()
            } catch {
                self.isBusyGlobal = false
                self.rebuildNavBarItems()
                self.tableView.reloadData()
                self.showMessage(title: "刷新多仓失败", message: error.localizedDescription)
            }
        }
    }

    @objc private func handleConfirmMerge() {
        guard !isBusyGlobal else { return }
        let chosen = subscription.depots.filter { selectedUrls.contains($0.url) }
        guard chosen.count >= 2 else {
            showMessage(title: "请至少选择 2 个子仓库", message: "勾选 2 个及以上子仓库即可合并并自动按仓库分组。")
            return
        }
        MarcoHaptics.medium()
        isBusyGlobal = true
        rebuildNavBarItems()
        tableView.reloadData()

        Task { [weak self] in
            guard let self = self else { return }
            do {
                let updated = try await AppStateStore.shared.mergeDepots(chosen, for: self.subscription)
                self.subscription = updated
                self.isBusyGlobal = false
                self.isMultiSelectMode = false
                self.selectedUrls.removeAll()
                self.syncSubscriptionFromStore()
                self.onDepotUpdated?(updated)
                MarcoHaptics.success()
                if self.dismissOnSwitch {
                    self.dismiss(animated: true)
                } else {
                    self.showMessage(
                        title: "多仓合并完成",
                        message: "已合并并按仓库自动分组（共 \(updated.siteCount) 站点 / \(updated.liveCount) 直播）。"
                    )
                }
            } catch {
                self.isBusyGlobal = false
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

        Task { [weak self] in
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
            return "若某个上游子仓库临时失效或超时，系统会自动保留当前可用线路，您可以随时切换其他子仓库或使用「多选合并」。"
        }
        return nil
    }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if section == 0 { return 1 }
        return max(filteredDepots.count, 1)
    }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            let activeText = subscription.activeDepotName.isEmpty ? "默认仓库" : subscription.activeDepotName
            let whText = subscription.warehouseUrl.isEmpty ? subscription.url : subscription.warehouseUrl
            let statusPrefix = isBusyGlobal ? "正在同步多仓…" : "当前：\(activeText)（\(subscription.siteCount) 站点 / \(subscription.liveCount) 直播）"
            let cell = makeSubtitleCell(
                title: "\(subscription.name) · \(subscription.depots.count) 仓",
                subtitle: "\(statusPrefix)\n\(whText)"
            )
            cell.detailTextLabel?.numberOfLines = 3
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

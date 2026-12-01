// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Adaptive iPadOS Double-Column Sidebar (.formSheet Settings) & iPhone UITabBarController + Liquid Glass Dock Coordinator

import MarcoIOSCore
import ObjectiveC
import UIKit

// MARK: - Primary App Sections

public enum AppSection: Int, CaseIterable, Hashable, Sendable {
    case home = 0
    case discover = 1
    case search = 2
    case live = 3
    case library = 4
    case settings = 5

    public var title: String {
        switch self {
        case .home: return "主页"
        case .discover: return "精选"
        case .search: return "搜索"
        case .live: return "直播"
        case .library: return "我的"
        case .settings: return "设置"
        }
    }

    public var sidebarTitle: String {
        switch self {
        case .home: return "主页"
        case .discover: return "精选发现"
        case .search: return "搜索"
        case .live: return "电视直播"
        case .library: return "我的"
        case .settings: return "设置"
        }
    }

    public var symbolName: String {
        switch self {
        case .home: return "house"
        case .discover: return "sparkles"
        case .search: return "magnifyingglass"
        case .live: return "play.tv"
        case .library: return "person.crop.circle"
        case .settings: return "gearshape"
        }
    }

    public var selectedSymbolName: String {
        switch self {
        case .home: return "house.fill"
        case .discover: return "sparkles"
        case .search: return "magnifyingglass"
        case .live: return "play.tv.fill"
        case .library: return "person.crop.circle.fill"
        case .settings: return "gearshape.fill"
        }
    }

    /// Strictly 4 primary compact-width iPhone tabs (`主页 / 直播 / 我的 / 设置`).
    /// Search lives in the detached right circular glass button; `.discover` is a pushed route alias ONLY.
    public static let compactTabs: [AppSection] = [.home, .live, .library, .settings]

    /// Strictly 5 primary iPad sidebar navigation items (`主页 / 搜索 / 电视直播 / 我的 / 设置`).
    public static let regularSidebarItems: [AppSection] = [.home, .search, .live, .library, .settings]
}

// MARK: - Compact Floating Dock Ownership

public enum MarcoDockOwner: Equatable, Sendable {
    case home
    case rootTab
    case curated
    case hidden
}

// MARK: - UIViewController Ancestor Lookup

public extension UIViewController {
    /// Walks the parent/presenting chain to find the owning `RootNavigationCoordinator`.
    var marcoRootCoordinator: RootNavigationCoordinator? {
        var current: UIViewController? = self
        while let vc = current {
            if let coordinator = vc as? RootNavigationCoordinator {
                return coordinator
            }
            current = vc.parent ?? vc.presentingViewController
        }
        return nil
    }
}

// MARK: - iPadOS Collapsible Left Sidebar Controller

private final class SidebarNavigationViewController: UIViewController, UICollectionViewDelegate {
    private enum SectionKind: Int, CaseIterable {
        case main
        case quickSites
    }

    private enum SidebarItem: Hashable {
        case nav(AppSection)
        case multiDepot(subId: String, title: String, count: Int)
        case site(key: String, title: String, isSelected: Bool, isPinned: Bool)
    }

    private let brandHeaderView = MarcoBrandHeaderView()
    private let headerDivider = UIView()
    private var collectionView: UICollectionView?
    private var dataSource: UICollectionViewDiffableDataSource<SectionKind, SidebarItem>?

    var selectedSection: AppSection = .home
    var onSelectSection: ((AppSection) -> Void)?
    var onSelectMultiDepot: ((SubscriptionEntry) -> Void)?
    var onSelectSite: ((CmsSite) -> Void)?

    private var sitesSnapshot: [CmsSite] = []
    private var multiDepotsSnapshot: [SubscriptionEntry] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        // Pinned top MarcoBrandHeaderView (static non-button logo with 5-tap privacy unlock + unlocked exit pill).
        brandHeaderView.translatesAutoresizingMaskIntoConstraints = false
        brandHeaderView.compact = true
        brandHeaderView.presenter = self
        brandHeaderView.onExitPrivacyTapped = { [weak self] in
            self?.reloadSidebar()
        }
        view.addSubview(brandHeaderView)

        headerDivider.translatesAutoresizingMaskIntoConstraints = false
        headerDivider.backgroundColor = MarcoColors.separator
        view.addSubview(headerDivider)

        var listConfig = UICollectionLayoutListConfiguration(appearance: .sidebar)
        listConfig.headerMode = .none
        listConfig.backgroundColor = .clear
        let layout = UICollectionViewCompositionalLayout.list(using: listConfig)

        let cv = UICollectionView(frame: .zero, collectionViewLayout: layout)
        cv.translatesAutoresizingMaskIntoConstraints = false
        cv.delegate = self
        cv.backgroundColor = .clear
        view.addSubview(cv)
        collectionView = cv

        NSLayoutConstraint.activate([
            brandHeaderView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            brandHeaderView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            brandHeaderView.trailingAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -14),

            headerDivider.topAnchor.constraint(equalTo: brandHeaderView.bottomAnchor, constant: 8),
            headerDivider.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            headerDivider.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            headerDivider.heightAnchor.constraint(equalToConstant: 0.5),

            cv.topAnchor.constraint(equalTo: headerDivider.bottomAnchor, constant: 4),
            cv.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            cv.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            cv.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        configureDataSource()
        reloadSidebar()

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(handleStateChanged), name: .marcoStateDidChange, object: nil)
        nc.addObserver(self, selector: #selector(handleStateChanged), name: .marcoSiteDidChange, object: nil)
        nc.addObserver(self, selector: #selector(handleStateChanged), name: .marcoPrivacyDidChange, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: false)
        brandHeaderView.refreshState()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func configureDataSource() {
        guard let collectionView = collectionView else { return }
        let navReg = UICollectionView.CellRegistration<UICollectionViewListCell, SidebarItem> { cell, _, item in
            var content = cell.defaultContentConfiguration()
            switch item {
            case .nav(let section):
                content.text = section.sidebarTitle
                content.textProperties.font = MarcoTypography.bodySemibold
                content.image = MarcoSymbols.image(
                    section.selectedSymbolName,
                    pointSize: 16,
                    weight: .medium,
                    hierarchicalColor: MarcoColors.accentTint
                ) ?? MarcoSymbols.image(
                    section.symbolName,
                    pointSize: 16,
                    weight: .medium,
                    hierarchicalColor: MarcoColors.accentTint
                )
            case .multiDepot(_, let title, let count):
                content.text = "\(title)（\(count) 仓）"
                content.textProperties.font = MarcoTypography.cardTitle
                content.textProperties.color = MarcoColors.accentTint
                content.image = MarcoSymbols.image(
                    "folder.badge.gear",
                    pointSize: 15,
                    weight: .medium,
                    hierarchicalColor: MarcoColors.accentTint
                )
            case .site(_, let title, let isSelected, let isPinned):
                content.text = title
                content.textProperties.font = isSelected ? MarcoTypography.cardTitle : MarcoTypography.cardSubtitle
                let symbol: String
                let tint: UIColor
                if isSelected {
                    symbol = "checkmark.circle.fill"
                    tint = MarcoColors.accentTint
                } else if isPinned {
                    symbol = "star.fill"
                    tint = MarcoColors.ratingGold
                } else {
                    symbol = "globe"
                    tint = MarcoColors.secondaryText
                }
                content.image = MarcoSymbols.image(symbol, pointSize: 14, weight: .medium, hierarchicalColor: tint)
            }
            cell.contentConfiguration = content
            cell.accessories = []
        }

        dataSource = UICollectionViewDiffableDataSource<SectionKind, SidebarItem>(
            collectionView: collectionView
        ) { collectionView, indexPath, item in
            collectionView.dequeueConfiguredReusableCell(using: navReg, for: indexPath, item: item)
        }
    }

    @objc private func handleStateChanged() {
        brandHeaderView.refreshState()
        reloadSidebar()
    }

    func reloadSidebar() {
        guard isViewLoaded, let dataSource = dataSource else { return }
        let store = AppStateStore.shared
        multiDepotsSnapshot = store.multiDepotSubscriptions()

        let pinnedSet = Set(store.storage.pickerSiteOrder())
        let rawSites = store.visibleAvailableSites().filter { !$0.isPickerHiddenUtilitySite && !$0.isBannerNoticeSite }
        let fallbackSites = rawSites.isEmpty ? store.visibleAvailableSites() : rawSites
        sitesSnapshot = Array(fallbackSites.prefix(8))
        let activeKey = store.activeSite?.key

        var snapshot = NSDiffableDataSourceSnapshot<SectionKind, SidebarItem>()
        snapshot.appendSections([.main])
        // Strictly 5 primary navigation rows (NO 6th Curated Discovery row, NO Privacy Space row).
        snapshot.appendItems(AppSection.regularSidebarItems.map { .nav($0) }, toSection: .main)

        if !multiDepotsSnapshot.isEmpty || !sitesSnapshot.isEmpty {
            snapshot.appendSections([.quickSites])
            var quickItems: [SidebarItem] = multiDepotsSnapshot.map { sub in
                let label = sub.activeDepotName.isEmpty ? "多仓切换" : sub.activeDepotName
                return .multiDepot(subId: sub.id, title: label, count: sub.depots.count)
            }
            quickItems.append(contentsOf: sitesSnapshot.map {
                .site(
                    key: $0.key,
                    title: $0.name,
                    isSelected: $0.key == activeKey,
                    isPinned: pinnedSet.contains($0.key)
                )
            })
            snapshot.appendItems(quickItems, toSection: .quickSites)
        }

        dataSource.apply(snapshot, animatingDifferences: false) { [weak self] in
            self?.highlightSelectedSection()
        }
    }

    func selectSectionVisually(_ section: AppSection) {
        selectedSection = (section == .discover) ? .home : section
        highlightSelectedSection()
    }

    private func highlightSelectedSection() {
        guard isViewLoaded,
              let dataSource = dataSource,
              let collectionView = collectionView,
              let indexPath = dataSource.indexPath(for: .nav(selectedSection))
        else { return }
        collectionView.selectItem(at: indexPath, animated: false, scrollPosition: [])
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let item = dataSource?.itemIdentifier(for: indexPath) else { return }
        MarcoHaptics.selection()
        switch item {
        case .nav(let section):
            if section != .settings {
                selectedSection = section
            }
            onSelectSection?(section)
        case .multiDepot(let subId, _, _):
            collectionView.deselectItem(at: indexPath, animated: true)
            if let sub = multiDepotsSnapshot.first(where: { $0.id == subId }) {
                onSelectMultiDepot?(sub)
            }
        case .site(let key, _, _, _):
            if let site = sitesSnapshot.first(where: { $0.key == key }) {
                onSelectSite?(site)
                selectedSection = .home
                onSelectSection?(.home)
            }
        }
    }
}

// MARK: - Left-Edge Interactive Pop Gesture Coordinator (Supports Hidden Navigation Bars)

private var marcoInteractivePopDelegateKey: UInt8 = 0

/// Enables reliable left-edge interactive swipe-back across every `UINavigationController`,
/// including screens whose navigation bar is intentionally hidden (`VideoDetail`, `CuratedPosterWall`,
/// `StudioRibbonHelix`) while yielding cleanly to horizontal carousels & 3D Ribbon Helix pans away from the edge.
private final class MarcoInteractivePopDelegate: NSObject, UIGestureRecognizerDelegate {
    private weak var navigationController: UINavigationController?

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
        super.init()
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let nav = navigationController,
              gestureRecognizer === nav.interactivePopGestureRecognizer
        else { return true }
        return nav.viewControllers.count > 1 && nav.transitionCoordinator == nil
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        guard let nav = navigationController,
              gestureRecognizer === nav.interactivePopGestureRecognizer,
              nav.viewControllers.count > 1
        else { return false }

        let edgeX: CGFloat? = {
            if gestureRecognizer.numberOfTouches > 0 {
                return gestureRecognizer.location(in: nav.view).x
            }
            if otherGestureRecognizer.numberOfTouches > 0 {
                return otherGestureRecognizer.location(in: nav.view).x
            }
            return nil
        }()

        if let x = edgeX {
            if x <= 28.0 {
                return true
            }
            if otherGestureRecognizer is UIPanGestureRecognizer, x <= 36.0 {
                return true
            }
        }
        return false
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        guard let nav = navigationController,
              gestureRecognizer === nav.interactivePopGestureRecognizer
        else { return false }
        return false
    }
}

// MARK: - Root Navigation Coordinator (iPhone UITabBarController + Liquid Glass Dock <-> iPadOS SplitView)

/// Pure Apple native adaptive application shell:
/// - **iPhone / Compact Width**: Genuine `UITabBarController` hosting 4 native `UINavigationController`
///   stacks (`.home`, `.live`, `.library`, `.settings`) with its default `tabBar` hidden and a single-layer
///   native `MarcoFloatingDockView` mounted directly on top. Dynamically calibrates `additionalSafeAreaInsets.bottom`
///   relative to the lowered symmetric 20pt Dock frame (Home manages full-bleed insets independently).
///   Tapping Search pushes `SearchViewController` and hides the bottom Dock cleanly.
/// - **iPad / Regular Width**: `UISplitViewController(style: .doubleColumn)` with pinned `MarcoBrandHeaderView`
///   inside the left sidebar, strictly 5 main navigation rows (`主页 / 搜索 / 电视直播 / 我的片库 / 设置`),
///   and centered `.formSheet` (`780x660`) two-column Settings modal (eliminating 3-column nesting).
public final class RootNavigationCoordinator: UIViewController,
    UISplitViewControllerDelegate,
    UINavigationControllerDelegate
{
    public static let compactDockSafeAreaInset: CGFloat = 78

    private enum ShellMode {
        case regularSplit
        case compactDock
    }

    public private(set) var activeSection: AppSection = .home
    public private(set) var dockOwner: MarcoDockOwner = .home

    private var currentShellMode: ShellMode?
    private var embeddedShellController: UIViewController?

    /// Exposes the installed shell mode (`"regularSplit"` vs `"compactDock"`) for Simulator QA verification.
    public var currentShellModeDescriptionForTesting: String {
        switch currentShellMode {
        case .regularSplit:
            return "regularSplit"
        case .compactDock:
            return "compactDock"
        case .none:
            return "none"
        }
    }

    // Regular iPad Split state
    private var splitController: UISplitViewController?
    private var sidebarController: SidebarNavigationViewController?
    private var secondaryNavController: UINavigationController?
    private var lastAutoSplitLayoutKey: String?
    private weak var presentedSettingsNav: UINavigationController?
    private weak var presentedSettingsController: SettingsSplitViewController?

    // Compact iPhone UITabBarController + Floating Liquid Glass Dock state
    private var compactTabBarController: UITabBarController?
    private var compactNavControllers: [AppSection: UINavigationController] = [:]
    private var floatingDockView: MarcoFloatingDockView?
    private var compactDockBottomConstraint: NSLayoutConstraint?
    private var dockHideReasons = Set<String>()
    private var homeDockCollapseProgress: CGFloat = 0
    private var lastHomeScrollOffsetY: CGFloat = 0
    private var lastAppliedDockHidden: Bool?
    private var lastAppliedDockCollapseTarget: CGFloat?
    private var hasScheduledCompactTabPrewarm = false

    // Cached root pages
    private var cachedControllers: [AppSection: UIViewController] = [:]

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MarcoColors.canvasBackground
        installShellIfNeeded(for: traitCollection)
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        scheduleCompactTabPrewarmIfNeeded()
    }

    public override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        updateCompactDockMetricsForSafeArea()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateSplitDisplayMode(for: activeSection)
        updateCompactDockMetricsForSafeArea()
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            installShellIfNeeded(for: traitCollection)
        }
        if previousTraitCollection?.verticalSizeClass != traitCollection.verticalSizeClass
            || previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass
        {
            updateCompactDockMetricsForSafeArea(for: traitCollection)
        }
    }

    public override func willTransition(
        to newCollection: UITraitCollection,
        with coordinator: UIViewControllerTransitionCoordinator
    ) {
        super.willTransition(to: newCollection, with: coordinator)
        coordinator.animate(alongsideTransition: { [weak self] _ in
            self?.updateCompactDockMetricsForSafeArea(for: newCollection)
            self?.view.layoutIfNeeded()
        }) { [weak self] _ in
            self?.installShellIfNeeded(for: newCollection)
            self?.updateCompactDockMetricsForSafeArea(for: newCollection)
        }
    }

    public override func viewWillTransition(
        to size: CGSize,
        with coordinator: UIViewControllerTransitionCoordinator
    ) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { [weak self] _ in
            guard let self = self else { return }
            self.updateSplitDisplayMode(for: self.activeSection, targetSize: size)
            self.updateCompactDockMetricsForSafeArea()
        })
    }

    // MARK: - Orientation Policy

    public override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .pad ? .all : .portrait
    }

    public override var shouldAutorotate: Bool {
        true
    }

    public override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation {
        .portrait
    }

    // MARK: - Magic Keyboard Shortcuts

    public override var canBecomeFirstResponder: Bool { true }

    public override var keyCommands: [UIKeyCommand]? {
        [
            UIKeyCommand(title: "搜索影片", action: #selector(shortcutSearch), input: "f", modifierFlags: .command),
            UIKeyCommand(title: "打开设置", action: #selector(shortcutSettings), input: ",", modifierFlags: .command),
            UIKeyCommand(title: "主页", action: #selector(shortcutTab1), input: "1", modifierFlags: .command),
            UIKeyCommand(title: "电视直播", action: #selector(shortcutTab2), input: "2", modifierFlags: .command),
            UIKeyCommand(title: "我的", action: #selector(shortcutTab3), input: "3", modifierFlags: .command),
            UIKeyCommand(title: "设置", action: #selector(shortcutTab4), input: "4", modifierFlags: .command),
            UIKeyCommand(title: "关闭弹窗或锁定隐私", action: #selector(shortcutEscape), input: UIKeyCommand.inputEscape, modifierFlags: []),
        ]
    }

    @objc private func shortcutSearch() { openSearch(withQuery: nil) }
    @objc private func shortcutSettings() { selectSection(.settings) }
    @objc private func shortcutTab1() { selectSection(.home) }
    @objc private func shortcutTab2() { selectSection(.live) }
    @objc private func shortcutTab3() { selectSection(.library) }
    @objc private func shortcutTab4() { selectSection(.settings) }

    @objc private func shortcutEscape() {
        if let presented = presentedViewController {
            presented.dismiss(animated: true)
        } else if AppStateStore.shared.isPrivacySpaceUnlocked {
            AppStateStore.shared.lockPrivacySpace()
        }
    }

    // MARK: - Public Navigation API

    /// Backwards-compatible alias forwarding to `selectSection(_:)`.
    public func navigate(to section: AppSection) {
        selectSection(section)
    }

    public func selectSection(_ section: AppSection) {
        if section == .discover {
            pushCuratedPosterWall(initialPresetId: nil, animated: true)
            return
        }

        switch currentShellMode {
        case .regularSplit:
            if section == .settings {
                // iPad: present centered .formSheet two-column Settings modal while keeping underlying content intact!
                sidebarController?.selectSectionVisually(activeSection)
                presentPadSettingsFormSheet(initialCategory: nil, animated: true)
                return
            }
            if let settingsNav = presentedSettingsNav, settingsNav.presentingViewController != nil {
                settingsNav.dismiss(animated: true)
            }

            activeSection = section
            let rootPage = rootPageForSection(section)
            if let nav = secondaryNavController {
                nav.navigationBar.prefersLargeTitles = false
                nav.setNavigationBarHidden(section == .home, animated: false)
                nav.setViewControllers([rootPage], animated: false)
            } else {
                let nav = makeStyledNavigationController(
                    root: rootPage,
                    prefersLargeTitles: false
                )
                nav.delegate = self
                nav.setNavigationBarHidden(section == .home, animated: false)
                secondaryNavController = nav
                splitController?.setViewController(nav, for: .secondary)
            }
            updateSplitDisplayMode(for: section)
            if view.bounds.width > 0 && view.bounds.width < 920,
               let split = splitController,
               split.displayMode != .secondaryOnly
            {
                split.hide(.primary)
            }
            sidebarController?.selectSectionVisually(section)
            notifyHomeBrandTitleVisibility()

        case .compactDock:
            if section == .search {
                pushCompactSearch(query: nil, animated: true)
                return
            }
            let previousSection = activeSection
            activeSection = section
            switchCompactTab(to: section, popIfSameTab: previousSection == section)

        case .none:
            activeSection = (section == .settings) ? .home : section
        }
    }

    public func openSearch(withQuery query: String? = nil) {
        let trimmed = query?.trimmingCharacters(in: .whitespacesAndNewlines)
        switch currentShellMode {
        case .compactDock:
            pushCompactSearch(query: (trimmed?.isEmpty == false) ? trimmed : nil, animated: true)
        case .regularSplit, .none:
            selectSection(.search)
            if let q = trimmed, !q.isEmpty,
               let searchVC = cachedControllers[.search] as? SearchViewController
            {
                searchVC.loadViewIfNeeded()
                searchVC.applySearchQuery(q)
            }
        }
    }

    public func setDockHidden(_ hidden: Bool, reason: String) {
        if hidden {
            dockHideReasons.insert(reason)
        } else {
            dockHideReasons.remove(reason)
        }
        applyDockPresentation(animated: true)
        NotificationCenter.default.post(
            name: .marcoDockVisibilityDidChange,
            object: self,
            userInfo: ["hidden": !dockHideReasons.isEmpty, "reason": reason]
        )
    }

    public func setDockOwner(_ owner: MarcoDockOwner, animated: Bool = true) {
        dockOwner = owner
        applyDockPresentation(animated: animated)
    }

    /// 120Hz zero-allocation scroll update: NEVER spawns spring animations during dragging or inertia!
    public func updateHomeScrollOffset(_ offsetY: CGFloat, isDragging: Bool) {
        lastHomeScrollOffsetY = offsetY
        guard currentShellMode == .compactDock, dockOwner == .home else { return }

        let targetProgress: CGFloat
        if offsetY <= 24 {
            targetProgress = 0
        } else if offsetY >= 172 {
            targetProgress = 1
        } else {
            targetProgress = (offsetY - 24) / (172 - 24)
        }
        homeDockCollapseProgress = targetProgress
        lastAppliedDockCollapseTarget = targetProgress
        floatingDockView?.updateScrollCollapseProgress(targetProgress)
    }

    /// Executes a single `UIViewPropertyAnimator` settle snap once dragging/deceleration ends.
    public func settleHomeDockAfterDrag() {
        guard currentShellMode == .compactDock, dockOwner == .home else { return }
        let snapped: CGFloat = (homeDockCollapseProgress >= 0.45 && lastHomeScrollOffsetY > 64) ? 1.0 : 0.0
        homeDockCollapseProgress = snapped
        lastAppliedDockCollapseTarget = snapped
        floatingDockView?.settleCollapseProgress(snapped, animated: true)
    }

    public func togglePadSidebar() {
        guard currentShellMode == .regularSplit, let split = splitController else { return }
        MarcoHaptics.light()
        if split.displayMode == .secondaryOnly {
            split.show(.primary)
        } else {
            split.hide(.primary)
        }
    }

    /// Pushes `CuratedPosterWallViewController` onto Home's navigation stack (never a separate tab/sidebar row).
    public func pushCuratedPosterWall(
        initialPresetId: String? = nil,
        customTitle: String? = nil,
        customSubtitle: String? = nil,
        initialVideos: [CmsVideo]? = nil,
        sourceViewProvider: (() -> UIView?)? = nil,
        animated: Bool = true
    ) {
        if activeSection != .home && activeSection != .discover {
            selectSection(.home)
        }
        activeSection = .discover

        let wall = CuratedPosterWallViewController(
            store: AppStateStore.shared,
            initialPresetId: initialPresetId,
            customTitle: customTitle,
            customSubtitle: customSubtitle,
            initialVideos: initialVideos
        )
        wall.onRequestSearch = { [weak self] keyword in
            self?.openSearch(withQuery: keyword)
        }

        if let homeNav = homeNavigationController() {
            if homeNav.topViewController is CuratedPosterWallViewController {
                var stack = homeNav.viewControllers
                stack.removeLast()
                stack.append(wall)
                homeNav.setViewControllers(stack, animated: animated)
            } else if let provider = sourceViewProvider {
                MarcoZoomTransitionHelper.push(wall, on: homeNav, from: provider, animated: animated)
            } else {
                homeNav.pushViewController(wall, animated: animated)
            }
            setDockOwner(.curated, animated: animated)
        } else {
            MarcoModalPresenter.present(
                wall,
                from: self,
                options: MarcoModalOptions(detents: [.large], wrapInNavigationController: true),
                animated: animated
            )
        }
    }

    /// Pushes `StudioRibbonHelixViewController` onto Home's navigation stack with optional zoom transition
    /// and hides the compact floating Dock cleanly while inside the immersive 3D Ribbon Helix.
    public func pushStudioRibbonHelix(
        initialPresetId: String = "marvel",
        customTitle: String? = nil,
        customSubtitle: String? = nil,
        initialVideos: [CmsVideo]? = nil,
        sourceViewProvider: (() -> UIView?)? = nil,
        animated: Bool = true
    ) {
        if activeSection != .home && activeSection != .discover {
            selectSection(.home)
        }
        activeSection = .discover

        let helix = StudioRibbonHelixViewController(
            store: AppStateStore.shared,
            initialPresetId: initialPresetId,
            initialTitle: customTitle,
            initialSubtitle: customSubtitle,
            initialVideos: initialVideos ?? []
        )

        if let homeNav = homeNavigationController() {
            if let provider = sourceViewProvider {
                MarcoZoomTransitionHelper.push(helix, on: homeNav, from: provider, animated: animated)
            } else {
                homeNav.pushViewController(helix, animated: animated)
            }
            setDockOwner(.hidden, animated: animated)
        } else {
            MarcoModalPresenter.present(
                helix,
                from: self,
                options: MarcoModalOptions(detents: [.large], wrapInNavigationController: true),
                animated: animated
            )
        }
    }

    /// Deterministic routing hook for `SimulatorVerificationHook` and hosted UI tests.
    public func presentDemoScreen(_ rawScreen: String) {
        let screen = rawScreen.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if screen != "settings", let presented = presentedViewController {
            presented.dismiss(animated: false) { [weak self] in
                self?.executeDemoScreen(screen)
            }
            return
        }
        executeDemoScreen(screen)
    }

    private func executeDemoScreen(_ screen: String) {
        switch screen {
        case "home":
            selectSection(.home)
            homeNavigationController()?.popToRootViewController(animated: false)
        case "discover", "curated":
            selectSection(.home)
            homeNavigationController()?.popToRootViewController(animated: false)
            pushCuratedPosterWall(initialPresetId: nil, animated: false)
        case "studio", "helix":
            selectSection(.home)
            homeNavigationController()?.popToRootViewController(animated: false)
            pushStudioRibbonHelix(initialPresetId: "marvel", animated: false)
        case "search":
            if currentShellMode == .compactDock {
                pushCompactSearch(query: nil, animated: false)
            } else {
                selectSection(.search)
            }
        case "live":
            selectSection(.live)
        case "library":
            selectSection(.library)
        case "settings":
            if currentShellMode == .regularSplit {
                sidebarController?.selectSectionVisually(activeSection)
                presentPadSettingsFormSheet(initialCategory: nil, animated: false)
            } else {
                selectSection(.settings)
            }
        case "detail":
            selectSection(.home)
            homeNavigationController()?.popToRootViewController(animated: false)
            #if DEBUG || targetEnvironment(simulator)
            let detail = VideoDetailViewController(
                store: AppStateStore.shared,
                site: SimulatorDemoFixtures.demoSite,
                video: SimulatorDemoFixtures.featuredVideo,
                initialSources: [],
                autoResumeHistory: nil
            )
            if let nav = currentActiveNavigationController() {
                nav.pushViewController(detail, animated: false)
            } else {
                MarcoModalPresenter.present(
                    detail,
                    from: self,
                    options: MarcoModalOptions(detents: [.large], wrapInNavigationController: true),
                    animated: false
                )
            }
            #endif
        case "split_detail", "stage2":
            selectSection(.home)
            homeNavigationController()?.popToRootViewController(animated: false)
            #if DEBUG || targetEnvironment(simulator)
            let stage2Site = SimulatorDemoFixtures.sites.first ?? SimulatorDemoFixtures.demoSite
            let stage2 = SplitMiniPlayerViewController(
                store: AppStateStore.shared,
                site: stage2Site,
                video: SimulatorDemoFixtures.featuredVideo,
                onActorSearch: { [weak self] keyword in
                    self?.openSearch(withQuery: keyword)
                }
            )
            if let nav = currentActiveNavigationController() {
                nav.pushViewController(stage2, animated: false)
            } else {
                MarcoModalPresenter.present(
                    stage2,
                    from: self,
                    options: MarcoModalOptions(detents: [.large], wrapInNavigationController: true),
                    animated: false
                )
            }
            #endif
        case "player":
            selectSection(.home)
            #if DEBUG || targetEnvironment(simulator)
            AppStateStore.shared.presentPlayer(
                from: self,
                video: SimulatorDemoFixtures.featuredVideo,
                site: SimulatorDemoFixtures.demoSite,
                lines: SimulatorDemoFixtures.featuredVideo.lines,
                initialLineIndex: 0,
                initialEpisodeIndex: 0,
                startPositionMs: 185_000,
                isLive: false,
                demoPreviewMode: true
            )
            #endif
        default:
            selectSection(.home)
        }
    }

    // MARK: - iPad Centered .formSheet Two-Column Settings Modal

    private func presentPadSettingsFormSheet(initialCategory: SettingsCategory?, animated: Bool) {
        if let existingNav = presentedSettingsNav, existingNav.presentingViewController != nil {
            if let category = initialCategory {
                presentedSettingsController?.openCategory(category)
            }
            return
        }

        let settingsVC = SettingsSplitViewController(store: AppStateStore.shared)
        settingsVC.prefersTwoColumnModalLayout = true
        settingsVC.navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "完成",
            style: .done,
            target: self,
            action: #selector(dismissPresentedSettingsModal)
        )
        if let category = initialCategory {
            settingsVC.openCategory(category)
        }

        let modalNav = makeStyledNavigationController(root: settingsVC, prefersLargeTitles: false)
        modalNav.modalPresentationStyle = .formSheet
        modalNav.preferredContentSize = CGSize(width: 780, height: 660)
        settingsVC.preferredContentSize = CGSize(width: 780, height: 660)

        presentedSettingsNav = modalNav
        presentedSettingsController = settingsVC

        // Present from the topmost presenter cleanly without altering the underlying split view content.
        if let existing = presentedViewController {
            existing.dismiss(animated: false) { [weak self] in
                self?.present(modalNav, animated: animated)
            }
        } else {
            present(modalNav, animated: animated)
        }
    }

    @objc private func dismissPresentedSettingsModal() {
        MarcoHaptics.light()
        presentedSettingsNav?.dismiss(animated: true)
    }

    // MARK: - Shell Construction

    private func installShellIfNeeded(for traits: UITraitCollection) {
        let isPadRegular = UIDevice.current.userInterfaceIdiom == .pad && traits.horizontalSizeClass == .regular
        let targetMode: ShellMode = isPadRegular ? .regularSplit : .compactDock
        guard targetMode != currentShellMode else { return }

        if let existing = embeddedShellController {
            existing.willMove(toParent: nil)
            existing.view.removeFromSuperview()
            existing.removeFromParent()
        }
        splitController = nil
        sidebarController = nil
        secondaryNavController = nil
        compactTabBarController = nil
        compactNavControllers.removeAll()
        floatingDockView = nil
        compactDockBottomConstraint = nil
        lastAppliedDockHidden = nil
        lastAppliedDockCollapseTarget = nil
        hasScheduledCompactTabPrewarm = false
        lastAutoSplitLayoutKey = nil
        cachedControllers.removeAll()
        currentShellMode = targetMode

        let nextShell: UIViewController
        switch targetMode {
        case .regularSplit:
            nextShell = buildRegularSplitShell()
        case .compactDock:
            nextShell = buildCompactTabBarDockShell()
        }

        addChild(nextShell)
        nextShell.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(nextShell.view)
        NSLayoutConstraint.activate([
            nextShell.view.topAnchor.constraint(equalTo: view.topAnchor),
            nextShell.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            nextShell.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            nextShell.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        nextShell.didMove(toParent: self)
        embeddedShellController = nextShell
        updateSplitDisplayMode(for: activeSection)
        updateCompactDockMetricsForSafeArea(for: traits)
        if view.window != nil {
            scheduleCompactTabPrewarmIfNeeded()
        }
    }

    /// Staggers lightweight view-hierarchy prewarming for secondary compact tabs after the initial
    /// Home frame settles so the first tab tap is instant without delaying launch or disturbing Simulator tests.
    private func scheduleCompactTabPrewarmIfNeeded() {
        guard !hasScheduledCompactTabPrewarm,
              currentShellMode == .compactDock,
              !ProcessInfo.processInfo.arguments.contains("-MarcoSimVerifyMode")
        else { return }
        hasScheduledCompactTabPrewarm = true

        let schedule: [(AppSection, TimeInterval)] = [
            (.live, 0.35),
            (.library, 0.55),
            (.settings, 0.75),
        ]
        for (section, delay) in schedule {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self = self,
                      self.view.window != nil,
                      self.currentShellMode == .compactDock,
                      let controller = self.cachedControllers[section],
                      !controller.isViewLoaded
                else { return }
                controller.loadViewIfNeeded()
            }
        }
    }

    // MARK: - iPad Regular Split Shell

    private func buildRegularSplitShell() -> UIViewController {
        let isPortraitOrNarrow = view.bounds.width > 0 && view.bounds.width < 920
        let split = UISplitViewController(style: .doubleColumn)
        split.delegate = self
        split.preferredSplitBehavior = .automatic
        split.preferredDisplayMode = isPortraitOrNarrow ? .secondaryOnly : .oneBesideSecondary
        split.presentsWithGesture = true
        split.primaryBackgroundStyle = .sidebar
        split.preferredPrimaryColumnWidth = 260
        split.minimumPrimaryColumnWidth = 228
        split.maximumPrimaryColumnWidth = 296

        let sidebar = SidebarNavigationViewController()
        let safeStart: AppSection = (activeSection == .discover || activeSection == .settings) ? .home : activeSection
        activeSection = safeStart
        sidebar.selectedSection = safeStart
        sidebar.onSelectSection = { [weak self] section in
            self?.selectSection(section)
        }
        sidebar.onSelectMultiDepot = { [weak self] sub in
            guard let self = self else { return }
            MultiDepotPickerViewController.presentSheet(from: self, subscription: sub) { [weak self] _ in
                self?.selectSection(.home)
                (self?.cachedControllers[.home] as? HomeViewController)?.refreshHomeContent()
            }
        }
        sidebar.onSelectSite = { site in
            AppStateStore.shared.selectSite(site)
        }

        let sidebarNav = makeStyledNavigationController(root: sidebar, prefersLargeTitles: false)
        sidebarNav.setNavigationBarHidden(true, animated: false)
        split.setViewController(sidebarNav, for: .primary)

        let initialPage = rootPageForSection(safeStart)
        let secondaryNav = makeStyledNavigationController(
            root: initialPage,
            prefersLargeTitles: false
        )
        secondaryNav.delegate = self
        secondaryNav.setNavigationBarHidden(safeStart == .home, animated: false)
        split.setViewController(secondaryNav, for: .secondary)

        self.splitController = split
        self.sidebarController = sidebar
        self.secondaryNavController = secondaryNav
        return split
    }

    private func updateSplitDisplayMode(for section: AppSection, targetSize: CGSize? = nil) {
        guard currentShellMode == .regularSplit, let split = splitController else { return }
        let width = targetSize?.width ?? view.bounds.width
        guard width > 0 else { return }
        let isPortraitOrNarrowRegular = width < 920
        let key = isPortraitOrNarrowRegular ? "portrait" : "landscape"
        guard key != lastAutoSplitLayoutKey else { return }
        lastAutoSplitLayoutKey = key

        if isPortraitOrNarrowRegular {
            split.preferredSplitBehavior = .overlay
            if split.preferredDisplayMode != .secondaryOnly {
                split.preferredDisplayMode = .secondaryOnly
            }
            if split.displayMode != .secondaryOnly {
                split.hide(.primary)
            }
            notifyHomeBrandTitleVisibility(sidebarBeside: false)
        } else {
            split.preferredSplitBehavior = .tile
            if split.preferredDisplayMode != .oneBesideSecondary {
                split.preferredDisplayMode = .oneBesideSecondary
            }
            if split.displayMode == .secondaryOnly {
                split.show(.primary)
            }
            notifyHomeBrandTitleVisibility(sidebarBeside: true)
        }
    }

    public func splitViewController(
        _ svc: UISplitViewController,
        willChangeTo displayMode: UISplitViewController.DisplayMode
    ) {
        let isBeside = !svc.isCollapsed && (displayMode == .oneBesideSecondary || displayMode == .twoBesideSecondary)
        notifyHomeBrandTitleVisibility(sidebarBeside: isBeside)
    }

    private func notifyHomeBrandTitleVisibility(sidebarBeside: Bool? = nil) {
        guard let home = cachedControllers[.home] as? HomeViewController else { return }
        let resolved: Bool
        if let explicit = sidebarBeside {
            resolved = explicit
        } else if let split = splitController, !split.isCollapsed {
            resolved = (split.displayMode == .oneBesideSecondary || split.displayMode == .twoBesideSecondary)
        } else {
            resolved = false
        }
        home.updateBrandTitleVisibility(sidebarVisibleBesideSecondary: resolved)
    }

    // MARK: - iPhone Compact Native UITabBarController + Liquid Glass Dock Shell

    private func isCompactLandscape(for traits: UITraitCollection? = nil) -> Bool {
        let resolved = traits ?? traitCollection
        return resolved.verticalSizeClass == .compact
    }

    private func dockBottomMarginForCurrentSafeArea(for traits: UITraitCollection? = nil) -> CGFloat {
        if isCompactLandscape(for: traits) {
            return max(view.safeAreaInsets.bottom - 6.0, 10.0)
        }
        return max(view.safeAreaInsets.bottom - 14.0, 12.0)
    }

    private func updateCompactDockMetricsForSafeArea(for traits: UITraitCollection? = nil) {
        guard currentShellMode == .compactDock else { return }
        let compactLandscape = isCompactLandscape(for: traits)
        floatingDockView?.isCompactLandscape = compactLandscape
        let margin = dockBottomMarginForCurrentSafeArea(for: traits)
        if let bottomC = compactDockBottomConstraint, abs(bottomC.constant - (-margin)) > 0.5 {
            bottomC.constant = -margin
        }
        let isHiddenNow = !dockHideReasons.isEmpty || dockOwner == .hidden
        syncCompactAdditionalSafeAreaInsets(isDockHidden: isHiddenNow, traits: traits)
    }

    private func buildCompactTabBarDockShell() -> UIViewController {
        let tabController = UITabBarController()
        tabController.view.backgroundColor = MarcoColors.canvasBackground
        // Hide default UITabBar chrome; our single-layer native Liquid Glass Dock serves as the visual tab bar
        // while UITabBarController provides authentic Apple tab lifecycle, state restoration & memory semantics.
        tabController.tabBar.isHidden = true
        tabController.tabBar.alpha = 0
        tabController.tabBar.isUserInteractionEnabled = false

        var tabNavs: [UINavigationController] = []
        for section in AppSection.compactTabs {
            let nav = makeCompactTabNavigationController(for: section)
            nav.tabBarItem = UITabBarItem(
                title: section.title,
                image: MarcoSymbols.image(section.symbolName, pointSize: 18),
                selectedImage: MarcoSymbols.image(section.selectedSymbolName, pointSize: 18)
            )
            compactNavControllers[section] = nav
            tabNavs.append(nav)
        }
        tabController.setViewControllers(tabNavs, animated: false)

        let dock = MarcoFloatingDockView()
        dock.translatesAutoresizingMaskIntoConstraints = false
        dock.isCompactLandscape = isCompactLandscape()
        dock.onSelectTab = { [weak self] section in
            self?.selectSection(section)
        }
        dock.onSelectSearch = { [weak self] in
            self?.openSearch(withQuery: nil)
        }
        dock.onScrollToTop = { [weak self] in
            self?.handleLogoMenuScrollToTop()
        }
        dock.onMenuAction = { [weak self] action in
            self?.handleDockMenuAction(action)
        }

        tabController.view.addSubview(dock)

        let safeGuide = tabController.view.safeAreaLayoutGuide
        let preferredWidth = dock.widthAnchor.constraint(lessThanOrEqualToConstant: 430)
        preferredWidth.priority = .required
        let fillWidth = dock.widthAnchor.constraint(equalTo: safeGuide.widthAnchor, constant: -32)
        fillWidth.priority = .defaultHigh
        let bottomC = dock.bottomAnchor.constraint(
            equalTo: tabController.view.bottomAnchor,
            constant: -dockBottomMarginForCurrentSafeArea()
        )
        compactDockBottomConstraint = bottomC

        NSLayoutConstraint.activate([
            dock.centerXAnchor.constraint(equalTo: safeGuide.centerXAnchor),
            dock.leadingAnchor.constraint(greaterThanOrEqualTo: safeGuide.leadingAnchor, constant: 16),
            dock.trailingAnchor.constraint(lessThanOrEqualTo: safeGuide.trailingAnchor, constant: -16),
            preferredWidth,
            fillWidth,
            bottomC,
        ])

        self.compactTabBarController = tabController
        self.floatingDockView = dock

        let initialTab: AppSection = AppSection.compactTabs.contains(activeSection) ? activeSection : .home
        activeSection = initialTab
        switchCompactTab(to: initialTab, popIfSameTab: false)
        return tabController
    }

    private func makeCompactTabNavigationController(for section: AppSection) -> UINavigationController {
        let page = rootPageForSection(section)
        let nav = makeStyledNavigationController(
            root: page,
            prefersLargeTitles: false
        )
        nav.delegate = self
        nav.setNavigationBarHidden(true, animated: false)
        return nav
    }

    private func activeCompactNavigationController() -> UINavigationController? {
        if let selected = compactTabBarController?.selectedViewController as? UINavigationController {
            return selected
        }
        return compactNavControllers[activeSection] ?? compactNavControllers[.home]
    }

    private func switchCompactTab(to section: AppSection, popIfSameTab: Bool) {
        guard let tabController = compactTabBarController,
              let dock = floatingDockView,
              let idx = AppSection.compactTabs.firstIndex(of: section),
              let targetNav = compactNavControllers[section]
        else { return }

        let wasSameTab = (tabController.selectedIndex == idx)
        if wasSameTab {
            if popIfSameTab {
                if targetNav.viewControllers.count > 1 {
                    targetNav.popToRootViewController(animated: true)
                } else if section == .home {
                    (cachedControllers[.home] as? HomeViewController)?.scrollToTop(animated: true)
                }
            }
        } else {
            tabController.selectedIndex = idx
        }

        // Keep floating dock above active tab content without redundant z-order churn.
        if tabController.view.subviews.last !== dock {
            tabController.view.bringSubviewToFront(dock)
        }
        if dock.selectedTab != section || dock.isSearchSelected {
            dock.setSelectedTab(section, animated: true)
        }
        reconcileDockOwner(for: targetNav, animated: !wasSameTab)
    }

    private func pushCompactSearch(query: String?, animated: Bool) {
        guard let nav = activeCompactNavigationController() else { return }
        if let existing = nav.topViewController as? SearchViewController {
            if let q = query, !q.isEmpty {
                existing.applySearchQuery(q)
            }
            reconcileDockOwner(for: nav, animated: animated)
            return
        }
        let searchVC = SearchViewController(store: AppStateStore.shared, initialQuery: query)
        nav.setNavigationBarHidden(false, animated: animated)
        nav.pushViewController(searchVC, animated: animated)
        reconcileDockOwner(for: nav, animated: animated)
    }

    private func reconcileDockOwner(for nav: UINavigationController, animated: Bool) {
        guard currentShellMode == .compactDock else { return }
        if nav.topViewController is CuratedPosterWallViewController {
            dockOwner = .curated
        } else if nav.topViewController is StudioRibbonHelixViewController
            || nav.topViewController is VideoDetailViewController
            || nav.topViewController is SplitMiniPlayerViewController
            || nav.topViewController is DynamicIslandSplitStageTransitionable
            || nav.viewControllers.count > 1
            || nav.topViewController is SearchViewController
        {
            dockOwner = .hidden
        } else if nav === compactNavControllers[.home] {
            dockOwner = .home
        } else {
            dockOwner = .rootTab
        }
        applyDockPresentation(animated: animated)
    }

    private func syncCompactAdditionalSafeAreaInsets(
        isDockHidden: Bool,
        traits: UITraitCollection? = nil
    ) {
        guard currentShellMode == .compactDock else { return }
        let compactLandscape = isCompactLandscape(for: traits)
        let margin = dockBottomMarginForCurrentSafeArea(for: traits)
        let dockHeight = floatingDockView?.currentDockHeight
            ?? (compactLandscape ? MarcoFloatingDockView.compactLandscapeHeight : MarcoFloatingDockView.expandedHeight)
        let dockTopFromBottom = margin + dockHeight
        let safeBottom = view.safeAreaInsets.bottom
        let minExtra: CGFloat = compactLandscape ? 54.0 : 62.0
        let extraPadding: CGFloat = compactLandscape ? 10.0 : 16.0
        let neededExtra = max(dockTopFromBottom - safeBottom + extraPadding, minExtra)

        for (section, nav) in compactNavControllers {
            // Home manages full-bleed hero & bottom insets independently.
            let targetBottom: CGFloat
            if section == .home {
                targetBottom = 0
            } else if isDockHidden || nav.viewControllers.count > 1 {
                targetBottom = 0
            } else {
                targetBottom = neededExtra
            }
            if abs(nav.additionalSafeAreaInsets.bottom - targetBottom) > 0.5 {
                nav.additionalSafeAreaInsets.bottom = targetBottom
            }
        }
    }

    private func applyDockPresentation(animated: Bool) {
        guard let dock = floatingDockView else { return }
        let isHiddenNow = !dockHideReasons.isEmpty || dockOwner == .hidden
        syncCompactAdditionalSafeAreaInsets(isDockHidden: isHiddenNow)

        let targetCollapse: CGFloat
        switch dockOwner {
        case .curated:
            targetCollapse = 1.0
        case .home:
            targetCollapse = homeDockCollapseProgress
        case .rootTab, .hidden:
            targetCollapse = 0.0
        }

        let collapseNeedsUpdate = (lastAppliedDockCollapseTarget == nil)
            || abs((lastAppliedDockCollapseTarget ?? -1) - targetCollapse) > 0.002
            || abs(dock.collapseProgress - targetCollapse) > 0.002
        if collapseNeedsUpdate {
            lastAppliedDockCollapseTarget = targetCollapse
            dock.settleCollapseProgress(targetCollapse, animated: animated)
        }

        let expectedAlpha: CGFloat = isHiddenNow ? 0.0 : 1.0
        let visibilityAlreadyMatches = (lastAppliedDockHidden == isHiddenNow)
            && abs(dock.alpha - expectedAlpha) < 0.005
            && dock.isUserInteractionEnabled == !isHiddenNow
        if visibilityAlreadyMatches {
            return
        }
        lastAppliedDockHidden = isHiddenNow

        let applyVisibility = {
            dock.alpha = expectedAlpha
            dock.transform = isHiddenNow ? CGAffineTransform(translationX: 0, y: 28) : .identity
            dock.isUserInteractionEnabled = !isHiddenNow
        }

        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.26,
                delay: 0,
                usingSpringWithDamping: 0.88,
                initialSpringVelocity: 0.15,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: applyVisibility
            )
        } else {
            applyVisibility()
        }
    }

    /// Invoked explicitly from the collapsed Logo bubble menu's "回到顶部" item (never on bare tap).
    private func handleLogoMenuScrollToTop() {
        homeDockCollapseProgress = 0
        floatingDockView?.settleCollapseProgress(0, animated: true)
        if let nav = activeCompactNavigationController() {
            if let home = nav.topViewController as? HomeViewController {
                home.scrollToTop(animated: true)
            } else if let scrollView = findPrimaryScrollView(in: nav.topViewController?.view) {
                let topY = -scrollView.adjustedContentInset.top
                scrollView.setContentOffset(CGPoint(x: 0, y: topY), animated: true)
            }
        }
    }

    private func findPrimaryScrollView(in view: UIView?) -> UIScrollView? {
        guard let root = view else { return nil }
        if let sv = root as? UIScrollView { return sv }
        for sub in root.subviews {
            if let found = findPrimaryScrollView(in: sub) { return found }
        }
        return nil
    }

    // MARK: - Dock Long-Press Menu Action Router

    private func handleDockMenuAction(_ action: MarcoDockMenuAction) {
        MarcoHaptics.selection()
        let store = AppStateStore.shared

        switch action {
        case .refreshHome:
            selectSection(.home)
            homeNavigationController()?.popToRootViewController(animated: false)
            (cachedControllers[.home] as? HomeViewController)?.refreshHomeContent()

        case .switchSource:
            selectSection(.home)
            homeNavigationController()?.popToRootViewController(animated: false)
            (cachedControllers[.home] as? HomeViewController)?.presentSitePicker()

        case .switchDepot:
            selectSection(.home)
            homeNavigationController()?.popToRootViewController(animated: false)
            (cachedControllers[.home] as? HomeViewController)?.presentMultiDepotPicker()

        case .scrollToTop:
            selectSection(.home)
            homeNavigationController()?.popToRootViewController(animated: false)
            (cachedControllers[.home] as? HomeViewController)?.scrollToTop(animated: true)

        case .importLive:
            selectSection(.live)
            if let liveVC = cachedControllers[.live] as? LiveTvViewController {
                liveVC.loadViewIfNeeded()
                liveVC.presentImportLiveSource()
            }

        case .manageLive:
            selectSection(.live)
            if let liveVC = cachedControllers[.live] as? LiveTvViewController {
                liveVC.loadViewIfNeeded()
                liveVC.presentManageLiveSources()
            }

        case .refreshLive:
            selectSection(.live)
            if let liveVC = cachedControllers[.live] as? LiveTvViewController {
                liveVC.loadViewIfNeeded()
                liveVC.refreshActiveLivePlaylist()
            }

        case .toggleHideUnreachable:
            selectSection(.live)
            if let liveVC = cachedControllers[.live] as? LiveTvViewController {
                liveVC.loadViewIfNeeded()
                liveVC.toggleHideUnreachable()
            }

        case .libraryFavorites:
            selectSection(.library)
            if let libVC = cachedControllers[.library] as? LibraryViewController {
                libVC.loadViewIfNeeded()
                libVC.selectSegment(0)
            }

        case .libraryHistory:
            selectSection(.library)
            if let libVC = cachedControllers[.library] as? LibraryViewController {
                libVC.loadViewIfNeeded()
                libVC.selectSegment(1)
            }

        case .libraryDownloads:
            selectSection(.library)
            if let libVC = cachedControllers[.library] as? LibraryViewController {
                libVC.loadViewIfNeeded()
                libVC.selectSegment(2)
            }

        case .libraryPersonal:
            selectSection(.library)
            if let libVC = cachedControllers[.library] as? LibraryViewController {
                libVC.loadViewIfNeeded()
                libVC.selectSegment(3)
            }

        case .libraryAdd:
            selectSection(.library)
            if let libVC = cachedControllers[.library] as? LibraryViewController {
                libVC.loadViewIfNeeded()
                libVC.presentAddResourceLibrary()
            }

        case .openConfigCenter:
            ConfigCenterViewController.presentSheet(from: self, store: store)

        case .settingsSources:
            openSettingsCategory(.sources)

        case .settingsNetdisk:
            openSettingsCategory(.netdisk)

        case .settingsCloudSync:
            openSettingsCategory(.cloudSync)

        case .settingsAiLab:
            openSettingsCategory(.aiLab)

        case .searchAggregate:
            openSearch(withQuery: nil)

        case .searchSwitchSource:
            selectSection(.home)
            if let homeVC = cachedControllers[.home] as? HomeViewController {
                homeVC.loadViewIfNeeded()
                homeVC.presentSitePicker()
            }

        case .searchClearHistory:
            store.storage.clearSearchHistory(isPrivateSpace: store.isPrivacySpaceUnlocked)
            NotificationCenter.default.post(name: .marcoStateDidChange, object: store)
        }
    }

    private func openSettingsCategory(_ category: SettingsCategory) {
        if currentShellMode == .regularSplit {
            presentPadSettingsFormSheet(initialCategory: category, animated: true)
            return
        }
        selectSection(.settings)
        if let settingsVC = cachedControllers[.settings] as? SettingsSplitViewController {
            settingsVC.loadViewIfNeeded()
            settingsVC.openCategory(category)
        }
    }

    // MARK: - UINavigationControllerDelegate

    public func navigationController(
        _ navigationController: UINavigationController,
        animationControllerFor operation: UINavigationController.Operation,
        from fromVC: UIViewController,
        to toVC: UIViewController
    ) -> UIViewControllerAnimatedTransitioning? {
        if #available(iOS 18.0, *) {
            if toVC is DynamicIslandSplitStageTransitionable {
                toVC.preferredTransition = nil
            }
            if fromVC is DynamicIslandSplitStageTransitionable {
                fromVC.preferredTransition = nil
            }
        }
        if operation == .push, toVC is DynamicIslandSplitStageTransitionable {
            return DynamicIslandSplitDetailTransitionAnimator(operation: .push)
        }
        if operation == .pop, fromVC is DynamicIslandSplitStageTransitionable {
            let popState = navigationController.interactivePopGestureRecognizer?.state
            if popState != .began && popState != .changed {
                return DynamicIslandSplitDetailTransitionAnimator(operation: .pop)
            }
        }
        return MarcoZoomTransitionHelper.animationController(
            for: navigationController,
            operation: operation,
            from: fromVC,
            to: toVC
        )
    }

    public func navigationController(
        _ navigationController: UINavigationController,
        willShow viewController: UIViewController,
        animated: Bool
    ) {
        if #available(iOS 18.0, *), viewController is DynamicIslandSplitStageTransitionable {
            viewController.preferredTransition = nil
        }
        // Localize system back button across all pushed screens (never show English "< Back").
        viewController.navigationItem.backButtonTitle = "返回"
        viewController.navigationItem.backButtonDisplayMode = .minimal

        let isCompactRootTabPage = (currentShellMode == .compactDock)
            && (viewController === navigationController.viewControllers.first)
            && (
                (viewController is LiveTvViewController)
                || (viewController is LibraryViewController)
                || (viewController is SettingsSplitViewController)
            )

        let shouldHideNavBar = (viewController is HomeViewController)
            || (viewController is CuratedPosterWallViewController)
            || (viewController is StudioRibbonHelixViewController)
            || (viewController is VideoDetailViewController)
            || (viewController is SplitMiniPlayerViewController)
            || (viewController is DynamicIslandSplitStageTransitionable)
            || isCompactRootTabPage
        navigationController.setNavigationBarHidden(shouldHideNavBar, animated: animated)
        if !shouldHideNavBar {
            navigationController.navigationBar.prefersLargeTitles = false
        }

        if currentShellMode == .compactDock && navigationController === activeCompactNavigationController() {
            if viewController is CuratedPosterWallViewController {
                dockOwner = .curated
            } else if viewController is StudioRibbonHelixViewController
                || viewController is VideoDetailViewController
                || viewController is SplitMiniPlayerViewController
                || viewController is DynamicIslandSplitStageTransitionable
                || navigationController.viewControllers.count > 1
                || viewController is SearchViewController
            {
                dockOwner = .hidden
            } else if navigationController === compactNavControllers[.home] {
                dockOwner = .home
            } else {
                dockOwner = .rootTab
            }
            applyDockPresentation(animated: animated)
        }
    }

    public func navigationController(
        _ navigationController: UINavigationController,
        didShow viewController: UIViewController,
        animated: Bool
    ) {
        navigationController.interactivePopGestureRecognizer?.isEnabled = navigationController.viewControllers.count > 1
        if currentShellMode == .compactDock && navigationController === activeCompactNavigationController() {
            reconcileDockOwner(for: navigationController, animated: animated)
        }
        if viewController is HomeViewController {
            activeSection = .home
        } else if viewController is CuratedPosterWallViewController
            || viewController is StudioRibbonHelixViewController
        {
            activeSection = .discover
        }
    }

    // MARK: - Styled Navigation & Section Factory

    private func makeStyledNavigationController(
        root: UIViewController,
        prefersLargeTitles: Bool
    ) -> UINavigationController {
        root.navigationItem.backButtonTitle = "返回"
        root.navigationItem.backButtonDisplayMode = .minimal

        let nav = UINavigationController(rootViewController: root)
        nav.navigationBar.prefersLargeTitles = prefersLargeTitles
        nav.navigationBar.tintColor = MarcoColors.accentTint

        let popDelegate = MarcoInteractivePopDelegate(navigationController: nav)
        objc_setAssociatedObject(
            nav,
            &marcoInteractivePopDelegateKey,
            popDelegate,
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC
        )
        nav.interactivePopGestureRecognizer?.delegate = popDelegate
        nav.interactivePopGestureRecognizer?.isEnabled = true

        let standard = UINavigationBarAppearance()
        standard.configureWithDefaultBackground()
        standard.backgroundEffect = UIBlurEffect(style: .systemChromeMaterial)
        standard.titleTextAttributes = [.foregroundColor: MarcoColors.primaryText]
        standard.largeTitleTextAttributes = [.foregroundColor: MarcoColors.primaryText]
        standard.shadowColor = MarcoColors.separator

        let scrollEdge = UINavigationBarAppearance()
        scrollEdge.configureWithTransparentBackground()
        scrollEdge.titleTextAttributes = [.foregroundColor: MarcoColors.primaryText]
        scrollEdge.largeTitleTextAttributes = [.foregroundColor: MarcoColors.primaryText]

        nav.navigationBar.standardAppearance = standard
        nav.navigationBar.compactAppearance = standard
        nav.navigationBar.scrollEdgeAppearance = scrollEdge
        return nav
    }

    private func rootPageForSection(_ section: AppSection) -> UIViewController {
        if let cached = cachedControllers[section] {
            return cached
        }
        let store = AppStateStore.shared
        let page: UIViewController
        switch section {
        case .home:
            let home = HomeViewController(store: store)
            home.onRequestSearch = { [weak self] in self?.openSearch(withQuery: nil) }
            home.onRequestOpenSettings = { [weak self] in self?.selectSection(.settings) }
            home.onRequestOpenCurated = { [weak self] in self?.pushCuratedPosterWall() }
            page = home
        case .discover:
            let discover = CuratedPosterWallViewController(store: store)
            discover.onRequestSearch = { [weak self] keyword in
                self?.openSearch(withQuery: keyword)
            }
            page = discover
        case .search:
            page = SearchViewController(store: store, initialQuery: nil)
        case .live:
            page = LiveTvViewController(store: store)
        case .library:
            page = LibraryViewController(store: store)
        case .settings:
            page = SettingsSplitViewController(store: store)
        }
        cachedControllers[section] = page
        return page
    }

    private func homeNavigationController() -> UINavigationController? {
        switch currentShellMode {
        case .compactDock:
            return compactNavControllers[.home]
        case .regularSplit:
            return secondaryNavController
        case .none:
            return nil
        }
    }

    public func currentActiveNavigationController() -> UINavigationController? {
        switch currentShellMode {
        case .compactDock:
            return activeCompactNavigationController()
        case .regularSplit:
            return secondaryNavController
        case .none:
            return nil
        }
    }
}

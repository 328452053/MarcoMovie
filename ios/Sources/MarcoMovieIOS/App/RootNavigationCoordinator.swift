// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Adaptive iPadOS Double-Column Sidebar & iPhone Floating Liquid Glass Dock Coordinator

import MarcoIOSCore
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
        case .library: return "片库"
        case .settings: return "设置"
        }
    }

    public var sidebarTitle: String {
        switch self {
        case .home: return "主页"
        case .discover: return "精选发现"
        case .search: return "搜索"
        case .live: return "电视直播"
        case .library: return "我的片库"
        case .settings: return "设置"
        }
    }

    public var symbolName: String {
        switch self {
        case .home: return "house"
        case .discover: return "sparkles.tv"
        case .search: return "magnifyingglass"
        case .live: return "play.tv"
        case .library: return "rectangle.stack"
        case .settings: return "gearshape"
        }
    }

    public var selectedSymbolName: String {
        switch self {
        case .home: return "house.fill"
        case .discover: return "sparkles.tv.fill"
        case .search: return "magnifyingglass"
        case .live: return "play.tv.fill"
        case .library: return "rectangle.stack.fill"
        case .settings: return "gearshape.fill"
        }
    }

    /// Strictly 4 primary compact-width iPhone tabs (`主页 / 直播 / 片库 / 设置`).
    /// Search lives in the detached right circular glass button; `.discover` is a pushed route alias ONLY.
    public static let compactTabs: [AppSection] = [.home, .live, .library, .settings]

    /// Strictly 5 primary iPad sidebar navigation items (`主页 / 搜索 / 电视直播 / 我的片库 / 设置`).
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
                    "folder.badge.gearshape",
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
            selectedSection = section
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

// MARK: - Root Navigation Coordinator (iPhone Floating Liquid Glass Dock <-> iPadOS SplitView)

/// Adaptive application shell:
/// - **iPhone / Compact Width**: Custom container hosting per-tab `UINavigationController`s (`.home`, `.live`,
///   `.library`, `.settings`) + `.search` root + floating `MarcoFloatingDockView` with scroll-shrink morph,
///   per-tab long-press menus, and automatic `MarcoDockOwner` visibility tracking.
/// - **iPad / Regular Width**: `UISplitViewController(style: .doubleColumn)` with pinned `MarcoBrandHeaderView`
///   inside the left sidebar, strictly 5 main navigation rows (`主页 / 搜索 / 电视直播 / 我的片库 / 设置`),
///   and quick multi-depot / pinned site switcher.
public final class RootNavigationCoordinator: UIViewController,
    UISplitViewControllerDelegate,
    UINavigationControllerDelegate
{
    private enum ShellMode {
        case regularSplit
        case compactDock
    }

    public private(set) var activeSection: AppSection = .home
    public private(set) var dockOwner: MarcoDockOwner = .home

    private var currentShellMode: ShellMode?
    private var embeddedShellController: UIViewController?

    // Regular iPad Split state
    private var splitController: UISplitViewController?
    private var sidebarController: SidebarNavigationViewController?
    private var secondaryNavController: UINavigationController?
    private var lastAutoSplitLayoutKey: String?

    // Compact iPhone Floating Dock state
    private var compactContainerVC: UIViewController?
    private var compactNavControllers: [AppSection: UINavigationController] = [:]
    private var activeCompactNav: UINavigationController?
    private var floatingDockView: MarcoFloatingDockView?
    private var dockHideReasons = Set<String>()
    private var homeDockCollapseProgress: CGFloat = 0
    private var lastHomeScrollOffsetY: CGFloat = 0

    // Cached root pages
    private var cachedControllers: [AppSection: UIViewController] = [:]

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MarcoColors.canvasBackground
        installShellIfNeeded(for: traitCollection)
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateSplitDisplayMode(for: activeSection)
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            installShellIfNeeded(for: traitCollection)
        }
    }

    public override func willTransition(
        to newCollection: UITraitCollection,
        with coordinator: UIViewControllerTransitionCoordinator
    ) {
        super.willTransition(to: newCollection, with: coordinator)
        coordinator.animate(alongsideTransition: nil) { [weak self] _ in
            self?.installShellIfNeeded(for: newCollection)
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
        })
    }

    // MARK: - Magic Keyboard Shortcuts

    public override var canBecomeFirstResponder: Bool { true }

    public override var keyCommands: [UIKeyCommand]? {
        [
            UIKeyCommand(title: "搜索影片", action: #selector(shortcutSearch), input: "f", modifierFlags: .command),
            UIKeyCommand(title: "打开设置", action: #selector(shortcutSettings), input: ",", modifierFlags: .command),
            UIKeyCommand(title: "主页", action: #selector(shortcutTab1), input: "1", modifierFlags: .command),
            UIKeyCommand(title: "电视直播", action: #selector(shortcutTab2), input: "2", modifierFlags: .command),
            UIKeyCommand(title: "我的片库", action: #selector(shortcutTab3), input: "3", modifierFlags: .command),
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

        let previousSection = activeSection
        activeSection = section

        switch currentShellMode {
        case .regularSplit:
            let rootPage = rootPageForSection(section)
            if let nav = secondaryNavController {
                nav.navigationBar.prefersLargeTitles = (section == .library)
                nav.setNavigationBarHidden(section == .home, animated: false)
                nav.setViewControllers([rootPage], animated: false)
            } else {
                let nav = makeStyledNavigationController(
                    root: rootPage,
                    prefersLargeTitles: (section == .library)
                )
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
            switchCompactNav(to: section, popIfSameTab: previousSection == section)

        case .none:
            break
        }
    }

    public func openSearch(withQuery query: String? = nil) {
        selectSection(.search)
        if let q = query?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty,
           let searchVC = cachedControllers[.search] as? SearchViewController
        {
            searchVC.loadViewIfNeeded()
            searchVC.applySearchQuery(q)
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
        floatingDockView?.setCollapseProgress(targetProgress, animated: !isDragging)
    }

    public func settleHomeDockAfterDrag() {
        guard currentShellMode == .compactDock, dockOwner == .home else { return }
        let snapped: CGFloat = (homeDockCollapseProgress >= 0.45 && lastHomeScrollOffsetY > 64) ? 1.0 : 0.0
        homeDockCollapseProgress = snapped
        floatingDockView?.setCollapseProgress(snapped, animated: true)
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

    /// Deterministic routing hook for `SimulatorVerificationHook` and hosted UI tests.
    public func presentDemoScreen(_ rawScreen: String) {
        let screen = rawScreen.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch screen {
        case "home":
            selectSection(.home)
            homeNavigationController()?.popToRootViewController(animated: false)
        case "discover", "curated":
            selectSection(.home)
            homeNavigationController()?.popToRootViewController(animated: false)
            pushCuratedPosterWall(initialPresetId: nil, animated: false)
        case "search":
            selectSection(.search)
        case "live":
            selectSection(.live)
        case "library":
            selectSection(.library)
        case "settings":
            selectSection(.settings)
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
                nav.setNavigationBarHidden(false, animated: false)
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

    // MARK: - Shell Construction

    private func installShellIfNeeded(for traits: UITraitCollection) {
        let targetMode: ShellMode = (traits.horizontalSizeClass == .regular) ? .regularSplit : .compactDock
        guard targetMode != currentShellMode else { return }

        if let existing = embeddedShellController {
            existing.willMove(toParent: nil)
            existing.view.removeFromSuperview()
            existing.removeFromParent()
        }
        splitController = nil
        sidebarController = nil
        secondaryNavController = nil
        compactContainerVC = nil
        compactNavControllers.removeAll()
        activeCompactNav = nil
        floatingDockView = nil
        lastAutoSplitLayoutKey = nil
        cachedControllers.removeAll()
        currentShellMode = targetMode

        let nextShell: UIViewController
        switch targetMode {
        case .regularSplit:
            nextShell = buildRegularSplitShell()
        case .compactDock:
            nextShell = buildCompactDockShell()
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
        sidebar.selectedSection = (activeSection == .discover) ? .home : activeSection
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

        let startSection: AppSection = (activeSection == .discover) ? .home : activeSection
        let initialPage = rootPageForSection(startSection)
        let secondaryNav = makeStyledNavigationController(
            root: initialPage,
            prefersLargeTitles: (startSection == .library)
        )
        secondaryNav.delegate = self
        secondaryNav.setNavigationBarHidden(startSection == .home, animated: false)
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

    // MARK: - iPhone Compact Floating Liquid Glass Dock Shell

    private func buildCompactDockShell() -> UIViewController {
        let container = UIViewController()
        container.view.backgroundColor = MarcoColors.canvasBackground

        let dock = MarcoFloatingDockView()
        dock.translatesAutoresizingMaskIntoConstraints = false
        dock.onSelectTab = { [weak self] section in
            self?.selectSection(section)
        }
        dock.onSelectSearch = { [weak self] in
            self?.openSearch(withQuery: nil)
        }
        dock.onCollapsedLogoTapped = { [weak self] in
            self?.handleCollapsedDockLogoTapped()
        }
        dock.onMenuAction = { [weak self] action in
            self?.handleDockMenuAction(action)
        }

        container.view.addSubview(dock)

        let preferredWidth = dock.widthAnchor.constraint(lessThanOrEqualToConstant: 430)
        preferredWidth.priority = .required
        let fillWidth = dock.widthAnchor.constraint(equalTo: container.view.widthAnchor, constant: -32)
        fillWidth.priority = .defaultHigh

        NSLayoutConstraint.activate([
            dock.centerXAnchor.constraint(equalTo: container.view.centerXAnchor),
            dock.leadingAnchor.constraint(greaterThanOrEqualTo: container.view.leadingAnchor, constant: 16),
            dock.trailingAnchor.constraint(lessThanOrEqualTo: container.view.trailingAnchor, constant: -16),
            preferredWidth,
            fillWidth,
            dock.bottomAnchor.constraint(equalTo: container.view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
        ])

        self.compactContainerVC = container
        self.floatingDockView = dock

        let initialSection: AppSection = (activeSection == .discover) ? .home : activeSection
        switchCompactNav(to: initialSection, popIfSameTab: false)
        return container
    }

    private func compactNavigationController(for section: AppSection) -> UINavigationController {
        if let existing = compactNavControllers[section] {
            return existing
        }
        let page = rootPageForSection(section)
        let nav = makeStyledNavigationController(
            root: page,
            prefersLargeTitles: (section == .library || section == .live || section == .settings)
        )
        nav.delegate = self
        if section == .home {
            nav.setNavigationBarHidden(true, animated: false)
        }
        compactNavControllers[section] = nav
        return nav
    }

    private func switchCompactNav(to section: AppSection, popIfSameTab: Bool) {
        guard let container = compactContainerVC, let dock = floatingDockView else { return }
        let targetSection: AppSection = (section == .discover) ? .home : section
        let targetNav = compactNavigationController(for: targetSection)

        if activeCompactNav === targetNav {
            if popIfSameTab {
                if targetNav.viewControllers.count > 1 {
                    targetNav.popToRootViewController(animated: true)
                } else if targetSection == .home {
                    (cachedControllers[.home] as? HomeViewController)?.scrollToTop(animated: true)
                }
            }
        } else {
            if let oldNav = activeCompactNav {
                oldNav.willMove(toParent: nil)
                oldNav.view.removeFromSuperview()
                oldNav.removeFromParent()
            }
            container.addChild(targetNav)
            targetNav.view.translatesAutoresizingMaskIntoConstraints = false
            container.view.insertSubview(targetNav.view, belowSubview: dock)
            NSLayoutConstraint.activate([
                targetNav.view.topAnchor.constraint(equalTo: container.view.topAnchor),
                targetNav.view.leadingAnchor.constraint(equalTo: container.view.leadingAnchor),
                targetNav.view.trailingAnchor.constraint(equalTo: container.view.trailingAnchor),
                targetNav.view.bottomAnchor.constraint(equalTo: container.view.bottomAnchor),
            ])
            targetNav.didMove(toParent: container)
            activeCompactNav = targetNav
        }

        if targetSection == .search {
            dock.isSearchSelected = true
        } else {
            dock.setSelectedTab(targetSection, animated: true)
        }

        reconcileDockOwner(for: targetNav, animated: true)
    }

    private func reconcileDockOwner(for nav: UINavigationController, animated: Bool) {
        guard currentShellMode == .compactDock else { return }
        if nav.topViewController is CuratedPosterWallViewController {
            dockOwner = .curated
        } else if nav.viewControllers.count > 1 {
            dockOwner = .hidden
        } else if nav === compactNavControllers[.home] {
            dockOwner = .home
        } else {
            dockOwner = .rootTab
        }
        applyDockPresentation(animated: animated)
    }

    private func applyDockPresentation(animated: Bool) {
        guard let dock = floatingDockView else { return }
        let isHiddenNow = !dockHideReasons.isEmpty || dockOwner == .hidden

        let targetCollapse: CGFloat
        switch dockOwner {
        case .curated:
            targetCollapse = 1.0
        case .home:
            targetCollapse = homeDockCollapseProgress
        case .rootTab, .hidden:
            targetCollapse = 0.0
        }

        dock.setCollapseProgress(targetCollapse, animated: animated)

        let applyVisibility = {
            dock.alpha = isHiddenNow ? 0.0 : 1.0
            dock.transform = isHiddenNow ? CGAffineTransform(translationX: 0, y: 28) : .identity
            dock.isUserInteractionEnabled = !isHiddenNow
        }

        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.28,
                delay: 0,
                usingSpringWithDamping: 0.86,
                initialSpringVelocity: 0.2,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: applyVisibility
            )
        } else {
            applyVisibility()
        }
    }

    private func handleCollapsedDockLogoTapped() {
        homeDockCollapseProgress = 0
        floatingDockView?.setCollapseProgress(0, animated: true)
        if dockOwner == .home && lastHomeScrollOffsetY > 140 {
            (cachedControllers[.home] as? HomeViewController)?.scrollToTop(animated: true)
        }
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
            selectSection(.settings)
            if let settingsVC = cachedControllers[.settings] as? SettingsSplitViewController {
                settingsVC.loadViewIfNeeded()
                settingsVC.openCategory(.sources)
            }

        case .settingsNetdisk:
            selectSection(.settings)
            if let settingsVC = cachedControllers[.settings] as? SettingsSplitViewController {
                settingsVC.loadViewIfNeeded()
                settingsVC.openCategory(.netdisk)
            }

        case .settingsCloudSync:
            selectSection(.settings)
            if let settingsVC = cachedControllers[.settings] as? SettingsSplitViewController {
                settingsVC.loadViewIfNeeded()
                settingsVC.openCategory(.cloudSync)
            }

        case .settingsAiLab:
            selectSection(.settings)
            if let settingsVC = cachedControllers[.settings] as? SettingsSplitViewController {
                settingsVC.loadViewIfNeeded()
                settingsVC.openCategory(.aiLab)
            }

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

    // MARK: - UINavigationControllerDelegate

    public func navigationController(
        _ navigationController: UINavigationController,
        willShow viewController: UIViewController,
        animated: Bool
    ) {
        let shouldHideNavBar = (viewController is HomeViewController)
            || (viewController is CuratedPosterWallViewController)
        navigationController.setNavigationBarHidden(shouldHideNavBar, animated: animated)

        if currentShellMode == .compactDock && navigationController === activeCompactNav {
            if viewController is CuratedPosterWallViewController {
                dockOwner = .curated
            } else if navigationController.viewControllers.count > 1 {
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
        if currentShellMode == .compactDock && navigationController === activeCompactNav {
            reconcileDockOwner(for: navigationController, animated: animated)
        }
        if viewController is HomeViewController {
            activeSection = .home
        } else if viewController is CuratedPosterWallViewController {
            activeSection = .discover
        }
    }

    // MARK: - Styled Navigation & Section Factory

    private func makeStyledNavigationController(
        root: UIViewController,
        prefersLargeTitles: Bool
    ) -> UINavigationController {
        let nav = UINavigationController(rootViewController: root)
        nav.navigationBar.prefersLargeTitles = prefersLargeTitles
        nav.navigationBar.tintColor = MarcoColors.accentTint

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
            return compactNavigationController(for: .home)
        case .regularSplit:
            return secondaryNavController
        case .none:
            return nil
        }
    }

    private func currentActiveNavigationController() -> UINavigationController? {
        switch currentShellMode {
        case .compactDock:
            return activeCompactNav
        case .regularSplit:
            return secondaryNavController
        case .none:
            return nil
        }
    }
}

// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Multi-Site Concurrent Search & AI Natural-Language Search (iPad Width-Bounded Controls)

import MarcoIOSCore
import UIKit

// MARK: - Search Result Wrapper

private struct AggregatedSearchHit: Hashable {
    let siteKey: String
    let siteName: String
    let isPrivate: Bool
    let video: CmsVideo
}

// MARK: - Site Filter Sheet Controller

private final class SearchFilterSheetViewController: UITableViewController {
    private let sites: [CmsSite]
    private var selectedKeys: Set<String>
    private let onApply: (Set<String>) -> Void

    init(sites: [CmsSite], selectedKeys: Set<String>, onApply: @escaping (Set<String>) -> Void) {
        self.sites = sites
        self.selectedKeys = selectedKeys
        self.onApply = onApply
        super.init(style: .insetGrouped)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "搜索片源筛选"
        tableView.backgroundColor = MarcoColors.canvasBackground
        let toggleAllTitle = selectedKeys.count == sites.count ? "全不选" : "全选"
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: toggleAllTitle,
            style: .plain,
            target: self,
            action: #selector(toggleAllSites)
        )
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "完成", style: .done, target: self, action: #selector(applyAndClose))
    }

    private func refreshToggleAllTitle() {
        navigationItem.leftBarButtonItem?.title = selectedKeys.count == sites.count ? "全不选" : "全选"
    }

    @objc private func toggleAllSites() {
        if selectedKeys.count == sites.count {
            selectedKeys.removeAll()
        } else {
            selectedKeys = Set(sites.map(\.key))
        }
        refreshToggleAllTitle()
        tableView.reloadData()
    }

    @objc private func applyAndClose() {
        let finalKeys = selectedKeys.isEmpty ? Set(sites.map(\.key)) : selectedKeys
        onApply(finalKeys)
        dismiss(animated: true)
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        selectedKeys.isEmpty ? "未勾选任何片源时，关闭后将自动恢复搜索全部可用片源。" : "已选 \(selectedKeys.count) / \(sites.count) 个片源"
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sites.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "site")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "site")
        let site = sites[indexPath.row]
        cell.textLabel?.text = site.name
        cell.detailTextLabel?.text = site.group
        cell.detailTextLabel?.textColor = MarcoColors.secondaryText
        cell.accessoryType = selectedKeys.contains(site.key) ? .checkmark : .none
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let key = sites[indexPath.row].key
        if selectedKeys.contains(key) {
            selectedKeys.remove(key)
        } else {
            selectedKeys.insert(key)
        }
        refreshToggleAllTitle()
        tableView.reloadData()
    }
}

// MARK: - Search View Controller

public final class SearchViewController: UIViewController, UISearchBarDelegate, UICollectionViewDelegate {
    private enum Section: Int {
        case results
    }

    private let initialQuery: String?

    /// Bounded control wrapper strictly constrained to 360...420pt on iPad (never stretched across 1300pt).
    private let boundedControlsWrapper = UIView()
    private let searchBar = UISearchBar()
    private let modeSegment = UISegmentedControl(items: ["全站聚合", "AI 语义找片"])
    private let historyScrollView = UIScrollView()
    private let historyStack = UIStackView()
    private let aiStatusBanner = UILabel()
    private let activityIndicator = UIActivityIndicatorView(style: .medium)

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Section, AggregatedSearchHit>!

    private var results: [AggregatedSearchHit] = []
    private var aiSuggestions: [AiSearchSuggestion] = []
    private var selectedSiteKeys: Set<String> = []
    private var knownSearchableSiteKeys: Set<String> = []
    private var searchTask: Task<Void, Never>?

    private var controlsLeadingConstraint: NSLayoutConstraint?
    private var controlsTrailingConstraint: NSLayoutConstraint?
    private var controlsWidthConstraint: NSLayoutConstraint?
    private var historyLeadingConstraint: NSLayoutConstraint?
    private var historyTrailingConstraint: NSLayoutConstraint?

    public init(initialQuery: String? = nil) {
        self.initialQuery = initialQuery
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        searchTask?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "搜索"
        view.backgroundColor = MarcoColors.canvasBackground

        syncSearchableSiteSelection(resetAll: true)
        setupNavigationItems()
        setupControls()
        setupResultsGrid()
        configureDataSource()
        rebuildHistoryChips()

        let nc = NotificationCenter.default
        nc.addObserver(
            self,
            selector: #selector(handleStateOrPrivacyChanged),
            name: .marcoPrivacyDidChange,
            object: nil
        )
        nc.addObserver(
            self,
            selector: #selector(handleStateOrPrivacyChanged),
            name: .marcoStateDidChange,
            object: nil
        )

        if let query = initialQuery, !query.isEmpty {
            executeExternalQuery(query)
        } else if AppStateStore.shared.isSimulatorDemoMode {
            executeExternalQuery("星际")
        }
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            updateAxisMargins()
            collectionView.collectionViewLayout.invalidateLayout()
        }
    }

    private func axisMargin(for traits: UITraitCollection) -> CGFloat {
        traits.horizontalSizeClass == .regular ? 20 : 16
    }

    private func updateAxisMargins() {
        let margin = axisMargin(for: traitCollection)
        controlsLeadingConstraint?.constant = margin
        controlsTrailingConstraint?.constant = -margin
        controlsWidthConstraint?.constant = -(margin * 2)
        historyLeadingConstraint?.constant = margin
        historyTrailingConstraint?.constant = -margin
    }

    public func executeExternalQuery(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        searchBar.text = trimmed
        performSearch(query: trimmed, preserveAiSuggestions: false)
    }

    // MARK: - UI Setup

    private func setupNavigationItems() {
        let filterButton = UIBarButtonItem(
            image: MarcoSymbols.image("line.3.horizontal.decrease.circle", pointSize: 17, weight: .medium),
            style: .plain,
            target: self,
            action: #selector(openFilterSheet(_:))
        )
        navigationItem.rightBarButtonItem = filterButton
    }

    private func setupControls() {
        boundedControlsWrapper.translatesAutoresizingMaskIntoConstraints = false
        boundedControlsWrapper.backgroundColor = .clear
        view.addSubview(boundedControlsWrapper)

        searchBar.translatesAutoresizingMaskIntoConstraints = false
        searchBar.searchBarStyle = .minimal
        searchBar.placeholder = "搜索片名、演员、导演或描述想看的类型"
        searchBar.delegate = self
        searchBar.returnKeyType = .search
        boundedControlsWrapper.addSubview(searchBar)

        modeSegment.translatesAutoresizingMaskIntoConstraints = false
        modeSegment.selectedSegmentIndex = 0
        modeSegment.addTarget(self, action: #selector(modeChanged), for: .valueChanged)
        boundedControlsWrapper.addSubview(modeSegment)

        aiStatusBanner.translatesAutoresizingMaskIntoConstraints = false
        aiStatusBanner.font = MarcoTypography.caption
        aiStatusBanner.textColor = MarcoColors.secondaryText
        aiStatusBanner.textAlignment = .left
        aiStatusBanner.numberOfLines = 2
        aiStatusBanner.isHidden = true
        boundedControlsWrapper.addSubview(aiStatusBanner)

        historyScrollView.translatesAutoresizingMaskIntoConstraints = false
        historyScrollView.showsHorizontalScrollIndicator = false
        view.addSubview(historyScrollView)

        historyStack.translatesAutoresizingMaskIntoConstraints = false
        historyStack.axis = .horizontal
        historyStack.spacing = 8
        historyStack.alignment = .center
        historyScrollView.addSubview(historyStack)

        activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        activityIndicator.hidesWhenStopped = true
        view.addSubview(activityIndicator)

        let guide = view.safeAreaLayoutGuide
        let margin = axisMargin(for: traitCollection)
        let leadingC = boundedControlsWrapper.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: margin)
        let trailingC = boundedControlsWrapper.trailingAnchor.constraint(lessThanOrEqualTo: guide.trailingAnchor, constant: -margin)
        let preferredWidth = boundedControlsWrapper.widthAnchor.constraint(equalTo: guide.widthAnchor, constant: -(margin * 2))
        preferredWidth.priority = .defaultHigh
        let histLead = historyStack.leadingAnchor.constraint(equalTo: historyScrollView.leadingAnchor, constant: margin)
        let histTrail = historyStack.trailingAnchor.constraint(equalTo: historyScrollView.trailingAnchor, constant: -margin)

        controlsLeadingConstraint = leadingC
        controlsTrailingConstraint = trailingC
        controlsWidthConstraint = preferredWidth
        historyLeadingConstraint = histLead
        historyTrailingConstraint = histTrail

        NSLayoutConstraint.activate([
            // Unified leading axis: search bar, segmented control, history chips, and poster grid align cleanly at 20pt on iPad (16pt on iPhone).
            boundedControlsWrapper.topAnchor.constraint(equalTo: guide.topAnchor, constant: 6),
            leadingC,
            trailingC,
            preferredWidth,
            boundedControlsWrapper.widthAnchor.constraint(lessThanOrEqualToConstant: 420),

            searchBar.topAnchor.constraint(equalTo: boundedControlsWrapper.topAnchor),
            searchBar.leadingAnchor.constraint(equalTo: boundedControlsWrapper.leadingAnchor, constant: -8),
            searchBar.trailingAnchor.constraint(equalTo: boundedControlsWrapper.trailingAnchor, constant: 8),

            modeSegment.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 6),
            modeSegment.leadingAnchor.constraint(equalTo: boundedControlsWrapper.leadingAnchor),
            modeSegment.trailingAnchor.constraint(equalTo: boundedControlsWrapper.trailingAnchor),
            modeSegment.heightAnchor.constraint(equalToConstant: 32),

            aiStatusBanner.topAnchor.constraint(equalTo: modeSegment.bottomAnchor, constant: 6),
            aiStatusBanner.leadingAnchor.constraint(equalTo: boundedControlsWrapper.leadingAnchor),
            aiStatusBanner.trailingAnchor.constraint(equalTo: boundedControlsWrapper.trailingAnchor),
            aiStatusBanner.bottomAnchor.constraint(equalTo: boundedControlsWrapper.bottomAnchor),

            historyScrollView.topAnchor.constraint(equalTo: boundedControlsWrapper.bottomAnchor, constant: 10),
            historyScrollView.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            historyScrollView.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            historyScrollView.heightAnchor.constraint(equalToConstant: 34),

            historyStack.topAnchor.constraint(equalTo: historyScrollView.topAnchor),
            historyStack.bottomAnchor.constraint(equalTo: historyScrollView.bottomAnchor),
            histLead,
            histTrail,
            historyStack.heightAnchor.constraint(equalTo: historyScrollView.heightAnchor),

            activityIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            activityIndicator.topAnchor.constraint(equalTo: historyScrollView.bottomAnchor, constant: 18),
        ])
    }

    private func setupResultsGrid() {
        let layout = UICollectionViewCompositionalLayout { [weak self] _, env in
            let isRegular = env.traitCollection.horizontalSizeClass == .regular
            let margin = self?.axisMargin(for: env.traitCollection) ?? (isRegular ? 20 : 16)
            let availW = max(env.container.effectiveContentSize.width - margin * 2, 300)
            let cols = isRegular ? max(4, min(6, Int(availW / 168))) : 3
            let spacing: CGFloat = isRegular ? 16 : 12
            let itemW = (availW - spacing * CGFloat(cols - 1)) / CGFloat(cols)
            let itemH = itemW * 1.5 + 58

            let item = NSCollectionLayoutItem(
                layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0 / CGFloat(cols)), heightDimension: .absolute(itemH))
            )
            let group = NSCollectionLayoutGroup.horizontal(
                layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(itemH)),
                subitem: item,
                count: cols
            )
            group.interItemSpacing = .fixed(spacing)

            let section = NSCollectionLayoutSection(group: group)
            section.interGroupSpacing = 18
            section.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: margin, bottom: 28, trailing: margin)
            return section
        }

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.delegate = self
        collectionView.keyboardDismissMode = .onDrag
        collectionView.register(PosterCardCell.self, forCellWithReuseIdentifier: PosterCardCell.reuseIdentifier)
        view.addSubview(collectionView)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: historyScrollView.bottomAnchor, constant: 8),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func configureDataSource() {
        dataSource = UICollectionViewDiffableDataSource<Section, AggregatedSearchHit>(
            collectionView: collectionView
        ) { collectionView, indexPath, hit in
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: PosterCardCell.reuseIdentifier,
                for: indexPath
            ) as! PosterCardCell
            let rating = hit.video.doubanScore.flatMap { $0 > 0 ? String(format: "%.1f", $0) : nil }
            let badge = hit.siteName.isEmpty ? hit.video.remarks : hit.siteName
            cell.configure(with: PosterCardModel(
                id: "\(hit.siteKey)|\(hit.video.id)",
                title: hit.video.title,
                subtitle: hit.video.remarks.isEmpty ? hit.video.year : hit.video.remarks,
                badge: badge,
                rating: rating,
                posterURL: hit.video.poster,
                isPrivate: hit.isPrivate
            ))
            return cell
        }
    }

    // MARK: - Search History & AI Chips

    private func rebuildHistoryChips() {
        for sub in historyStack.arrangedSubviews {
            historyStack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }

        let store = AppStateStore.shared
        if !aiSuggestions.isEmpty {
            for sug in aiSuggestions {
                let title = sug.year.isEmpty ? "✦ \(sug.title)" : "✦ \(sug.title) (\(sug.year))"
                let btn = makeChipButton(title: title, highlighted: true)
                btn.addAction(UIAction { [weak self] _ in
                    self?.modeSegment.selectedSegmentIndex = 0
                    self?.searchBar.text = sug.title
                    self?.performSearch(query: sug.title, preserveAiSuggestions: true)
                }, for: .touchUpInside)
                historyStack.addArrangedSubview(btn)
            }
            return
        }

        let history = store.storage.searchHistory(isPrivateSpace: store.isPrivacySpaceUnlocked)
        let chips: [String]
        #if DEBUG || targetEnvironment(simulator)
        chips = (history.isEmpty && store.isSimulatorDemoMode)
            ? ["星际地平线", "4K HDR", "纪录片", "午夜港湾"]
            : history
        #else
        chips = history
        #endif

        for word in chips.prefix(12) {
            let btn = makeChipButton(title: word, highlighted: false)
            btn.addAction(UIAction { [weak self] _ in
                self?.executeExternalQuery(word)
            }, for: .touchUpInside)
            historyStack.addArrangedSubview(btn)
        }

        if !history.isEmpty {
            let clearBtn = makeChipButton(title: "清空历史", highlighted: false)
            clearBtn.setTitleColor(MarcoColors.destructive, for: .normal)
            clearBtn.addAction(UIAction { [weak self] _ in
                AppStateStore.shared.storage.clearSearchHistory(
                    isPrivateSpace: AppStateStore.shared.isPrivacySpaceUnlocked
                )
                self?.rebuildHistoryChips()
            }, for: .touchUpInside)
            historyStack.addArrangedSubview(clearBtn)
        }
    }

    private func makeChipButton(title: String, highlighted: Bool) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.titleLabel?.font = MarcoTypography.caption
        btn.setTitleColor(highlighted ? MarcoColors.primaryActionForeground : MarcoColors.primaryText, for: .normal)
        btn.backgroundColor = highlighted ? MarcoColors.accentTint : MarcoColors.subtleFill
        btn.applyContinuousCorners(14)
        btn.contentEdgeInsets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        return btn
    }

    // MARK: - Search Execution

    private func syncSearchableSiteSelection(resetAll: Bool) {
        let latestKeys = Set(AppStateStore.shared.visibleAvailableSites().filter(\.searchable).map(\.key))
        if resetAll || selectedSiteKeys.isEmpty {
            selectedSiteKeys = latestKeys
        } else {
            let newlyAdded = latestKeys.subtracting(knownSearchableSiteKeys)
            selectedSiteKeys = selectedSiteKeys.intersection(latestKeys).union(newlyAdded)
            if selectedSiteKeys.isEmpty {
                selectedSiteKeys = latestKeys
            }
        }
        knownSearchableSiteKeys = latestKeys
    }

    @objc private func modeChanged() {
        MarcoHaptics.selection()
        updateAiBannerState()
        if let q = searchBar.text?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty {
            performSearch(query: q, preserveAiSuggestions: false)
        }
    }

    @objc private func handleStateOrPrivacyChanged() {
        syncSearchableSiteSelection(resetAll: false)
        updateAiBannerState()
        rebuildHistoryChips()
    }

    private func isAiSearchAllowed() -> Bool {
        let store = AppStateStore.shared
        let aiCfg = store.storage.aiConfig()
        return !store.isPrivacySpaceUnlocked && store.isAiLabUnlocked && aiCfg.enabled && aiCfg.nlSearchEnabled
    }

    private func updateAiBannerState() {
        let isAiMode = modeSegment.selectedSegmentIndex == 1
        if !isAiMode {
            if aiSuggestions.isEmpty {
                aiStatusBanner.isHidden = true
            }
            return
        }
        let store = AppStateStore.shared
        let aiCfg = store.storage.aiConfig()
        aiStatusBanner.isHidden = false
        if store.isPrivacySpaceUnlocked {
            aiStatusBanner.text = "隐私空间安全熔断已触发：已自动禁用外部 AI 网络请求"
            aiStatusBanner.textColor = MarcoColors.ratingGold
        } else if !store.isAiLabUnlocked {
            aiStatusBanner.text = "请先前往「设置 → AI 观影实验室」输入 Ed25519 口令解锁实验室"
            aiStatusBanner.textColor = MarcoColors.secondaryText
        } else if !aiCfg.enabled {
            aiStatusBanner.text = "前往「设置 → AI 观影实验室」开启 AI 观影能力并配置接口后即可启用语义找片"
            aiStatusBanner.textColor = MarcoColors.secondaryText
        } else if !aiCfg.nlSearchEnabled {
            aiStatusBanner.text = "前往「设置 → AI 观影实验室」开启「AI 自然语言语义找片」开关"
            aiStatusBanner.textColor = MarcoColors.secondaryText
        } else {
            aiStatusBanner.text = "输入剧情、氛围或关键词，AI 将自动生成多组候选片名"
            aiStatusBanner.textColor = MarcoColors.secondaryText
        }
    }

    public func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
        guard let q = searchBar.text?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty else { return }
        performSearch(query: q, preserveAiSuggestions: false)
    }

    private func performSearch(query: String, preserveAiSuggestions: Bool = false) {
        searchTask?.cancel()
        if !preserveAiSuggestions {
            aiSuggestions.removeAll()
        }
        let store = AppStateStore.shared
        if !store.isSimulatorDemoMode {
            store.storage.addSearchKeyword(query, isPrivateSpace: store.isPrivacySpaceUnlocked)
        }
        rebuildHistoryChips()

        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            let lower = query.lowercased()
            let matched = SimulatorDemoFixtures.videos.filter {
                $0.title.lowercased().contains(lower)
                    || $0.tag.lowercased().contains(lower)
                    || $0.remarks.lowercased().contains(lower)
                    || $0.description.lowercased().contains(lower)
            }
            let pool = matched.isEmpty ? SimulatorDemoFixtures.videos : matched
            results = pool.map {
                AggregatedSearchHit(
                    siteKey: SimulatorDemoFixtures.demoSite.key,
                    siteName: SimulatorDemoFixtures.demoSite.name,
                    isPrivate: false,
                    video: $0
                )
            }
            applyResults()
            return
        }
        #endif

        if modeSegment.selectedSegmentIndex == 1 {
            performAiSearch(naturalQuery: query)
            return
        }

        let allSearchable = store.visibleAvailableSites().filter(\.searchable)
        let activeFilter = selectedSiteKeys.intersection(Set(allSearchable.map(\.key)))
        let searchableSites = allSearchable.filter {
            activeFilter.isEmpty || activeFilter.contains($0.key)
        }
        guard !searchableSites.isEmpty else {
            results = []
            applyResults()
            return
        }

        activityIndicator.startAnimating()
        results = []
        applyResults()

        let cmsClient = store.cmsClient
        let storage = store.storage
        searchTask = Task { [weak self] in
            guard let self = self else { return }
            var aggregated: [AggregatedSearchHit] = []
            await withTaskGroup(of: [AggregatedSearchHit].self) { group in
                for site in searchableSites {
                    group.addTask {
                        do {
                            let found = try await cmsClient.search(
                                site: site,
                                keyword: query,
                                page: 1,
                                storage: storage
                            )
                            return found.map {
                                AggregatedSearchHit(
                                    siteKey: site.key,
                                    siteName: site.name,
                                    isPrivate: site.isEffectivelyPrivate,
                                    video: $0
                                )
                            }
                        } catch {
                            return []
                        }
                    }
                }
                for await batch in group {
                    if Task.isCancelled { break }
                    aggregated.append(contentsOf: batch)
                }
            }
            guard !Task.isCancelled else { return }
            self.activityIndicator.stopAnimating()
            self.results = aggregated
            self.applyResults()
        }
    }

    private func performAiSearch(naturalQuery: String) {
        let store = AppStateStore.shared
        updateAiBannerState()
        guard isAiSearchAllowed() else { return }
        activityIndicator.startAnimating()
        searchTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let suggestions = try await store.aiService.suggestSearchQueries(
                    naturalLanguageQuery: naturalQuery,
                    isPrivateSpace: store.isPrivacySpaceUnlocked
                )
                guard !Task.isCancelled else { return }
                self.activityIndicator.stopAnimating()
                self.aiSuggestions = suggestions
                self.aiStatusBanner.isHidden = false
                self.aiStatusBanner.text = suggestions.isEmpty
                    ? "未生成候选片名，请尝试更具体的描述"
                    : "AI 推荐了 \(suggestions.count) 部相关片单，轻点下方芯片即可全站搜索"
                self.rebuildHistoryChips()
                if let first = suggestions.first {
                    self.modeSegment.selectedSegmentIndex = 0
                    self.performSearch(query: first.title, preserveAiSuggestions: true)
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.activityIndicator.stopAnimating()
                self.aiStatusBanner.isHidden = false
                self.aiStatusBanner.text = error.localizedDescription
            }
        }
    }

    private func applyResults() {
        var snapshot = NSDiffableDataSourceSnapshot<Section, AggregatedSearchHit>()
        snapshot.appendSections([.results])
        snapshot.appendItems(results, toSection: .results)
        dataSource.apply(snapshot, animatingDifferences: false)
    }

    @objc private func openFilterSheet(_ sender: UIBarButtonItem) {
        syncSearchableSiteSelection(resetAll: false)
        let sites = AppStateStore.shared.visibleAvailableSites().filter(\.searchable)
        let previousKeys = selectedSiteKeys
        let vc = SearchFilterSheetViewController(
            sites: sites,
            selectedKeys: selectedSiteKeys.isEmpty ? Set(sites.map(\.key)) : selectedSiteKeys
        ) { [weak self] nextKeys in
            guard let self = self else { return }
            self.selectedSiteKeys = nextKeys.isEmpty ? Set(sites.map(\.key)) : nextKeys
            if self.selectedSiteKeys != previousKeys,
               let q = self.searchBar.text?.trimmingCharacters(in: .whitespacesAndNewlines),
               !q.isEmpty
            {
                self.performSearch(query: q, preserveAiSuggestions: !self.aiSuggestions.isEmpty)
            }
        }
        let options = MarcoModalOptions(
            detents: [.medium, .large],
            preferredFormSheetSize: CGSize(width: 420, height: 520),
            barButtonItem: sender,
            wrapInNavigationController: true
        )
        MarcoModalPresenter.present(vc, from: self, options: options)
    }

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let hit = dataSource.itemIdentifier(for: indexPath) else { return }
        MarcoHaptics.selection()
        let store = AppStateStore.shared
        let site = store.storage.resolveSite(matching: hit.siteKey, in: store.visibleAvailableSites())
            ?? AppStateStore.makeSyntheticPlaybackSite(key: hit.siteKey, name: hit.siteName, isPrivate: hit.isPrivate)
        let detail = VideoDetailViewController(video: hit.video, site: site)
        let cell = collectionView.cellForItem(at: indexPath) as? PosterCardCell
        MarcoZoomTransitionHelper.push(
            detail,
            on: navigationController,
            from: { [weak cell] in cell?.zoomSourceView }
        )
    }
}

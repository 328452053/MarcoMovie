// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Curated Poster Wall View Controller (3-Col iPhone / 4–5-Col iPad + Floating Glass Chrome)

import MarcoIOSCore
import UIKit

/// Backwards-compatible alias preserved for existing routes and simulator verification tests.
public typealias CuratedDiscoveryViewController = CuratedPosterWallViewController

// MARK: - Curated Preset Filter Chip Cell

private final class CuratedPresetChipCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "CuratedPresetChipCell"

    private let pill = UIView()
    private let dot = UIView()
    private let label = UILabel()
    private let stack = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        pill.translatesAutoresizingMaskIntoConstraints = false
        pill.applyContinuousCorners(16)
        contentView.addSubview(pill)

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.spacing = 6
        stack.alignment = .center
        pill.addSubview(stack)

        dot.translatesAutoresizingMaskIntoConstraints = false
        dot.layer.cornerRadius = 3.5
        dot.clipsToBounds = true

        label.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        label.numberOfLines = 1

        stack.addArrangedSubview(dot)
        stack.addArrangedSubview(label)

        NSLayoutConstraint.activate([
            pill.topAnchor.constraint(equalTo: contentView.topAnchor),
            pill.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            pill.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            pill.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            dot.widthAnchor.constraint(equalToConstant: 7),
            dot.heightAnchor.constraint(equalToConstant: 7),

            stack.topAnchor.constraint(equalTo: pill.topAnchor, constant: 7),
            stack.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -7),
            stack.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -12),
        ])

        addInteraction(UIPointerInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String, accentColor: UIColor, selected: Bool) {
        label.text = title
        if selected {
            pill.backgroundColor = MarcoColors.primaryActionFill
            label.textColor = MarcoColors.primaryActionForeground
            dot.backgroundColor = accentColor
            pill.layer.borderWidth = 0
        } else {
            pill.backgroundColor = MarcoColors.subtleFill
            label.textColor = MarcoColors.primaryText
            dot.backgroundColor = accentColor
            pill.applyHairlineBorder()
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .highlight(UITargetedPreview(view: pill)))
    }
}

// MARK: - Curated Poster Wall View Controller

/// High-density 3-column (iPhone) / 4–5-column (iPad) curated discovery poster wall pushed from Home's
/// embedded Curated Discovery shelves:
/// - Ambient top aura (`AmbientGlowView`) tinted by the active curated preset
/// - Custom floating glass back button & search action (hidden `UINavigationBar`)
/// - Interactive preset filter bar across all 8 `CuratedDiscoveryService` metadata collections
/// - Declares `.curated` dock ownership on `viewWillAppear` and restores on `viewWillDisappear`
public final class CuratedPosterWallViewController: UIViewController,
    UICollectionViewDelegate,
    UICollectionViewDataSourcePrefetching
{
    private enum SectionKind: Int, Hashable {
        case presets
        case posterWall
    }

    private enum WallItem: Hashable {
        case preset(id: String, title: String, accentHex: UInt32, selected: Bool)
        case video(presetId: String, video: CmsVideo)
    }

    private static let allPresetsId = "__all_curated__"

    private let store: AppStateStore
    private let initialPresetId: String?
    private let customTitle: String?
    private let customSubtitle: String?
    private let injectedVideos: [CmsVideo]?

    public var onRequestSearch: ((String) -> Void)?

    private let ambientGlowView = AmbientGlowView()
    private let floatingHeaderContainer = UIView()
    private let headerBlurBackdrop = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterial))
    private let backGlassButton = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let backIconView = UIImageView()
    private let titleStack = UIStackView()
    private let headerTitleLabel = UILabel()
    private let headerSubtitleLabel = UILabel()
    private let searchGlassButton = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let searchIconView = UIImageView()

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<SectionKind, WallItem>!
    private let refreshControl = UIRefreshControl()

    private var activePresetId: String
    private var videosByPreset: [String: [CmsVideo]] = [:]
    private var hasAppliedInitialTopOffset = false
    private var loadTask: Task<Void, Never>?

    public init(
        store: AppStateStore = .shared,
        initialPresetId: String? = nil,
        customTitle: String? = nil,
        customSubtitle: String? = nil,
        initialVideos: [CmsVideo]? = nil
    ) {
        self.store = store
        self.initialPresetId = initialPresetId
        self.customTitle = customTitle
        self.customSubtitle = customSubtitle
        self.injectedVideos = initialVideos
        self.activePresetId = initialPresetId ?? CuratedDiscoveryService.modules.first?.id ?? Self.allPresetsId
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        loadTask?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MarcoColors.canvasBackground
        setupHierarchy()
        configureDataSource()
        hydrateImmediateData()
        applySnapshot()
        refreshLiveIfNeeded(force: false)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStateChanged),
            name: .marcoStateDidChange,
            object: nil
        )
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        marcoRootCoordinator?.setDockOwner(.curated, animated: animated)
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent {
            marcoRootCoordinator?.setDockOwner(.home, animated: animated)
        }
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let topInset = view.safeAreaInsets.top + 62
        let isCompact = traitCollection.horizontalSizeClass == .compact
        let bottomInset: CGFloat = (isCompact ? 72 : 36) + view.safeAreaInsets.bottom
        if abs(collectionView.contentInset.top - topInset) > 0.5
            || abs(collectionView.contentInset.bottom - bottomInset) > 0.5
        {
            collectionView.contentInset = UIEdgeInsets(top: topInset, left: 0, bottom: bottomInset, right: 0)
            collectionView.scrollIndicatorInsets = UIEdgeInsets(top: topInset, left: 0, bottom: bottomInset, right: 0)
        }
        if !hasAppliedInitialTopOffset && collectionView.bounds.height > 0 && topInset > 0 {
            hasAppliedInitialTopOffset = true
            collectionView.contentOffset = CGPoint(x: 0, y: -topInset)
        }
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            collectionView.collectionViewLayout.invalidateLayout()
        }
    }

    // MARK: - Hierarchy

    private func setupHierarchy() {
        ambientGlowView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(ambientGlowView)

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.alwaysBounceVertical = true
        collectionView.delegate = self
        collectionView.prefetchDataSource = self

        refreshControl.addTarget(self, action: #selector(handlePullRefresh), for: .valueChanged)
        collectionView.refreshControl = refreshControl

        collectionView.register(CuratedPresetChipCell.self, forCellWithReuseIdentifier: CuratedPresetChipCell.reuseIdentifier)
        collectionView.register(PosterCardCell.self, forCellWithReuseIdentifier: PosterCardCell.reuseIdentifier)
        view.addSubview(collectionView)

        // Floating glass header
        floatingHeaderContainer.translatesAutoresizingMaskIntoConstraints = false
        floatingHeaderContainer.backgroundColor = .clear
        view.addSubview(floatingHeaderContainer)

        headerBlurBackdrop.translatesAutoresizingMaskIntoConstraints = false
        headerBlurBackdrop.alpha = 0.0
        headerBlurBackdrop.isUserInteractionEnabled = false
        floatingHeaderContainer.addSubview(headerBlurBackdrop)

        backGlassButton.translatesAutoresizingMaskIntoConstraints = false
        backGlassButton.isAccessibilityElement = true
        backGlassButton.accessibilityTraits = .button
        backGlassButton.accessibilityLabel = "返回"
        backGlassButton.accessibilityIdentifier = "marco.curated.back"
        let backTap = UITapGestureRecognizer(target: self, action: #selector(handleBackTapped))
        backGlassButton.addGestureRecognizer(backTap)
        floatingHeaderContainer.addSubview(backGlassButton)

        backIconView.translatesAutoresizingMaskIntoConstraints = false
        backIconView.image = MarcoSymbols.image("chevron.left", pointSize: 16, weight: .semibold, hierarchicalColor: MarcoColors.primaryText)
        backIconView.contentMode = .scaleAspectFit
        backIconView.isUserInteractionEnabled = false
        backGlassButton.contentView.addSubview(backIconView)

        titleStack.translatesAutoresizingMaskIntoConstraints = false
        titleStack.axis = .vertical
        titleStack.spacing = 1
        titleStack.alignment = .leading
        floatingHeaderContainer.addSubview(titleStack)

        headerTitleLabel.font = UIFont.systemFont(ofSize: 18, weight: .bold)
        headerTitleLabel.textColor = MarcoColors.primaryText
        headerTitleLabel.numberOfLines = 1
        headerTitleLabel.lineBreakMode = .byTruncatingTail

        headerSubtitleLabel.font = MarcoTypography.caption
        headerSubtitleLabel.textColor = MarcoColors.secondaryText
        headerSubtitleLabel.numberOfLines = 1
        headerSubtitleLabel.lineBreakMode = .byTruncatingTail

        titleStack.addArrangedSubview(headerTitleLabel)
        titleStack.addArrangedSubview(headerSubtitleLabel)

        searchGlassButton.translatesAutoresizingMaskIntoConstraints = false
        searchGlassButton.isAccessibilityElement = true
        searchGlassButton.accessibilityTraits = .button
        searchGlassButton.accessibilityLabel = "搜索精选片单"
        let searchTap = UITapGestureRecognizer(target: self, action: #selector(handleSearchTapped))
        searchGlassButton.addGestureRecognizer(searchTap)
        floatingHeaderContainer.addSubview(searchGlassButton)

        searchIconView.translatesAutoresizingMaskIntoConstraints = false
        searchIconView.image = MarcoSymbols.image("magnifyingglass", pointSize: 15, weight: .semibold, hierarchicalColor: MarcoColors.primaryText)
        searchIconView.contentMode = .scaleAspectFit
        searchIconView.isUserInteractionEnabled = false
        searchGlassButton.contentView.addSubview(searchIconView)

        NSLayoutConstraint.activate([
            ambientGlowView.topAnchor.constraint(equalTo: view.topAnchor),
            ambientGlowView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            ambientGlowView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ambientGlowView.heightAnchor.constraint(equalToConstant: 420),

            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            floatingHeaderContainer.topAnchor.constraint(equalTo: view.topAnchor),
            floatingHeaderContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            floatingHeaderContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            headerBlurBackdrop.topAnchor.constraint(equalTo: floatingHeaderContainer.topAnchor),
            headerBlurBackdrop.leadingAnchor.constraint(equalTo: floatingHeaderContainer.leadingAnchor),
            headerBlurBackdrop.trailingAnchor.constraint(equalTo: floatingHeaderContainer.trailingAnchor),
            headerBlurBackdrop.bottomAnchor.constraint(equalTo: floatingHeaderContainer.bottomAnchor),

            backGlassButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            backGlassButton.leadingAnchor.constraint(equalTo: floatingHeaderContainer.leadingAnchor, constant: 16),
            backGlassButton.widthAnchor.constraint(equalToConstant: 38),
            backGlassButton.heightAnchor.constraint(equalToConstant: 38),
            backGlassButton.bottomAnchor.constraint(equalTo: floatingHeaderContainer.bottomAnchor, constant: -10),

            backIconView.centerXAnchor.constraint(equalTo: backGlassButton.contentView.centerXAnchor, constant: -1),
            backIconView.centerYAnchor.constraint(equalTo: backGlassButton.contentView.centerYAnchor),
            backIconView.widthAnchor.constraint(equalToConstant: 18),
            backIconView.heightAnchor.constraint(equalToConstant: 18),

            titleStack.leadingAnchor.constraint(equalTo: backGlassButton.trailingAnchor, constant: 12),
            titleStack.centerYAnchor.constraint(equalTo: backGlassButton.centerYAnchor),
            titleStack.trailingAnchor.constraint(lessThanOrEqualTo: searchGlassButton.leadingAnchor, constant: -12),

            searchGlassButton.centerYAnchor.constraint(equalTo: backGlassButton.centerYAnchor),
            searchGlassButton.trailingAnchor.constraint(equalTo: floatingHeaderContainer.trailingAnchor, constant: -16),
            searchGlassButton.widthAnchor.constraint(equalToConstant: 38),
            searchGlassButton.heightAnchor.constraint(equalToConstant: 38),

            searchIconView.centerXAnchor.constraint(equalTo: searchGlassButton.contentView.centerXAnchor),
            searchIconView.centerYAnchor.constraint(equalTo: searchGlassButton.contentView.centerYAnchor),
            searchIconView.widthAnchor.constraint(equalToConstant: 18),
            searchIconView.heightAnchor.constraint(equalToConstant: 18),
        ])
    }

    // MARK: - Layout

    private func makeLayout() -> UICollectionViewCompositionalLayout {
        UICollectionViewCompositionalLayout { [weak self] sectionIndex, env in
            guard let self = self else { return nil }
            let sections = self.dataSource?.snapshot().sectionIdentifiers ?? []
            guard sectionIndex < sections.count else { return nil }
            let isRegular = env.traitCollection.horizontalSizeClass == .regular
            let margin = MarcoSpacing.horizontalMargin(for: env.traitCollection)

            switch sections[sectionIndex] {
            case .presets:
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .estimated(100), heightDimension: .absolute(34))
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .estimated(100), heightDimension: .absolute(34)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.orthogonalScrollingBehavior = .continuous
                sec.interGroupSpacing = 8
                sec.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: margin, bottom: 16, trailing: margin)
                return sec

            case .posterWall:
                let containerWidth = max(env.container.effectiveContentSize.width - margin * 2, 300)
                let cols: Int
                if isRegular {
                    cols = containerWidth >= 860 ? 5 : 4
                } else {
                    cols = 3
                }
                let spacing: CGFloat = isRegular ? 16 : 11
                let itemWidth = floor((containerWidth - spacing * CGFloat(cols - 1)) / CGFloat(cols))
                let itemHeight = itemWidth * 1.5 + 56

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
                group.interItemSpacing = .fixed(spacing)

                let sec = NSCollectionLayoutSection(group: group)
                sec.interGroupSpacing = isRegular ? 20 : 16
                sec.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: margin, bottom: 24, trailing: margin)
                return sec
            }
        }
    }

    private func configureDataSource() {
        dataSource = UICollectionViewDiffableDataSource<SectionKind, WallItem>(
            collectionView: collectionView
        ) { [weak self] collectionView, indexPath, item in
            guard let self = self else { return nil }
            switch item {
            case .preset(_, let title, let accentHex, let selected):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: CuratedPresetChipCell.reuseIdentifier,
                    for: indexPath
                ) as! CuratedPresetChipCell
                cell.configure(title: title, accentColor: Self.color(fromHex: accentHex), selected: selected)
                return cell

            case .video(let presetId, let video):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PosterCardCell.reuseIdentifier,
                    for: indexPath
                ) as! PosterCardCell
                let rating = video.doubanScore.flatMap { $0 > 0 ? String(format: "%.1f", $0) : nil }
                let sub = [video.year, video.area].filter { !$0.isEmpty }.joined(separator: " · ")
                cell.configure(with: PosterCardModel(
                    id: "\(presetId)|\(video.id)",
                    title: video.title,
                    subtitle: sub.isEmpty ? (video.tag.isEmpty ? nil : video.tag) : sub,
                    badge: video.remarks.isEmpty ? nil : video.remarks,
                    rating: rating,
                    posterURL: video.poster,
                    isPrivate: false,
                    year: video.year
                ))
                return cell
            }
        }
    }

    // MARK: - UICollectionViewDataSourcePrefetching

    public func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        for indexPath in indexPaths {
            guard let item = dataSource.itemIdentifier(for: indexPath),
                  case .video(_, let video) = item
            else { continue }
            PosterImageLoader.shared.prefetch(
                urlString: video.poster,
                isPrivate: false,
                title: video.title,
                year: video.year,
                maxPixelDimension: 720
            )
        }
    }

    public func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
        for indexPath in indexPaths {
            guard let item = dataSource.itemIdentifier(for: indexPath),
                  case .video(_, let video) = item
            else { continue }
            PosterImageLoader.shared.cancelPrefetch(
                urlString: video.poster,
                isPrivate: false
            )
        }
    }

    // MARK: - Data Hydration & Live Refresh

    private func hydrateImmediateData() {
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            let demo = SimulatorDemoFixtures.videos
            for (idx, spec) in CuratedDiscoveryService.modules.enumerated() {
                let rotated = Array(demo.dropFirst(idx % max(demo.count, 1)) + demo.prefix(idx % max(demo.count, 1)))
                videosByPreset[spec.id] = rotated
            }
            if let initId = initialPresetId, let injected = injectedVideos, !injected.isEmpty {
                videosByPreset[initId] = injected
            }
            return
        }
        #endif

        _ = CuratedDiscoveryService.warmFromDisk()
        for spec in CuratedDiscoveryService.modules {
            videosByPreset[spec.id] = CuratedDiscoveryService.peekModule(spec)
        }
        if let initId = initialPresetId, let injected = injectedVideos, !injected.isEmpty {
            videosByPreset[initId] = injected
        }
    }

    private func refreshLiveIfNeeded(force: Bool) {
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            refreshControl.endRefreshing()
            return
        }
        #endif

        loadTask?.cancel()
        loadTask = Task { [weak self] in
            let fetched = await CuratedDiscoveryService.refreshAllModules(
                forceRefresh: force,
                onWaveCompleted: { [weak self] _, waveModules in
                    Task { @MainActor [weak self] in
                        guard let self = self else { return }
                        var changed = false
                        for mod in waveModules where !mod.items.isEmpty {
                            self.videosByPreset[mod.id] = mod.items
                            changed = true
                        }
                        if changed {
                            self.applySnapshot()
                        }
                    }
                }
            )
            await MainActor.run { [weak self] in
                guard let self = self, !Task.isCancelled else { return }
                for mod in fetched where !mod.items.isEmpty {
                    self.videosByPreset[mod.id] = mod.items
                }
                self.refreshControl.endRefreshing()
                self.applySnapshot()
            }
        }
    }

    private func currentVideosForActivePreset() -> [CmsVideo] {
        let raw: [CmsVideo]
        if activePresetId == Self.allPresetsId {
            var seenTitles = Set<String>()
            var seenIds = Set<String>()
            var combined: [CmsVideo] = []
            for spec in CuratedDiscoveryService.modules {
                for v in (videosByPreset[spec.id] ?? spec.seedItems) {
                    if seenIds.insert(v.id).inserted && seenTitles.insert(v.title).inserted {
                        combined.append(v)
                    }
                }
            }
            return combined
        } else if let hit = videosByPreset[activePresetId], !hit.isEmpty {
            raw = hit
        } else {
            raw = CuratedDiscoveryService.modules.first(where: { $0.id == activePresetId })?.seedItems ?? []
        }

        var seenIds = Set<String>()
        return raw.filter { seenIds.insert($0.id).inserted }
    }

    private func applySnapshot() {
        let prefs = store.storage.preferences()
        ambientGlowView.isHidden = !prefs.ambientGlowEnabled

        // Header title & ambient tint
        let matchedSpec = CuratedDiscoveryService.modules.first(where: { $0.id == activePresetId })
        if activePresetId == initialPresetId, let ct = customTitle, !ct.isEmpty {
            headerTitleLabel.text = ct
            headerSubtitleLabel.text = customSubtitle ?? matchedSpec?.subtitle ?? "精选发现片单"
        } else if let spec = matchedSpec {
            headerTitleLabel.text = spec.title
            headerSubtitleLabel.text = spec.subtitle
        } else {
            headerTitleLabel.text = "精选发现"
            headerSubtitleLabel.text = "多维精选片单 · 自动匹配自有片源"
        }

        if let spec = matchedSpec {
            ambientGlowView.setDominantColor(Self.color(fromHex: spec.accentHex), animated: true)
        } else {
            ambientGlowView.resetToDefault(animated: true)
        }

        var snapshot = NSDiffableDataSourceSnapshot<SectionKind, WallItem>()
        snapshot.appendSections([.presets, .posterWall])

        var presetItems: [WallItem] = [
            .preset(id: Self.allPresetsId, title: "全部精选", accentHex: 0x0A84FF, selected: activePresetId == Self.allPresetsId),
        ]
        for spec in CuratedDiscoveryService.modules {
            presetItems.append(.preset(
                id: spec.id,
                title: spec.title,
                accentHex: spec.accentHex,
                selected: activePresetId == spec.id
            ))
        }
        snapshot.appendItems(presetItems, toSection: .presets)

        let wallVideos = currentVideosForActivePreset()
        snapshot.appendItems(wallVideos.map { .video(presetId: activePresetId, video: $0) }, toSection: .posterWall)
        dataSource.apply(snapshot, animatingDifferences: false)
    }

    // MARK: - Actions & Scroll

    @objc private func handleBackTapped() {
        MarcoHaptics.light()
        if let nav = navigationController, nav.viewControllers.count > 1 {
            nav.popViewController(animated: true)
        } else if presentingViewController != nil {
            dismiss(animated: true)
        } else {
            marcoRootCoordinator?.selectSection(.home)
        }
    }

    @objc private func handleSearchTapped() {
        MarcoHaptics.selection()
        if let onRequestSearch = onRequestSearch {
            onRequestSearch("")
        } else {
            marcoRootCoordinator?.openSearch(withQuery: nil)
        }
    }

    @objc private func handlePullRefresh() {
        refreshLiveIfNeeded(force: true)
    }

    @objc private func handleStateChanged() {
        applySnapshot()
    }

    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let scrolled = scrollView.contentOffset.y + scrollView.contentInset.top
        let blurAlpha = min(max(scrolled / 48.0, 0.0), 1.0)
        headerBlurBackdrop.alpha = blurAlpha
    }

    // MARK: - Selection

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let item = dataSource.itemIdentifier(for: indexPath) else { return }
        MarcoHaptics.selection()
        switch item {
        case .preset(let id, _, _, _):
            guard id != activePresetId else { return }
            activePresetId = id
            applySnapshot()

        case .video(_, let video):
            let site: CmsSite
            #if DEBUG || targetEnvironment(simulator)
            if store.isSimulatorDemoMode {
                site = SimulatorDemoFixtures.demoSite
            } else {
                site = video.id.hasPrefix("curated:")
                    ? CuratedDiscoveryService.curatedSiteSentinel
                    : (store.activeSite ?? CuratedDiscoveryService.curatedSiteSentinel)
            }
            #else
            site = video.id.hasPrefix("curated:")
                ? CuratedDiscoveryService.curatedSiteSentinel
                : (store.activeSite ?? CuratedDiscoveryService.curatedSiteSentinel)
            #endif

            let detail = VideoDetailViewController(
                store: store,
                site: site,
                video: video,
                initialSources: [],
                autoResumeHistory: nil
            )
            let sourceView = (collectionView.cellForItem(at: indexPath) as? PosterCardCell)?.zoomSourceView
            MarcoZoomTransitionHelper.push(
                detail,
                on: navigationController,
                from: { [weak sourceView] in sourceView }
            )
        }
    }

    private static func color(fromHex hex: UInt32) -> UIColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: 1.0)
    }
}

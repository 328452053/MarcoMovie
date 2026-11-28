// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Personal Netdisk & External Media Library Browser (Breadcrumbs, Live Search Filter & Grid/List Toggle)

import MarcoIOSCore
import UIKit

// MARK: - List & Grid Browser Cells

private final class MediaBrowserListCell: UICollectionViewCell {
    static let reuseIdentifier = "MediaBrowserListCell"

    private let card = UIView()
    private let thumbContainer = UIView()
    private let thumbImageView = UIImageView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let chevronView = UIImageView()
    private var imageToken: PosterImageLoadToken?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = MarcoColors.cardSurface
        card.applyContinuousCorners(12)
        card.applyHairlineBorder()
        contentView.addSubview(card)

        thumbContainer.translatesAutoresizingMaskIntoConstraints = false
        thumbContainer.backgroundColor = MarcoColors.subtleFill
        thumbContainer.applyContinuousCorners(9)
        thumbContainer.clipsToBounds = true
        card.addSubview(thumbContainer)

        thumbImageView.translatesAutoresizingMaskIntoConstraints = false
        thumbImageView.contentMode = .scaleAspectFill
        thumbImageView.clipsToBounds = true
        thumbContainer.addSubview(thumbImageView)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        thumbContainer.addSubview(iconView)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = MarcoTypography.cardTitle
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 1
        card.addSubview(titleLabel)

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = MarcoTypography.caption
        subtitleLabel.textColor = MarcoColors.secondaryText
        subtitleLabel.numberOfLines = 1
        card.addSubview(subtitleLabel)

        chevronView.translatesAutoresizingMaskIntoConstraints = false
        chevronView.image = MarcoSymbols.image("chevron.right", pointSize: 12, weight: .semibold, hierarchicalColor: MarcoColors.tertiaryText)
        chevronView.contentMode = .scaleAspectFit
        card.addSubview(chevronView)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            thumbContainer.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            thumbContainer.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            thumbContainer.widthAnchor.constraint(equalToConstant: 42),
            thumbContainer.heightAnchor.constraint(equalToConstant: 42),

            thumbImageView.topAnchor.constraint(equalTo: thumbContainer.topAnchor),
            thumbImageView.leadingAnchor.constraint(equalTo: thumbContainer.leadingAnchor),
            thumbImageView.trailingAnchor.constraint(equalTo: thumbContainer.trailingAnchor),
            thumbImageView.bottomAnchor.constraint(equalTo: thumbContainer.bottomAnchor),

            iconView.centerXAnchor.constraint(equalTo: thumbContainer.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: thumbContainer.centerYAnchor),

            chevronView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            chevronView.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            chevronView.widthAnchor.constraint(equalToConstant: 12),
            chevronView.heightAnchor.constraint(equalToConstant: 12),

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: thumbContainer.trailingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevronView.leadingAnchor, constant: -8),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevronView.leadingAnchor, constant: -8),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        thumbImageView.image = nil
        iconView.isHidden = false
    }

    func configure(title: String, subtitle: String, symbol: String, isFolder: Bool, thumbUrl: String?) {
        titleLabel.text = title
        subtitleLabel.text = subtitle
        chevronView.isHidden = !isFolder
        iconView.image = MarcoSymbols.image(
            symbol,
            pointSize: 18,
            weight: .semibold,
            hierarchicalColor: isFolder ? MarcoColors.accentTint : MarcoColors.secondaryText
        )

        imageToken?.cancel()
        imageToken = nil
        thumbImageView.image = nil
        iconView.isHidden = false

        if let url = thumbUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty {
            imageToken = PosterImageLoader.shared.loadImage(urlString: url) { [weak self] img in
                guard let self = self, let img = img else { return }
                self.thumbImageView.image = img
                self.iconView.isHidden = true
            }
        }
    }
}

private final class MediaBrowserGridCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "MediaBrowserGridCell"

    private let card = UIView()
    private let mediaArea = UIView()
    private let thumbImageView = UIImageView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private var imageToken: PosterImageLoadToken?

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
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = MarcoColors.cardSurface
        card.applyContinuousCorners(MarcoRadii.poster)
        card.applyHairlineBorder()
        contentView.addSubview(card)

        mediaArea.translatesAutoresizingMaskIntoConstraints = false
        mediaArea.backgroundColor = MarcoColors.subtleFill
        mediaArea.clipsToBounds = true
        card.addSubview(mediaArea)

        thumbImageView.translatesAutoresizingMaskIntoConstraints = false
        thumbImageView.contentMode = .scaleAspectFill
        thumbImageView.clipsToBounds = true
        mediaArea.addSubview(thumbImageView)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        mediaArea.addSubview(iconView)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = MarcoTypography.cardTitle
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        card.addSubview(titleLabel)

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = MarcoTypography.caption
        subtitleLabel.textColor = MarcoColors.secondaryText
        subtitleLabel.numberOfLines = 1
        card.addSubview(subtitleLabel)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            mediaArea.topAnchor.constraint(equalTo: card.topAnchor),
            mediaArea.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            mediaArea.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            mediaArea.heightAnchor.constraint(equalTo: mediaArea.widthAnchor, multiplier: 0.72),

            thumbImageView.topAnchor.constraint(equalTo: mediaArea.topAnchor),
            thumbImageView.leadingAnchor.constraint(equalTo: mediaArea.leadingAnchor),
            thumbImageView.trailingAnchor.constraint(equalTo: mediaArea.trailingAnchor),
            thumbImageView.bottomAnchor.constraint(equalTo: mediaArea.bottomAnchor),

            iconView.centerXAnchor.constraint(equalTo: mediaArea.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: mediaArea.centerYAnchor),

            titleLabel.topAnchor.constraint(equalTo: mediaArea.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            subtitleLabel.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -8),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        thumbImageView.image = nil
        iconView.isHidden = false
    }

    func configure(title: String, subtitle: String, symbol: String, isFolder: Bool, thumbUrl: String?) {
        titleLabel.text = title
        subtitleLabel.text = subtitle
        iconView.image = MarcoSymbols.image(
            symbol,
            pointSize: 28,
            weight: .medium,
            hierarchicalColor: isFolder ? MarcoColors.accentTint : MarcoColors.secondaryText
        )

        imageToken?.cancel()
        imageToken = nil
        thumbImageView.image = nil
        iconView.isHidden = false

        if let url = thumbUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty {
            imageToken = PosterImageLoader.shared.loadImage(urlString: url) { [weak self] img in
                guard let self = self, let img = img else { return }
                self.thumbImageView.image = img
                self.iconView.isHidden = true
            }
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: card)))
    }
}

// MARK: - Upgraded Netdisk & Media Library Browser View Controller

public final class NetdiskAndMediaBrowserViewController: UIViewController,
    UICollectionViewDataSource,
    UICollectionViewDelegate,
    UISearchBarDelegate {

    public enum Mode {
        case personalNetdisk(provider: NetdiskProvider, folderId: String, driveId: String, title: String)
        case mediaLibrary(site: CmsSite, categoryId: String?, title: String)
    }

    private enum DisplayEntry {
        case cloudFile(PersonalCloudFile)
        case mediaCategory(CmsCategory)
        case mediaVideo(CmsVideo)
    }

    private static let gridLayoutDefaultsKey = "marco_ios_media_browser_grid_mode"

    private let mode: Mode
    private let browserTitle: String

    private var cloudFiles: [PersonalCloudFile] = []
    private var libraryCategories: [CmsCategory] = []
    private var libraryVideos: [CmsVideo] = []
    private var filterQuery: String = ""
    private var isGridLayout: Bool = false

    private var currentPage: Int = 1
    private var hasMore: Bool = false
    private var isLoadingMore: Bool = false
    private var nextMarker: String = ""
    private var activeDriveId: String = ""
    private var activePaginationCategoryId: String?
    private var loadTask: Task<Void, Never>?

    private let breadcrumbScroll = UIScrollView()
    private let breadcrumbStack = UIStackView()
    private let searchBar = UISearchBar()
    private var collectionView: UICollectionView!
    private let refreshControl = UIRefreshControl()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let loadMoreBar = UIButton(type: .system)
    private var loadMoreHeightConstraint: NSLayoutConstraint?

    public init(mode: Mode) {
        self.mode = mode
        switch mode {
        case .personalNetdisk(_, _, let driveId, let title):
            self.activeDriveId = driveId
            self.browserTitle = title
        case .mediaLibrary(_, let categoryId, let title):
            self.activePaginationCategoryId = categoryId
            self.browserTitle = title
        }
        super.init(nibName: nil, bundle: nil)
        self.navigationItem.title = browserTitle
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        loadTask?.cancel()
    }

    // MARK: - Lifecycle

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MarcoColors.canvasBackground
        navigationItem.largeTitleDisplayMode = .never
        isGridLayout = UserDefaults.standard.bool(forKey: Self.gridLayoutDefaultsKey)

        rebuildNavBarItems()
        setupBreadcrumbBar()
        setupSearchBar()
        setupCollectionView()
        setupLoadMoreFooterBar()
        loadContents()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        rebuildBreadcrumbs()
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            collectionView.collectionViewLayout.invalidateLayout()
        }
    }

    // MARK: - Nav Bar & Chrome

    private func rebuildNavBarItems() {
        let layoutIcon = isGridLayout ? "list.bullet" : "square.grid.2x2"
        let toggleItem = UIBarButtonItem(
            image: MarcoSymbols.image(layoutIcon, pointSize: 16, weight: .medium),
            style: .plain,
            target: self,
            action: #selector(toggleLayoutTapped)
        )
        toggleItem.accessibilityLabel = isGridLayout ? "切换为列表视图" : "切换为网格视图"
        let spinnerItem = UIBarButtonItem(customView: spinner)
        navigationItem.rightBarButtonItems = [toggleItem, spinnerItem]
    }

    @objc private func toggleLayoutTapped() {
        MarcoHaptics.selection()
        isGridLayout.toggle()
        UserDefaults.standard.set(isGridLayout, forKey: Self.gridLayoutDefaultsKey)
        rebuildNavBarItems()
        collectionView.collectionViewLayout.invalidateLayout()
        collectionView.reloadData()
    }

    private func setupBreadcrumbBar() {
        breadcrumbScroll.translatesAutoresizingMaskIntoConstraints = false
        breadcrumbScroll.showsHorizontalScrollIndicator = false
        view.addSubview(breadcrumbScroll)

        breadcrumbStack.translatesAutoresizingMaskIntoConstraints = false
        breadcrumbStack.axis = .horizontal
        breadcrumbStack.alignment = .center
        breadcrumbStack.spacing = 4
        breadcrumbScroll.addSubview(breadcrumbStack)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            breadcrumbScroll.topAnchor.constraint(equalTo: guide.topAnchor, constant: 6),
            breadcrumbScroll.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            breadcrumbScroll.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            breadcrumbScroll.heightAnchor.constraint(equalToConstant: 34),

            breadcrumbStack.topAnchor.constraint(equalTo: breadcrumbScroll.topAnchor),
            breadcrumbStack.bottomAnchor.constraint(equalTo: breadcrumbScroll.bottomAnchor),
            breadcrumbStack.leadingAnchor.constraint(equalTo: breadcrumbScroll.leadingAnchor, constant: 14),
            breadcrumbStack.trailingAnchor.constraint(equalTo: breadcrumbScroll.trailingAnchor, constant: -14),
            breadcrumbStack.heightAnchor.constraint(equalTo: breadcrumbScroll.heightAnchor),
        ])
    }

    private func rebuildBreadcrumbs() {
        for v in breadcrumbStack.arrangedSubviews {
            breadcrumbStack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }

        let chain: [NetdiskAndMediaBrowserViewController] = {
            if let stack = navigationController?.viewControllers {
                let browsers = stack.compactMap { $0 as? NetdiskAndMediaBrowserViewController }
                if !browsers.isEmpty { return browsers }
            }
            return [self]
        }()

        for (idx, targetVC) in chain.enumerated() {
            if idx > 0 {
                let sep = UIImageView(image: MarcoSymbols.image(
                    "chevron.right",
                    pointSize: 10,
                    weight: .semibold,
                    hierarchicalColor: MarcoColors.tertiaryText
                ))
                sep.contentMode = .scaleAspectFit
                breadcrumbStack.addArrangedSubview(sep)
            }
            let isCurrent = targetVC === self
            let pill = UIButton(type: .system)
            pill.setTitle(targetVC.browserTitle, for: .normal)
            pill.titleLabel?.font = MarcoTypography.caption
            pill.setTitleColor(isCurrent ? MarcoColors.primaryActionForeground : MarcoColors.primaryText, for: .normal)
            pill.backgroundColor = isCurrent ? MarcoColors.accentTint : MarcoColors.subtleFill
            pill.applyContinuousCorners(12)
            pill.contentEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)
            pill.isEnabled = !isCurrent
            if !isCurrent {
                pill.addAction(UIAction { [weak self, weak targetVC] _ in
                    guard let self = self, let target = targetVC else { return }
                    MarcoHaptics.selection()
                    self.navigationController?.popToViewController(target, animated: true)
                }, for: .touchUpInside)
            }
            breadcrumbStack.addArrangedSubview(pill)
        }

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let maxX = max(0, self.breadcrumbScroll.contentSize.width - self.breadcrumbScroll.bounds.width)
            if maxX > 0 {
                self.breadcrumbScroll.setContentOffset(CGPoint(x: maxX, y: 0), animated: false)
            }
        }
    }

    private func setupSearchBar() {
        searchBar.translatesAutoresizingMaskIntoConstraints = false
        searchBar.searchBarStyle = .minimal
        searchBar.placeholder = "筛选当前目录文件夹或视频名称"
        searchBar.delegate = self
        view.addSubview(searchBar)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            searchBar.topAnchor.constraint(equalTo: breadcrumbScroll.bottomAnchor, constant: 2),
            searchBar.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 8),
            searchBar.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -8),
        ])
    }

    private func setupCollectionView() {
        let layout = UICollectionViewCompositionalLayout { [weak self] _, env in
            guard let self = self else { return nil }
            let isRegular = env.traitCollection.horizontalSizeClass == .regular
            let margin = MarcoSpacing.horizontalMargin(for: env.traitCollection)
            let availW = max(env.container.effectiveContentSize.width - margin * 2, 280)

            if self.isGridLayout {
                let cols = isRegular ? max(3, min(5, Int(availW / 172))) : 2
                let spacing: CGFloat = 12
                let itemW = (availW - spacing * CGFloat(cols - 1)) / CGFloat(cols)
                let itemH = itemW * 0.72 + 62
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0 / CGFloat(cols)), heightDimension: .absolute(itemH))
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(itemH)),
                    subitem: item,
                    count: cols
                )
                group.interItemSpacing = .fixed(spacing)
                let sec = NSCollectionLayoutSection(group: group)
                sec.interGroupSpacing = 12
                sec.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: margin, bottom: 24, trailing: margin)
                return sec
            } else {
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(62))
                )
                let group = NSCollectionLayoutGroup.vertical(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(62)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.interGroupSpacing = 8
                sec.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: margin, bottom: 24, trailing: margin)
                return sec
            }
        }

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.keyboardDismissMode = .onDrag
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(MediaBrowserListCell.self, forCellWithReuseIdentifier: MediaBrowserListCell.reuseIdentifier)
        collectionView.register(MediaBrowserGridCell.self, forCellWithReuseIdentifier: MediaBrowserGridCell.reuseIdentifier)

        refreshControl.addTarget(self, action: #selector(loadContents), for: .valueChanged)
        collectionView.refreshControl = refreshControl
        view.addSubview(collectionView)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 2),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
    }

    private func setupLoadMoreFooterBar() {
        loadMoreBar.translatesAutoresizingMaskIntoConstraints = false
        loadMoreBar.titleLabel?.font = MarcoTypography.cardTitle
        loadMoreBar.setTitleColor(MarcoColors.accentTint, for: .normal)
        loadMoreBar.backgroundColor = MarcoColors.cardSurface
        loadMoreBar.addTarget(self, action: #selector(loadMoreTapped), for: .touchUpInside)
        view.addSubview(loadMoreBar)

        let hConstraint = loadMoreBar.heightAnchor.constraint(equalToConstant: 0)
        loadMoreHeightConstraint = hConstraint

        NSLayoutConstraint.activate([
            loadMoreBar.topAnchor.constraint(equalTo: collectionView.bottomAnchor),
            loadMoreBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            loadMoreBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            loadMoreBar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            hConstraint,
        ])
    }

    // MARK: - Filtering & Data Loading

    private var filteredEntries: [DisplayEntry] {
        let q = filterQuery.lowercased()
        switch mode {
        case .personalNetdisk:
            let base = q.isEmpty ? cloudFiles : cloudFiles.filter { $0.name.lowercased().contains(q) }
            return base.map { .cloudFile($0) }
        case .mediaLibrary:
            let cats = q.isEmpty ? libraryCategories : libraryCategories.filter { $0.name.lowercased().contains(q) }
            let vids = q.isEmpty ? libraryVideos : libraryVideos.filter {
                $0.title.lowercased().contains(q) || $0.remarks.lowercased().contains(q)
            }
            return cats.map { .mediaCategory($0) } + vids.map { .mediaVideo($0) }
        }
    }

    @objc private func loadContents() {
        loadTask?.cancel()
        isLoadingMore = false
        currentPage = 1
        hasMore = false
        nextMarker = ""
        spinner.startAnimating()
        collectionView.backgroundView = nil
        updateLoadMoreFooter()
        let store = AppStateStore.shared

        loadTask = Task { [weak self] in
            guard let self = self else { return }
            defer {
                self.spinner.stopAnimating()
                self.refreshControl.endRefreshing()
            }
            do {
                switch self.mode {
                case .personalNetdisk(let provider, let folderId, let driveId, _):
                    let page = try await store.personalNetdiskLibrary.listFolder(
                        provider: provider,
                        folderId: folderId,
                        page: 1,
                        marker: "",
                        driveId: driveId
                    )
                    guard !Task.isCancelled else { return }
                    self.cloudFiles = page.items
                    self.currentPage = page.page
                    self.hasMore = page.hasMore
                    self.nextMarker = page.nextMarker
                    if !page.driveId.isEmpty { self.activeDriveId = page.driveId }
                    self.reloadUI()

                case .mediaLibrary(let site, let categoryId, _):
                    if let catId = categoryId {
                        let listing = try await store.cmsClient.fetchCategory(
                            site: site,
                            categoryId: catId,
                            page: 1,
                            storage: store.storage
                        )
                        guard !Task.isCancelled else { return }
                        self.libraryCategories = []
                        self.libraryVideos = listing.videos
                        self.currentPage = max(1, listing.page)
                        self.activePaginationCategoryId = catId
                        self.hasMore = listing.pageCount > self.currentPage && !listing.videos.isEmpty
                    } else {
                        let home = try await store.cmsClient.fetchHome(site: site, storage: store.storage)
                        guard !Task.isCancelled else { return }
                        self.libraryCategories = home.categories
                        self.libraryVideos = home.listing.videos
                        self.currentPage = max(1, home.listing.page)
                        self.activePaginationCategoryId = home.categories.first?.id
                        self.hasMore = home.listing.pageCount > self.currentPage && !home.listing.videos.isEmpty && self.activePaginationCategoryId != nil
                    }
                    self.reloadUI()
                }
            } catch {
                guard !Task.isCancelled else { return }
                let label = UILabel()
                label.text = error.localizedDescription
                label.font = MarcoTypography.body
                label.textColor = MarcoColors.secondaryText
                label.textAlignment = .center
                label.numberOfLines = 0
                self.collectionView.backgroundView = label
                self.hasMore = false
                self.updateLoadMoreFooter()
            }
        }
    }

    @objc private func loadMoreTapped() {
        MarcoHaptics.selection()
        loadNextPage()
    }

    private func loadNextPage() {
        guard hasMore, !isLoadingMore else { return }
        isLoadingMore = true
        updateLoadMoreFooter()
        let nextPage = currentPage + 1
        let store = AppStateStore.shared

        loadTask = Task { [weak self] in
            guard let self = self else { return }
            defer {
                self.isLoadingMore = false
                self.updateLoadMoreFooter()
            }
            do {
                switch self.mode {
                case .personalNetdisk(let provider, let folderId, _, _):
                    let page = try await store.personalNetdiskLibrary.listFolder(
                        provider: provider,
                        folderId: folderId,
                        page: nextPage,
                        marker: self.nextMarker,
                        driveId: self.activeDriveId
                    )
                    guard !Task.isCancelled else { return }
                    let existingIds = Set(self.cloudFiles.map(\.id))
                    let appended = page.items.filter { !existingIds.contains($0.id) }
                    self.cloudFiles.append(contentsOf: appended)
                    self.currentPage = max(nextPage, page.page)
                    self.nextMarker = page.nextMarker
                    if !page.driveId.isEmpty { self.activeDriveId = page.driveId }
                    self.hasMore = page.hasMore && !appended.isEmpty
                    self.reloadUI()

                case .mediaLibrary(let site, _, _):
                    guard let catId = self.activePaginationCategoryId else {
                        self.hasMore = false
                        return
                    }
                    let listing = try await store.cmsClient.fetchCategory(
                        site: site,
                        categoryId: catId,
                        page: nextPage,
                        storage: store.storage
                    )
                    guard !Task.isCancelled else { return }
                    let existingIds = Set(self.libraryVideos.map(\.id))
                    let appended = listing.videos.filter { !existingIds.contains($0.id) }
                    self.libraryVideos.append(contentsOf: appended)
                    self.currentPage = max(nextPage, listing.page)
                    self.hasMore = listing.pageCount > self.currentPage && !appended.isEmpty
                    self.reloadUI()
                }
            } catch {
                // Keep previously loaded items visible; user can tap "加载更多" to retry.
            }
        }
    }

    private func reloadUI() {
        updateEmptyBackgroundIfNeeded()
        updateLoadMoreFooter()
        collectionView.reloadData()
    }

    private func updateLoadMoreFooter() {
        if hasMore && filterQuery.isEmpty {
            loadMoreBar.setTitle(isLoadingMore ? "正在加载更多…" : "加载更多", for: .normal)
            loadMoreBar.isEnabled = !isLoadingMore
            loadMoreBar.isHidden = false
            loadMoreHeightConstraint?.constant = 46
        } else {
            loadMoreBar.isHidden = true
            loadMoreHeightConstraint?.constant = 0
        }
    }

    private func updateEmptyBackgroundIfNeeded() {
        if filteredEntries.isEmpty {
            let label = UILabel()
            label.text = filterQuery.isEmpty ? "当前目录暂无可显示的媒体文件" : "未找到匹配「\(filterQuery)」的目录或文件"
            label.font = MarcoTypography.body
            label.textColor = MarcoColors.secondaryText
            label.textAlignment = .center
            label.numberOfLines = 0
            collectionView.backgroundView = label
        } else {
            collectionView.backgroundView = nil
        }
    }

    // MARK: - UISearchBarDelegate

    public func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        filterQuery = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        reloadUI()
    }

    public func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
    }

    // MARK: - UICollectionViewDataSource & Delegate

    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        filteredEntries.count
    }

    public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let entry = filteredEntries[indexPath.item]
        let title: String
        let subtitle: String
        let symbol: String
        let isFolder: Bool
        let thumbUrl: String?

        switch entry {
        case .cloudFile(let file):
            title = file.name
            subtitle = file.isDir ? "文件夹" : formatBytes(file.size)
            symbol = file.isDir ? "folder.fill" : "film.fill"
            isFolder = file.isDir
            thumbUrl = file.thumbnail
        case .mediaCategory(let cat):
            title = cat.name
            subtitle = "媒体库目录"
            symbol = "folder.fill"
            isFolder = true
            thumbUrl = nil
        case .mediaVideo(let vid):
            let folderFlag = vid.tag == ExternalMediaLibraryDispatcher.folderTag
            title = vid.title
            subtitle = folderFlag ? "目录" : (vid.remarks.isEmpty ? vid.year : vid.remarks)
            symbol = folderFlag ? "folder.fill" : (vid.title.lowercased().hasSuffix(".iso") ? "opticaldisc.fill" : "play.rectangle.fill")
            isFolder = folderFlag
            thumbUrl = vid.poster
        }

        if isGridLayout {
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: MediaBrowserGridCell.reuseIdentifier,
                for: indexPath
            ) as! MediaBrowserGridCell
            cell.configure(title: title, subtitle: subtitle, symbol: symbol, isFolder: isFolder, thumbUrl: thumbUrl)
            return cell
        } else {
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: MediaBrowserListCell.reuseIdentifier,
                for: indexPath
            ) as! MediaBrowserListCell
            cell.configure(title: title, subtitle: subtitle, symbol: symbol, isFolder: isFolder, thumbUrl: thumbUrl)
            return cell
        }
    }

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard indexPath.item < filteredEntries.count else { return }
        MarcoHaptics.selection()
        let store = AppStateStore.shared
        let entry = filteredEntries[indexPath.item]

        switch entry {
        case .cloudFile(let file):
            guard case .personalNetdisk(let provider, _, _, _) = mode else { return }
            if file.isDir {
                let next = NetdiskAndMediaBrowserViewController(
                    mode: .personalNetdisk(
                        provider: provider,
                        folderId: file.id,
                        driveId: file.driveId.isEmpty ? activeDriveId : file.driveId,
                        title: file.name
                    )
                )
                navigationController?.pushViewController(next, animated: true)
            } else {
                spinner.startAnimating()
                Task { [weak self] in
                    guard let self = self else { return }
                    defer { self.spinner.stopAnimating() }
                    do {
                        let resolved = try await store.personalNetdiskLibrary.resolveFile(
                            file,
                            rangeProxy: store.rangeProxy,
                            headerProxy: store.headerProxy
                        )
                        let ep = CmsEpisode(name: file.name, url: resolved.playableUrl.absoluteString, headers: resolved.headers)
                        let line = CmsLine(name: "\(provider.displayName) · \(resolved.resolutionBadge)", episodes: [ep])
                        let video = CmsVideo(
                            id: file.id,
                            title: ExternalMediaLibraryDispatcher.cleanMediaTitle(file.name),
                            poster: file.thumbnail,
                            lines: [line]
                        )
                        let site = AppStateStore.makeSyntheticPlaybackSite(key: "cloud_\(provider.rawValue)", name: provider.displayName)
                        store.presentPlayer(from: self, video: video, site: site, lines: [line])
                    } catch {
                        let alert = UIAlertController(title: "解析失败", message: error.localizedDescription, preferredStyle: .alert)
                        alert.addAction(UIAlertAction(title: "好的", style: .default))
                        self.present(alert, animated: true)
                    }
                }
            }

        case .mediaCategory(let cat):
            guard case .mediaLibrary(let site, _, _) = mode else { return }
            let next = NetdiskAndMediaBrowserViewController(
                mode: .mediaLibrary(site: site, categoryId: cat.id, title: cat.name)
            )
            navigationController?.pushViewController(next, animated: true)

        case .mediaVideo(let vid):
            guard case .mediaLibrary(let site, _, _) = mode else { return }
            if vid.tag == ExternalMediaLibraryDispatcher.folderTag {
                let next = NetdiskAndMediaBrowserViewController(
                    mode: .mediaLibrary(site: site, categoryId: vid.id, title: vid.title)
                )
                navigationController?.pushViewController(next, animated: true)
            } else {
                let detail = VideoDetailViewController(store: store, site: site, video: vid, autoResumeHistory: nil)
                navigationController?.pushViewController(detail, animated: true)
            }
        }
    }

    public func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        guard hasMore, !isLoadingMore, filterQuery.isEmpty else { return }
        if indexPath.item >= max(0, filteredEntries.count - 4) {
            loadNextPage()
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "媒体文件" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

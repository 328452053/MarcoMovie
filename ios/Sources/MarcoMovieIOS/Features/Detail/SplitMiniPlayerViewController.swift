// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Stage 2 Upper/Lower Split-Screen Mini-Player Detail Controller

import MarcoIOSCore
import UIKit

// MARK: - Mini-Player Circular Icon Control Button

private final class MiniStageIconButton: UIButton {
    init(symbolName: String, pointSize: CGFloat = 13.5, diameter: CGFloat = 32) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = UIColor.black.withAlphaComponent(0.48)
        tintColor = .white
        layer.cornerCurve = .continuous
        layer.cornerRadius = diameter * 0.5
        layer.borderWidth = 0.6
        layer.borderColor = UIColor.white.withAlphaComponent(0.22).cgColor
        clipsToBounds = true
        setSymbol(symbolName, pointSize: pointSize)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: diameter),
            heightAnchor.constraint(equalToConstant: diameter),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setSymbol(_ name: String, pointSize: CGFloat = 13.5) {
        let img = MarcoSymbols.image(name, pointSize: pointSize, weight: .semibold)
        setImage(img, for: .normal)
    }

    override var isHighlighted: Bool {
        didSet {
            alpha = isHighlighted ? 0.68 : 1.0
        }
    }
}

// MARK: - Stage 2: Split Mini-Player View Controller

/// Stage 2 native iOS / iPadOS upper/lower split-screen mini-player detail controller:
/// - Conforms to `DynamicIslandSplitStageTransitionable` so push/pop expands out of & contracts back
///   into the physical Dynamic Island pill.
/// - **Upper Half (`miniPlayerStageContainer`)**: Fixed `16:9` real playback stage pinned to
///   `safeAreaLayoutGuide.topAnchor`, powered by `MarcoSharedPlaybackSession` (AVPlayer + libmpv Metal
///   with 4-tier silent escalation & V6 proxy-unwrap fix for Tiers 3/4), with `<` back, Play/Pause,
///   Mute, status pill, `竖屏` (`.portraitCinema`) and `全屏` (`.landscapeCinema`) handoff buttons.
/// - **Lower Half (`lowerDetailContainer`)**: Strictly ZERO `播放`/`继续播放` primary CTA button:
///   1. Compact header bar (18pt bold title + 12pt matched filename left; compact `下载` + `收藏` pills right)
///   2. Unified `52pt` collapsible `PlaybackRouteControlCardView` (`仓库 · 片源 · 线路`)
///   3. First-screen direct `选集` section (multi-season + pagination + pills + 16:9 stills; single-tap switches playback in upper mini-player)
///   4. `演职员` (`CastAvatarSectionView`)
public final class SplitMiniPlayerViewController: UIViewController,
    DynamicIslandSplitStageTransitionable,
    UICollectionViewDataSource,
    UICollectionViewDelegateFlowLayout,
    UIGestureRecognizerDelegate,
    UIPointerInteractionDelegate,
    MarcoAvPlayerEngineDelegate,
    MarcoMpvMetalViewDelegate
{
    // MARK: - Dependencies & Playback State

    private let store: AppStateStore
    private var activeSite: CmsSite
    private var video: CmsVideo
    private var aggregatedSources: [WorkSourceRef]
    private var activeSourceId: String
    private let onActorSearch: ((String) -> Void)?

    private var sharedPlaybackSession: MarcoSharedPlaybackSession
    private var hasExistingLiveSessionOnInit: Bool
    private var isSessionHandedOffToFullscreen: Bool = false

    private var sourceDetailCache: [String: CmsVideo] = [:]
    private var selectedLineIndex: Int
    private var initialRequestedEpisodeIndex: Int
    private var initialStartPositionMs: Int64
    private var isDescending: Bool = false
    private var selectedInLineSeasonNumber: Int?
    private var inLineSeasons: [InLineSeason] = []
    private var siblingSeasons: [DetailSiblingSeasonItem] = []

    private var scrapedLineResult = LineEpisodeScrapeResult()
    private var orderedEpisodeIndices: [Int] = []
    private var selectedPage: Int = 0
    private var focusedVisibleIndex: Int = 0

    private var episodeMetaByNumber: [Int: EpisodeRichMetadata]
    private var fallbackStillUrls: [String]
    private var initialPosterImage: UIImage?
    private var currentPosterImage: UIImage?
    private var activeSeriesOverride: SeriesScrapeOverride?
    private var activeEpisodeOverride: EpisodeScrapeOverride?
    private var isSynopsisExpanded: Bool = false
    private var lastHeaderLayoutWidth: CGFloat = 0

    private var selectedDepotOptionId: String = ""
    private var depotSourcePools: [String: [WorkSourceRef]] = [:]
    private var searchedDepotOptionIds: Set<String> = []
    private var isLoadingSelectedSourceLines: Bool = false
    private var loadingSourceName: String?

    private var isDiscoveringSources = false
    private var isSwitchingDepot = false
    private var hasTriggeredInitialMiniAutoPlay = false

    private var isMiniPlaying: Bool = false
    private var isMiniMuted: Bool = false
    private var miniControlsVisible: Bool = true
    private var isEscalatingSilently: Bool = false
    private var miniStatusText: String = "正在预解析片源…"

    private var detailTask: Task<Void, Never>?
    private var aggregationTask: Task<Void, Never>?
    private var metadataScrapeTask: Task<Void, Never>?
    private var miniResolveTask: Task<Void, Never>?
    private var depotSwitchTask: Task<Void, Never>?
    private var depotSearchTask: Task<Void, Never>?
    private var posterToken: PosterImageLoadToken?
    private var artworkLoadGeneration: UInt64 = 0
    private var stateObserver: NSObjectProtocol?
    private weak var previousPopGestureDelegate: UIGestureRecognizerDelegate?

    // MARK: - DynamicIslandSplitStageTransitionable Containers

    public let miniPlayerStageContainer = UIView()
    public let lowerDetailContainer = UIView()
    public let miniPlayerOverlayControlsView = UIView()

    // MARK: - Upper 16:9 Mini-Player Subviews

    private let miniStageMediaArea = UIView()
    private var miniStageHeightConstraint: NSLayoutConstraint?
    private let miniPlayerVideoHostView = UIView()
    private let miniStagePosterView = UIImageView()
    private let miniTopScrimLayer = CAGradientLayer()
    private let miniBottomScrimLayer = CAGradientLayer()
    private let floatingBackGlass = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let floatingBackIconView = UIImageView()
    private let miniLoadingSpinner = UIActivityIndicatorView(style: .medium)
    private let miniBottomBarStack = UIStackView()
    private let miniPlayToggleButton = MiniStageIconButton(symbolName: "play.fill")
    private let miniMuteToggleButton = MiniStageIconButton(symbolName: "speaker.wave.2.fill")
    private let miniStatusPillView = UIView()
    private let miniStatusLabel = UILabel()
    private let miniExpandPortraitButton = MiniStageIconButton(symbolName: "rectangle.portrait")
    private let miniExpandLandscapeButton = MiniStageIconButton(symbolName: "arrow.up.left.and.arrow.down.right")

    // MARK: - Lower Scrollable Detail Subviews (STRICTLY NO PRIMARY PLAY BUTTON)

    private let scrollView = UIScrollView()
    private let mainStack = UIStackView()

    // 1. Compact Header Bar (Left-Aligned CinemaDepthTitleView + Matched Filename + Expandable 2-Line Synopsis)
    private let compactHeaderSection = UIView()
    private let depthTitleView = CinemaDepthTitleView()
    private let leftHeaderStack = UIStackView()
    private let matchedFileNameLabel = UILabel()
    private let synopsisLabel = UILabel()
    private let synopsisToggleHintLabel = UILabel()
    private let downloadButton = DetailCompactActionButton(title: "下载", symbolName: "arrow.down.circle")
    private let favoriteButton = DetailCompactActionButton(title: "收藏", symbolName: "heart")

    // Optional Netdisk Notice Banner
    private var noticeBannerWrapper: UIView?
    private let noticeBannerCard = UIView()
    private let noticeLabel = UILabel()
    private let noticeActionButton = UIButton(type: .system)

    // 2. Unified 52pt Route Control Card
    private let routeControlCard = PlaybackRouteControlCardView()
    private var routeCardWrapper: UIView?

    // 3. First-Screen Direct Episodes Section
    private let episodesSection = UIView()
    private let seasonSection = UIView()
    private let seasonScroll = UIScrollView()
    private let seasonStack = UIStackView()
    private let episodesHeaderLabel = UILabel()
    private let episodesCountLabel = UILabel()
    private let sortOrderButton = UIButton(type: .system)
    private let scrapeTriggerButton = UIButton(type: .system)
    private let paginationScroll = UIScrollView()
    private let paginationStack = UIStackView()
    private var pillsCollectionView: UICollectionView!
    private var stillsCollectionView: UICollectionView!

    // 4. Cast & Crew Section
    private let castSectionView = CastAvatarSectionView()

    // MARK: - Init

    public init(
        store: AppStateStore = .shared,
        site: CmsSite,
        video: CmsVideo,
        aggregatedSources: [WorkSourceRef] = [],
        selectedLineIndex: Int = 0,
        selectedEpisodeIndex: Int = 0,
        startPositionMs: Int64 = 0,
        episodeMetadataMap: [Int: EpisodeRichMetadata] = [:],
        existingSharedSession: MarcoSharedPlaybackSession? = nil,
        fallbackStillUrls: [String] = [],
        initialPosterImage: UIImage? = nil,
        initialDepotOptionId: String = "",
        onActorSearch: ((String) -> Void)? = nil
    ) {
        self.store = store
        self.activeSite = site
        self.video = video
        self.selectedLineIndex = max(0, selectedLineIndex)
        self.initialRequestedEpisodeIndex = max(0, selectedEpisodeIndex)
        self.initialStartPositionMs = max(0, startPositionMs)
        self.episodeMetaByNumber = episodeMetadataMap
        self.fallbackStillUrls = fallbackStillUrls
        self.initialPosterImage = initialPosterImage
        self.currentPosterImage = initialPosterImage
        self.onActorSearch = onActorSearch

        let currentIdentity = WorkAggregationService.extractIdentity(from: video)
        let currentRef = WorkSourceRef(site: site, video: video, identity: currentIdentity)
        var mergedSources = aggregatedSources
        if !CuratedDiscoveryService.isCuratedSite(site) && site.key != "curated" && !site.isDoubanSearchUtilitySite {
            if !mergedSources.contains(where: { $0.id == currentRef.id }) {
                mergedSources.insert(currentRef, at: 0)
            }
        }
        self.aggregatedSources = mergedSources
        self.activeSourceId = currentRef.id
        if !video.lines.isEmpty {
            self.sourceDetailCache[currentRef.id] = video
        }

        let resolvedDepotId: String = {
            if !initialDepotOptionId.isEmpty { return initialDepotOptionId }
            if let existing = existingSharedSession, !existing.syncedActiveDepotIdentifier.isEmpty {
                return existing.syncedActiveDepotIdentifier
            }
            return store.activeDepotOption(for: site)?.id
                ?? store.allSelectableDepotOptions().first(where: { $0.isActive })?.id
                ?? store.allSelectableDepotOptions().first?.id
                ?? ""
        }()
        self.selectedDepotOptionId = resolvedDepotId
        if !resolvedDepotId.isEmpty {
            let matchingInitial = mergedSources.filter { ref in
                guard let opt = store.allSelectableDepotOptions().first(where: { $0.id == resolvedDepotId }) else {
                    return true
                }
                let depotSites = store.sitesInDepotOption(opt)
                if !depotSites.isEmpty {
                    let keys = Set(depotSites.map(\.key))
                    let rawKeys = Set(depotSites.map(\.rawKey))
                    return keys.contains(ref.site.key) || (ref.site.subscriptionId == opt.subscriptionId && rawKeys.contains(ref.site.rawKey))
                }
                return ref.site.subscriptionId == opt.subscriptionId
            }
            if !matchingInitial.isEmpty {
                self.depotSourcePools[resolvedDepotId] = matchingInitial
            }
        }

        if let existing = existingSharedSession {
            self.sharedPlaybackSession = existing
            self.hasExistingLiveSessionOnInit = existing.isStreamLoaded
            if video.lines.indices.contains(existing.currentLineIndex) {
                self.selectedLineIndex = existing.currentLineIndex
            }
            self.initialRequestedEpisodeIndex = max(0, existing.currentEpisodeIndex)
            self.initialStartPositionMs = max(0, existing.currentPositionMs)
            self.isMiniPlaying = existing.isPlaying
            self.isMiniMuted = existing.isMuted
        } else {
            let safeLineIdx = video.lines.isEmpty ? 0 : min(max(0, selectedLineIndex), video.lines.count - 1)
            let initialCtx = CinemaPlayerLaunchContext(
                video: video,
                site: site,
                lines: video.lines,
                initialLineIndex: safeLineIdx,
                initialEpisodeIndex: max(0, selectedEpisodeIndex),
                startPositionMs: max(0, startPositionMs),
                isLive: site.isLiveRoomSource,
                isPrivate: site.isEffectivelyPrivate,
                demoPreviewMode: store.isSimulatorDemoMode,
                aggregatedSources: mergedSources,
                activeDepotIdentifier: resolvedDepotId
            )
            self.sharedPlaybackSession = MarcoSharedPlaybackSession(
                context: initialCtx,
                headerProxy: store.headerProxy,
                rangeProxy: store.rangeProxy
            )
            self.hasExistingLiveSessionOnInit = false
        }

        super.init(nibName: nil, bundle: nil)
        if #available(iOS 18.0, *) {
            preferredTransition = nil
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        detailTask?.cancel()
        aggregationTask?.cancel()
        metadataScrapeTask?.cancel()
        miniResolveTask?.cancel()
        depotSwitchTask?.cancel()
        depotSearchTask?.cancel()
        posterToken?.cancel()
        if let observer = stateObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if !isSessionHandedOffToFullscreen {
            let sessionToClose = sharedPlaybackSession
            Task { @MainActor in
                sessionToClose.teardown()
            }
        }
    }

    // MARK: - Testing Hooks (V6/V8 Stage 2)

    public var miniPlayerStageViewForTesting: UIView {
        miniPlayerStageContainer
    }

    public var lowerDetailContainerForTesting: UIView {
        lowerDetailContainer
    }

    /// Stage 2 strictly contains ZERO `播放` / `继续播放` primary button in its lower detail pane.
    public var hasPrimaryPlayButtonForTesting: Bool {
        false
    }

    public var depthTitleViewForTesting: CinemaDepthTitleView {
        depthTitleView
    }

    public var synopsisLabelForTesting: UILabel {
        synopsisLabel
    }

    public func injectSynopsisForTesting(_ text: String, expanded: Bool = false) {
        loadViewIfNeeded()
        video.description = text
        if var ov = activeSeriesOverride {
            ov.synopsis = text
            activeSeriesOverride = ov
        }
        isSynopsisExpanded = expanded
        renderCompactHeader()
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    public var matchedFileNameTextForTesting: String {
        matchedFileNameLabel.text ?? ""
    }

    public var routeControlCardForTesting: PlaybackRouteControlCardView {
        routeControlCard
    }

    public var selectedDepotOptionIdForTesting: String {
        selectedDepotOptionId
    }

    public var activeSourceIdForTesting: String {
        activeSourceId
    }

    public var isLoadingSelectedSourceLinesForTesting: Bool {
        isLoadingSelectedSourceLines
    }

    public var sourcesForCurrentDepotForTesting: [WorkSourceRef] {
        sourcesBelongingToSelectedDepot()
    }

    public func selectDepotOptionForTesting(at index: Int) {
        loadViewIfNeeded()
        let options = store.allSelectableDepotOptions()
        guard options.indices.contains(index) else { return }
        routeControlCard.selectDepotOptionForTesting(at: index)
    }

    public func selectDepotOptionForTesting(_ option: AppStateStore.SelectableDepotOption) {
        loadViewIfNeeded()
        selectDepotOption(option)
    }

    public func injectSourcesForTesting(_ sources: [WorkSourceRef], depotOptionId: String? = nil) {
        loadViewIfNeeded()
        for ref in sources where !aggregatedSources.contains(where: { $0.id == ref.id }) {
            aggregatedSources.append(ref)
        }
        if let depotId = depotOptionId, !depotId.isEmpty {
            var pool = depotSourcePools[depotId] ?? []
            for ref in sources where !pool.contains(where: { $0.id == ref.id }) {
                pool.append(ref)
            }
            depotSourcePools[depotId] = pool
        }
        refreshRouteControlCard()
    }

    public var orderedSectionMinYsForTesting: [(id: String, minY: CGFloat)] {
        view.layoutIfNeeded()
        scrollView.layoutIfNeeded()
        let orderedPairs: [(String, UIView)] = [
            ("route", routeCardWrapper ?? routeControlCard),
            ("episodes", episodesSection),
            ("cast", castSectionView),
        ]
        return orderedPairs.map { id, sectionView in
            let rect = sectionView.convert(sectionView.bounds, to: scrollView)
            return (id: id, minY: rect.minY)
        }
    }

    public var sharedPlaybackSessionIdentifierForTesting: ObjectIdentifier {
        ObjectIdentifier(sharedPlaybackSession)
    }

    public var isMiniPlayerStageAttachedForTesting: Bool {
        sharedPlaybackSession.stageContainerView.superview === miniPlayerVideoHostView
    }

    public var isDetailNavigationBarHiddenForTesting: Bool {
        navigationController?.isNavigationBarHidden ?? true
    }

    public var floatingBackButtonForTesting: UIView {
        floatingBackGlass
    }

    public var headerDownloadButtonForTesting: UIView {
        downloadButton
    }

    public var headerFavoriteButtonForTesting: UIView {
        favoriteButton
    }

    public var loadedEpisodeStillCountForTesting: Int {
        var uniqueUrls = Set<String>()
        for meta in episodeMetaByNumber.values {
            let trimmed = meta.stillUrl.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { uniqueUrls.insert(trimmed) }
        }
        for raw in fallbackStillUrls {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { uniqueUrls.insert(trimmed) }
        }
        let renderedVisibleCells = stillsCollectionView?.visibleCells
            .compactMap { $0 as? EpisodeStillCardCell }
            .filter { $0.hasVisibleStillImage }
            .count ?? 0
        return max(uniqueUrls.count, renderedVisibleCells)
    }

    public var noticeBannerCardForTesting: UIView {
        noticeBannerCard
    }

    public var noticeLabelForTesting: UILabel {
        noticeLabel
    }

    public var noticeActionButtonForTesting: UIButton {
        noticeActionButton
    }

    public func showNoticeBannerForTesting(_ message: String, showAction: Bool = true) {
        loadViewIfNeeded()
        noticeLabel.text = message
        noticeActionButton.isHidden = !showAction
        noticeBannerCard.isHidden = false
        noticeBannerWrapper?.isHidden = false
        applyNoticeBannerAppearance()
    }

    // MARK: - Lifecycle

    public override func willMove(toParent parent: UIViewController?) {
        super.willMove(toParent: parent)
        if #available(iOS 18.0, *) {
            preferredTransition = nil
        }
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        if #available(iOS 18.0, *) {
            preferredTransition = nil
        }
        view.backgroundColor = MarcoColors.canvasBackground
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.title = ""
        navigationItem.backButtonTitle = "返回"
        navigationItem.backButtonDisplayMode = .minimal
        isDescending = store.storage.preferences().episodesDescending

        setupSplitScreenContainers()
        setupMiniPlayerStageContent()
        setupLowerScrollHierarchy()
        setupCompactHeaderSection()
        setupNoticeBanner()
        setupRouteControlCardSection()
        setupDirectEpisodesSection()
        setupCastSection()
        updateScrollInsetsForCurrentTraits()

        attachSharedSessionToMiniPlayer()

        stateObserver = NotificationCenter.default.addObserver(
            forName: .marcoStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshRouteControlCard()
                self?.renderCompactHeader()
                self?.updateNoticeBanner()
            }
        }

        loadScrapeOverrides()
        applyInitialLineAndEpisodeSelection()
        renderAllSections()
        startStage2Pipeline()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        if !isSessionHandedOffToFullscreen {
            attachSharedSessionToMiniPlayer()
            refreshMiniPlayerOverlayUI()
        }
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let nav = navigationController {
            if nav.topViewController === self && !nav.isNavigationBarHidden {
                nav.setNavigationBarHidden(true, animated: false)
            }
            if let popGesture = nav.interactivePopGestureRecognizer {
                if popGesture.delegate == nil {
                    previousPopGestureDelegate = nil
                    popGesture.delegate = self
                }
                popGesture.isEnabled = nav.viewControllers.count > 1
            }
        }
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if let popGesture = navigationController?.interactivePopGestureRecognizer,
           popGesture.delegate === self
        {
            popGesture.delegate = previousPopGestureDelegate
        }
        if (isMovingFromParent || isBeingDismissed) && !isSessionHandedOffToFullscreen {
            miniResolveTask?.cancel()
            sharedPlaybackSession.teardown()
        }
    }

    public override func viewWillTransition(
        to size: CGSize,
        with coordinator: UIViewControllerTransitionCoordinator
    ) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { [weak self] _ in
            guard let self = self, self.isViewLoaded else { return }
            self.syncMiniStageHeightForCurrentBounds(targetSize: size)
            self.updateScrollInsetsForCurrentTraits()
            self.view.layoutIfNeeded()
        })
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        syncMiniStageHeightForCurrentBounds()
        updateMiniScrimFrames()
        updateScrollInsetsForCurrentTraits()

        let safeW = view.safeAreaLayoutGuide.layoutFrame.width > 1
            ? view.safeAreaLayoutGuide.layoutFrame.width
            : view.bounds.width
        if safeW > 1 {
            let fullSynopsisW = max(120, safeW - 32)
            if abs(synopsisLabel.preferredMaxLayoutWidth - fullSynopsisW) > 0.5 {
                synopsisLabel.preferredMaxLayoutWidth = fullSynopsisW
            }
            let leftW = leftHeaderStack.bounds.width
            let matchedMaxW = leftW > 40 ? leftW : max(120, safeW - 32 - 162)
            if abs(matchedFileNameLabel.preferredMaxLayoutWidth - matchedMaxW) > 0.5 {
                matchedFileNameLabel.preferredMaxLayoutWidth = matchedMaxW
            }
            if abs(lastHeaderLayoutWidth - safeW) > 4.0 {
                lastHeaderLayoutWidth = safeW
                configureStage2DepthTitle(availableSafeWidth: safeW)
            }
        }
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
            applyNoticeBannerAppearance()
            let hairlineColor = MarcoColors.hairlineBorder.resolvedColor(with: traitCollection)
            for sub in seasonStack.arrangedSubviews where sub.layer.borderWidth > 0 {
                sub.layer.borderColor = hairlineColor.cgColor
            }
        }
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass
            || previousTraitCollection?.verticalSizeClass != traitCollection.verticalSizeClass
        {
            syncMiniStageHeightForCurrentBounds()
            updateScrollInsetsForCurrentTraits()
            view.setNeedsLayout()
        }
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === navigationController?.interactivePopGestureRecognizer {
            return (navigationController?.viewControllers.count ?? 0) > 1
        }
        return true
    }

    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if let touchedView = touch.view {
            if touchedView is UIControl || touchedView.isDescendant(of: floatingBackGlass) {
                return false
            }
        }
        return true
    }

    public func pointerInteraction(
        _ interaction: UIPointerInteraction,
        styleFor region: UIPointerRegion
    ) -> UIPointerStyle? {
        guard interaction.view === floatingBackGlass else { return nil }
        return UIPointerStyle(effect: .lift(UITargetedPreview(view: floatingBackGlass)))
    }

    // MARK: - Split-Screen Geometry

    private func resolvedMiniStageHeight(for size: CGSize) -> CGFloat {
        let w = size.width > 1 ? size.width : UIScreen.main.bounds.width
        let h = size.height > 1 ? size.height : UIScreen.main.bounds.height
        if UIDevice.current.userInterfaceIdiom == .pad {
            return max(220.0, min(round(w * 9.0 / 16.0), round(h * 0.40)))
        }
        if traitCollection.verticalSizeClass == .compact {
            return min(max(round(h * 0.42), 148.0), 184.0)
        }
        return min(max(round(w * 9.0 / 16.0), 208.0), 252.0)
    }

    private func syncMiniStageHeightForCurrentBounds(targetSize: CGSize? = nil) {
        let size = targetSize ?? view.bounds.size
        let targetH = resolvedMiniStageHeight(for: size)
        if let constraint = miniStageHeightConstraint, abs(constraint.constant - targetH) > 0.5 {
            constraint.constant = targetH
        }
    }

    private func updateMiniScrimFrames() {
        let bounds = miniPlayerOverlayControlsView.bounds
        guard bounds.width > 1 && bounds.height > 1 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        miniTopScrimLayer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: min(76.0, bounds.height * 0.42))
        let bottomH = min(84.0, bounds.height * 0.45)
        miniBottomScrimLayer.frame = CGRect(x: 0, y: bounds.height - bottomH, width: bounds.width, height: bottomH)
        CATransaction.commit()
    }

    private func updateScrollInsetsForCurrentTraits() {
        let isRegular = traitCollection.horizontalSizeClass == .regular
        let isCompactVertical = traitCollection.verticalSizeClass == .compact
        let margin = MarcoSpacing.horizontalMargin(for: traitCollection)
        let bottomPad: CGFloat = view.safeAreaInsets.bottom + (isRegular ? 36.0 : (isCompactVertical ? 20.0 : 28.0))
        if abs(scrollView.contentInset.top - 12.0) > 0.5 || abs(scrollView.contentInset.bottom - bottomPad) > 0.5 {
            scrollView.contentInset = UIEdgeInsets(top: 12.0, left: 0, bottom: bottomPad, right: 0)
            scrollView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0, left: 0, bottom: bottomPad, right: 0)
        }
        castSectionView.updateHorizontalInset(margin + max(view.safeAreaInsets.left, view.safeAreaInsets.right))
    }

    // MARK: - Hierarchy Construction

    private func setupSplitScreenContainers() {
        miniPlayerStageContainer.translatesAutoresizingMaskIntoConstraints = false
        miniPlayerStageContainer.accessibilityIdentifier = "marco.stage2.mini_player_stage"
        miniPlayerStageContainer.backgroundColor = .black
        miniPlayerStageContainer.clipsToBounds = true
        view.addSubview(miniPlayerStageContainer)

        lowerDetailContainer.translatesAutoresizingMaskIntoConstraints = false
        lowerDetailContainer.accessibilityIdentifier = "marco.stage2.lower_container"
        lowerDetailContainer.backgroundColor = MarcoColors.canvasBackground
        view.addSubview(lowerDetailContainer)

        NSLayoutConstraint.activate([
            miniPlayerStageContainer.topAnchor.constraint(equalTo: view.topAnchor),
            miniPlayerStageContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            miniPlayerStageContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            lowerDetailContainer.topAnchor.constraint(equalTo: miniPlayerStageContainer.bottomAnchor),
            lowerDetailContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            lowerDetailContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            lowerDetailContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func setupMiniPlayerStageContent() {
        miniStageMediaArea.translatesAutoresizingMaskIntoConstraints = false
        miniStageMediaArea.backgroundColor = .black
        miniStageMediaArea.clipsToBounds = true
        miniPlayerStageContainer.addSubview(miniStageMediaArea)

        let initialHeight = resolvedMiniStageHeight(for: view.bounds.size)
        let heightConstraint = miniStageMediaArea.heightAnchor.constraint(equalToConstant: initialHeight)
        heightConstraint.priority = .defaultHigh
        miniStageHeightConstraint = heightConstraint

        let safeTop = miniStageMediaArea.topAnchor.constraint(equalTo: miniPlayerStageContainer.safeAreaLayoutGuide.topAnchor)
        safeTop.priority = .defaultHigh

        NSLayoutConstraint.activate([
            safeTop,
            miniStageMediaArea.topAnchor.constraint(greaterThanOrEqualTo: miniPlayerStageContainer.topAnchor),
            miniStageMediaArea.leadingAnchor.constraint(equalTo: miniPlayerStageContainer.leadingAnchor),
            miniStageMediaArea.trailingAnchor.constraint(equalTo: miniPlayerStageContainer.trailingAnchor),
            miniStageMediaArea.bottomAnchor.constraint(equalTo: miniPlayerStageContainer.bottomAnchor),
            heightConstraint,
        ])

        // 1. Live playback video host (receives sharedPlaybackSession.stageContainerView)
        miniPlayerVideoHostView.translatesAutoresizingMaskIntoConstraints = false
        miniPlayerVideoHostView.backgroundColor = .black
        miniStageMediaArea.addSubview(miniPlayerVideoHostView)

        // 2. HD backdrop preview until first video frame renders
        miniStagePosterView.translatesAutoresizingMaskIntoConstraints = false
        miniStagePosterView.contentMode = .scaleAspectFill
        miniStagePosterView.clipsToBounds = true
        miniStagePosterView.backgroundColor = UIColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 1.0)
        miniStageMediaArea.addSubview(miniStagePosterView)

        // 3. Interactive overlay controls
        miniPlayerOverlayControlsView.translatesAutoresizingMaskIntoConstraints = false
        miniPlayerOverlayControlsView.backgroundColor = .clear
        miniStageMediaArea.addSubview(miniPlayerOverlayControlsView)

        miniTopScrimLayer.colors = [
            UIColor.black.withAlphaComponent(0.60).cgColor,
            UIColor.clear.cgColor,
        ]
        miniTopScrimLayer.locations = [0.0, 1.0]
        miniPlayerOverlayControlsView.layer.addSublayer(miniTopScrimLayer)

        miniBottomScrimLayer.colors = [
            UIColor.clear.cgColor,
            UIColor.black.withAlphaComponent(0.74).cgColor,
        ]
        miniBottomScrimLayer.locations = [0.0, 1.0]
        miniPlayerOverlayControlsView.layer.addSublayer(miniBottomScrimLayer)

        // Top-left floating `<` Back button
        floatingBackGlass.translatesAutoresizingMaskIntoConstraints = false
        floatingBackGlass.overrideUserInterfaceStyle = .dark
        floatingBackGlass.isAccessibilityElement = true
        floatingBackGlass.accessibilityTraits = .button
        floatingBackGlass.accessibilityIdentifier = "marco.stage2.back_button"
        floatingBackGlass.accessibilityLabel = "返回详情页"
        let backTap = UITapGestureRecognizer(target: self, action: #selector(handleFloatingBackTapped))
        floatingBackGlass.addGestureRecognizer(backTap)
        floatingBackGlass.addInteraction(UIPointerInteraction(delegate: self))
        miniPlayerOverlayControlsView.addSubview(floatingBackGlass)

        floatingBackIconView.translatesAutoresizingMaskIntoConstraints = false
        floatingBackIconView.image = MarcoSymbols.image("chevron.backward", pointSize: 16, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        floatingBackIconView.contentMode = .scaleAspectFit
        floatingBackIconView.isUserInteractionEnabled = false
        floatingBackIconView.tintColor = .white
        floatingBackGlass.contentView.addSubview(floatingBackIconView)

        miniLoadingSpinner.translatesAutoresizingMaskIntoConstraints = false
        miniLoadingSpinner.color = .white
        miniLoadingSpinner.hidesWhenStopped = true
        miniPlayerOverlayControlsView.addSubview(miniLoadingSpinner)

        // Bottom bar: Play/Pause, Mute, Status pill, Portrait button, Fullscreen button
        miniPlayToggleButton.accessibilityIdentifier = "marco.stage2.play_toggle"
        miniPlayToggleButton.accessibilityLabel = "播放或暂停"
        miniPlayToggleButton.addTarget(self, action: #selector(handleMiniPlayToggleTapped), for: .touchUpInside)

        miniMuteToggleButton.accessibilityIdentifier = "marco.stage2.mute_toggle"
        miniMuteToggleButton.accessibilityLabel = "静音或取消静音"
        miniMuteToggleButton.addTarget(self, action: #selector(handleMiniMuteToggleTapped), for: .touchUpInside)

        miniStatusPillView.translatesAutoresizingMaskIntoConstraints = false
        miniStatusPillView.backgroundColor = UIColor.black.withAlphaComponent(0.48)
        miniStatusPillView.layer.cornerCurve = .continuous
        miniStatusPillView.layer.cornerRadius = 13
        miniStatusPillView.layer.borderWidth = 0.5
        miniStatusPillView.layer.borderColor = UIColor.white.withAlphaComponent(0.20).cgColor
        miniStatusPillView.clipsToBounds = true

        miniStatusLabel.translatesAutoresizingMaskIntoConstraints = false
        miniStatusLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .semibold)
        miniStatusLabel.textColor = UIColor.white.withAlphaComponent(0.94)
        miniStatusLabel.numberOfLines = 1
        miniStatusLabel.lineBreakMode = .byTruncatingTail
        miniStatusLabel.text = miniStatusText
        miniStatusPillView.addSubview(miniStatusLabel)

        miniExpandPortraitButton.accessibilityIdentifier = "marco.stage2.portrait_button"
        miniExpandPortraitButton.accessibilityLabel = "竖屏播放"
        miniExpandPortraitButton.addTarget(self, action: #selector(handleExpandPortraitTapped), for: .touchUpInside)

        miniExpandLandscapeButton.accessibilityIdentifier = "marco.stage2.fullscreen_button"
        miniExpandLandscapeButton.accessibilityLabel = "全屏播放"
        miniExpandLandscapeButton.addTarget(self, action: #selector(handleExpandLandscapeTapped), for: .touchUpInside)

        let barSpacer = UIView()
        barSpacer.translatesAutoresizingMaskIntoConstraints = false
        barSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        barSpacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        miniBottomBarStack.translatesAutoresizingMaskIntoConstraints = false
        miniBottomBarStack.axis = .horizontal
        miniBottomBarStack.alignment = .center
        miniBottomBarStack.spacing = 8
        miniBottomBarStack.addArrangedSubview(miniPlayToggleButton)
        miniBottomBarStack.addArrangedSubview(miniMuteToggleButton)
        miniBottomBarStack.addArrangedSubview(miniStatusPillView)
        miniBottomBarStack.addArrangedSubview(barSpacer)
        miniBottomBarStack.addArrangedSubview(miniExpandPortraitButton)
        miniBottomBarStack.addArrangedSubview(miniExpandLandscapeButton)
        miniPlayerOverlayControlsView.addSubview(miniBottomBarStack)

        let stageTap = UITapGestureRecognizer(target: self, action: #selector(handleMiniStageTapped))
        stageTap.cancelsTouchesInView = false
        stageTap.delegate = self
        miniStageMediaArea.addGestureRecognizer(stageTap)

        let backTop = floatingBackGlass.topAnchor.constraint(equalTo: miniPlayerOverlayControlsView.topAnchor, constant: 10)
        backTop.priority = .defaultHigh
        let backHeight = floatingBackGlass.heightAnchor.constraint(equalToConstant: 40)
        backHeight.priority = .defaultHigh
        let backWidth = floatingBackGlass.widthAnchor.constraint(equalToConstant: 40)
        backWidth.priority = .defaultHigh

        let barBottom = miniBottomBarStack.bottomAnchor.constraint(equalTo: miniPlayerOverlayControlsView.bottomAnchor, constant: -10)
        barBottom.priority = .defaultHigh
        let barHeight = miniBottomBarStack.heightAnchor.constraint(equalToConstant: 34)
        barHeight.priority = .defaultHigh

        NSLayoutConstraint.activate([
            miniPlayerVideoHostView.topAnchor.constraint(equalTo: miniStageMediaArea.topAnchor),
            miniPlayerVideoHostView.leadingAnchor.constraint(equalTo: miniStageMediaArea.leadingAnchor),
            miniPlayerVideoHostView.trailingAnchor.constraint(equalTo: miniStageMediaArea.trailingAnchor),
            miniPlayerVideoHostView.bottomAnchor.constraint(equalTo: miniStageMediaArea.bottomAnchor),

            miniStagePosterView.topAnchor.constraint(equalTo: miniStageMediaArea.topAnchor),
            miniStagePosterView.leadingAnchor.constraint(equalTo: miniStageMediaArea.leadingAnchor),
            miniStagePosterView.trailingAnchor.constraint(equalTo: miniStageMediaArea.trailingAnchor),
            miniStagePosterView.bottomAnchor.constraint(equalTo: miniStageMediaArea.bottomAnchor),

            miniPlayerOverlayControlsView.topAnchor.constraint(equalTo: miniStageMediaArea.topAnchor),
            miniPlayerOverlayControlsView.leadingAnchor.constraint(equalTo: miniStageMediaArea.leadingAnchor),
            miniPlayerOverlayControlsView.trailingAnchor.constraint(equalTo: miniStageMediaArea.trailingAnchor),
            miniPlayerOverlayControlsView.bottomAnchor.constraint(equalTo: miniStageMediaArea.bottomAnchor),

            backTop,
            floatingBackGlass.leadingAnchor.constraint(equalTo: miniPlayerOverlayControlsView.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            backWidth,
            backHeight,

            floatingBackIconView.centerXAnchor.constraint(equalTo: floatingBackGlass.contentView.centerXAnchor, constant: -1),
            floatingBackIconView.centerYAnchor.constraint(equalTo: floatingBackGlass.contentView.centerYAnchor),
            floatingBackIconView.widthAnchor.constraint(equalToConstant: 18),
            floatingBackIconView.heightAnchor.constraint(equalToConstant: 18),

            miniLoadingSpinner.centerXAnchor.constraint(equalTo: miniPlayerOverlayControlsView.centerXAnchor),
            miniLoadingSpinner.centerYAnchor.constraint(equalTo: miniPlayerOverlayControlsView.centerYAnchor),

            miniStatusPillView.heightAnchor.constraint(equalToConstant: 26),
            miniStatusLabel.leadingAnchor.constraint(equalTo: miniStatusPillView.leadingAnchor, constant: 10),
            miniStatusLabel.trailingAnchor.constraint(equalTo: miniStatusPillView.trailingAnchor, constant: -10),
            miniStatusLabel.centerYAnchor.constraint(equalTo: miniStatusPillView.centerYAnchor),

            miniBottomBarStack.leadingAnchor.constraint(equalTo: miniPlayerOverlayControlsView.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            miniBottomBarStack.trailingAnchor.constraint(equalTo: miniPlayerOverlayControlsView.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            barBottom,
            barHeight,
        ])
    }

    private func setupLowerScrollHierarchy() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.alwaysBounceVertical = true
        scrollView.showsVerticalScrollIndicator = true
        scrollView.backgroundColor = .clear
        lowerDetailContainer.addSubview(scrollView)

        mainStack.translatesAutoresizingMaskIntoConstraints = false
        mainStack.axis = .vertical
        mainStack.spacing = 14
        mainStack.alignment = .fill
        scrollView.addSubview(mainStack)

        let mainWidth = mainStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        mainWidth.priority = .required

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: lowerDetailContainer.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: lowerDetailContainer.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: lowerDetailContainer.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: lowerDetailContainer.bottomAnchor),

            mainStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            mainStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            mainStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            mainWidth,
        ])
    }

    private func setupCompactHeaderSection() {
        compactHeaderSection.translatesAutoresizingMaskIntoConstraints = false
        compactHeaderSection.accessibilityIdentifier = "marco.stage2.section.header"
        mainStack.addArrangedSubview(compactHeaderSection)

        depthTitleView.translatesAutoresizingMaskIntoConstraints = false
        depthTitleView.accessibilityIdentifier = "marco.stage2.depth_title"
        depthTitleView.adaptsToInterfaceStyle = true
        depthTitleView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        matchedFileNameLabel.translatesAutoresizingMaskIntoConstraints = false
        matchedFileNameLabel.accessibilityIdentifier = "marco.stage2.matched_filename_label"
        matchedFileNameLabel.font = UIFont.systemFont(ofSize: 12, weight: .regular)
        matchedFileNameLabel.textColor = MarcoColors.secondaryText
        matchedFileNameLabel.numberOfLines = 2
        matchedFileNameLabel.lineBreakMode = .byTruncatingMiddle
        matchedFileNameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        leftHeaderStack.translatesAutoresizingMaskIntoConstraints = false
        leftHeaderStack.axis = .vertical
        leftHeaderStack.spacing = 4
        leftHeaderStack.alignment = .fill
        leftHeaderStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        leftHeaderStack.addArrangedSubview(depthTitleView)
        leftHeaderStack.addArrangedSubview(matchedFileNameLabel)

        downloadButton.accessibilityIdentifier = "marco.stage2.download_button"
        downloadButton.addTarget(self, action: #selector(handleOpenDownloadPicker), for: .touchUpInside)

        favoriteButton.accessibilityIdentifier = "marco.stage2.favorite_button"
        favoriteButton.addTarget(self, action: #selector(handleToggleFavorite), for: .touchUpInside)

        let rightActions = UIStackView(arrangedSubviews: [downloadButton, favoriteButton])
        rightActions.translatesAutoresizingMaskIntoConstraints = false
        rightActions.axis = .horizontal
        rightActions.spacing = 8
        rightActions.alignment = .center
        rightActions.setContentHuggingPriority(.required, for: .horizontal)
        rightActions.setContentCompressionResistancePriority(.required, for: .horizontal)

        let headerRow = UIStackView(arrangedSubviews: [leftHeaderStack, rightActions])
        headerRow.translatesAutoresizingMaskIntoConstraints = false
        headerRow.axis = .horizontal
        headerRow.spacing = 10
        headerRow.alignment = .top

        synopsisLabel.translatesAutoresizingMaskIntoConstraints = false
        synopsisLabel.accessibilityIdentifier = "marco.stage2.synopsis"
        synopsisLabel.font = UIFont.systemFont(ofSize: 13.0, weight: .regular)
        synopsisLabel.textColor = MarcoColors.secondaryText
        synopsisLabel.textAlignment = .left
        synopsisLabel.numberOfLines = 2
        synopsisLabel.lineBreakMode = .byTruncatingTail
        synopsisLabel.isUserInteractionEnabled = true
        synopsisLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let synopsisTap = UITapGestureRecognizer(target: self, action: #selector(toggleSynopsisExpansion))
        synopsisLabel.addGestureRecognizer(synopsisTap)

        synopsisToggleHintLabel.translatesAutoresizingMaskIntoConstraints = false
        synopsisToggleHintLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .semibold)
        synopsisToggleHintLabel.textColor = MarcoColors.accentTint
        synopsisToggleHintLabel.textAlignment = .left
        synopsisToggleHintLabel.text = "展开 ▾"
        synopsisToggleHintLabel.isUserInteractionEnabled = true
        synopsisToggleHintLabel.isHidden = true
        let hintTap = UITapGestureRecognizer(target: self, action: #selector(toggleSynopsisExpansion))
        synopsisToggleHintLabel.addGestureRecognizer(hintTap)

        let headerOuterStack = UIStackView(arrangedSubviews: [headerRow, synopsisLabel, synopsisToggleHintLabel])
        headerOuterStack.translatesAutoresizingMaskIntoConstraints = false
        headerOuterStack.axis = .vertical
        headerOuterStack.alignment = .fill
        headerOuterStack.spacing = 4
        headerOuterStack.setCustomSpacing(8, after: headerRow)
        headerOuterStack.setCustomSpacing(2, after: synopsisLabel)
        compactHeaderSection.addSubview(headerOuterStack)

        NSLayoutConstraint.activate([
            headerOuterStack.topAnchor.constraint(equalTo: compactHeaderSection.topAnchor, constant: 12),
            headerOuterStack.bottomAnchor.constraint(equalTo: compactHeaderSection.bottomAnchor),
            headerOuterStack.leadingAnchor.constraint(equalTo: compactHeaderSection.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            headerOuterStack.trailingAnchor.constraint(equalTo: compactHeaderSection.safeAreaLayoutGuide.trailingAnchor, constant: -16),
        ])
    }

    private func setupNoticeBanner() {
        noticeBannerCard.applyContinuousCorners(14)

        let row = UIStackView(arrangedSubviews: [noticeLabel, noticeActionButton])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis = .horizontal
        row.spacing = 10
        row.alignment = .center

        noticeLabel.font = MarcoTypography.caption
        noticeLabel.numberOfLines = 0

        noticeActionButton.setTitle("管理网盘", for: .normal)
        noticeActionButton.titleLabel?.font = MarcoTypography.caption
        noticeActionButton.setContentHuggingPriority(.required, for: .horizontal)
        noticeActionButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        noticeActionButton.addTarget(self, action: #selector(handleOpenConfigCenter), for: .touchUpInside)

        noticeBannerCard.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: noticeBannerCard.topAnchor, constant: 10),
            row.leadingAnchor.constraint(equalTo: noticeBannerCard.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: noticeBannerCard.trailingAnchor, constant: -12),
            row.bottomAnchor.constraint(equalTo: noticeBannerCard.bottomAnchor, constant: -10),
        ])
        applyNoticeBannerAppearance()

        let wrapper = wrapWithMargins(noticeBannerCard)
        wrapper.isHidden = true
        noticeBannerWrapper = wrapper
        mainStack.addArrangedSubview(wrapper)
    }

    private func applyNoticeBannerAppearance() {
        let isDark = traitCollection.userInterfaceStyle == .dark
        let resolvedGold = MarcoColors.ratingGold.resolvedColor(with: traitCollection)
        let resolvedAccent = MarcoColors.accentTint.resolvedColor(with: traitCollection)

        if isDark {
            noticeBannerCard.backgroundColor = resolvedGold.withAlphaComponent(0.18)
            noticeBannerCard.applyHairlineBorder(color: resolvedGold.withAlphaComponent(0.42))
            noticeLabel.textColor = UIColor.white.withAlphaComponent(0.94)
            noticeActionButton.setTitleColor(resolvedAccent, for: .normal)
        } else {
            noticeBannerCard.backgroundColor = UIColor(red: 0.96, green: 0.89, blue: 0.74, alpha: 0.55)
            noticeBannerCard.applyHairlineBorder(color: resolvedGold.withAlphaComponent(0.45))
            noticeLabel.textColor = MarcoColors.primaryText.resolvedColor(with: traitCollection)
            noticeActionButton.setTitleColor(resolvedAccent, for: .normal)
        }
    }

    private func setupRouteControlCardSection() {
        routeControlCard.onSelectDepotOption = { [weak self] option in
            self?.selectDepotOption(option)
        }
        routeControlCard.onSelectDepot = { [weak self] depot, sub in
            self?.switchQuickDepot(depot, in: sub)
        }
        routeControlCard.onSelectSource = { [weak self] ref in
            self?.switchToSource(ref)
        }
        routeControlCard.onSelectLine = { [weak self] idx in
            self?.selectLine(at: idx)
        }
        routeControlCard.onOpenMultiDepotManager = { [weak self] in
            self?.handleOpenMultiDepotManager()
        }
        routeControlCard.onOpenDrivePriority = { [weak self] in
            self?.handleOpenDrivePrioritySheet()
        }
        routeControlCard.onExpansionChanged = { [weak self] _ in
            self?.view.setNeedsLayout()
        }

        let wrapper = wrapWithMargins(routeControlCard)
        wrapper.accessibilityIdentifier = "marco.stage2.section.route"
        routeCardWrapper = wrapper
        mainStack.addArrangedSubview(wrapper)
    }

    private func setupDirectEpisodesSection() {
        episodesSection.translatesAutoresizingMaskIntoConstraints = false
        episodesSection.accessibilityIdentifier = "marco.stage2.section.episodes"
        mainStack.addArrangedSubview(episodesSection)

        episodesHeaderLabel.font = MarcoTypography.sectionHeader
        episodesHeaderLabel.textColor = MarcoColors.primaryText
        episodesHeaderLabel.text = "选集"

        episodesCountLabel.font = MarcoTypography.caption
        episodesCountLabel.textColor = MarcoColors.tertiaryText

        sortOrderButton.titleLabel?.font = MarcoTypography.caption
        sortOrderButton.setTitleColor(MarcoColors.primaryText, for: .normal)
        sortOrderButton.backgroundColor = MarcoColors.subtleFill
        sortOrderButton.applyContinuousCorners(11)
        sortOrderButton.contentEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)
        sortOrderButton.addTarget(self, action: #selector(handleToggleEpisodeSort), for: .touchUpInside)

        scrapeTriggerButton.setTitle("手动刮削", for: .normal)
        scrapeTriggerButton.setImage(MarcoSymbols.image("sparkles", pointSize: 11, weight: .semibold), for: .normal)
        scrapeTriggerButton.titleLabel?.font = MarcoTypography.caption
        scrapeTriggerButton.tintColor = MarcoColors.accentTint
        scrapeTriggerButton.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.12)
        scrapeTriggerButton.applyContinuousCorners(11)
        scrapeTriggerButton.contentEdgeInsets = UIEdgeInsets(top: 5, left: 9, bottom: 5, right: 9)
        scrapeTriggerButton.addTarget(self, action: #selector(handleOpenScrapeSheet), for: .touchUpInside)

        let titleGroup = UIStackView(arrangedSubviews: [episodesHeaderLabel, episodesCountLabel])
        titleGroup.axis = .horizontal
        titleGroup.spacing = 6
        titleGroup.alignment = .firstBaseline

        let controlsSpacer = UIView()
        controlsSpacer.translatesAutoresizingMaskIntoConstraints = false
        controlsSpacer.heightAnchor.constraint(equalToConstant: 1).isActive = true

        let controlsRow = UIStackView(arrangedSubviews: [titleGroup, controlsSpacer, scrapeTriggerButton, sortOrderButton])
        controlsRow.axis = .horizontal
        controlsRow.spacing = 8
        controlsRow.alignment = .center

        // Multi-season pills bar
        seasonSection.translatesAutoresizingMaskIntoConstraints = false
        seasonSection.isHidden = true

        seasonScroll.translatesAutoresizingMaskIntoConstraints = false
        seasonScroll.showsHorizontalScrollIndicator = false
        seasonSection.addSubview(seasonScroll)

        seasonStack.translatesAutoresizingMaskIntoConstraints = false
        seasonStack.axis = .horizontal
        seasonStack.spacing = 8
        seasonStack.alignment = .center
        seasonScroll.addSubview(seasonStack)

        NSLayoutConstraint.activate([
            seasonScroll.topAnchor.constraint(equalTo: seasonSection.topAnchor),
            seasonScroll.leadingAnchor.constraint(equalTo: seasonSection.leadingAnchor),
            seasonScroll.trailingAnchor.constraint(equalTo: seasonSection.trailingAnchor),
            seasonScroll.heightAnchor.constraint(equalToConstant: 34),
            seasonScroll.bottomAnchor.constraint(equalTo: seasonSection.bottomAnchor),

            seasonStack.topAnchor.constraint(equalTo: seasonScroll.topAnchor),
            seasonStack.bottomAnchor.constraint(equalTo: seasonScroll.bottomAnchor),
            seasonStack.leadingAnchor.constraint(equalTo: seasonScroll.leadingAnchor, constant: 16),
            seasonStack.trailingAnchor.constraint(equalTo: seasonScroll.trailingAnchor, constant: -16),
            seasonStack.heightAnchor.constraint(equalTo: seasonScroll.heightAnchor),
        ])

        // Pagination strip
        paginationScroll.translatesAutoresizingMaskIntoConstraints = false
        paginationScroll.showsHorizontalScrollIndicator = false
        paginationScroll.isHidden = true

        paginationStack.translatesAutoresizingMaskIntoConstraints = false
        paginationStack.axis = .horizontal
        paginationStack.spacing = 8
        paginationStack.alignment = .center
        paginationScroll.addSubview(paginationStack)

        // Row 1: Compact Episode Index Pills
        let pillsFlow = UICollectionViewFlowLayout()
        pillsFlow.scrollDirection = .horizontal
        pillsFlow.minimumInteritemSpacing = 8
        pillsFlow.minimumLineSpacing = 8
        pillsFlow.sectionInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)

        pillsCollectionView = UICollectionView(frame: .zero, collectionViewLayout: pillsFlow)
        pillsCollectionView.translatesAutoresizingMaskIntoConstraints = false
        pillsCollectionView.backgroundColor = .clear
        pillsCollectionView.showsHorizontalScrollIndicator = false
        pillsCollectionView.dataSource = self
        pillsCollectionView.delegate = self
        pillsCollectionView.register(EpisodeIndexPillCell.self, forCellWithReuseIdentifier: EpisodeIndexPillCell.reuseIdentifier)

        // Row 2: Rich 16:9 Episode Stills Cards
        let stillsFlow = UICollectionViewFlowLayout()
        stillsFlow.scrollDirection = .horizontal
        stillsFlow.itemSize = CGSize(width: 220, height: 212)
        stillsFlow.minimumLineSpacing = 12
        stillsFlow.sectionInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)

        stillsCollectionView = UICollectionView(frame: .zero, collectionViewLayout: stillsFlow)
        stillsCollectionView.translatesAutoresizingMaskIntoConstraints = false
        stillsCollectionView.backgroundColor = .clear
        stillsCollectionView.showsHorizontalScrollIndicator = false
        stillsCollectionView.dataSource = self
        stillsCollectionView.delegate = self
        stillsCollectionView.register(EpisodeStillCardCell.self, forCellWithReuseIdentifier: EpisodeStillCardCell.reuseIdentifier)

        let stack = UIStackView(arrangedSubviews: [
            wrapWithMargins(controlsRow),
            seasonSection,
            paginationScroll,
            pillsCollectionView,
            stillsCollectionView,
        ])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 10
        episodesSection.addSubview(stack)

        NSLayoutConstraint.activate([
            paginationScroll.heightAnchor.constraint(equalToConstant: 30),
            paginationStack.topAnchor.constraint(equalTo: paginationScroll.topAnchor),
            paginationStack.bottomAnchor.constraint(equalTo: paginationScroll.bottomAnchor),
            paginationStack.leadingAnchor.constraint(equalTo: paginationScroll.leadingAnchor, constant: 16),
            paginationStack.trailingAnchor.constraint(equalTo: paginationScroll.trailingAnchor, constant: -16),
            paginationStack.heightAnchor.constraint(equalTo: paginationScroll.heightAnchor),

            pillsCollectionView.heightAnchor.constraint(equalToConstant: 38),
            stillsCollectionView.heightAnchor.constraint(equalToConstant: 216),

            stack.topAnchor.constraint(equalTo: episodesSection.topAnchor),
            stack.leadingAnchor.constraint(equalTo: episodesSection.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: episodesSection.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: episodesSection.bottomAnchor),
        ])
    }

    private func setupCastSection() {
        castSectionView.translatesAutoresizingMaskIntoConstraints = false
        castSectionView.accessibilityIdentifier = "marco.stage2.section.cast"
        mainStack.addArrangedSubview(castSectionView)
    }

    private func wrapWithMargins(_ child: UIView) -> UIView {
        let container = UIView()
        container.backgroundColor = .clear
        child.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: container.topAnchor),
            child.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            child.leadingAnchor.constraint(equalTo: container.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            child.trailingAnchor.constraint(equalTo: container.safeAreaLayoutGuide.trailingAnchor, constant: -16),
        ])
        return container
    }

    // MARK: - Shared Session Attachment & Zero-Black-Screen Fullscreen Handoff

    private func attachSharedSessionToMiniPlayer() {
        sharedPlaybackSession.attachStage(to: miniPlayerVideoHostView)
        sharedPlaybackSession.avEngine.delegate = self
        sharedPlaybackSession.mpvMetalView.delegate = self
        isMiniPlaying = sharedPlaybackSession.isPlaying
        isMiniMuted = sharedPlaybackSession.isMuted

        if sharedPlaybackSession.isStreamLoaded && !store.isSimulatorDemoMode {
            miniStagePosterView.alpha = 0.0
            if sharedPlaybackSession.isBuffering && !isMiniPlaying {
                miniLoadingSpinner.startAnimating()
            } else {
                sharedPlaybackSession.isBuffering = false
                miniLoadingSpinner.stopAnimating()
            }
            updateMiniStatusForActiveTier()
        }
        refreshMiniPlayerOverlayUI()
    }

    private func refreshMiniPlayerOverlayUI() {
        miniPlayToggleButton.setSymbol(isMiniPlaying ? "pause.fill" : "play.fill")
        miniMuteToggleButton.setSymbol(isMiniMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
        miniStatusLabel.text = miniStatusText
    }

    private func updateMiniStatusForActiveTier() {
        let tierLabel = sharedPlaybackSession.activeDecoderTier.shortLabel
        let spec = sharedPlaybackSession.activeTrackSpec
        let resTag: String
        if spec.width >= 3600 || spec.height >= 2000 {
            resTag = "4K"
        } else if spec.width >= 1800 || spec.height >= 1000 {
            resTag = "1080P"
        } else if spec.width >= 1200 || spec.height >= 680 {
            resTag = "720P"
        } else if !sharedPlaybackSession.currentResolutionBadge.isEmpty {
            resTag = sharedPlaybackSession.currentResolutionBadge
        } else {
            resTag = tierLabel
        }
        miniStatusText = isMiniPlaying ? "小窗播放中 · \(resTag)" : "小窗已暂停 · \(resTag)"
        miniStatusLabel.text = miniStatusText
    }

    private func targetPlaybackEpisodeIndex() -> Int {
        guard let line = currentActiveLine, !line.episodes.isEmpty else { return 0 }
        let pageIndices = currentPageEpisodeIndices
        if focusedVisibleIndex >= 0 && focusedVisibleIndex < pageIndices.count {
            let candidate = pageIndices[focusedVisibleIndex]
            if line.episodes.indices.contains(candidate) {
                return candidate
            }
        }
        if line.episodes.indices.contains(initialRequestedEpisodeIndex) {
            return initialRequestedEpisodeIndex
        }
        if let hist = matchingWatchHistory(), line.episodes.indices.contains(hist.index) {
            return hist.index
        }
        return min(max(0, orderedEpisodeIndices.first ?? 0), line.episodes.count - 1)
    }

    private func focusedEpisode() -> CmsEpisode? {
        guard let line = currentActiveLine, !line.episodes.isEmpty else { return nil }
        let idx = targetPlaybackEpisodeIndex()
        guard line.episodes.indices.contains(idx) else { return line.episodes.first }
        return line.episodes[idx]
    }

    private func prewarmFocusedEpisode() {
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode { return }
        #endif
        guard !isLiveRoomDetail,
              let line = currentActiveLine,
              let ep = focusedEpisode(),
              !ep.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }

        PlaybackStreamPrewarmer.shared.prewarm(
            site: activeSite,
            line: line,
            episode: ep,
            cmsClient: store.cmsClient,
            parses: store.config.parses,
            storage: store.storage,
            headerProxy: store.headerProxy,
            rangeProxy: store.rangeProxy
        )
    }

    private func autoStartMiniPlayerIfReady(forceEpisodeIndex: Int? = nil, startPositionMs: Int64? = nil) {
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            miniLoadingSpinner.stopAnimating()
            miniStagePosterView.alpha = 1.0
            isMiniPlaying = true
            sharedPlaybackSession.isPlaying = true
            sharedPlaybackSession.isBuffering = false
            sharedPlaybackSession.isStreamLoaded = true
            if let forced = forceEpisodeIndex {
                sharedPlaybackSession.currentEpisodeIndex = forced
            }
            sharedPlaybackSession.currentLineIndex = selectedLineIndex
            miniStatusText = "小窗播放中 · 4K HDR"
            refreshMiniPlayerOverlayUI()
            return
        }
        #endif

        guard !isSessionHandedOffToFullscreen else { return }
        guard let line = currentActiveLine, !line.episodes.isEmpty else { return }

        let targetEpIdx: Int
        if let forced = forceEpisodeIndex, line.episodes.indices.contains(forced) {
            targetEpIdx = forced
        } else {
            targetEpIdx = targetPlaybackEpisodeIndex()
        }
        guard line.episodes.indices.contains(targetEpIdx) else { return }
        let ep = line.episodes[targetEpIdx]

        // Already playing/loaded this exact episode inside sharedPlaybackSession -> zero reload!
        if sharedPlaybackSession.matchesLoadedStream(
            siteKey: activeSite.key,
            lineIndex: selectedLineIndex,
            episodeIndex: targetEpIdx,
            episodeUrl: ep.url
        ) {
            attachSharedSessionToMiniPlayer()
            return
        }

        let hist = matchingWatchHistory()
        let resumeMs: Int64
        if let explicitPos = startPositionMs {
            resumeMs = max(0, explicitPos)
        } else if !hasTriggeredInitialMiniAutoPlay && initialStartPositionMs > 0 {
            resumeMs = initialStartPositionMs
        } else if let hist = hist, hist.index == targetEpIdx {
            resumeMs = Int64(max(0, hist.resumePosition))
        } else {
            resumeMs = 0
        }

        hasTriggeredInitialMiniAutoPlay = true
        startMiniPlaybackForEpisode(
            line: line,
            lineIndex: selectedLineIndex,
            episode: ep,
            episodeIndex: targetEpIdx,
            startPositionMs: resumeMs
        )
    }

    private func startMiniPlaybackForEpisode(
        line: CmsLine,
        lineIndex: Int,
        episode: CmsEpisode,
        episodeIndex: Int,
        startPositionMs: Int64
    ) {
        miniResolveTask?.cancel()
        isEscalatingSilently = false
        sharedPlaybackSession.isBuffering = true
        miniLoadingSpinner.startAnimating()
        miniStatusText = "正在预解析片源…"
        refreshMiniPlayerOverlayUI()

        let targetSite = activeSite
        let targetVideo = effectiveVideoForDisplay
        let liveMode = isLiveRoomDetail
        let cmsClient = store.cmsClient
        let storage = store.storage
        let headerProxy = sharedPlaybackSession.headerProxy
        let rangeProxy = sharedPlaybackSession.rangeProxy
        let prewarmHeaderProxy = store.headerProxy
        let prewarmRangeProxy = store.rangeProxy
        let previousHeaderSid = sharedPlaybackSession.activeHeaderProxySessionId
        let previousRangeRid = sharedPlaybackSession.activeRangeProxyResourceId
        let previousOfflineLease = sharedPlaybackSession.activeOfflineHlsLease
        let streamKey = MarcoSharedPlaybackSession.makeStreamKey(
            siteKey: targetSite.key,
            lineIndex: lineIndex,
            episodeIndex: episodeIndex,
            episodeUrl: episode.url
        )

        miniResolveTask = Task { [weak self] in
            guard let self = self else { return }
            var newlyOwnedHeaderSid: String?
            var newlyOwnedRangeRid: String?
            var newlyOwnedOfflineLease: OfflineHlsLease?
            var didAdoptIntoSession = false
            do {
                let resolved: ResolvedPlayback
                if let prewarmed = await PlaybackStreamPrewarmer.shared.takeOrAwaitPrewarmed(
                    siteKey: targetSite.key,
                    lineId: line.id,
                    episodeUrl: episode.url,
                    timeoutSeconds: 3.0,
                    headerProxy: prewarmHeaderProxy,
                    rangeProxy: prewarmRangeProxy
                ) {
                    resolved = prewarmed
                } else {
                    let parses = self.store.config.parses
                    resolved = try await cmsClient.resolvePlayableStream(
                        site: targetSite,
                        lineName: line.name,
                        episode: episode,
                        parses: parses,
                        storage: storage,
                        headerProxy: headerProxy,
                        rangeProxy: rangeProxy
                    )
                }
                newlyOwnedHeaderSid = resolved.headerProxySessionId
                newlyOwnedRangeRid = resolved.rangeProxyResourceId
                try Task.checkCancellation()

                var finalPlayableUrl = resolved.playableUrl
                if finalPlayableUrl.isFileURL && OfflineHlsLease.isLocalM3u8(finalPlayableUrl.path) {
                    let lease = try await OfflineHlsLease.open(path: finalPlayableUrl.path)
                    newlyOwnedOfflineLease = lease
                    finalPlayableUrl = lease.url
                }
                var headerProxySid = resolved.headerProxySessionId
                let originalUrlStr = resolved.originalUrl.isEmpty ? resolved.playableUrl.absoluteString : resolved.originalUrl
                let resolvedHeaders = resolved.headers

                let probeResult: StreamFirstPacketProbeResult?
                if !finalPlayableUrl.isFileURL,
                   let probeUrl = URL(string: originalUrlStr),
                   let scheme = probeUrl.scheme?.lowercased(),
                   (scheme == "http" || scheme == "https"),
                   let host = probeUrl.host?.lowercased(),
                   host != "127.0.0.1" && host != "localhost" && host != "::1"
                {
                    probeResult = await StreamFirstPacketProbeResult.probeHead(
                        url: probeUrl,
                        headers: resolvedHeaders,
                        timeoutMs: 200,
                        allowInvalidCert: resolved.allowInvalidCert
                    )
                } else {
                    probeResult = nil
                }
                try Task.checkCancellation()

                let prefs = storage.preferences()
                let hardware = DeviceHardwareProfile.current(
                    maxPotentialEdrHeadroom: MarcoAvPlayerEngine.potentialEdrHeadroom()
                )
                let epDescriptor = episode.originalFileName.isEmpty
                    ? episode.name
                    : "\(episode.name) \(episode.originalFileName)"
                let mergedSubUrls = resolved.subtitleUrls.isEmpty ? episode.subtitleUrls : resolved.subtitleUrls
                let streamProfile = StreamFeatureProfile(
                    url: originalUrlStr,
                    episodeName: epDescriptor,
                    lineName: line.name,
                    videoTitle: targetVideo.title,
                    videoRemarks: targetVideo.remarks,
                    subtitleUrl: mergedSubUrls.first ?? "",
                    subtitleUrls: mergedSubUrls,
                    isLive: liveMode,
                    allowInvalidCert: resolved.allowInvalidCert,
                    containerHint: resolved.containerHint.isEmpty ? episode.containerHint : resolved.containerHint,
                    audioCodecHint: resolved.audioCodecHint.isEmpty ? episode.audioCodecHint : resolved.audioCodecHint
                )
                let decision = StreamQualityAutoRouter.route(
                    stream: streamProfile,
                    headers: resolvedHeaders,
                    probe: probeResult,
                    hardware: hardware,
                    preferredTierOverride: prefs.preferredDecoderTier,
                    preferredMode: prefs.iosEngineMode,
                    preferredToneMapping: prefs.hdrToneMapping,
                    vocalLoudness: prefs.vocalLoudness,
                    mpvAvailable: MarcoMpvMetalView.isRuntimeAvailable
                )

                // Tier 2 (Proxy Wash): automatically wrap through LocalHeaderProxyServer if not already proxied.
                if decision.effectiveExecutionTier == .avPlayerProxyWash,
                   headerProxySid == nil,
                   newlyOwnedOfflineLease == nil,
                   resolved.rangeProxyResourceId == nil,
                   let scheme = finalPlayableUrl.scheme?.lowercased(),
                   (scheme == "http" || scheme == "https"),
                   let host = finalPlayableUrl.host?.lowercased(),
                   host != "127.0.0.1" && host != "localhost" && host != "::1"
                {
                    let adHosts = self.store.config.ads
                    if let wrapped = try? await headerProxy.registerStreamWithId(
                        url: finalPlayableUrl,
                        headers: resolvedHeaders,
                        isLive: liveMode,
                        stripHlsAds: prefs.hlsAdStripEnabled,
                        adHosts: adHosts,
                        allowInvalidCert: resolved.allowInvalidCert
                    ) {
                        headerProxySid = wrapped.sessionId
                        newlyOwnedHeaderSid = wrapped.sessionId
                        finalPlayableUrl = wrapped.proxyUrl
                    }
                } else if (decision.effectiveExecutionTier == .mpvMetalHardware || decision.effectiveExecutionTier == .mpvMultiCoreSoftware),
                          resolved.rangeProxyResourceId == nil,
                          newlyOwnedOfflineLease == nil,
                          !originalUrlStr.isEmpty,
                          let directOrigUrl = URL(string: originalUrlStr)
                {
                    // Direct libmpv start: avoid unnecessary LocalHeaderProxy wrapper when no range proxy is needed.
                    if let sid = headerProxySid {
                        if sid != previousHeaderSid {
                            headerProxy.revokeSession(sid)
                        }
                        headerProxySid = nil
                        newlyOwnedHeaderSid = nil
                    }
                    finalPlayableUrl = directOrigUrl
                }
                try Task.checkCancellation()

                let adoptedPlayableUrl = finalPlayableUrl
                let adoptedHeaderProxySid = headerProxySid
                let adoptedOfflineLease = newlyOwnedOfflineLease

                let adopted: Bool = await MainActor.run { [weak self] in
                    guard let self = self, !self.isSessionHandedOffToFullscreen else { return false }
                    let session = self.sharedPlaybackSession
                    let activePrevHeaderSid = session.activeHeaderProxySessionId ?? previousHeaderSid
                    let activePrevRangeRid = session.activeRangeProxyResourceId ?? previousRangeRid
                    let activePrevOfflineLease = session.activeOfflineHlsLease ?? previousOfflineLease

                    session.activeHeaderProxySessionId = adoptedHeaderProxySid
                    session.activeRangeProxyResourceId = resolved.rangeProxyResourceId
                    session.activeOfflineHlsLease = adoptedOfflineLease

                    // Revoke ONLY previous leases whose IDs differ from newly adopted leases.
                    if let oldLease = activePrevOfflineLease, oldLease !== adoptedOfflineLease {
                        oldLease.close()
                    }
                    if let oldSid = activePrevHeaderSid, !oldSid.isEmpty, oldSid != adoptedHeaderProxySid {
                        session.headerProxy.revokeSession(oldSid)
                    }
                    if let oldRid = activePrevRangeRid, !oldRid.isEmpty, oldRid != resolved.rangeProxyResourceId {
                        let rp = session.rangeProxy
                        Task {
                            await rp.revokeResource(oldRid)
                        }
                    }

                    session.currentLineIndex = lineIndex
                    session.currentEpisodeIndex = episodeIndex
                    session.currentPositionMs = startPositionMs
                    session.currentResolvedPlayback = resolved
                    session.currentResolvedURL = adoptedPlayableUrl
                    session.currentOriginalStreamURL = originalUrlStr
                    session.currentResolvedHeaders = resolvedHeaders
                    session.currentResolutionBadge = resolved.resolutionBadge
                    session.loadedStreamKey = streamKey
                    session.isStreamLoaded = true
                    session.fallbackEscalator = SilentFallbackEscalator(initialTier: decision.effectiveExecutionTier)
                    session.configureEmbyReporter(
                        for: resolved.embyPlaybackSession,
                        startPositionMs: startPositionMs
                    )
                    session.currentContext = CinemaPlayerLaunchContext(
                        video: targetVideo,
                        site: targetSite,
                        lines: self.video.lines,
                        initialLineIndex: lineIndex,
                        initialEpisodeIndex: episodeIndex,
                        startPositionMs: startPositionMs,
                        isLive: liveMode,
                        isPrivate: targetSite.isEffectivelyPrivate,
                        liveChannelName: liveMode ? targetVideo.title : nil,
                        demoPreviewMode: false,
                        aggregatedSources: self.aggregatedSources,
                        activeDepotIdentifier: self.selectedDepotOptionId
                    )
                    session.syncedSite = targetSite
                    session.syncedVideo = targetVideo
                    session.syncedAggregatedSources = self.aggregatedSources
                    session.syncedActiveDepotIdentifier = self.selectedDepotOptionId

                    self.startMiniEnginePlayback(
                        tier: decision.effectiveExecutionTier,
                        plan: decision.adaptivePlan,
                        url: adoptedPlayableUrl,
                        headers: resolvedHeaders,
                        startPositionMs: startPositionMs,
                        isLive: liveMode,
                        title: targetVideo.title,
                        subtitle: episode.name
                    )
                    return true
                }
                didAdoptIntoSession = adopted
                if !adopted {
                    if let lease = adoptedOfflineLease, lease !== previousOfflineLease {
                        lease.close()
                    }
                    if let sid = adoptedHeaderProxySid, !sid.isEmpty, sid != previousHeaderSid {
                        headerProxy.revokeSession(sid)
                    }
                    if let rid = newlyOwnedRangeRid, !rid.isEmpty, rid != previousRangeRid {
                        Task {
                            await rangeProxy.revokeResource(rid)
                        }
                    }
                }
            } catch is CancellationError {
                if !didAdoptIntoSession {
                    if let lease = newlyOwnedOfflineLease, lease !== previousOfflineLease {
                        lease.close()
                    }
                    if let sid = newlyOwnedHeaderSid, !sid.isEmpty, sid != previousHeaderSid {
                        headerProxy.revokeSession(sid)
                    }
                    if let rid = newlyOwnedRangeRid, !rid.isEmpty, rid != previousRangeRid {
                        Task {
                            await rangeProxy.revokeResource(rid)
                        }
                    }
                }
                return
            } catch {
                if !didAdoptIntoSession {
                    if let lease = newlyOwnedOfflineLease, lease !== previousOfflineLease {
                        lease.close()
                    }
                    if let sid = newlyOwnedHeaderSid, !sid.isEmpty, sid != previousHeaderSid {
                        headerProxy.revokeSession(sid)
                    }
                    if let rid = newlyOwnedRangeRid, !rid.isEmpty, rid != previousRangeRid {
                        Task {
                            await rangeProxy.revokeResource(rid)
                        }
                    }
                }
                await MainActor.run { [weak self] in
                    guard let self = self else { return }
                    self.sharedPlaybackSession.isBuffering = false
                    self.miniLoadingSpinner.stopAnimating()
                    self.miniStatusText = "解析失败 · 可尝试切换线路"
                    self.refreshMiniPlayerOverlayUI()
                }
            }
        }
    }

    private func startMiniEnginePlayback(
        tier: IosDecoderTier,
        plan: AdaptivePlaybackPlan,
        url: URL,
        headers: [String: String],
        startPositionMs: Int64,
        isLive: Bool,
        title: String,
        subtitle: String
    ) {
        let session = sharedPlaybackSession
        session.activeDecoderTier = tier
        session.activeAdaptivePlan = plan
        session.isBuffering = true
        session.configureActiveEngineVisibility(tier.engineMode)
        session.attachStage(to: miniPlayerVideoHostView)
        session.avEngine.delegate = self
        session.mpvMetalView.delegate = self

        let prefs = store.storage.preferences()
        let rate = Float(prefs.playSpeed)
        let aspect = MarcoVideoAspectMode.fromPreference(prefs.defaultAspectMode)

        switch tier.engineMode {
        case .avplayer:
            session.mpvMetalView.stop()
            session.avLayerView.setAspectMode(aspect)
            session.avEngine.setRate(rate)
            session.avEngine.setVocalLoudness(prefs.vocalLoudness)
            session.avEngine.isMuted = isMiniMuted
            session.avEngine.open(
                url: url,
                headers: headers,
                startPositionMs: startPositionMs,
                isLive: isLive,
                title: title,
                subtitle: subtitle,
                posterImage: currentPosterImage,
                autoPlay: true,
                preferredForwardBufferDuration: plan.avPreferredForwardBufferSeconds
            )
        case .mpv:
            session.avEngine.stop()
            session.mpvMetalView.setAspectMode(aspect)
            session.mpvMetalView.setRate(rate)
            session.mpvMetalView.setVocalLoudness(prefs.vocalLoudness)
            session.mpvMetalView.setHdrToneMapping(plan.effectiveToneMapping)
            session.mpvMetalView.setAnime4kEnabled(prefs.anime4kLightweight)
            session.mpvMetalView.setVolume(isMiniMuted ? 0.0 : 1.0)
            session.mpvMetalView.applyDecoderTier(tier)
            let extSubs = session.currentResolvedPlayback?.externalSubtitles ?? []
            session.mpvMetalView.open(
                url: url,
                headers: headers,
                startPositionMs: startPositionMs,
                isLive: isLive,
                adaptivePlan: plan,
                externalSubtitles: extSubs
            )
        }

        isMiniPlaying = true
        session.isPlaying = true
        updateMiniStatusForActiveTier()
        refreshMiniPlayerOverlayUI()
    }

    /// Silent 4-tier escalation for Stage 2 mini-player failures (zero toast).
    /// Unwraps back to `URL(string: session.currentOriginalStreamURL)` when escalating
    /// to Tier 3 (`.mpvMetalHardware`) or Tier 4 (`.mpvMultiCoreSoftware`) unless
    /// `activeRangeProxyResourceId != nil || activeOfflineHlsLease != nil`, and wraps local `.m3u8`
    /// via `OfflineHlsLease` when needed.
    private func escalateMiniPlayerSilently(positionMs: Int64, failureReason: String = "") {
        _ = failureReason
        guard !isSessionHandedOffToFullscreen, !isEscalatingSilently else { return }
        let session = sharedPlaybackSession
        let rawUrlStr = session.currentOriginalStreamURL.isEmpty
            ? (session.currentResolvedURL?.absoluteString ?? "")
            : session.currentOriginalStreamURL
        guard var escalator = session.fallbackEscalator,
              !rawUrlStr.isEmpty,
              let baseUrl = URL(string: rawUrlStr) ?? session.currentResolvedURL
        else {
            session.isBuffering = false
            miniLoadingSpinner.stopAnimating()
            return
        }

        let scheme = baseUrl.scheme?.lowercased() ?? ""
        let host = baseUrl.host?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let isLoopback = (host == "127.0.0.1" || host == "localhost" || host == "::1")
        let alreadyProxied = session.activeHeaderProxySessionId != nil
            || session.activeRangeProxyResourceId != nil
            || session.activeOfflineHlsLease != nil
        let allowWash = !alreadyProxied && (scheme == "http" || scheme == "https") && !baseUrl.isFileURL && !isLoopback
        guard let step = escalator.escalateAfterFailure(
            mpvAvailable: MarcoMpvMetalView.isRuntimeAvailable,
            allowProxyWash: allowWash
        ) else {
            session.isBuffering = false
            miniLoadingSpinner.stopAnimating()
            return
        }
        session.fallbackEscalator = escalator

        let targetTier = step.nextTier
        let prefs = store.storage.preferences()
        let hardware = DeviceHardwareProfile.current(
            maxPotentialEdrHeadroom: MarcoAvPlayerEngine.potentialEdrHeadroom()
        )
        let streamProfile = StreamFeatureProfile(
            url: rawUrlStr,
            episodeName: focusedEpisode()?.name ?? "",
            lineName: currentActiveLine?.name ?? "",
            videoTitle: effectiveDisplayTitle,
            videoRemarks: video.remarks,
            subtitleUrl: "",
            isLive: isLiveRoomDetail
        )
        let decision = StreamQualityAutoRouter.route(
            stream: streamProfile,
            headers: session.currentResolvedHeaders,
            probe: nil,
            hardware: hardware,
            preferredTierOverride: targetTier,
            preferredMode: targetTier.engineMode,
            preferredToneMapping: prefs.hdrToneMapping,
            vocalLoudness: prefs.vocalLoudness,
            mpvAvailable: MarcoMpvMetalView.isRuntimeAvailable
        )

        let carryMs = max(session.currentPositionMs, positionMs)
        let headers = session.currentResolvedHeaders
        let liveMode = isLiveRoomDetail
        let displayTitle = effectiveDisplayTitle
        let epTitle = focusedEpisode()?.name ?? ""

        if targetTier == .avPlayerProxyWash && allowWash && session.activeRangeProxyResourceId == nil && session.activeOfflineHlsLease == nil {
            isEscalatingSilently = true
            let adHosts = store.config.ads
            Task { [weak self] in
                guard let self = self else { return }
                if let oldSid = session.activeHeaderProxySessionId {
                    session.headerProxy.revokeSession(oldSid)
                    session.activeHeaderProxySessionId = nil
                }
                let registered = try? await session.headerProxy.registerStreamWithId(
                    url: baseUrl,
                    headers: headers,
                    isLive: liveMode,
                    stripHlsAds: prefs.hlsAdStripEnabled,
                    adHosts: adHosts
                )
                await MainActor.run { [weak self] in
                    guard let self = self else { return }
                    self.isEscalatingSilently = false
                    guard !self.isSessionHandedOffToFullscreen else { return }
                    if let wrapped = registered {
                        session.activeHeaderProxySessionId = wrapped.sessionId
                        session.currentResolvedURL = wrapped.proxyUrl
                        self.startMiniEnginePlayback(
                            tier: targetTier,
                            plan: decision.adaptivePlan,
                            url: wrapped.proxyUrl,
                            headers: headers,
                            startPositionMs: carryMs,
                            isLive: liveMode,
                            title: displayTitle,
                            subtitle: epTitle
                        )
                    } else if MarcoMpvMetalView.isRuntimeAvailable {
                        let fallbackDecision = StreamQualityAutoRouter.route(
                            stream: streamProfile,
                            headers: headers,
                            probe: nil,
                            hardware: hardware,
                            preferredTierOverride: .mpvMetalHardware,
                            preferredMode: .mpv,
                            preferredToneMapping: prefs.hdrToneMapping,
                            vocalLoudness: prefs.vocalLoudness,
                            mpvAvailable: true
                        )
                        session.currentResolvedURL = baseUrl
                        self.startMiniEnginePlayback(
                            tier: .mpvMetalHardware,
                            plan: fallbackDecision.adaptivePlan,
                            url: baseUrl,
                            headers: headers,
                            startPositionMs: carryMs,
                            isLive: liveMode,
                            title: displayTitle,
                            subtitle: epTitle
                        )
                    } else {
                        session.currentResolvedURL = baseUrl
                        self.startMiniEnginePlayback(
                            tier: .avPlayerHardware,
                            plan: decision.adaptivePlan,
                            url: baseUrl,
                            headers: headers,
                            startPositionMs: carryMs,
                            isLive: liveMode,
                            title: displayTitle,
                            subtitle: epTitle
                        )
                    }
                }
            }
            return
        }

        // Proxy Unwrap for Tiers 3 & 4 (libmpv Metal Hardware / Multi-Core Software):
        // Strip LocalHeaderProxyServer wrapper unless netdisk range proxy or offline HLS lease is active.
        let playUrl: URL
        if targetTier == .mpvMetalHardware || targetTier == .mpvMultiCoreSoftware {
            if session.activeRangeProxyResourceId != nil || session.activeOfflineHlsLease != nil {
                playUrl = session.currentResolvedURL ?? baseUrl
            } else if !session.currentOriginalStreamURL.isEmpty,
                      let unwrapped = URL(string: session.currentOriginalStreamURL)
            {
                if let sid = session.activeHeaderProxySessionId {
                    session.headerProxy.revokeSession(sid)
                    session.activeHeaderProxySessionId = nil
                }
                session.currentResolvedURL = unwrapped
                playUrl = unwrapped
            } else {
                playUrl = session.currentResolvedURL ?? baseUrl
            }
        } else {
            playUrl = session.currentResolvedURL ?? baseUrl
        }

        // Wrap local offline .m3u8 via OfflineHlsLease when needed.
        if playUrl.isFileURL && OfflineHlsLease.isLocalM3u8(playUrl.path) && session.activeOfflineHlsLease == nil {
            isEscalatingSilently = true
            Task { [weak self] in
                guard let self = self else { return }
                let openedLease = try? await OfflineHlsLease.open(path: playUrl.path)
                await MainActor.run { [weak self] in
                    guard let self = self else { return }
                    self.isEscalatingSilently = false
                    guard !self.isSessionHandedOffToFullscreen else {
                        openedLease?.close()
                        return
                    }
                    let finalUrl: URL
                    if let lease = openedLease {
                        session.activeOfflineHlsLease = lease
                        finalUrl = lease.url
                    } else {
                        finalUrl = playUrl
                    }
                    session.currentResolvedURL = finalUrl
                    self.startMiniEnginePlayback(
                        tier: targetTier,
                        plan: decision.adaptivePlan,
                        url: finalUrl,
                        headers: headers,
                        startPositionMs: carryMs,
                        isLive: liveMode,
                        title: displayTitle,
                        subtitle: epTitle
                    )
                }
            }
            return
        }

        startMiniEnginePlayback(
            tier: targetTier,
            plan: decision.adaptivePlan,
            url: playUrl,
            headers: headers,
            startPositionMs: carryMs,
            isLive: liveMode,
            title: displayTitle,
            subtitle: epTitle
        )
    }

    // MARK: - Fullscreen Handoff & Zero-Black-Screen Reclaim

    public func openFullscreenPlayer(mode: CinemaPresentationMode) {
        MarcoHaptics.medium()
        guard let line = currentActiveLine, !line.episodes.isEmpty else {
            showAlert(title: "暂无可播放线路", message: "当前片源未返回有效的播放线路，可展开路由栏切换「片源」或「仓库」。")
            return
        }
        let targetEpIdx = targetPlaybackEpisodeIndex()
        let hist = matchingWatchHistory()
        let startMs: Int
        if sharedPlaybackSession.isStreamLoaded && sharedPlaybackSession.currentEpisodeIndex == targetEpIdx {
            startMs = Int(max(0, sharedPlaybackSession.currentPositionMs))
        } else if let hist = hist, hist.index == targetEpIdx {
            startMs = max(0, hist.resumePosition)
        } else {
            startMs = Int(max(0, initialStartPositionMs))
        }

        let displayVideo = effectiveVideoForDisplay
        let liveMode = isLiveRoomDetail
        miniResolveTask?.cancel()
        isSessionHandedOffToFullscreen = true

        sharedPlaybackSession.syncedSite = activeSite
        sharedPlaybackSession.syncedVideo = displayVideo
        sharedPlaybackSession.syncedAggregatedSources = aggregatedSources
        sharedPlaybackSession.syncedActiveDepotIdentifier = selectedDepotOptionId

        store.presentPlayer(
            from: self,
            video: displayVideo,
            site: activeSite,
            lines: video.lines,
            initialLineIndex: selectedLineIndex,
            initialEpisodeIndex: targetEpIdx,
            startPositionMs: liveMode ? 0 : startMs,
            isLive: liveMode,
            liveChannelName: liveMode ? displayVideo.title : nil,
            demoPreviewMode: store.isSimulatorDemoMode,
            sharedSession: sharedPlaybackSession,
            initialPresentationMode: mode,
            aggregatedSources: aggregatedSources,
            activeDepotIdentifier: selectedDepotOptionId,
            onReturnToMiniDetail: { [weak self] returnedSession in
                guard let self = self else { return }
                self.reclaimSharedSessionFromFullscreen(returnedSession)
            }
        )
    }

    private func reclaimSharedSessionFromFullscreen(_ returnedSession: MarcoSharedPlaybackSession) {
        sharedPlaybackSession = returnedSession
        isSessionHandedOffToFullscreen = false
        isEscalatingSilently = false

        if !returnedSession.syncedActiveDepotIdentifier.isEmpty {
            selectedDepotOptionId = returnedSession.syncedActiveDepotIdentifier
        }
        if !returnedSession.syncedAggregatedSources.isEmpty {
            for ref in returnedSession.syncedAggregatedSources {
                _ = recordSourceIntoDepotPools(ref, insertAtFront: false)
            }
        }

        let returnedSite = returnedSession.syncedSite ?? returnedSession.currentContext.site
        let returnedVideo = returnedSession.syncedVideo ?? returnedSession.currentContext.video
        let siteChanged = returnedSite.map { $0.key != activeSite.key || $0.subscriptionId != activeSite.subscriptionId } ?? false
        let videoChanged = returnedVideo.id != video.id || returnedVideo.lines.count != video.lines.count

        if let nextSite = returnedSite, siteChanged || videoChanged {
            if returnedVideo.poster != video.poster {
                initialPosterImage = nil
                currentPosterImage = nil
            }
            activeSite = nextSite
            video = returnedVideo
            let identity = WorkAggregationService.extractIdentity(from: returnedVideo)
            let activeRef = WorkSourceRef(site: nextSite, video: returnedVideo, identity: identity)
            activeSourceId = activeRef.id
            if !returnedVideo.lines.isEmpty {
                sourceDetailCache[activeRef.id] = returnedVideo
            }
            _ = recordSourceIntoDepotPools(
                activeRef,
                preferredDepotOptionId: selectedDepotOptionId.isEmpty ? nil : selectedDepotOptionId,
                insertAtFront: true
            )
            loadScrapeOverrides()
        }

        if video.lines.indices.contains(returnedSession.currentLineIndex) {
            selectedLineIndex = returnedSession.currentLineIndex
        } else if !video.lines.isEmpty {
            selectedLineIndex = 0
        }
        rebuildEpisodeOrderingForCurrentLine()
        focusEpisodeIndex(returnedSession.currentEpisodeIndex)

        attachSharedSessionToMiniPlayer()
        if siteChanged || videoChanged {
            renderMiniStagePosterArtwork()
            renderCastSection()
            rebuildMultiSeasonBar()
        }
        renderCompactHeader()
        updateNoticeBanner()
        refreshRouteControlCard()
        renderEpisodesSection()
    }

    // MARK: - Stage 2 Pipeline (Immediate Playback + Background Enrichment)

    private var isLiveRoomDetail: Bool {
        if activeSite.isLiveRoomSource { return true }
        let displayVideo = effectiveVideoForDisplay
        if displayVideo.remarks.contains("直播") { return true }
        let lines = video.lines
        guard !lines.isEmpty else { return false }
        if lines.allSatisfy({ $0.name.contains("直播") }) { return true }
        return lines.allSatisfy { line in
            line.episodes.count <= 4 && (
                line.name.contains("直播")
                    || (!line.episodes.isEmpty && line.episodes.allSatisfy { ep in
                        let lowerUrl = ep.url.lowercased()
                        return ep.name.contains("直播")
                            || lowerUrl.contains(".flv")
                            || lowerUrl.hasPrefix("rtmp://")
                    })
            )
        }
    }

    private func startStage2Pipeline() {
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            if video.lines.isEmpty, let rich = SimulatorDemoFixtures.videos.first(where: { $0.id == video.id }) {
                video = rich
            }
            if aggregatedSources.count <= 1 {
                let id = WorkAggregationService.extractIdentity(from: video)
                aggregatedSources = [
                    WorkSourceRef(site: SimulatorDemoFixtures.demoSite, video: video, identity: id, qualityScore: 95),
                    WorkSourceRef(site: SimulatorDemoFixtures.demoSiteAlt, video: video, identity: id, qualityScore: 88),
                ]
                activeSourceId = aggregatedSources[0].id
            }
            if episodeMetaByNumber.isEmpty {
                populateDemoEpisodeMetadata()
            }
            applyInitialLineAndEpisodeSelection()
            renderAllSections()
            autoStartMiniPlayerIfReady(forceEpisodeIndex: initialRequestedEpisodeIndex, startPositionMs: initialStartPositionMs)
            return
        }
        #endif

        let hasEnrichedMetadata = episodeMetaByNumber.values.contains(where: {
            !$0.stillUrl.isEmpty || !$0.overview.isEmpty
        }) || !fallbackStillUrls.isEmpty

        if hasExistingLiveSessionOnInit && !video.lines.isEmpty {
            attachSharedSessionToMiniPlayer()
            if !isLiveRoomDetail {
                if !hasEnrichedMetadata {
                    triggerAsyncEpisodeMetadataEnrichment()
                }
                if aggregatedSources.count <= 1 {
                    discoverAdditionalCrossSiteSourcesInBackground()
                }
            }
            return
        }

        if !video.lines.isEmpty {
            autoStartMiniPlayerIfReady(
                forceEpisodeIndex: initialRequestedEpisodeIndex,
                startPositionMs: initialStartPositionMs
            )
            if !isLiveRoomDetail {
                if !hasEnrichedMetadata {
                    triggerAsyncEpisodeMetadataEnrichment()
                }
                if aggregatedSources.count <= 1 {
                    discoverAdditionalCrossSiteSourcesInBackground()
                }
            }
            return
        }

        fetchDetailForCurrentSite()
        if aggregatedSources.count <= 1 && !isLiveRoomDetail {
            discoverAdditionalCrossSiteSourcesInBackground()
        }
    }

    private func fetchDetailForCurrentSite() {
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode && !video.lines.isEmpty {
            isLoadingSelectedSourceLines = false
            loadingSourceName = nil
            sourceDetailCache[activeSourceId] = video
            applyLineSortingAndScrape()
            renderAllSections()
            autoStartMiniPlayerIfReady()
            return
        }
        #endif
        if let cached = sourceDetailCache[activeSourceId], !cached.lines.isEmpty {
            isLoadingSelectedSourceLines = false
            loadingSourceName = nil
            video = cached
            applyLineSortingAndScrape()
            renderAllSections()
            autoStartMiniPlayerIfReady()
            if !isLiveRoomDetail {
                triggerAsyncEpisodeMetadataEnrichment()
            }
            return
        }

        let targetSite = activeSite
        let targetVideo = video
        let targetSourceId = activeSourceId
        let cmsClient = store.cmsClient
        let storage = store.storage

        detailTask?.cancel()
        detailTask = Task { [weak self] in
            var stage1Video: CmsVideo?
            do {
                stage1Video = try await cmsClient.fetchDetailFastTwoStage(
                    site: targetSite,
                    video: targetVideo,
                    storage: storage,
                    primaryLimit: 1,
                    stage1TimeoutSeconds: 1.1,
                    onRemainingExpanded: { [weak self] mergedStage2 in
                        Task { @MainActor [weak self] in
                            guard let self = self, self.activeSourceId == targetSourceId else { return }
                            self.applyStage2MergedDetail(mergedStage2, forSourceId: targetSourceId)
                        }
                    }
                )
            } catch {
                stage1Video = nil
            }

            if stage1Video == nil || stage1Video?.lines.isEmpty == true {
                if let recovered = try? await cmsClient.fetchDetailWithSameSiteRecovery(
                    site: targetSite,
                    video: targetVideo,
                    storage: storage
                ) {
                    stage1Video = recovered
                }
            }

            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self = self, self.activeSourceId == targetSourceId else { return }
                self.isLoadingSelectedSourceLines = false
                self.loadingSourceName = nil
                guard let hydrated = stage1Video else {
                    self.refreshRouteControlCard()
                    self.renderEpisodesSection()
                    return
                }
                self.video = hydrated
                self.sourceDetailCache[targetSourceId] = hydrated
                self.selectedLineIndex = 0
                self.applyLineSortingAndScrape()
                self.renderAllSections()
                self.autoStartMiniPlayerIfReady()
                if !self.isLiveRoomDetail {
                    self.triggerAsyncEpisodeMetadataEnrichment()
                }
            }
        }
    }

    private func applyStage2MergedDetail(_ merged: CmsVideo, forSourceId sourceId: String) {
        let prevLineId = currentActiveLine?.id
        let prevLineName = currentActiveLine?.name
        video = merged
        sourceDetailCache[sourceId] = merged
        isLoadingSelectedSourceLines = false
        loadingSourceName = nil

        let prefs = store.storage.preferences()
        let loggedIn = Set(store.storage.loggedInNetdiskDrives().map { $0.lowercased() })
        video.lines = CmsClient.sortLinesByNetdiskPreference(
            video.lines,
            driveOrder: prefs.netdiskDriveOrder,
            loggedInDrives: loggedIn,
            prioritizeLoggedIn: prefs.prioritizeLoggedInDrives,
            preferredQuality: prefs.preferredQuality
        )

        if let prevId = prevLineId, !prevId.isEmpty,
           let preserved = video.lines.firstIndex(where: { $0.id == prevId })
        {
            selectedLineIndex = preserved
        } else if let prevName = prevLineName, !prevName.isEmpty,
                  let preserved = video.lines.firstIndex(where: { $0.name == prevName })
        {
            selectedLineIndex = preserved
        } else {
            selectedLineIndex = min(max(0, selectedLineIndex), max(0, video.lines.count - 1))
        }

        rebuildEpisodeOrderingForCurrentLine()
        refreshRouteControlCard()
        updateNoticeBanner()
        rebuildMultiSeasonBar()
        renderEpisodesSection()
        renderCompactHeader()
    }

    private func discoverAdditionalCrossSiteSourcesInBackground() {
        guard !isLiveRoomDetail else {
            aggregationTask?.cancel()
            isDiscoveringSources = false
            refreshRouteControlCard()
            return
        }
        let query = CspBridge.searchTitleForVideo(video)
        guard !query.isEmpty else { return }
        let targetIdentity = WorkAggregationService.extractIdentity(from: video)
        let baseVideo = video
        let currentSiteKey = activeSite.key
        let existingKeys = Set(aggregatedSources.map(\.siteIdentityKey))

        let scopedPool: [CmsSite]
        let activeOption = resolvedSelectedDepotOption()
        if let opt = activeOption {
            let depotSites = store.sitesInDepotOption(opt)
            scopedPool = depotSites.isEmpty ? store.visibleAvailableSites() : depotSites
        } else {
            scopedPool = store.visibleAvailableSites()
        }

        let candidateSites = scopedPool.filter { site in
            site.supported
                && site.searchable
                && !site.isBannerNoticeSite
                && !site.isPickerHiddenUtilitySite
                && !site.isDoubanSearchUtilitySite
                && !CuratedDiscoveryService.isCuratedSite(site)
                && (store.isPrivacySpaceUnlocked || !site.isEffectivelyPrivate)
                && site.key != currentSiteKey
                && !existingKeys.contains("\(site.subscriptionId):\(site.key)")
        }
        guard !candidateSites.isEmpty else { return }

        isDiscoveringSources = true
        refreshRouteControlCard()

        let cappedSites = Array(candidateSites.prefix(12))
        let targetDepotId = activeOption?.id
        let cmsClient = store.cmsClient
        let storage = store.storage

        aggregationTask?.cancel()
        aggregationTask = Task { [weak self] in
            await withTaskGroup(of: (sameWork: [WorkSourceRef], seasons: [DetailSiblingSeasonItem]).self) { group in
                var nextIdx = 0
                let maxConcurrent = 6

                func enqueue() {
                    guard nextIdx < cappedSites.count else { return }
                    let site = cappedSites[nextIdx]
                    nextIdx += 1
                    group.addTask {
                        guard let hits = await Self.searchSiteWithTimeout(
                            site: site,
                            keyword: query,
                            timeoutSeconds: 4.0,
                            cmsClient: cmsClient,
                            storage: storage
                        ) else {
                            return ([], [])
                        }
                        var refs: [WorkSourceRef] = []
                        var seasons: [DetailSiblingSeasonItem] = []
                        for hit in hits {
                            let candId = WorkAggregationService.extractIdentity(from: hit)
                            if WorkAggregationService.isSameWorkIdentity(targetIdentity, candId) {
                                refs.append(WorkSourceRef(site: site, video: hit, identity: candId))
                            } else if let seasonMatch = WorkAggregationService.isSameFranchiseSeasonCandidate(base: baseVideo, candidate: hit),
                                      let sNum = seasonMatch.seasonNumber
                            {
                                seasons.append(DetailSiblingSeasonItem(seasonNumber: sNum, label: seasonMatch.label, site: site, video: hit))
                            }
                        }
                        return (refs, seasons)
                    }
                }

                for _ in 0..<min(maxConcurrent, cappedSites.count) { enqueue() }

                for await batch in group {
                    if Task.isCancelled { break }
                    if !batch.sameWork.isEmpty || !batch.seasons.isEmpty {
                        await MainActor.run { [weak self] in
                            guard let self = self else { return }
                            var changedSources = false
                            for ref in batch.sameWork {
                                if self.recordSourceIntoDepotPools(ref, preferredDepotOptionId: targetDepotId, insertAtFront: false) {
                                    changedSources = true
                                }
                            }
                            var changedSeasons = false
                            for s in batch.seasons where !self.siblingSeasons.contains(where: { $0.seasonNumber == s.seasonNumber }) {
                                self.siblingSeasons.append(s)
                                changedSeasons = true
                            }
                            if changedSources {
                                self.refreshRouteControlCard()
                            }
                            if changedSeasons {
                                self.siblingSeasons.sort { $0.seasonNumber < $1.seasonNumber }
                                self.rebuildMultiSeasonBar()
                            }
                        }
                    }
                    enqueue()
                }
            }

            await MainActor.run { [weak self] in
                guard let self = self else { return }
                if let targetDepotId = targetDepotId, !targetDepotId.isEmpty {
                    self.searchedDepotOptionIds.insert(targetDepotId)
                }
                self.isDiscoveringSources = false
                self.refreshRouteControlCard()
            }
        }
    }

    private func triggerAsyncEpisodeMetadataEnrichment() {
        guard !isLiveRoomDetail else {
            metadataScrapeTask?.cancel()
            return
        }
        let isPriv = activeSite.isEffectivelyPrivate || store.isPrivacySpaceUnlocked
        guard !isPriv else { return }
        guard let line = currentActiveLine, !line.episodes.isEmpty else { return }

        let lookupTitle = effectiveDisplayTitle
        let lookupYear = activeSeriesOverride?.matchedYear.isEmpty == false ? activeSeriesOverride!.matchedYear : video.year
        let seasonNum = selectedInLineSeasonNumber ?? 1
        let epCount = min(line.episodes.count, 30)
        let tmdbApiKey = store.storage.tmdbApiKey()

        metadataScrapeTask?.cancel()
        metadataScrapeTask = Task { [weak self] in
            async let metaTask = EpisodeScraperService.fetchEpisodeMetadata(
                title: lookupTitle,
                season: seasonNum,
                year: lookupYear,
                tmdbApiKey: tmdbApiKey
            )
            async let stillsTask = EpisodeScraperService.fetchEpisodeStills(
                title: lookupTitle,
                count: epCount,
                year: lookupYear,
                tmdbApiKey: tmdbApiKey,
                season: seasonNum
            )
            let (richList, stills) = await (metaTask, stillsTask)
            guard !Task.isCancelled else { return }

            await MainActor.run { [weak self] in
                guard let self = self else { return }
                var map = self.episodeMetaByNumber
                for item in richList {
                    if let existing = map[item.episodeNumber] {
                        map[item.episodeNumber] = EpisodeRichMetadata(
                            seasonNumber: item.seasonNumber,
                            episodeNumber: item.episodeNumber,
                            title: item.title.isEmpty ? existing.title : item.title,
                            overview: item.overview.isEmpty ? existing.overview : item.overview,
                            stillUrl: item.stillUrl.isEmpty ? existing.stillUrl : item.stillUrl,
                            airDate: item.airDate.isEmpty ? existing.airDate : item.airDate,
                            runtimeMinutes: item.runtimeMinutes ?? existing.runtimeMinutes,
                            voteAverage: item.voteAverage ?? existing.voteAverage
                        )
                    } else {
                        map[item.episodeNumber] = item
                    }
                }
                self.episodeMetaByNumber = map
                if !stills.isEmpty {
                    self.fallbackStillUrls = stills
                }
                self.stillsCollectionView.reloadData()
            }
        }
    }

    #if DEBUG || targetEnvironment(simulator)
    private func populateDemoEpisodeMetadata() {
        guard let line = currentActiveLine else { return }
        let list = SimulatorDemoFixtures.episodeMetadata(for: video, count: line.episodes.count)
        var map: [Int: EpisodeRichMetadata] = [:]
        for item in list { map[item.episodeNumber] = item }
        episodeMetaByNumber = map
    }
    #endif

    // MARK: - Line Sorting & Episode Ordering

    private func loadScrapeOverrides() {
        activeSeriesOverride = SeriesScrapeSheetViewController.loadSeriesOverride(
            storage: store.storage,
            site: activeSite,
            video: video
        )
        activeEpisodeOverride = SeriesScrapeSheetViewController.loadEpisodeOverride(
            storage: store.storage,
            site: activeSite,
            video: video
        )
    }

    private func applyInitialLineAndEpisodeSelection() {
        if !video.lines.isEmpty {
            selectedLineIndex = min(max(0, selectedLineIndex), video.lines.count - 1)
        } else {
            selectedLineIndex = 0
        }
        rebuildEpisodeOrderingForCurrentLine()
        focusEpisodeIndex(initialRequestedEpisodeIndex)
    }

    private func applyLineSortingAndScrape() {
        let prefs = store.storage.preferences()
        let loggedIn = Set(store.storage.loggedInNetdiskDrives().map { $0.lowercased() })
        video.lines = CmsClient.sortLinesByNetdiskPreference(
            video.lines,
            driveOrder: prefs.netdiskDriveOrder,
            loggedInDrives: loggedIn,
            prioritizeLoggedIn: prefs.prioritizeLoggedInDrives,
            preferredQuality: prefs.preferredQuality
        )
        selectedLineIndex = video.lines.isEmpty ? 0 : min(max(0, selectedLineIndex), video.lines.count - 1)
        rebuildEpisodeOrderingForCurrentLine()
    }

    private func focusEpisodeIndex(_ targetOriginalIndex: Int) {
        guard let pos = orderedEpisodeIndices.firstIndex(of: targetOriginalIndex) else {
            focusedVisibleIndex = min(max(0, focusedVisibleIndex), max(0, currentPageEpisodeIndices.count - 1))
            return
        }
        if orderedEpisodeIndices.count > 30 {
            let pageSize = effectivePageSize
            selectedPage = pos / pageSize
            focusedVisibleIndex = pos % pageSize
        } else {
            selectedPage = 0
            focusedVisibleIndex = pos
        }
    }

    private func rebuildEpisodeOrderingForCurrentLine() {
        guard let line = currentActiveLine else {
            inLineSeasons = []
            selectedInLineSeasonNumber = nil
            orderedEpisodeIndices = []
            scrapedLineResult = LineEpisodeScrapeResult()
            return
        }

        inLineSeasons = WorkAggregationService.extractInLineSeasons(from: line.episodes)
        if inLineSeasons.count >= 2 {
            if selectedInLineSeasonNumber == nil || !inLineSeasons.contains(where: { $0.seasonNumber == selectedInLineSeasonNumber }) {
                selectedInLineSeasonNumber = inLineSeasons.first?.seasonNumber
            }
        } else {
            selectedInLineSeasonNumber = nil
        }

        scrapedLineResult = SeriesScraperService.scrapeLineEpisodes(
            episodes: line.episodes,
            seriesTitle: effectiveDisplayTitle,
            override: activeEpisodeOverride,
            seriesOverride: activeSeriesOverride
        )

        let sortByScraped = activeSeriesOverride?.sortByScrapedEpisode ?? activeEpisodeOverride?.sortByEpisodeNumber ?? false
        let hideSpecials = (activeSeriesOverride?.hideSpecials ?? false) || (activeEpisodeOverride?.hideSpecials ?? false)
        var baseIndices = scrapedLineResult.orderedIndices(sortByScraped: sortByScraped, hideSpecials: hideSpecials)

        if let activeSeasonNum = selectedInLineSeasonNumber,
           let bucket = inLineSeasons.first(where: { $0.seasonNumber == activeSeasonNum })
        {
            let allowed = Set(bucket.episodeIndices)
            baseIndices = baseIndices.filter { allowed.contains($0) }
        }
        if isDescending {
            baseIndices.reverse()
        }
        orderedEpisodeIndices = baseIndices

        let pageSize = effectivePageSize
        let totalPages = max(1, (orderedEpisodeIndices.count + pageSize - 1) / pageSize)
        selectedPage = min(max(0, selectedPage), totalPages - 1)
        focusedVisibleIndex = min(max(0, focusedVisibleIndex), max(0, currentPageEpisodeIndices.count - 1))

        if episodeMetaByNumber.isEmpty {
            let localMeta = EpisodeScraperService.buildLineMetadata(for: line)
            for item in localMeta where episodeMetaByNumber[item.episodeNumber] == nil {
                episodeMetaByNumber[item.episodeNumber] = item
            }
        }
    }

    private var currentActiveLine: CmsLine? {
        guard selectedLineIndex >= 0 && selectedLineIndex < video.lines.count else { return nil }
        return video.lines[selectedLineIndex]
    }

    private var effectiveDisplayTitle: String {
        if let matched = activeSeriesOverride?.matchedTitle, !matched.isEmpty {
            return matched
        }
        return video.title
    }

    private var effectiveVideoForDisplay: CmsVideo {
        var v = video
        if let ov = activeSeriesOverride {
            if !ov.matchedTitle.isEmpty { v.title = ov.matchedTitle }
            if !ov.matchedYear.isEmpty { v.year = ov.matchedYear }
            if !ov.posterUrl.isEmpty { v.poster = ov.posterUrl }
            if !ov.backdropUrl.isEmpty { v.backdropUrl = ov.backdropUrl }
            if !ov.logoUrl.isEmpty { v.logoUrl = ov.logoUrl }
            if !ov.synopsis.isEmpty { v.description = ov.synopsis }
            if let ds = ov.doubanScore, ds > 0 { v.doubanScore = ds }
        }
        return v
    }

    private var resolvedSeriesBackdropFallbackUrl: String {
        let displayVideo = effectiveVideoForDisplay
        let candidates: [String?] = [
            displayVideo.backdropUrl,
            activeSeriesOverride?.backdropUrl,
            CuratedDiscoveryService.backdropFor(displayVideo),
            displayVideo.poster,
        ]
        for raw in candidates {
            if let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                return trimmed
            }
        }
        return ""
    }

    private var effectivePageSize: Int {
        orderedEpisodeIndices.count > 50 ? 50 : 30
    }

    private var currentPageEpisodeIndices: [Int] {
        guard !orderedEpisodeIndices.isEmpty else { return [] }
        if orderedEpisodeIndices.count <= 30 {
            return orderedEpisodeIndices
        }
        let pageSize = effectivePageSize
        let start = selectedPage * pageSize
        guard start < orderedEpisodeIndices.count else { return [] }
        let end = min(start + pageSize, orderedEpisodeIndices.count)
        return Array(orderedEpisodeIndices[start..<end])
    }

    private func matchingWatchHistory() -> WatchHistoryItem? {
        store.storage.watchHistory().first {
            store.storage.matchesSiteKey($0.site, site: activeSite) && $0.id == video.id
        }
    }

    private func resolvedMatchedFileName() -> String {
        if let ep = focusedEpisode() {
            let orig = ep.originalFileName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !orig.isEmpty {
                return orig
            }
            let epName = ep.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let lineName = currentActiveLine?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !lineName.isEmpty && !epName.isEmpty {
                return "\(lineName) · \(epName)"
            }
            if !epName.isEmpty {
                return epName
            }
        }
        let remarks = effectiveVideoForDisplay.remarks.trimmingCharacters(in: .whitespacesAndNewlines)
        if !remarks.isEmpty {
            return "\(activeSite.name) · \(remarks)"
        }
        return "\(activeSite.name) · \(effectiveDisplayTitle)"
    }

    // MARK: - Section Rendering

    private func renderAllSections() {
        renderMiniStagePosterArtwork()
        renderCompactHeader()
        updateNoticeBanner()
        refreshRouteControlCard()
        rebuildMultiSeasonBar()
        renderEpisodesSection()
        renderCastSection()
    }

    private func renderMiniStagePosterArtwork() {
        let displayVideo = effectiveVideoForDisplay
        let isPrivate = activeSite.isEffectivelyPrivate || store.isPrivacySpaceUnlocked
        let siteHeaders = activeSite.headers

        posterToken?.cancel()
        posterToken = nil
        artworkLoadGeneration &+= 1
        let expectedGen = artworkLoadGeneration

        let backdropUrl = resolvedSeriesBackdropFallbackUrl
        let posterUrl = displayVideo.poster.trimmingCharacters(in: .whitespacesAndNewlines)
        let primaryUrl = !backdropUrl.isEmpty ? backdropUrl : posterUrl
        let lookupTitle = displayVideo.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawLookupYear = displayVideo.year.trimmingCharacters(in: .whitespacesAndNewlines)
        let lookupYear: String? = rawLookupYear.isEmpty ? nil : rawLookupYear

        // Priority 1: 0ms handoff image passed directly from Stage 1 (zero placeholder flash)
        var hasImmediateArtwork = false
        if let handedOff = initialPosterImage {
            miniStagePosterView.image = handedOff
            currentPosterImage = handedOff
            hasImmediateArtwork = true
        } else if !isPrivate, !lookupTitle.isEmpty,
                  let cachedKeyArt = PosterImageLoader.shared.cachedTextlessKeyArt(
                      title: lookupTitle,
                      year: lookupYear,
                      preferPortrait: false
                  ) ?? PosterImageLoader.shared.cachedTextlessKeyArt(
                      title: lookupTitle,
                      year: lookupYear,
                      preferPortrait: true
                  )
        {
            // Priority 2: 0ms shared textless key-art cache (landscape preferred, portrait fallback)
            miniStagePosterView.image = cachedKeyArt
            currentPosterImage = cachedKeyArt
            hasImmediateArtwork = true
        } else if let cached = PosterImageLoader.shared.cachedImage(
            urlString: primaryUrl,
            headers: siteHeaders,
            isPrivate: isPrivate,
            title: displayVideo.title,
            year: displayVideo.year,
            preferHighRes: true,
            maxPixelDimension: 1440
        ) {
            // Priority 3: 0ms high-res memory cache hit
            miniStagePosterView.image = cached
            currentPosterImage = cached
            hasImmediateArtwork = true
        } else {
            // Priority 4: Studio placeholder only if all 3 zero-latency paths miss
            let placeholder = PosterImageLoader.makeStudioPlaceholder(
                title: displayVideo.title,
                subtitle: displayVideo.remarks,
                seed: displayVideo.id,
                aspectRatio: 16.0 / 9.0,
                includeText: false
            )
            miniStagePosterView.image = placeholder
            if currentPosterImage == nil {
                currentPosterImage = placeholder
            }
        }

        guard !hasImmediateArtwork, !primaryUrl.isEmpty else { return }
        posterToken = PosterImageLoader.shared.loadImage(
            urlString: primaryUrl,
            headers: siteHeaders,
            isPrivate: isPrivate,
            title: displayVideo.title,
            year: displayVideo.year,
            preferHighRes: true,
            maxPixelDimension: 1440,
            priority: .heroImmediate
        ) { [weak self] img in
            guard let self = self, self.artworkLoadGeneration == expectedGen, let img = img else { return }
            self.currentPosterImage = img
            self.miniStagePosterView.image = img
        }
    }

    private func configureStage2DepthTitle(availableSafeWidth: CGFloat? = nil) {
        let displayVideo = effectiveVideoForDisplay
        let safeW: CGFloat = {
            if let explicit = availableSafeWidth, explicit > 1 { return explicit }
            let layoutW = view.safeAreaLayoutGuide.layoutFrame.width
            if layoutW > 1 { return layoutW }
            if view.bounds.width > 1 { return view.bounds.width }
            return UIScreen.main.bounds.width
        }()
        let measuredLeft = leftHeaderStack.bounds.width
        let availableLeftWidth = measuredLeft > 120 ? measuredLeft : max(180, safeW - 32 - 162)

        depthTitleView.adaptsToInterfaceStyle = true
        depthTitleView.configure(
            video: displayVideo,
            override: activeSeriesOverride,
            headers: activeSite.headers,
            tmdbApiKey: store.storage.tmdbApiKey(),
            isPrivate: activeSite.isEffectivelyPrivate || store.isPrivacySpaceUnlocked,
            maxWidth: max(180, availableLeftWidth),
            maxHeight: 50,
            alignment: .left
        )
    }

    private func renderCompactHeader() {
        let displayVideo = effectiveVideoForDisplay
        configureStage2DepthTitle()
        matchedFileNameLabel.text = resolvedMatchedFileName()

        let rawSynopsis = displayVideo.description.trimmingCharacters(in: .whitespacesAndNewlines)
        if rawSynopsis.isEmpty {
            synopsisLabel.text = nil
            synopsisLabel.isHidden = true
            synopsisToggleHintLabel.isHidden = true
        } else {
            synopsisLabel.isHidden = false
            synopsisLabel.text = rawSynopsis
            synopsisLabel.numberOfLines = isSynopsisExpanded ? 0 : 2
            let isLong = rawSynopsis.count > 48
            synopsisToggleHintLabel.isHidden = !isLong
            synopsisToggleHintLabel.text = isSynopsisExpanded ? "收起 ▴" : "展开 ▾"
            synopsisLabel.accessibilityHint = isLong
                ? (isSynopsisExpanded ? "轻点收起剧情简介" : "轻点展开完整剧情简介")
                : nil
        }

        let isFav = store.storage.isFavorite(site: activeSite.key, id: video.id)
        favoriteButton.setContent(
            title: isFav ? "已收藏" : "收藏",
            symbolName: isFav ? "heart.fill" : "heart",
            active: isFav
        )
    }

    private func updateNoticeBanner() {
        var messages = video.sourceWarnings.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        var needsNetdiskAction = false

        if let line = currentActiveLine,
           let dk = line.netdiskDriveKey,
           !store.storage.isNetdiskLoggedIn(dk)
        {
            let name = NetdiskProvider.fromKey(dk)?.displayName ?? "网盘"
            messages.append("当前线路来自\(name)，登录网盘账号可解锁 4K 原画直出播放。")
            needsNetdiskAction = true
        }

        if messages.isEmpty {
            noticeBannerCard.isHidden = true
            noticeBannerWrapper?.isHidden = true
        } else {
            noticeLabel.text = messages.joined(separator: "\n")
            noticeActionButton.isHidden = !needsNetdiskAction
            noticeBannerCard.isHidden = false
            noticeBannerWrapper?.isHidden = false
            applyNoticeBannerAppearance()
        }
    }

    private func refreshRouteControlCard() {
        let activeSub = store.activeMultiDepotSubscription()
        let visibleDepots = activeSub?.depots.filter { store.isPrivacySpaceUnlocked || !$0.isPrivate } ?? []
        let depotOptions = store.allSelectableDepotOptions()
        let selectedOption = resolvedSelectedDepotOption()
        let sourcesToRender = sourcesBelongingToSelectedDepot()

        var lineCounts: [String: Int] = [:]
        for (sourceId, cached) in sourceDetailCache where !cached.lines.isEmpty {
            lineCounts[sourceId] = cached.lines.count
        }
        let loggedInDrives = Set(store.storage.loggedInNetdiskDrives().map { $0.lowercased() })

        routeControlCard.configure(
            activeDepotSubscription: activeSub,
            visibleDepots: visibleDepots,
            activeSiteName: activeSite.name,
            isSwitchingDepot: isSwitchingDepot,
            sources: sourcesToRender,
            activeSourceId: activeSourceId,
            sourceLineCounts: lineCounts,
            isDiscoveringSources: isDiscoveringSources,
            lines: video.lines,
            selectedLineIndex: selectedLineIndex,
            isResolvingLines: video.lines.isEmpty && isLoadingSelectedSourceLines,
            placeholderLineTitle: video.lines.isEmpty ? "正在展开剧集…" : nil,
            loggedInDrives: loggedInDrives,
            depotOptions: depotOptions,
            selectedDepotOptionId: selectedOption?.id ?? selectedDepotOptionId,
            loadingSourceName: loadingSourceName ?? activeSite.name,
            isLoadingSelectedSourceLines: isLoadingSelectedSourceLines
        )
    }

    private func renderCastSection() {
        let displayVideo = effectiveVideoForDisplay
        castSectionView.isSitePrivate = activeSite.isEffectivelyPrivate
        castSectionView.configure(
            video: displayVideo,
            isPrivacySpaceUnlocked: store.isPrivacySpaceUnlocked || activeSite.isEffectivelyPrivate
        ) { [weak self] actorName in
            self?.handleActorSelected(actorName)
        }
    }

    private func rebuildMultiSeasonBar() {
        for sub in seasonStack.arrangedSubviews {
            seasonStack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }

        if inLineSeasons.count >= 2 {
            seasonSection.isHidden = false
            for season in inLineSeasons {
                let isSelected = season.seasonNumber == selectedInLineSeasonNumber
                let btn = makeSeasonChip(title: "\(season.label)（\(season.episodeIndices.count)）", isSelected: isSelected) { [weak self] in
                    guard let self = self else { return }
                    MarcoHaptics.selection()
                    self.selectedInLineSeasonNumber = season.seasonNumber
                    self.selectedPage = 0
                    self.focusedVisibleIndex = 0
                    self.rebuildEpisodeOrderingForCurrentLine()
                    self.rebuildMultiSeasonBar()
                    self.renderEpisodesSection()
                    self.renderCompactHeader()
                    self.autoStartMiniPlayerIfReady(startPositionMs: 0)
                    self.triggerAsyncEpisodeMetadataEnrichment()
                }
                seasonStack.addArrangedSubview(btn)
            }
            return
        }

        if siblingSeasons.count >= 1 {
            var allSeasons = siblingSeasons
            let curIdentity = WorkAggregationService.extractIdentity(from: video)
            let curSeasonNum = curIdentity.effectiveSeason
            if !allSeasons.contains(where: { $0.seasonNumber == curSeasonNum }) {
                allSeasons.append(
                    DetailSiblingSeasonItem(
                        seasonNumber: curSeasonNum,
                        label: "第 \(curSeasonNum) 季",
                        site: activeSite,
                        video: video
                    )
                )
            }
            allSeasons.sort { $0.seasonNumber < $1.seasonNumber }

            if allSeasons.count >= 2 {
                seasonSection.isHidden = false
                for item in allSeasons {
                    let isSelected = item.video.id == video.id && item.site.key == activeSite.key
                    let btn = makeSeasonChip(title: item.label, isSelected: isSelected) { [weak self] in
                        self?.switchToSiblingSeason(item)
                    }
                    seasonStack.addArrangedSubview(btn)
                }
                return
            }
        }

        seasonSection.isHidden = true
    }

    private func makeSeasonChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 12.5, weight: isSelected ? .bold : .medium)
        btn.setTitleColor(isSelected ? .white : MarcoColors.primaryText, for: .normal)
        btn.backgroundColor = isSelected ? MarcoColors.accentTint : MarcoColors.cardSurface
        btn.applyContinuousCorners(15)
        if !isSelected { btn.applyHairlineBorder() }
        btn.contentEdgeInsets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        btn.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return btn
    }

    private func renderEpisodesSection() {
        let totalCount = orderedEpisodeIndices.count
        episodesSection.isHidden = (currentActiveLine == nil || totalCount == 0)
        episodesCountLabel.text = "共 \(totalCount) 集"
        sortOrderButton.setTitle(isDescending ? "倒序 ↓" : "正序 ↑", for: .normal)

        for sub in paginationStack.arrangedSubviews {
            paginationStack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }
        if totalCount > 30 {
            paginationScroll.isHidden = false
            let pageSize = effectivePageSize
            let pageCount = (totalCount + pageSize - 1) / pageSize
            for p in 0..<pageCount {
                let startNum = p * pageSize + 1
                let endNum = min((p + 1) * pageSize, totalCount)
                let isSelected = p == selectedPage
                let chip = UIButton(type: .system)
                chip.setTitle("\(startNum)·\(endNum)", for: .normal)
                chip.titleLabel?.font = MarcoTypography.monospacedDigits(size: 12, weight: isSelected ? .bold : .medium)
                chip.setTitleColor(isSelected ? .white : MarcoColors.secondaryText, for: .normal)
                chip.backgroundColor = isSelected ? MarcoColors.accentTint : MarcoColors.subtleFill
                chip.applyContinuousCorners(13)
                chip.contentEdgeInsets = UIEdgeInsets(top: 4, left: 10, bottom: 4, right: 10)
                chip.addAction(UIAction { [weak self] _ in
                    guard let self = self else { return }
                    MarcoHaptics.selection()
                    self.selectedPage = p
                    self.focusedVisibleIndex = 0
                    self.renderEpisodesSection()
                    self.renderCompactHeader()
                    self.prewarmFocusedEpisode()
                }, for: .touchUpInside)
                paginationStack.addArrangedSubview(chip)
            }
        } else {
            paginationScroll.isHidden = true
        }

        pillsCollectionView.reloadData()
        stillsCollectionView.reloadData()
    }

    // MARK: - User Actions & Switching

    @objc private func handleFloatingBackTapped() {
        MarcoHaptics.light()
        miniResolveTask?.cancel()
        if !isSessionHandedOffToFullscreen {
            sharedPlaybackSession.teardown()
        }
        if let nav = navigationController, nav.viewControllers.count > 1 {
            nav.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }

    @objc private func handleMiniStageTapped() {
        miniControlsVisible.toggle()
        let targetAlpha: CGFloat = miniControlsVisible ? 1.0 : 0.0
        UIView.animate(withDuration: 0.18, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.miniBottomBarStack.alpha = targetAlpha
        }
    }

    @objc private func handleMiniPlayToggleTapped() {
        MarcoHaptics.light()
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            isMiniPlaying.toggle()
            sharedPlaybackSession.isPlaying = isMiniPlaying
            miniStatusText = isMiniPlaying ? "小窗播放中 · 4K HDR" : "小窗已暂停 · 4K HDR"
            refreshMiniPlayerOverlayUI()
            return
        }
        #endif
        if !sharedPlaybackSession.isStreamLoaded {
            autoStartMiniPlayerIfReady()
            return
        }
        sharedPlaybackSession.togglePlayPause()
        isMiniPlaying = sharedPlaybackSession.isPlaying
        updateMiniStatusForActiveTier()
        refreshMiniPlayerOverlayUI()
    }

    @objc private func handleMiniMuteToggleTapped() {
        MarcoHaptics.light()
        isMiniMuted.toggle()
        sharedPlaybackSession.setMuted(isMiniMuted)
        refreshMiniPlayerOverlayUI()
    }

    @objc private func handleExpandPortraitTapped() {
        openFullscreenPlayer(mode: .portraitCinema)
    }

    @objc private func handleExpandLandscapeTapped() {
        openFullscreenPlayer(mode: .landscapeCinema)
    }

    @objc private func toggleSynopsisExpansion() {
        MarcoHaptics.light()
        isSynopsisExpanded.toggle()
        synopsisLabel.numberOfLines = isSynopsisExpanded ? 0 : 2
        synopsisToggleHintLabel.text = isSynopsisExpanded ? "收起 ▴" : "展开 ▾"
        synopsisLabel.accessibilityHint = isSynopsisExpanded ? "轻点收起剧情简介" : "轻点展开完整剧情简介"
        if UIAccessibility.isReduceMotionEnabled {
            view.layoutIfNeeded()
        } else {
            UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
                self.view.layoutIfNeeded()
            }
        }
    }

    private func handleOpenMultiDepotManager() {
        MarcoHaptics.selection()
        MultiDepotPickerViewController.presentManagementSheet(from: self, store: store) { [weak self] in
            self?.handleMultiDepotUpdated()
        }
    }

    // MARK: - Strict Depot -> Source -> Line Cascading State Machine

    private func resolvedSelectedDepotOption() -> AppStateStore.SelectableDepotOption? {
        let options = store.allSelectableDepotOptions()
        guard !options.isEmpty else { return nil }
        if !selectedDepotOptionId.isEmpty,
           let matched = options.first(where: { $0.id == selectedDepotOptionId })
        {
            return matched
        }
        if let activeOpt = store.activeDepotOption(for: activeSite) {
            selectedDepotOptionId = activeOpt.id
            return activeOpt
        }
        let fallback = options.first(where: { $0.isActive }) ?? options.first
        if let id = fallback?.id {
            selectedDepotOptionId = id
        }
        return fallback
    }

    private func sourcesBelongingToSelectedDepot() -> [WorkSourceRef] {
        guard let option = resolvedSelectedDepotOption() else {
            if aggregatedSources.isEmpty {
                let identity = WorkAggregationService.extractIdentity(from: video)
                return [WorkSourceRef(site: activeSite, video: video, identity: identity)]
            }
            return aggregatedSources
        }

        let depotSites = store.sitesInDepotOption(option)
        let depotSiteKeys = Set(depotSites.map(\.key))
        let depotRawKeys = Set(depotSites.map(\.rawKey))

        var combined: [WorkSourceRef] = []
        var seenIds = Set<String>()
        if let pooled = depotSourcePools[option.id] {
            for ref in pooled where seenIds.insert(ref.id).inserted {
                combined.append(ref)
            }
        }
        for ref in aggregatedSources where seenIds.insert(ref.id).inserted {
            combined.append(ref)
        }

        return combined.filter { ref in
            if !depotSiteKeys.isEmpty {
                if depotSiteKeys.contains(ref.site.key) { return true }
                if ref.site.subscriptionId == option.subscriptionId && depotRawKeys.contains(ref.site.rawKey) {
                    return true
                }
                return false
            }
            if option.depot != nil && !option.isActive {
                return depotSourcePools[option.id]?.contains(where: { $0.id == ref.id }) ?? false
            }
            return ref.site.subscriptionId == option.subscriptionId
        }
    }

    @discardableResult
    private func recordSourceIntoDepotPools(
        _ ref: WorkSourceRef,
        preferredDepotOptionId: String? = nil,
        insertAtFront: Bool
    ) -> Bool {
        var changed = false
        if !aggregatedSources.contains(where: { $0.id == ref.id }) {
            if insertAtFront {
                aggregatedSources.insert(ref, at: 0)
            } else {
                aggregatedSources.append(ref)
            }
            changed = true
        }
        let targetDepotId: String? = {
            if let preferred = preferredDepotOptionId, !preferred.isEmpty {
                return preferred
            }
            if let matchedOpt = store.activeDepotOption(for: ref.site) {
                return matchedOpt.id
            }
            if !selectedDepotOptionId.isEmpty {
                return selectedDepotOptionId
            }
            return nil
        }()
        if let depotId = targetDepotId, !depotId.isEmpty {
            var pool = depotSourcePools[depotId] ?? []
            if !pool.contains(where: { $0.id == ref.id }) {
                if insertAtFront {
                    pool.insert(ref, at: 0)
                } else {
                    pool.append(ref)
                }
                depotSourcePools[depotId] = pool
                changed = true
            }
        }
        return changed
    }

    private func selectDepotOption(_ option: AppStateStore.SelectableDepotOption) {
        MarcoHaptics.selection()
        selectedDepotOptionId = option.id
        depotSwitchTask?.cancel()
        depotSearchTask?.cancel()
        aggregationTask?.cancel()

        let cachedSites = store.sitesInDepotOption(option)
        let existingSources = sourcesBelongingToSelectedDepot()
        isSwitchingDepot = cachedSites.isEmpty && !option.isActive
        if existingSources.isEmpty && !store.isSimulatorDemoMode {
            isDiscoveringSources = true
        }
        refreshRouteControlCard()

        let storeRef = store
        depotSwitchTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let depotSites = try await marcoWithHardTimeout(
                    seconds: 6.5,
                    timeoutError: MarcoError.networkFailure("切换仓库超时（6.5s），请稍后重试或检查网络。")
                ) {
                    try await storeRef.activateDepotOption(option)
                }
                guard !Task.isCancelled else { return }
                await MainActor.run { [weak self] in
                    guard let self = self, self.selectedDepotOptionId == option.id else { return }
                    self.isSwitchingDepot = false
                    let currentInDepot = self.sourcesBelongingToSelectedDepot()
                    if !currentInDepot.isEmpty {
                        self.depotSourcePools[option.id] = currentInDepot
                    }
                    self.refreshRouteControlCard()

                    if self.store.isSimulatorDemoMode {
                        self.isDiscoveringSources = false
                        if let firstHit = currentInDepot.first,
                           !currentInDepot.contains(where: { $0.id == self.activeSourceId })
                        {
                            self.switchToSource(firstHit)
                        } else {
                            self.refreshRouteControlCard()
                        }
                        return
                    }

                    if currentInDepot.isEmpty || !self.searchedDepotOptionIds.contains(option.id) {
                        self.searchSourcesInDepot(option: option, depotSites: depotSites)
                    } else {
                        self.isDiscoveringSources = false
                        if let best = currentInDepot.first,
                           !currentInDepot.contains(where: { $0.id == self.activeSourceId })
                        {
                            self.switchToSource(best)
                        } else {
                            self.refreshRouteControlCard()
                        }
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run { [weak self] in
                    guard let self = self else { return }
                    self.isSwitchingDepot = false
                    self.isDiscoveringSources = false
                    self.refreshRouteControlCard()
                    self.showAlert(title: "切换仓库失败", message: error.localizedDescription)
                }
            }
        }
    }

    private func searchSourcesInDepot(
        option: AppStateStore.SelectableDepotOption,
        depotSites: [CmsSite]
    ) {
        let query = CspBridge.searchTitleForVideo(effectiveVideoForDisplay)
        guard !query.isEmpty else {
            isDiscoveringSources = false
            refreshRouteControlCard()
            return
        }

        let targetIdentity = WorkAggregationService.extractIdentity(from: effectiveVideoForDisplay)
        let baseVideo = effectiveVideoForDisplay
        let existingKeysInDepot = Set((depotSourcePools[option.id] ?? []).map(\.siteIdentityKey))

        let searchableSites = depotSites.filter { site in
            site.supported
                && site.searchable
                && !site.isBannerNoticeSite
                && !site.isPickerHiddenUtilitySite
                && !site.isDoubanSearchUtilitySite
                && !CuratedDiscoveryService.isCuratedSite(site)
                && (store.isPrivacySpaceUnlocked || !site.isEffectivelyPrivate)
                && !existingKeysInDepot.contains("\(site.subscriptionId):\(site.key)")
        }

        guard !searchableSites.isEmpty else {
            searchedDepotOptionIds.insert(option.id)
            isDiscoveringSources = false
            refreshRouteControlCard()
            return
        }

        isDiscoveringSources = true
        refreshRouteControlCard()

        let cappedSites = Array(searchableSites.prefix(18))
        let cmsClient = store.cmsClient
        let storage = store.storage
        let targetDepotId = option.id

        depotSearchTask?.cancel()
        depotSearchTask = Task { [weak self] in
            var hasAutoSelectedInDepot = false
            await withTaskGroup(of: (sameWork: [WorkSourceRef], seasons: [DetailSiblingSeasonItem]).self) { group in
                var nextIdx = 0
                let maxConcurrent = 6

                func enqueue() {
                    guard nextIdx < cappedSites.count else { return }
                    let site = cappedSites[nextIdx]
                    nextIdx += 1
                    group.addTask {
                        guard let hits = await Self.searchSiteWithTimeout(
                            site: site,
                            keyword: query,
                            timeoutSeconds: 3.5,
                            cmsClient: cmsClient,
                            storage: storage
                        ) else {
                            return ([], [])
                        }
                        var refs: [WorkSourceRef] = []
                        var seasons: [DetailSiblingSeasonItem] = []
                        for hit in hits {
                            let candId = WorkAggregationService.extractIdentity(from: hit)
                            if WorkAggregationService.isSameWorkIdentity(targetIdentity, candId) {
                                refs.append(WorkSourceRef(site: site, video: hit, identity: candId))
                            } else if let seasonMatch = WorkAggregationService.isSameFranchiseSeasonCandidate(base: baseVideo, candidate: hit),
                                      let sNum = seasonMatch.seasonNumber
                            {
                                seasons.append(DetailSiblingSeasonItem(seasonNumber: sNum, label: seasonMatch.label, site: site, video: hit))
                            }
                        }
                        return (refs, seasons)
                    }
                }

                for _ in 0..<min(maxConcurrent, cappedSites.count) { enqueue() }

                for await batch in group {
                    if Task.isCancelled { break }
                    if !batch.sameWork.isEmpty || !batch.seasons.isEmpty {
                        let shouldAutoSelect = !hasAutoSelectedInDepot
                        let didAutoSelect: Bool = await MainActor.run { [weak self] in
                            guard let self = self, self.selectedDepotOptionId == targetDepotId else { return false }
                            var firstNewHit: WorkSourceRef?
                            for ref in batch.sameWork {
                                if self.recordSourceIntoDepotPools(ref, preferredDepotOptionId: targetDepotId, insertAtFront: false),
                                   firstNewHit == nil
                                {
                                    firstNewHit = ref
                                }
                            }
                            var changedSeasons = false
                            for s in batch.seasons where !self.siblingSeasons.contains(where: { $0.seasonNumber == s.seasonNumber }) {
                                self.siblingSeasons.append(s)
                                changedSeasons = true
                            }
                            if changedSeasons {
                                self.siblingSeasons.sort { $0.seasonNumber < $1.seasonNumber }
                                self.rebuildMultiSeasonBar()
                            }

                            let currentDepotSources = self.sourcesBelongingToSelectedDepot()
                            let activeBelongsToDepot = currentDepotSources.contains(where: { $0.id == self.activeSourceId })
                            if shouldAutoSelect, !activeBelongsToDepot, let bestHit = firstNewHit ?? currentDepotSources.first {
                                self.switchToSource(bestHit)
                                return true
                            } else {
                                self.refreshRouteControlCard()
                                return false
                            }
                        }
                        if didAutoSelect {
                            hasAutoSelectedInDepot = true
                        }
                    }
                    enqueue()
                }
            }

            await MainActor.run { [weak self] in
                guard let self = self else { return }
                if !Task.isCancelled {
                    self.searchedDepotOptionIds.insert(targetDepotId)
                }
                if self.selectedDepotOptionId == targetDepotId {
                    self.isDiscoveringSources = false
                    self.refreshRouteControlCard()
                }
            }
        }
    }

    private nonisolated static func searchSiteWithTimeout(
        site: CmsSite,
        keyword: String,
        timeoutSeconds: Double,
        cmsClient: CmsClient,
        storage: IOSStorageManager
    ) async -> [CmsVideo]? {
        try? await marcoWithHardTimeout(
            seconds: max(0.5, timeoutSeconds),
            timeoutError: URLError(.timedOut)
        ) {
            try await cmsClient.search(site: site, keyword: keyword, page: 1, storage: storage)
        }
    }

    private func switchQuickDepot(_ depot: CmsDepot, in subscription: SubscriptionEntry) {
        if let matched = store.allSelectableDepotOptions().first(where: {
            $0.subscriptionId == subscription.id
                && ($0.depot?.url == depot.url || $0.depot?.name == depot.name)
        }) {
            selectDepotOption(matched)
            return
        }
        guard !isSwitchingDepot else { return }
        MarcoHaptics.selection()
        isSwitchingDepot = true
        refreshRouteControlCard()

        let storeRef = store
        depotSwitchTask?.cancel()
        depotSwitchTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                _ = try await marcoWithHardTimeout(
                    seconds: 6.5,
                    timeoutError: MarcoError.networkFailure("切换仓库超时（6.5s），请稍后重试或检查网络。")
                ) {
                    try await storeRef.switchDepot(depot, for: subscription)
                }
                await MainActor.run { [weak self] in
                    guard let self = self else { return }
                    self.isSwitchingDepot = false
                    self.handleMultiDepotUpdated()
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self = self else { return }
                    self.isSwitchingDepot = false
                    self.refreshRouteControlCard()
                    self.showAlert(title: "切换仓库失败", message: error.localizedDescription)
                }
            }
        }
    }

    private func handleMultiDepotUpdated() {
        if let opt = store.activeDepotOption(for: activeSite) ?? store.allSelectableDepotOptions().first(where: { $0.isActive }) {
            selectedDepotOptionId = opt.id
        }
        refreshRouteControlCard()
        if !isLiveRoomDetail && !store.isSimulatorDemoMode {
            discoverAdditionalCrossSiteSourcesInBackground()
        }
    }

    private func switchToSource(_ ref: WorkSourceRef) {
        MarcoHaptics.selection()
        let cachedDetail = sourceDetailCache[ref.id]
        let nextVideo = cachedDetail ?? ref.video
        let hasReadyLines = !nextVideo.lines.isEmpty

        if ref.id == activeSourceId {
            if !hasReadyLines {
                isLoadingSelectedSourceLines = true
                loadingSourceName = ref.sourceLabel
                refreshRouteControlCard()
                fetchDetailForCurrentSite()
            } else {
                isLoadingSelectedSourceLines = false
                loadingSourceName = nil
                refreshRouteControlCard()
            }
            return
        }

        if nextVideo.poster != video.poster {
            initialPosterImage = nil
            currentPosterImage = nil
        }
        activeSourceId = ref.id
        activeSite = ref.site
        video = nextVideo
        isLoadingSelectedSourceLines = !hasReadyLines
        loadingSourceName = hasReadyLines ? nil : ref.sourceLabel
        selectedLineIndex = 0
        selectedPage = 0
        focusedVisibleIndex = 0
        initialStartPositionMs = 0
        loadScrapeOverrides()
        applyLineSortingAndScrape()
        renderAllSections()
        fetchDetailForCurrentSite()
    }

    private func switchToSiblingSeason(_ item: DetailSiblingSeasonItem) {
        guard !(item.video.id == video.id && item.site.key == activeSite.key) else { return }
        MarcoHaptics.selection()
        if item.video.poster != video.poster {
            initialPosterImage = nil
            currentPosterImage = nil
        }
        activeSite = item.site
        video = item.video
        let ref = WorkSourceRef(site: item.site, video: item.video, identity: WorkAggregationService.extractIdentity(from: item.video))
        activeSourceId = ref.id
        _ = recordSourceIntoDepotPools(ref, insertAtFront: true)
        isLoadingSelectedSourceLines = item.video.lines.isEmpty
        loadingSourceName = item.video.lines.isEmpty ? ref.sourceLabel : nil
        selectedLineIndex = 0
        selectedPage = 0
        focusedVisibleIndex = 0
        initialStartPositionMs = 0
        episodeMetaByNumber.removeAll()
        loadScrapeOverrides()
        applyLineSortingAndScrape()
        renderAllSections()
        fetchDetailForCurrentSite()
    }

    private func selectLine(at index: Int) {
        guard index >= 0 && index < video.lines.count else { return }
        MarcoHaptics.selection()
        selectedLineIndex = index
        selectedPage = 0
        focusedVisibleIndex = 0
        rebuildEpisodeOrderingForCurrentLine()
        refreshRouteControlCard()
        updateNoticeBanner()
        rebuildMultiSeasonBar()
        renderEpisodesSection()
        renderCompactHeader()
        autoStartMiniPlayerIfReady(startPositionMs: sharedPlaybackSession.currentPositionMs)
    }

    @objc private func handleToggleEpisodeSort() {
        MarcoHaptics.selection()
        isDescending.toggle()
        store.storage.updatePreferences { $0.episodesDescending = isDescending }
        selectedPage = 0
        focusedVisibleIndex = 0
        rebuildEpisodeOrderingForCurrentLine()
        renderEpisodesSection()
        renderCompactHeader()
    }

    @objc private func handleToggleFavorite() {
        MarcoHaptics.light()
        if let iv = favoriteButton.imageView {
            MarcoSymbols.bounce(iv)
        }
        let nowFav = store.storage.toggleFavorite(
            site: activeSite.key,
            video: effectiveVideoForDisplay,
            isPrivateSpace: activeSite.isEffectivelyPrivate
        )
        if activeSite.isEffectivelyPrivate {
            NotificationCenter.default.post(name: .marcoStateDidChange, object: store)
        } else {
            store.notifyMutatedPublicData()
        }
        renderCompactHeader()

        if let window = view.window {
            FavoritePostcardFlightOverlay.play(
                in: window,
                video: effectiveVideoForDisplay,
                posterImage: currentPosterImage ?? miniStagePosterView.image,
                isFavorite: nowFav
            )
        }
    }

    private func handleOpenDrivePrioritySheet() {
        MarcoHaptics.selection()
        IOSDrivePrioritySheetViewController.presentSheet(from: self, store: store) { [weak self] in
            guard let self = self else { return }
            self.applyLineSortingAndScrape()
            self.renderAllSections()
        }
    }

    @objc private func handleOpenScrapeSheet() {
        MarcoHaptics.selection()
        let activeLine = currentActiveLine
        SeriesScrapeSheetViewController.presentSheet(
            from: self,
            store: store,
            site: activeSite,
            video: video,
            lineName: activeLine?.name ?? "",
            episodes: activeLine?.episodes ?? []
        ) { [weak self] in
            guard let self = self else { return }
            self.loadScrapeOverrides()
            self.episodeMetaByNumber.removeAll()
            self.rebuildEpisodeOrderingForCurrentLine()
            self.renderAllSections()
            self.triggerAsyncEpisodeMetadataEnrichment()
        }
    }

    @objc private func handleOpenDownloadPicker() {
        MarcoHaptics.selection()
        if activeSite.isEffectivelyPrivate {
            showAlert(title: "隐私保护", message: DownloadManager.privacyBlockedMessage)
            return
        }
        guard let line = currentActiveLine, !line.episodes.isEmpty else {
            showAlert(title: "暂无可离线剧集", message: "当前片源暂未返回可供离线缓存的分集线路。")
            return
        }
        let picker = EpisodeDownloadPickerViewController(
            videoTitle: effectiveDisplayTitle,
            lineName: line.name,
            episodes: line.episodes
        ) { [weak self] indices in
            self?.enqueueDownloadEpisodes(indices: indices, in: line)
        }
        let options = MarcoModalOptions(
            detents: [.medium, .large],
            preferredFormSheetSize: CGSize(width: 480, height: 580),
            wrapInNavigationController: true
        )
        MarcoModalPresenter.present(picker, from: self, options: options)
    }

    private func enqueueDownloadEpisodes(indices: [Int], in line: CmsLine) {
        let validIndices = indices.filter { $0 >= 0 && $0 < line.episodes.count }
        guard !validIndices.isEmpty else { return }

        let targetVideo = effectiveVideoForDisplay
        let targetSite = activeSite
        let tasks: [DownloadTask] = validIndices.map { epIdx in
            let ep = line.episodes[epIdx]
            return DownloadTask(
                id: "\(targetSite.key)_\(targetVideo.id)_\(line.id)_\(epIdx)",
                siteKey: targetSite.key,
                siteName: targetSite.name,
                siteApi: targetSite.api,
                siteType: targetSite.type,
                videoId: targetVideo.id,
                title: targetVideo.title,
                poster: targetVideo.poster,
                lineName: line.name,
                episodeName: ep.name,
                episodeIndex: epIdx,
                sourceUrl: ep.url,
                headers: ep.headers,
                sourceSite: targetSite,
                isPrivate: targetSite.isEffectivelyPrivate,
                subscriptionId: targetSite.subscriptionId
            )
        }

        let downloadManager = store.downloadManager
        Task { [weak self] in
            var queuedCount = 0
            for task in tasks {
                let res = await downloadManager.enqueue(task)
                if res.status != .failed { queuedCount += 1 }
            }
            await MainActor.run { [weak self] in
                guard let self = self else { return }
                let msg = queuedCount == 1
                    ? "《\(targetVideo.title)》\(line.episodes[validIndices[0]].name) 已加入片库离线下载队列。"
                    : "《\(targetVideo.title)》共 \(queuedCount) 集已加入片库离线下载队列。"
                self.showAlert(title: "已加入离线缓存", message: msg)
            }
        }
    }

    @objc private func handleOpenConfigCenter() {
        MarcoHaptics.selection()
        ConfigCenterViewController.presentSheet(from: self, store: store)
    }

    private func handleActorSelected(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let custom = onActorSearch {
            custom(trimmed)
        } else if let coordinator = marcoRootCoordinator {
            coordinator.openSearch(withQuery: trimmed)
        } else {
            let searchVC = SearchViewController(store: store, initialQuery: trimmed)
            navigationController?.pushViewController(searchVC, animated: true)
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好的", style: .default))
        present(alert, animated: true)
    }

    // MARK: - Dual-Row Linked Episodes UICollectionViewDataSource & Delegate

    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        currentPageEpisodeIndices.count
    }

    public func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        let pageIndices = currentPageEpisodeIndices
        guard let line = currentActiveLine, indexPath.item < pageIndices.count else {
            return UICollectionViewCell()
        }
        let origIdx = pageIndices[indexPath.item]
        let ep = line.episodes[origIdx]
        let scraped = scrapedLineResult.infoForOriginalIndex(origIdx)
        let hist = matchingWatchHistory()
        let isWatched = hist?.index == origIdx
        let isFocused = indexPath.item == focusedVisibleIndex

        if collectionView === pillsCollectionView {
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: EpisodeIndexPillCell.reuseIdentifier,
                for: indexPath
            ) as! EpisodeIndexPillCell
            let pillTitle: String
            if let num = scraped?.resolvedEpisodeNumber, num > 0 {
                pillTitle = "\(num)"
            } else {
                pillTitle = ep.name.count <= 6 ? ep.name : "\(origIdx + 1)"
            }
            cell.configure(text: pillTitle, isFocused: isFocused, isWatched: isWatched)
            return cell
        }

        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: EpisodeStillCardCell.reuseIdentifier,
            for: indexPath
        ) as! EpisodeStillCardCell
        let epNum = scraped?.resolvedEpisodeNumber ?? (origIdx + 1)
        let meta = episodeMetaByNumber[epNum]
        let fallbackStill: String? = (!fallbackStillUrls.isEmpty)
            ? fallbackStillUrls[(max(0, epNum - 1)) % fallbackStillUrls.count]
            : nil
        let progress: Double? = (hist?.index == origIdx) ? hist?.progressFraction : nil
        cell.configure(
            episode: ep,
            lineName: line.name,
            meta: meta,
            fallbackStillUrl: fallbackStill,
            seriesTitle: effectiveDisplayTitle,
            seriesBackdropFallbackUrl: resolvedSeriesBackdropFallbackUrl,
            headers: activeSite.headers,
            isFocused: isFocused,
            watchProgress: progress,
            isPrivate: activeSite.isEffectivelyPrivate || store.isPrivacySpaceUnlocked
        )
        return cell
    }

    public func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> CGSize {
        if collectionView === stillsCollectionView {
            return CGSize(width: 220, height: 212)
        }
        let pageIndices = currentPageEpisodeIndices
        guard let line = currentActiveLine, indexPath.item < pageIndices.count else {
            return CGSize(width: 48, height: 34)
        }
        let origIdx = pageIndices[indexPath.item]
        let scraped = scrapedLineResult.infoForOriginalIndex(origIdx)
        let text: String
        if let num = scraped?.resolvedEpisodeNumber, num > 0 {
            text = "\(num)"
        } else {
            let name = line.episodes[origIdx].name
            text = name.count <= 6 ? name : "\(origIdx + 1)"
        }
        let measured = (text as NSString).size(withAttributes: [
            .font: MarcoTypography.monospacedDigits(size: 13.5, weight: .semibold),
        ]).width
        return CGSize(width: max(46, ceil(measured) + 26), height: 34)
    }

    /// Single-tapping ANY episode pill or still card immediately switches playback seamlessly in the upper mini-player.
    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let pageIndices = currentPageEpisodeIndices
        guard indexPath.item < pageIndices.count else { return }
        let origIdx = pageIndices[indexPath.item]

        MarcoHaptics.selection()
        focusedVisibleIndex = indexPath.item
        pillsCollectionView.reloadData()
        stillsCollectionView.reloadData()
        if indexPath.item < stillsCollectionView.numberOfItems(inSection: 0) {
            stillsCollectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: true)
        }
        if indexPath.item < pillsCollectionView.numberOfItems(inSection: 0) {
            pillsCollectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: true)
        }
        renderCompactHeader()
        autoStartMiniPlayerIfReady(forceEpisodeIndex: origIdx, startPositionMs: 0)
    }

    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        syncPillFocusFromStillsScroll(scrollView)
    }

    public func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate {
            syncPillFocusFromStillsScroll(scrollView)
        }
    }

    private func syncPillFocusFromStillsScroll(_ targetScroll: UIScrollView) {
        guard targetScroll === stillsCollectionView else { return }
        let centerPoint = CGPoint(
            x: stillsCollectionView.contentOffset.x + stillsCollectionView.bounds.width * 0.35,
            y: stillsCollectionView.bounds.midY
        )
        guard let indexPath = stillsCollectionView.indexPathForItem(at: centerPoint),
              indexPath.item != focusedVisibleIndex,
              indexPath.item < currentPageEpisodeIndices.count
        else { return }
        focusedVisibleIndex = indexPath.item
        pillsCollectionView.reloadData()
        if indexPath.item < pillsCollectionView.numberOfItems(inSection: 0) {
            pillsCollectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: true)
        }
        renderCompactHeader()
        prewarmFocusedEpisode()
    }

    // MARK: - MarcoAvPlayerEngineDelegate

    public func avPlayerEngine(
        _ engine: MarcoAvPlayerEngine,
        onPositionUpdate positionMs: Int64,
        durationMs: Int64,
        bufferedMs: Int64
    ) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .avplayer else { return }
        sharedPlaybackSession.currentPositionMs = positionMs
        if durationMs > 0 { sharedPlaybackSession.currentDurationMs = durationMs }
        sharedPlaybackSession.currentBufferedMs = bufferedMs
        sharedPlaybackSession.reportEmbyProgress(positionMs: positionMs, isPaused: !isMiniPlaying)
        if positionMs > 0 && miniStagePosterView.alpha > 0.01 {
            UIView.animate(withDuration: 0.22) {
                self.miniStagePosterView.alpha = 0.0
            }
        }
    }

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onBufferingChanged isBuffering: Bool) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .avplayer else { return }
        sharedPlaybackSession.isBuffering = isBuffering
        if isBuffering {
            miniLoadingSpinner.startAnimating()
        } else {
            miniLoadingSpinner.stopAnimating()
            if miniStagePosterView.alpha > 0.01 {
                UIView.animate(withDuration: 0.22) {
                    self.miniStagePosterView.alpha = 0.0
                }
            }
        }
    }

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onPlaybackStateChanged state: MarcoAvPlayerState) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .avplayer else { return }
        let wasPlaying = isMiniPlaying
        isMiniPlaying = state.isPlaying
        sharedPlaybackSession.isPlaying = state.isPlaying
        sharedPlaybackSession.isBuffering = state.isBuffering
        if wasPlaying != state.isPlaying {
            sharedPlaybackSession.reportEmbyProgress(
                positionMs: sharedPlaybackSession.currentPositionMs,
                isPaused: !state.isPlaying,
                eventName: state.isPlaying ? "Unpause" : "Pause",
                force: true
            )
        }
        if state.videoSize.width > 1 && state.videoSize.height > 1 {
            sharedPlaybackSession.naturalVideoSize = state.videoSize
        }
        if state.trackSpec.width > 0 || state.trackSpec.height > 0 {
            sharedPlaybackSession.activeTrackSpec = state.trackSpec
        }
        if state.isPlaying && miniStagePosterView.alpha > 0.01 {
            UIView.animate(withDuration: 0.22) {
                self.miniStagePosterView.alpha = 0.0
            }
        }
        updateMiniStatusForActiveTier()
        refreshMiniPlayerOverlayUI()
    }

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onTrackSpecUpdated spec: MediaTrackSpec) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .avplayer else { return }
        sharedPlaybackSession.activeTrackSpec = spec
        _ = sharedPlaybackSession.refreshNaturalVideoSize()
        updateMiniStatusForActiveTier()
    }

    public func avPlayerEngine(
        _ engine: MarcoAvPlayerEngine,
        onTracksUpdated audioTracks: [MarcoMediaTrack],
        subtitleTracks: [MarcoMediaTrack]
    ) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .avplayer else { return }
        sharedPlaybackSession.audioTracks = audioTracks
        sharedPlaybackSession.subtitleTracks = subtitleTracks
    }

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onSubtitleCue lines: [String], hasNativeSamples: Bool) {}

    public func avPlayerEngine(
        _ engine: MarcoAvPlayerEngine,
        onPipStateChanged isActive: Bool,
        isPossible: Bool,
        phase: String,
        error: String?
    ) {}

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onAirPlayChanged isActive: Bool, deviceName: String) {}

    public func avPlayerEngineDidComplete(_ engine: MarcoAvPlayerEngine) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .avplayer else { return }
        isMiniPlaying = false
        sharedPlaybackSession.isPlaying = false
        sharedPlaybackSession.isBuffering = false
        sharedPlaybackSession.stopEmbyReporter(positionMs: sharedPlaybackSession.currentDurationMs > 0 ? sharedPlaybackSession.currentDurationMs : sharedPlaybackSession.currentPositionMs)
        updateMiniStatusForActiveTier()
        refreshMiniPlayerOverlayUI()
    }

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onFallbackToMpv positionMs: Int64, reason: String) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .avplayer else { return }
        escalateMiniPlayerSilently(positionMs: positionMs, failureReason: reason)
    }

    // MARK: - MarcoMpvMetalViewDelegate

    public func mpvMetalView(
        _ view: MarcoMpvMetalView,
        onPositionUpdate positionMs: Int64,
        durationMs: Int64,
        bufferedMs: Int64
    ) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .mpv else { return }
        sharedPlaybackSession.currentPositionMs = positionMs
        if durationMs > 0 { sharedPlaybackSession.currentDurationMs = durationMs }
        sharedPlaybackSession.currentBufferedMs = bufferedMs
        sharedPlaybackSession.reportEmbyProgress(positionMs: positionMs, isPaused: !isMiniPlaying)
        if positionMs > 0 && miniStagePosterView.alpha > 0.01 {
            UIView.animate(withDuration: 0.22) {
                self.miniStagePosterView.alpha = 0.0
            }
        }
    }

    public func mpvMetalView(_ view: MarcoMpvMetalView, onBufferingChanged isBuffering: Bool) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .mpv else { return }
        sharedPlaybackSession.isBuffering = isBuffering
        if isBuffering {
            miniLoadingSpinner.startAnimating()
        } else {
            miniLoadingSpinner.stopAnimating()
            if miniStagePosterView.alpha > 0.01 {
                UIView.animate(withDuration: 0.22) {
                    self.miniStagePosterView.alpha = 0.0
                }
            }
        }
    }

    public func mpvMetalView(
        _ view: MarcoMpvMetalView,
        onPlaybackStateChanged isPlaying: Bool,
        isBuffering: Bool,
        rate: Float
    ) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .mpv else { return }
        let wasPlaying = isMiniPlaying
        isMiniPlaying = isPlaying
        sharedPlaybackSession.isPlaying = isPlaying
        sharedPlaybackSession.isBuffering = isBuffering
        if wasPlaying != isPlaying {
            sharedPlaybackSession.reportEmbyProgress(
                positionMs: sharedPlaybackSession.currentPositionMs,
                isPaused: !isPlaying,
                eventName: isPlaying ? "Unpause" : "Pause",
                force: true
            )
        }
        if isPlaying && miniStagePosterView.alpha > 0.01 {
            UIView.animate(withDuration: 0.22) {
                self.miniStagePosterView.alpha = 0.0
            }
        }
        updateMiniStatusForActiveTier()
        refreshMiniPlayerOverlayUI()
    }

    public func mpvMetalView(_ view: MarcoMpvMetalView, onTracksUpdated snapshot: MarcoMpvTracksSnapshot) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .mpv else { return }
        sharedPlaybackSession.audioTracks = snapshot.audioTracks
        sharedPlaybackSession.subtitleTracks = snapshot.subtitleTracks
    }

    public func mpvMetalView(_ view: MarcoMpvMetalView, onVideoSizeChanged size: CGSize) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .mpv else { return }
        if size.width > 1 && size.height > 1 {
            sharedPlaybackSession.naturalVideoSize = size
        }
    }

    public func mpvMetalView(_ view: MarcoMpvMetalView, onTrackSpecUpdated spec: MediaTrackSpec) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .mpv else { return }
        sharedPlaybackSession.activeTrackSpec = spec
        _ = sharedPlaybackSession.refreshNaturalVideoSize()
        updateMiniStatusForActiveTier()
    }

    public func mpvMetalViewDidComplete(_ view: MarcoMpvMetalView) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .mpv else { return }
        isMiniPlaying = false
        sharedPlaybackSession.isPlaying = false
        sharedPlaybackSession.isBuffering = false
        updateMiniStatusForActiveTier()
        refreshMiniPlayerOverlayUI()
    }

    public func mpvMetalView(_ view: MarcoMpvMetalView, onError message: String) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .mpv else { return }
        escalateMiniPlayerSilently(positionMs: sharedPlaybackSession.currentPositionMs)
    }

    public func mpvMetalView(_ view: MarcoMpvMetalView, onUnavailable reason: String) {
        guard !isSessionHandedOffToFullscreen else { return }
        if let url = sharedPlaybackSession.currentResolvedURL {
            let plan = AdaptivePlaybackAutoTuner.buildPlan(
                preferredMode: .avplayer,
                stream: StreamFeatureProfile(url: url.absoluteString, isLive: isLiveRoomDetail),
                hardware: DeviceHardwareProfile.current(maxPotentialEdrHeadroom: MarcoAvPlayerEngine.potentialEdrHeadroom()),
                mpvAvailable: false
            )
            startMiniEnginePlayback(
                tier: .avPlayerHardware,
                plan: plan,
                url: url,
                headers: sharedPlaybackSession.currentResolvedHeaders,
                startPositionMs: sharedPlaybackSession.currentPositionMs,
                isLive: isLiveRoomDetail,
                title: effectiveDisplayTitle,
                subtitle: focusedEpisode()?.name ?? ""
            )
        }
    }
}

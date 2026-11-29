// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Full-Bleed Cinema Detail, Cross-Site Aggregation, Two-Tier Source/Line Switcher,
// Multi-Season Bar, Dual-Row Linked Episode Selector & Cast Strip

import MarcoIOSCore
import UIKit

// MARK: - Compact Episode Index Pill Cell (Row 1)

private final class EpisodeIndexPillCell: UICollectionViewCell {
    static let reuseIdentifier = "EpisodeIndexPillCell"

    private let pillView = UIView()
    private let label = UILabel()
    private let watchedDot = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        pillView.translatesAutoresizingMaskIntoConstraints = false
        pillView.applyContinuousCorners(12)
        contentView.addSubview(pillView)

        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = MarcoTypography.monospacedDigits(size: 13.5, weight: .semibold, textStyle: .footnote)
        label.textAlignment = .center
        label.lineBreakMode = .byTruncatingTail
        pillView.addSubview(label)

        watchedDot.translatesAutoresizingMaskIntoConstraints = false
        watchedDot.layer.cornerRadius = 2.5
        watchedDot.backgroundColor = MarcoColors.ratingGold
        watchedDot.isHidden = true
        pillView.addSubview(watchedDot)

        NSLayoutConstraint.activate([
            pillView.topAnchor.constraint(equalTo: contentView.topAnchor),
            pillView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            pillView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            pillView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            label.centerYAnchor.constraint(equalTo: pillView.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: pillView.leadingAnchor, constant: 10),
            label.trailingAnchor.constraint(equalTo: pillView.trailingAnchor, constant: -10),

            watchedDot.topAnchor.constraint(equalTo: pillView.topAnchor, constant: 5),
            watchedDot.trailingAnchor.constraint(equalTo: pillView.trailingAnchor, constant: -5),
            watchedDot.widthAnchor.constraint(equalToConstant: 5),
            watchedDot.heightAnchor.constraint(equalToConstant: 5),
        ])
    }

    func configure(text: String, isFocused: Bool, isWatched: Bool) {
        label.text = text
        watchedDot.isHidden = !isWatched
        if isFocused {
            pillView.backgroundColor = MarcoColors.accentTint
            label.textColor = .white
            pillView.layer.borderWidth = 0
        } else {
            pillView.backgroundColor = MarcoColors.cardSurface
            label.textColor = isWatched ? MarcoColors.accentTint : MarcoColors.primaryText
            pillView.applyHairlineBorder(color: isWatched ? MarcoColors.accentTint.withAlphaComponent(0.42) : MarcoColors.hairlineBorder)
        }
    }
}

// MARK: - Rich 16:9 Episode Still Card Cell (Row 2, 220pt wide)

private final class EpisodeStillCardCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "EpisodeStillCardCell"

    private let card = UIView()
    private let stillView = UIImageView()
    private let techBadgeLabel = UILabel()
    private let progressTrack = UIView()
    private let progressFill = UIView()
    private var progressWidthConstraint: NSLayoutConstraint?
    private let titleLabel = UILabel()
    private let metaLabel = UILabel()
    private let overviewLabel = UILabel()
    private var imageToken: PosterImageLoadToken?
    private var configuredEpisodeKey: String = ""

    var hasVisibleStillImage: Bool {
        guard let img = stillView.image else { return false }
        return img.size.width > 0 && img.size.height > 0
    }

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
        card.applyContinuousCorners(MarcoRadii.card)
        card.applyHairlineBorder()
        contentView.addSubview(card)

        stillView.translatesAutoresizingMaskIntoConstraints = false
        stillView.contentMode = .scaleAspectFill
        stillView.clipsToBounds = true
        stillView.backgroundColor = MarcoColors.posterPlaceholderBase
        card.addSubview(stillView)

        techBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        techBadgeLabel.font = MarcoTypography.badge
        techBadgeLabel.textColor = .white
        techBadgeLabel.backgroundColor = UIColor.black.withAlphaComponent(0.64)
        techBadgeLabel.applyContinuousCorners(6)
        techBadgeLabel.isHidden = true
        stillView.addSubview(techBadgeLabel)

        progressTrack.translatesAutoresizingMaskIntoConstraints = false
        progressTrack.backgroundColor = UIColor.white.withAlphaComponent(0.28)
        progressTrack.applyContinuousCorners(1.5)
        progressTrack.isHidden = true
        stillView.addSubview(progressTrack)

        progressFill.translatesAutoresizingMaskIntoConstraints = false
        progressFill.backgroundColor = MarcoColors.accentTint
        progressFill.applyContinuousCorners(1.5)
        progressTrack.addSubview(progressFill)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = MarcoTypography.cardTitle
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        card.addSubview(titleLabel)

        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        metaLabel.font = MarcoTypography.caption
        metaLabel.textColor = MarcoColors.tertiaryText
        metaLabel.numberOfLines = 1
        metaLabel.lineBreakMode = .byTruncatingTail
        card.addSubview(metaLabel)

        overviewLabel.translatesAutoresizingMaskIntoConstraints = false
        overviewLabel.font = MarcoTypography.cardSubtitle
        overviewLabel.textColor = MarcoColors.secondaryText
        overviewLabel.numberOfLines = 2
        overviewLabel.lineBreakMode = .byTruncatingTail
        card.addSubview(overviewLabel)

        let pw = progressFill.widthAnchor.constraint(equalTo: progressTrack.widthAnchor, multiplier: 0.01)
        progressWidthConstraint = pw

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            stillView.topAnchor.constraint(equalTo: card.topAnchor),
            stillView.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            stillView.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            stillView.heightAnchor.constraint(equalToConstant: 124),

            techBadgeLabel.topAnchor.constraint(equalTo: stillView.topAnchor, constant: 8),
            techBadgeLabel.trailingAnchor.constraint(equalTo: stillView.trailingAnchor, constant: -8),
            techBadgeLabel.heightAnchor.constraint(equalToConstant: 20),

            progressTrack.leadingAnchor.constraint(equalTo: stillView.leadingAnchor, constant: 8),
            progressTrack.trailingAnchor.constraint(equalTo: stillView.trailingAnchor, constant: -8),
            progressTrack.bottomAnchor.constraint(equalTo: stillView.bottomAnchor, constant: -7),
            progressTrack.heightAnchor.constraint(equalToConstant: 3),

            progressFill.topAnchor.constraint(equalTo: progressTrack.topAnchor),
            progressFill.leadingAnchor.constraint(equalTo: progressTrack.leadingAnchor),
            progressFill.bottomAnchor.constraint(equalTo: progressTrack.bottomAnchor),
            pw,

            titleLabel.topAnchor.constraint(equalTo: stillView.bottomAnchor, constant: 9),
            titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 11),
            titleLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -11),

            metaLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            metaLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            metaLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),

            overviewLabel.topAnchor.constraint(equalTo: metaLabel.bottomAnchor, constant: 4),
            overviewLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            overviewLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            overviewLabel.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -9),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        configuredEpisodeKey = ""
        stillView.image = nil
        progressTrack.isHidden = true
    }

    func configure(
        episode: CmsEpisode,
        lineName: String,
        meta: EpisodeRichMetadata?,
        fallbackStillUrl: String?,
        seriesTitle: String,
        seriesBackdropFallbackUrl: String,
        headers: [String: String] = [:],
        isFocused: Bool,
        watchProgress: Double?,
        isPrivate: Bool
    ) {
        let parsed = EpisodeScraperService.parseEpisodeBadges(
            name: episode.name,
            url: episode.url,
            lineName: lineName
        )

        let richTitle = meta?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !richTitle.isEmpty && richTitle != episode.name {
            titleLabel.text = "\(episode.name) · \(richTitle)"
        } else {
            titleLabel.text = episode.name
        }
        titleLabel.textColor = isFocused ? MarcoColors.accentTint : MarcoColors.primaryText

        card.applyHairlineBorder(
            color: isFocused ? MarcoColors.accentTint.withAlphaComponent(0.78) : MarcoColors.hairlineBorder,
            width: isFocused ? 1.35 : nil
        )

        var metaBits: [String] = []
        if let mins = meta?.runtimeMinutes, mins > 0 { metaBits.append("\(mins) 分钟") }
        if let air = meta?.airDate, !air.isEmpty { metaBits.append(air) }
        if metaBits.isEmpty { metaBits.append(lineName) }
        metaLabel.text = metaBits.joined(separator: " · ")

        if let ov = meta?.overview.trimmingCharacters(in: .whitespacesAndNewlines), !ov.isEmpty {
            overviewLabel.text = ov
        } else {
            overviewLabel.text = "点击立即播放本集 · \(lineName)"
        }

        let techTags = [parsed.resolution, parsed.hdrBadge, parsed.audioBadge].filter { !$0.isEmpty }
        if !techTags.isEmpty {
            techBadgeLabel.text = "  \(techTags.joined(separator: " · "))  "
            techBadgeLabel.isHidden = false
        } else {
            techBadgeLabel.isHidden = true
        }

        if let prog = watchProgress, prog > 0.01 {
            let clamped = CGFloat(min(max(prog, 0.03), 1.0))
            progressTrack.isHidden = false
            progressWidthConstraint?.isActive = false
            let next = progressFill.widthAnchor.constraint(equalTo: progressTrack.widthAnchor, multiplier: clamped)
            next.isActive = true
            progressWidthConstraint = next
        } else {
            progressTrack.isHidden = true
        }

        imageToken?.cancel()
        imageToken = nil

        let episodeKey = "\(seriesTitle)|\(lineName)|\(episode.name)|\(episode.url)"
        configuredEpisodeKey = episodeKey
        let loaderTitle = "\(seriesTitle) \(episode.name)".trimmingCharacters(in: .whitespacesAndNewlines)

        // Priority: 1. Real per-episode still -> 2. Official stills list -> 3. 16:9 series backdrop / poster
        var candidateUrls: [String] = []
        for raw in [meta?.stillUrl, fallbackStillUrl, seriesBackdropFallbackUrl] {
            if let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
               !trimmed.isEmpty,
               !candidateUrls.contains(trimmed)
            {
                candidateUrls.append(trimmed)
            }
        }

        if let firstUrl = candidateUrls.first,
           let cached = PosterImageLoader.shared.cachedImage(
               urlString: firstUrl,
               headers: headers,
               isPrivate: isPrivate,
               title: loaderTitle
           )
        {
            stillView.image = cached
            return
        }

        let placeholder = PosterImageLoader.makeStudioPlaceholder(
            title: episode.name,
            subtitle: seriesTitle,
            seed: "\(seriesTitle)|\(episode.name)",
            aspectRatio: 16.0 / 9.0,
            includeText: false
        )
        stillView.image = placeholder

        if !candidateUrls.isEmpty {
            loadStillCandidate(
                at: 0,
                candidates: candidateUrls,
                episodeKey: episodeKey,
                loaderTitle: loaderTitle,
                headers: headers,
                isPrivate: isPrivate
            )
        }
    }

    private func loadStillCandidate(
        at index: Int,
        candidates: [String],
        episodeKey: String,
        loaderTitle: String,
        headers: [String: String],
        isPrivate: Bool
    ) {
        guard configuredEpisodeKey == episodeKey, index < candidates.count else { return }
        let urlStr = candidates[index]
        if let cached = PosterImageLoader.shared.cachedImage(
            urlString: urlStr,
            headers: headers,
            isPrivate: isPrivate,
            title: loaderTitle
        ) {
            stillView.image = cached
            return
        }

        imageToken = PosterImageLoader.shared.loadImage(
            urlString: urlStr,
            headers: headers,
            isPrivate: isPrivate,
            title: loaderTitle,
            maxPixelDimension: 640
        ) { [weak self] img in
            guard let self = self, self.configuredEpisodeKey == episodeKey else { return }
            if let img = img {
                self.stillView.image = img
            } else if index + 1 < candidates.count {
                self.loadStillCandidate(
                    at: index + 1,
                    candidates: candidates,
                    episodeKey: episodeKey,
                    loaderTitle: loaderTitle,
                    headers: headers,
                    isPrivate: isPrivate
                )
            }
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: card)))
    }
}

// MARK: - Offline Episode Download Picker Sheet

private final class EpisodeDownloadPickerViewController: UITableViewController {
    private let videoTitle: String
    private let lineName: String
    private let episodes: [CmsEpisode]
    private var selectedIndices: Set<Int> = []
    private let onConfirm: ([Int]) -> Void

    private lazy var confirmButton = UIBarButtonItem(
        title: "下载所选",
        style: .done,
        target: self,
        action: #selector(confirmSelectedTapped)
    )

    init(
        videoTitle: String,
        lineName: String,
        episodes: [CmsEpisode],
        onConfirm: @escaping ([Int]) -> Void
    ) {
        self.videoTitle = videoTitle
        self.lineName = lineName
        self.episodes = episodes
        self.onConfirm = onConfirm
        super.init(style: .insetGrouped)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "选择离线剧集"
        navigationItem.prompt = "\(videoTitle) · \(lineName)"
        tableView.backgroundColor = MarcoColors.canvasBackground

        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "取消",
            style: .plain,
            target: self,
            action: #selector(cancelTapped)
        )
        let downloadAllButton = UIBarButtonItem(
            title: "全部下载",
            style: .plain,
            target: self,
            action: #selector(downloadAllTapped)
        )
        navigationItem.rightBarButtonItems = [confirmButton, downloadAllButton]
        updateConfirmButtonState()
    }

    private func updateConfirmButtonState() {
        if selectedIndices.isEmpty {
            confirmButton.title = "下载所选"
            confirmButton.isEnabled = false
        } else {
            confirmButton.title = "下载(\(selectedIndices.count))"
            confirmButton.isEnabled = true
        }
    }

    @objc private func cancelTapped() { dismiss(animated: true) }

    @objc private func downloadAllTapped() {
        MarcoHaptics.medium()
        let allIndices = Array(episodes.indices)
        dismiss(animated: true) { [onConfirm] in onConfirm(allIndices) }
    }

    @objc private func confirmSelectedTapped() {
        let sorted = selectedIndices.sorted()
        guard !sorted.isEmpty else { return }
        MarcoHaptics.medium()
        dismiss(animated: true) { [onConfirm] in onConfirm(sorted) }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "共 \(episodes.count) 集 · 轻点多选剧集，或点右上角「全部下载」"
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        episodes.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "epDownloadRow")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "epDownloadRow")
        let ep = episodes[indexPath.row]
        let isPicked = selectedIndices.contains(indexPath.row)
        cell.backgroundColor = MarcoColors.cardSurface
        cell.textLabel?.text = ep.name
        cell.textLabel?.font = MarcoTypography.cardTitle
        cell.textLabel?.textColor = isPicked ? MarcoColors.accentTint : MarcoColors.primaryText
        cell.detailTextLabel?.text = "第 \(indexPath.row + 1) 集"
        cell.detailTextLabel?.font = MarcoTypography.caption
        cell.detailTextLabel?.textColor = MarcoColors.secondaryText
        cell.accessoryType = isPicked ? .checkmark : .none
        cell.tintColor = MarcoColors.accentTint
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        MarcoHaptics.selection()
        if selectedIndices.contains(indexPath.row) {
            selectedIndices.remove(indexPath.row)
        } else {
            selectedIndices.insert(indexPath.row)
        }
        updateConfirmButtonState()
        tableView.reloadRows(at: [indexPath], with: .automatic)
    }
}

// MARK: - Video Detail View Controller

/// Full-featured native iOS / iPadOS cinema detail screen featuring:
/// - Curated / Douban direct-fetch bypass (`fetchPlayableDetailAcrossSites`)
/// - Zero-redundant-search cross-site aggregation (`initialSources` + background discovery)
/// - Full-bleed hero backdrop + `AmbientGlowView` + `MediaBadgeRowView` + expandable synopsis
/// - Two-tier source & netdisk-sorted line switchers + `IOSDrivePrioritySheetViewController`
/// - In-line & sibling multi-season switcher bar
/// - Dual-row linked episode selector (compact index pills synced with 220pt 16:9 stills cards)
/// - Manual metadata/episode calibration (`SeriesScrapeSheetViewController`)
/// - Collectible 4-style `FavoritePostcardFlightOverlay`
/// - `CastAvatarSectionView` with Privacy Space hard fuse and actor search routing
public final class VideoDetailViewController: UIViewController,
    UICollectionViewDataSource,
    UICollectionViewDelegateFlowLayout,
    UIGestureRecognizerDelegate,
    UIPointerInteractionDelegate
{
    private struct SiblingSeasonItem: Hashable, Sendable {
        let seasonNumber: Int
        let label: String
        let site: CmsSite
        let video: CmsVideo
    }

    // MARK: - Dependencies & State

    private let store: AppStateStore
    private var activeSite: CmsSite
    private var video: CmsVideo
    private var aggregatedSources: [WorkSourceRef]
    private var activeSourceId: String
    private let autoResumeHistory: WatchHistoryItem?
    private let onActorSearch: ((String) -> Void)?

    private var sourceDetailCache: [String: CmsVideo] = [:]
    private var selectedLineIndex: Int = 0
    private var isDescending: Bool = false
    private var isSynopsisExpanded: Bool = false
    private var selectedInLineSeasonNumber: Int?
    private var inLineSeasons: [InLineSeason] = []
    private var siblingSeasons: [SiblingSeasonItem] = []

    private var scrapedLineResult = LineEpisodeScrapeResult()
    private var orderedEpisodeIndices: [Int] = []
    private var selectedPage: Int = 0
    private var focusedVisibleIndex: Int = 0

    private var episodeMetaByNumber: [Int: EpisodeRichMetadata] = [:]
    private var fallbackStillUrls: [String] = []
    private var currentPosterImage: UIImage?
    private var activeSeriesOverride: SeriesScrapeOverride?
    private var activeEpisodeOverride: EpisodeScrapeOverride?

    private var isDiscoveringSources = false
    private var isResolvingCurated = false
    private var curatedResolutionFailed = false

    private var detailTask: Task<Void, Never>?
    private var aggregationTask: Task<Void, Never>?
    private var metadataScrapeTask: Task<Void, Never>?
    private var posterToken: PosterImageLoadToken?
    private var padPosterToken: PosterImageLoadToken?
    private var heroArtworkLoadGeneration: UInt64 = 0
    private var hasLoadedRealHeroArtwork: Bool = false

    // MARK: - View Hierarchy

    private let ambientGlowView = AmbientGlowView()
    private let scrollView = UIScrollView()
    private let mainStack = UIStackView()

    // Floating Liquid Glass Chrome (replaces solid system navigation bar)
    private let topEdgeFeatherView = UIView()
    private let topEdgeFeatherLayer = CAGradientLayer()
    private var topEdgeFeatherHeightConstraint: NSLayoutConstraint?
    private let floatingBackGlass = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let floatingBackIconView = UIImageView()
    private let floatingNavTitleLabel = UILabel()
    private var isBackButtonOverHero: Bool = true
    private var isHeroOverCinemaBackdrop: Bool = true
    private var isNavTitleVisible: Bool = false
    private weak var previousPopGestureDelegate: UIGestureRecognizerDelegate?

    private var cinemaBackdropFadeSpan: CGFloat {
        UIDevice.current.userInterfaceIdiom == .pad ? 340.0 : 280.0
    }

    // Full-Bleed Immersive Hero Section
    private let heroContainer = UIView()
    private let heroStageFrameView = UIView()
    private var heroStageHeightConstraint: NSLayoutConstraint?
    private var currentHeroStageHeight: CGFloat = 500
    private let heroArtworkContainer = UIView()
    private let heroPosterImageView = UIImageView()
    private let heroTopVignetteLayer = CAGradientLayer()
    private let heroBottomScrimLayer = CAGradientLayer()
    private let heroArtworkMaskLayer = CAGradientLayer()

    // iPad Regular Crisp Poster Artwork Overlay
    private let padPosterCardContainer = UIView()
    private let padPosterImageView = UIImageView()
    private var lastPadPosterShadowBounds: CGRect = .zero

    // Editorial Info Block
    private let heroInfoStack = UIStackView()
    private let depthTitleView = CinemaDepthTitleView()
    private let mediaBadgeRow = MediaBadgeRowView(layoutMode: .wrappingFlow)
    private let heroMetaLabel = UILabel()
    private let resumeBannerLabel = UILabel()
    private let synopsisLabel = UILabel()
    private let synopsisToggleButton = UIButton(type: .system)
    private let primaryRow = UIStackView()
    private let primaryPlayButton = MarcoPrimaryButton(title: "立即播放", symbolName: "play.fill")
    private let favoriteButton = MarcoSecondaryGlassButton(title: "收藏", symbolName: "heart")
    private let secondaryActionsScroll = UIScrollView()
    private let secondaryActionsStack = UIStackView()
    private let downloadButton = MarcoSecondaryGlassButton(title: "下载", symbolName: "arrow.down.circle")
    private let manualScrapeButton = MarcoSecondaryGlassButton(title: "手动刮削", symbolName: "sparkles")
    private let aiBriefButton = MarcoSecondaryGlassButton(title: "AI 导览", symbolName: "wand.and.stars")

    private var compactHeroInfoTopConstraint: NSLayoutConstraint?
    private var compactHeroConstraints: [NSLayoutConstraint] = []
    private var regularHeroConstraints: [NSLayoutConstraint] = []
    private var currentIsRegularHero: Bool?

    // Curated / Resolution Status Banner
    private var statusBannerWrapper: UIView?
    private let statusBannerCard = UIView()
    private let statusSpinner = UIActivityIndicatorView(style: .medium)
    private let statusLabel = UILabel()
    private let statusActionStack = UIStackView()

    // Tier 1: Cross-Site Source Switcher
    private let tier1Section = UIView()
    private let tier1TitleLabel = UILabel()
    private let tier1Spinner = UIActivityIndicatorView(style: .medium)
    private let tier1Scroll = UIScrollView()
    private let tier1Stack = UIStackView()

    // Tier 2: Active Site Playback Lines Switcher
    private let tier2Section = UIView()
    private let tier2TitleLabel = UILabel()
    private let tier2DriveSortButton = UIButton(type: .system)
    private let tier2Scroll = UIScrollView()
    private let tier2Stack = UIStackView()

    // Warnings / Netdisk Login Notice Banner
    private var noticeBannerWrapper: UIView?
    private let noticeBannerCard = UIView()
    private let noticeLabel = UILabel()
    private let noticeActionButton = UIButton(type: .system)

    // Multi-Season Bar
    private let seasonSection = UIView()
    private let seasonTitleLabel = UILabel()
    private let seasonScroll = UIScrollView()
    private let seasonStack = UIStackView()

    // Dual-Row Linked Episode Selector Section
    private let episodesSection = UIView()
    private let episodesHeaderLabel = UILabel()
    private let episodesCountLabel = UILabel()
    private let sortOrderButton = UIButton(type: .system)
    private let scrapeTriggerButton = UIButton(type: .system)
    private let paginationScroll = UIScrollView()
    private let paginationStack = UIStackView()
    private var pillsCollectionView: UICollectionView!
    private var stillsCollectionView: UICollectionView!

    // Cast & Crew Section
    private let castSectionView = CastAvatarSectionView()

    // MARK: - Locked Public Init + Backward-Compatible Convenience Init

    public init(
        store: AppStateStore = .shared,
        site: CmsSite,
        video: CmsVideo,
        initialSources: [WorkSourceRef] = [],
        autoResumeHistory: WatchHistoryItem? = nil,
        onActorSearch: ((String) -> Void)? = nil
    ) {
        self.store = store
        self.activeSite = site
        self.video = video
        self.autoResumeHistory = autoResumeHistory
        self.onActorSearch = onActorSearch

        let currentIdentity = WorkAggregationService.extractIdentity(from: video)
        let currentRef = WorkSourceRef(site: site, video: video, identity: currentIdentity)
        var mergedSources = initialSources
        if !CuratedDiscoveryService.isCuratedSite(site) && site.key != "curated" && !site.isDoubanSearchUtilitySite {
            if !mergedSources.contains(where: { $0.id == currentRef.id }) {
                mergedSources.insert(currentRef, at: 0)
            }
        }
        self.aggregatedSources = mergedSources
        self.activeSourceId = currentRef.id

        super.init(nibName: nil, bundle: nil)
    }

    public convenience init(
        video: CmsVideo,
        site: CmsSite,
        autoResumeHistory: WatchHistoryItem? = nil
    ) {
        self.init(
            store: .shared,
            site: site,
            video: video,
            initialSources: [],
            autoResumeHistory: autoResumeHistory,
            onActorSearch: nil
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        detailTask?.cancel()
        aggregationTask?.cancel()
        metadataScrapeTask?.cancel()
        posterToken?.cancel()
        padPosterToken?.cancel()
    }

    // MARK: - QA Inspection Accessors

    public var synopsisToPrimaryActionGapForTesting: CGFloat {
        view.layoutIfNeeded()
        let anchorView: UIView = (!synopsisToggleButton.isHidden && synopsisToggleButton.bounds.height > 0)
            ? synopsisToggleButton
            : synopsisLabel
        guard anchorView.superview != nil, primaryPlayButton.superview != nil else { return 0 }
        let anchorRect = anchorView.convert(anchorView.bounds, to: view)
        let playRect = primaryPlayButton.convert(primaryPlayButton.bounds, to: view)
        return playRect.minY - anchorRect.maxY
    }

    public var isDetailNavigationBarHiddenForTesting: Bool {
        navigationController?.isNavigationBarHidden ?? true
    }

    public var floatingBackButtonForTesting: UIView {
        floatingBackGlass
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

    public var heroUsesAlphaMaskForTesting: Bool {
        heroArtworkContainer.layer.mask != nil
    }

    // MARK: - Lifecycle

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MarcoColors.canvasBackground
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.title = ""
        navigationItem.backButtonTitle = "返回"
        navigationItem.backButtonDisplayMode = .minimal
        isDescending = store.storage.preferences().episodesDescending

        setupScrollAndBackground()
        if #available(iOS 15.0, *) {
            setContentScrollView(scrollView, for: .all)
        }
        setupHeroSection()
        setupStatusBanner()
        setupTier1SourceSwitcher()
        setupTier2LineSwitcher()
        setupNoticeBanner()
        setupMultiSeasonBar()
        setupDualRowEpisodesSection()
        setupCastSection()
        setupFloatingChrome()
        updateScrollInsetsForCurrentTraits()

        ambientGlowView.configureFullScreenCinemaBackdrop(
            fadeSpan: cinemaBackdropFadeSpan,
            animated: false
        )
        let initialFade = ambientGlowView.updateCinemaBackdropScrollOffset(scrollView.contentOffset.y)
        updateAtmosphereInkForFadeProgress(initialFade, forceButtonUpdate: true)

        loadScrapeOverrides()
        renderAllSections()
        startHydrationPipeline()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        // Ensure the parent VC's back button never defaults to English "< Back".
        if let stack = navigationController?.viewControllers, stack.count >= 2 {
            let previousVC = stack[stack.count - 2]
            if previousVC.navigationItem.backButtonTitle == nil {
                previousVC.navigationItem.backButtonTitle = "返回"
            }
            previousVC.navigationItem.backButtonDisplayMode = .minimal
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
    }

    public override func viewWillTransition(
        to size: CGSize,
        with coordinator: UIViewControllerTransitionCoordinator
    ) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { [weak self] _ in
            guard let self = self, self.isViewLoaded else { return }
            self.syncHeroStageHeightForCurrentBounds()
            self.updateHeroArtworkGeometry()
            self.updateScrollInsetsForCurrentTraits()
            self.updateFloatingChromeForScroll()
        })
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        syncHeroStageHeightForCurrentBounds()

        let targetFeatherH = view.safeAreaInsets.top + 64
        if let fh = topEdgeFeatherHeightConstraint, abs(fh.constant - targetFeatherH) > 0.5 {
            fh.constant = targetFeatherH
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topEdgeFeatherLayer.frame = topEdgeFeatherView.bounds
        CATransaction.commit()

        if !padPosterCardContainer.isHidden {
            let posterBounds = padPosterCardContainer.bounds
            if posterBounds != lastPadPosterShadowBounds && posterBounds.width > 0 && posterBounds.height > 0 {
                lastPadPosterShadowBounds = posterBounds
                padPosterCardContainer.layer.shadowPath = UIBezierPath(
                    roundedRect: posterBounds,
                    cornerRadius: MarcoRadii.hero
                ).cgPath
            }
        }

        updateHeroArtworkGeometry()
        centerSecondaryActionsIfNeeded()
        updateScrollInsetsForCurrentTraits()
        updateFloatingChromeForScroll()
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        let horizontalChanged = previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass
        let verticalChanged = previousTraitCollection?.verticalSizeClass != traitCollection.verticalSizeClass
        if horizontalChanged || verticalChanged {
            updateHeroLayoutMode()
            syncHeroStageHeightForCurrentBounds()
            updateScrollInsetsForCurrentTraits()
            updateHeroArtworkGeometry()
            view.setNeedsLayout()
            if isViewLoaded {
                renderHeroSection()
            }
        }
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            updateHeroScrimColors()
            updateTopEdgeFeatherColors()
            let fadeProgress = ambientGlowView.currentBackdropFadeProgress
            updateAtmosphereInkForFadeProgress(fadeProgress, forceButtonUpdate: true)
            updateFloatingChromeForScroll(fadeProgress: fadeProgress)
        }
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === navigationController?.interactivePopGestureRecognizer {
            return (navigationController?.viewControllers.count ?? 0) > 1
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

    private func resolvedHeroStageHeight(for bounds: CGRect, isRegular: Bool) -> CGFloat {
        let viewportHeight = bounds.height > 100 ? bounds.height : UIScreen.main.bounds.height
        if traitCollection.verticalSizeClass == .compact {
            return min(max(floor(viewportHeight * 0.61), 240), 280)
        }
        if isRegular {
            return min(max(floor(viewportHeight * 0.48), 380), 460)
        }
        return min(max(floor(viewportHeight * 0.60), 480), 550)
    }

    private func syncHeroStageHeightForCurrentBounds() {
        let isCompactVertical = traitCollection.verticalSizeClass == .compact
        let isRegular = traitCollection.horizontalSizeClass == .regular && !isCompactVertical
        let targetHeight = resolvedHeroStageHeight(for: view.bounds, isRegular: isRegular)
        let targetInfoTop: CGFloat = isCompactVertical ? -118 : -74
        if compactHeroInfoTopConstraint?.constant != targetInfoTop {
            compactHeroInfoTopConstraint?.constant = targetInfoTop
        }
        if abs(currentHeroStageHeight - targetHeight) > 0.5 || heroStageHeightConstraint?.constant != targetHeight {
            currentHeroStageHeight = targetHeight
            heroStageHeightConstraint?.constant = targetHeight
            ambientGlowView.configureFullScreenCinemaBackdrop(
                fadeSpan: cinemaBackdropFadeSpan,
                animated: false
            )
            let fadeProgress = ambientGlowView.updateCinemaBackdropScrollOffset(scrollView.contentOffset.y)
            updateAtmosphereInkForFadeProgress(fadeProgress)
        }
    }

    private func updateScrollInsetsForCurrentTraits() {
        let isRegular = traitCollection.horizontalSizeClass == .regular
        let isCompactVertical = traitCollection.verticalSizeClass == .compact
        let margin = MarcoSpacing.horizontalMargin(for: traitCollection)
        let bottomPad: CGFloat = view.safeAreaInsets.bottom + (isRegular ? 44 : (isCompactVertical ? 24 : 36))
        if abs(scrollView.contentInset.bottom - bottomPad) > 0.5 {
            scrollView.contentInset.bottom = bottomPad
        }
        let topIndicatorInset = view.safeAreaInsets.top
        if abs(scrollView.verticalScrollIndicatorInsets.top - topIndicatorInset) > 0.5
            || abs(scrollView.verticalScrollIndicatorInsets.bottom - bottomPad) > 0.5
        {
            scrollView.verticalScrollIndicatorInsets = UIEdgeInsets(
                top: topIndicatorInset,
                left: 0,
                bottom: bottomPad,
                right: 0
            )
        }
        castSectionView.updateHorizontalInset(margin + max(view.safeAreaInsets.left, view.safeAreaInsets.right))
    }

    private func centerSecondaryActionsIfNeeded() {
        let scrollWidth = secondaryActionsScroll.bounds.width
        guard scrollWidth > 1 else { return }
        let isRegular = traitCollection.horizontalSizeClass == .regular
        let contentWidth = secondaryActionsStack.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).width
        let targetInset: CGFloat = (!isRegular && contentWidth > 0 && contentWidth < scrollWidth)
            ? floor((scrollWidth - contentWidth) * 0.5)
            : 0
        if abs(secondaryActionsScroll.contentInset.left - targetInset) > 0.5 {
            secondaryActionsScroll.contentInset = UIEdgeInsets(top: 0, left: targetInset, bottom: 0, right: targetInset)
        }
    }

    // MARK: - Hierarchy Construction

    private func setupScrollAndBackground() {
        ambientGlowView.translatesAutoresizingMaskIntoConstraints = false
        ambientGlowView.isHidden = false
        view.addSubview(ambientGlowView)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.alwaysBounceVertical = true
        scrollView.showsVerticalScrollIndicator = true
        scrollView.backgroundColor = .clear
        scrollView.delegate = self
        view.addSubview(scrollView)

        mainStack.translatesAutoresizingMaskIntoConstraints = false
        mainStack.axis = .vertical
        mainStack.spacing = 18
        mainStack.alignment = .fill
        scrollView.addSubview(mainStack)

        NSLayoutConstraint.activate([
            ambientGlowView.topAnchor.constraint(equalTo: view.topAnchor),
            ambientGlowView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            ambientGlowView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ambientGlowView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            mainStack.topAnchor.constraint(equalTo: scrollView.topAnchor),
            mainStack.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            mainStack.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -24),
            mainStack.widthAnchor.constraint(equalTo: scrollView.widthAnchor),
        ])
    }

    private func setupHeroSection() {
        heroContainer.translatesAutoresizingMaskIntoConstraints = false
        heroContainer.backgroundColor = .clear
        heroContainer.clipsToBounds = false
        mainStack.addArrangedSubview(heroContainer)

        let isRegularInitial = traitCollection.horizontalSizeClass == .regular
        currentHeroStageHeight = resolvedHeroStageHeight(for: view.bounds, isRegular: isRegularInitial)

        heroStageFrameView.translatesAutoresizingMaskIntoConstraints = false
        heroStageFrameView.backgroundColor = .clear
        heroStageFrameView.isUserInteractionEnabled = false
        heroContainer.addSubview(heroStageFrameView)

        let stageHeight = heroStageFrameView.heightAnchor.constraint(equalToConstant: currentHeroStageHeight)
        heroStageHeightConstraint = stageHeight

        // Full-bleed artwork stage with deterministic frame (overscroll stretch + 0.86x parallax) & multi-stop Alpha Mask
        heroArtworkContainer.backgroundColor = .clear
        heroArtworkContainer.clipsToBounds = true
        heroArtworkContainer.isUserInteractionEnabled = false
        heroContainer.addSubview(heroArtworkContainer)

        heroPosterImageView.contentMode = .scaleAspectFill
        heroPosterImageView.clipsToBounds = true
        heroPosterImageView.backgroundColor = .clear
        heroPosterImageView.setContentHuggingPriority(.fittingSizeLevel, for: .vertical)
        heroPosterImageView.setContentCompressionResistancePriority(.fittingSizeLevel, for: .vertical)
        heroArtworkContainer.addSubview(heroPosterImageView)

        heroTopVignetteLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        heroTopVignetteLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        heroTopVignetteLayer.colors = [
            UIColor.black.withAlphaComponent(0.42).cgColor,
            UIColor.clear.cgColor,
        ]
        heroTopVignetteLayer.locations = [0.0, 1.0]
        heroArtworkContainer.layer.addSublayer(heroTopVignetteLayer)

        heroBottomScrimLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        heroBottomScrimLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        heroBottomScrimLayer.locations = [0.0, 0.36, 0.62, 0.84, 1.0]
        heroArtworkContainer.layer.addSublayer(heroBottomScrimLayer)
        updateHeroScrimColors()

        heroArtworkMaskLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        heroArtworkMaskLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        heroArtworkMaskLayer.locations = [0.0, 0.44, 0.58, 0.72, 0.84, 0.94, 1.0]
        heroArtworkMaskLayer.colors = [
            UIColor.white.cgColor,
            UIColor.white.cgColor,
            UIColor.white.withAlphaComponent(0.88).cgColor,
            UIColor.white.withAlphaComponent(0.58).cgColor,
            UIColor.white.withAlphaComponent(0.26).cgColor,
            UIColor.white.withAlphaComponent(0.06).cgColor,
            UIColor.clear.cgColor,
        ]
        heroArtworkContainer.layer.mask = heroArtworkMaskLayer

        // iPad Regular Crisp Poster Artwork Overlay (hidden on compact iPhone)
        padPosterCardContainer.translatesAutoresizingMaskIntoConstraints = false
        padPosterCardContainer.backgroundColor = MarcoColors.posterPlaceholderBase
        padPosterCardContainer.applyContinuousCorners(MarcoRadii.hero, clipsToBounds: false)
        padPosterCardContainer.applyHairlineBorder()
        padPosterCardContainer.layer.shadowColor = UIColor.black.cgColor
        padPosterCardContainer.layer.shadowOpacity = 0.28
        padPosterCardContainer.layer.shadowRadius = 18
        padPosterCardContainer.layer.shadowOffset = CGSize(width: 0, height: 10)
        heroContainer.addSubview(padPosterCardContainer)

        padPosterImageView.translatesAutoresizingMaskIntoConstraints = false
        padPosterImageView.contentMode = .scaleAspectFill
        padPosterImageView.clipsToBounds = true
        padPosterImageView.applyContinuousCorners(MarcoRadii.hero)
        padPosterCardContainer.addSubview(padPosterImageView)

        // Compact Centered / Leading Editorial Info Block
        heroInfoStack.translatesAutoresizingMaskIntoConstraints = false
        heroInfoStack.axis = .vertical
        heroInfoStack.spacing = 10
        heroInfoStack.distribution = .fill
        heroInfoStack.alignment = isRegularInitial ? .leading : .center
        heroContainer.addSubview(heroInfoStack)

        depthTitleView.translatesAutoresizingMaskIntoConstraints = false
        depthTitleView.setContentHuggingPriority(.required, for: .vertical)
        depthTitleView.setContentCompressionResistancePriority(.required, for: .vertical)

        mediaBadgeRow.translatesAutoresizingMaskIntoConstraints = false
        mediaBadgeRow.onDarkBackdrop = true
        mediaBadgeRow.setContentHuggingPriority(.required, for: .vertical)
        mediaBadgeRow.setContentCompressionResistancePriority(.required, for: .vertical)

        heroMetaLabel.translatesAutoresizingMaskIntoConstraints = false
        heroMetaLabel.font = MarcoTypography.cardSubtitle
        heroMetaLabel.textColor = UIColor.white.withAlphaComponent(0.82)
        heroMetaLabel.numberOfLines = 2
        heroMetaLabel.setContentHuggingPriority(.required, for: .vertical)
        heroMetaLabel.setContentCompressionResistancePriority(.required, for: .vertical)

        resumeBannerLabel.translatesAutoresizingMaskIntoConstraints = false
        resumeBannerLabel.font = MarcoTypography.caption
        resumeBannerLabel.textColor = UIColor.white.withAlphaComponent(0.95)
        resumeBannerLabel.numberOfLines = 1
        resumeBannerLabel.isHidden = true
        resumeBannerLabel.setContentHuggingPriority(.required, for: .vertical)
        resumeBannerLabel.setContentCompressionResistancePriority(.required, for: .vertical)

        synopsisLabel.translatesAutoresizingMaskIntoConstraints = false
        synopsisLabel.font = MarcoTypography.body
        synopsisLabel.textColor = UIColor.white.withAlphaComponent(0.88)
        synopsisLabel.numberOfLines = 2
        synopsisLabel.lineBreakMode = .byTruncatingTail
        synopsisLabel.setContentHuggingPriority(.required, for: .vertical)
        synopsisLabel.setContentCompressionResistancePriority(.required, for: .vertical)

        synopsisToggleButton.translatesAutoresizingMaskIntoConstraints = false
        synopsisToggleButton.setTitle("展开全部", for: .normal)
        synopsisToggleButton.titleLabel?.font = MarcoTypography.caption
        synopsisToggleButton.setTitleColor(UIColor.white.withAlphaComponent(0.92), for: .normal)
        synopsisToggleButton.contentEdgeInsets = .zero
        synopsisToggleButton.setContentHuggingPriority(.required, for: .vertical)
        synopsisToggleButton.setContentCompressionResistancePriority(.required, for: .vertical)
        synopsisToggleButton.addTarget(self, action: #selector(toggleSynopsisExpansion), for: .touchUpInside)

        primaryPlayButton.addTarget(self, action: #selector(handlePlayPrimary), for: .touchUpInside)
        favoriteButton.addTarget(self, action: #selector(handleToggleFavorite), for: .touchUpInside)
        downloadButton.addTarget(self, action: #selector(handleOpenDownloadPicker), for: .touchUpInside)
        manualScrapeButton.addTarget(self, action: #selector(handleOpenScrapeSheet), for: .touchUpInside)
        aiBriefButton.addTarget(self, action: #selector(handleOpenAiWatchBrief), for: .touchUpInside)

        primaryRow.translatesAutoresizingMaskIntoConstraints = false
        primaryRow.axis = .horizontal
        primaryRow.spacing = 12
        primaryRow.alignment = .center
        primaryRow.distribution = .fill
        primaryRow.setContentHuggingPriority(.required, for: .vertical)
        primaryRow.setContentCompressionResistancePriority(.required, for: .vertical)
        primaryRow.addArrangedSubview(primaryPlayButton)
        primaryRow.addArrangedSubview(favoriteButton)

        secondaryActionsScroll.translatesAutoresizingMaskIntoConstraints = false
        secondaryActionsScroll.showsHorizontalScrollIndicator = false
        secondaryActionsScroll.alwaysBounceHorizontal = false
        secondaryActionsScroll.setContentHuggingPriority(.required, for: .vertical)
        secondaryActionsScroll.setContentCompressionResistancePriority(.required, for: .vertical)

        secondaryActionsStack.translatesAutoresizingMaskIntoConstraints = false
        secondaryActionsStack.axis = .horizontal
        secondaryActionsStack.spacing = 8
        secondaryActionsStack.alignment = .center
        secondaryActionsStack.addArrangedSubview(downloadButton)
        secondaryActionsStack.addArrangedSubview(manualScrapeButton)
        secondaryActionsStack.addArrangedSubview(aiBriefButton)
        secondaryActionsScroll.addSubview(secondaryActionsStack)

        heroInfoStack.addArrangedSubview(depthTitleView)
        heroInfoStack.addArrangedSubview(mediaBadgeRow)
        heroInfoStack.addArrangedSubview(heroMetaLabel)
        heroInfoStack.addArrangedSubview(resumeBannerLabel)
        heroInfoStack.addArrangedSubview(synopsisLabel)
        heroInfoStack.addArrangedSubview(synopsisToggleButton)
        heroInfoStack.addArrangedSubview(primaryRow)
        heroInfoStack.addArrangedSubview(secondaryActionsScroll)

        heroInfoStack.setCustomSpacing(4, after: synopsisLabel)
        heroInfoStack.setCustomSpacing(14, after: synopsisToggleButton)

        NSLayoutConstraint.activate([
            heroStageFrameView.topAnchor.constraint(equalTo: heroContainer.topAnchor),
            heroStageFrameView.leadingAnchor.constraint(equalTo: heroContainer.leadingAnchor),
            heroStageFrameView.trailingAnchor.constraint(equalTo: heroContainer.trailingAnchor),
            stageHeight,

            padPosterImageView.topAnchor.constraint(equalTo: padPosterCardContainer.topAnchor),
            padPosterImageView.leadingAnchor.constraint(equalTo: padPosterCardContainer.leadingAnchor),
            padPosterImageView.trailingAnchor.constraint(equalTo: padPosterCardContainer.trailingAnchor),
            padPosterImageView.bottomAnchor.constraint(equalTo: padPosterCardContainer.bottomAnchor),

            depthTitleView.widthAnchor.constraint(equalTo: heroInfoStack.widthAnchor),
            mediaBadgeRow.widthAnchor.constraint(equalTo: heroInfoStack.widthAnchor),
            heroMetaLabel.widthAnchor.constraint(equalTo: heroInfoStack.widthAnchor),
            resumeBannerLabel.widthAnchor.constraint(equalTo: heroInfoStack.widthAnchor),
            synopsisLabel.widthAnchor.constraint(equalTo: heroInfoStack.widthAnchor),
            synopsisToggleButton.heightAnchor.constraint(equalToConstant: 24),

            primaryRow.heightAnchor.constraint(equalToConstant: 48),
            primaryRow.widthAnchor.constraint(lessThanOrEqualTo: heroInfoStack.widthAnchor),

            secondaryActionsScroll.heightAnchor.constraint(equalToConstant: 46),
            secondaryActionsScroll.widthAnchor.constraint(equalTo: heroInfoStack.widthAnchor),

            secondaryActionsStack.topAnchor.constraint(equalTo: secondaryActionsScroll.topAnchor),
            secondaryActionsStack.bottomAnchor.constraint(equalTo: secondaryActionsScroll.bottomAnchor),
            secondaryActionsStack.leadingAnchor.constraint(equalTo: secondaryActionsScroll.leadingAnchor),
            secondaryActionsStack.trailingAnchor.constraint(equalTo: secondaryActionsScroll.trailingAnchor),
            secondaryActionsStack.heightAnchor.constraint(equalTo: secondaryActionsScroll.heightAnchor),
        ])

        let infoTop = heroInfoStack.topAnchor.constraint(
            equalTo: heroStageFrameView.bottomAnchor,
            constant: traitCollection.verticalSizeClass == .compact ? -118 : -74
        )
        compactHeroInfoTopConstraint = infoTop
        compactHeroConstraints = [
            infoTop,
            heroInfoStack.leadingAnchor.constraint(equalTo: heroContainer.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            heroInfoStack.trailingAnchor.constraint(equalTo: heroContainer.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            heroInfoStack.bottomAnchor.constraint(equalTo: heroContainer.bottomAnchor, constant: -4),
        ]

        let regPadBottomHug = padPosterCardContainer.bottomAnchor.constraint(equalTo: heroContainer.bottomAnchor, constant: -8)
        regPadBottomHug.priority = .defaultLow
        let regInfoBottomHug = heroInfoStack.bottomAnchor.constraint(equalTo: heroContainer.bottomAnchor, constant: -8)
        regInfoBottomHug.priority = .defaultLow

        regularHeroConstraints = [
            padPosterCardContainer.topAnchor.constraint(equalTo: heroStageFrameView.bottomAnchor, constant: -110),
            padPosterCardContainer.leadingAnchor.constraint(equalTo: heroContainer.safeAreaLayoutGuide.leadingAnchor, constant: 28),
            padPosterCardContainer.widthAnchor.constraint(equalToConstant: 168),
            padPosterCardContainer.heightAnchor.constraint(equalToConstant: 252),
            padPosterCardContainer.bottomAnchor.constraint(lessThanOrEqualTo: heroContainer.bottomAnchor, constant: -8),
            regPadBottomHug,

            heroInfoStack.topAnchor.constraint(equalTo: heroStageFrameView.bottomAnchor, constant: -82),
            heroInfoStack.leadingAnchor.constraint(equalTo: padPosterCardContainer.trailingAnchor, constant: 24),
            heroInfoStack.trailingAnchor.constraint(equalTo: heroContainer.safeAreaLayoutGuide.trailingAnchor, constant: -28),
            heroInfoStack.bottomAnchor.constraint(lessThanOrEqualTo: heroContainer.bottomAnchor, constant: -8),
            regInfoBottomHug,
        ]

        updateHeroLayoutMode()
    }

    private func setupFloatingChrome() {
        // Borderless, hairline-free top-edge feather mask fading in smoothly past the hero artwork
        topEdgeFeatherView.translatesAutoresizingMaskIntoConstraints = false
        topEdgeFeatherView.backgroundColor = .clear
        topEdgeFeatherView.isUserInteractionEnabled = false
        topEdgeFeatherView.alpha = 0.0
        view.addSubview(topEdgeFeatherView)

        topEdgeFeatherLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        topEdgeFeatherLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        topEdgeFeatherLayer.locations = [0.0, 0.52, 1.0]
        topEdgeFeatherView.layer.addSublayer(topEdgeFeatherLayer)
        updateTopEdgeFeatherColors()

        let featherH = topEdgeFeatherView.heightAnchor.constraint(equalToConstant: 108)
        topEdgeFeatherHeightConstraint = featherH

        // Floating Liquid Glass circular `<` Back Button
        floatingBackGlass.translatesAutoresizingMaskIntoConstraints = false
        floatingBackGlass.isAccessibilityElement = true
        floatingBackGlass.accessibilityTraits = .button
        floatingBackGlass.accessibilityIdentifier = "marco.detail.back_button"
        floatingBackGlass.accessibilityLabel = "返回"
        let backTap = UITapGestureRecognizer(target: self, action: #selector(handleFloatingBackTapped))
        floatingBackGlass.addGestureRecognizer(backTap)
        floatingBackGlass.addInteraction(UIPointerInteraction(delegate: self))
        view.addSubview(floatingBackGlass)

        floatingBackIconView.translatesAutoresizingMaskIntoConstraints = false
        floatingBackIconView.image = MarcoSymbols.image("chevron.left", pointSize: 17, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        floatingBackIconView.contentMode = .scaleAspectFit
        floatingBackIconView.isUserInteractionEnabled = false
        floatingBackIconView.tintColor = .white
        floatingBackGlass.contentView.addSubview(floatingBackIconView)

        // Subtle floating centered title label (reveals ONLY after scrolling past depthTitleView)
        floatingNavTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        floatingNavTitleLabel.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        floatingNavTitleLabel.textColor = .white
        floatingNavTitleLabel.textAlignment = .center
        floatingNavTitleLabel.numberOfLines = 1
        floatingNavTitleLabel.lineBreakMode = .byTruncatingTail
        floatingNavTitleLabel.isUserInteractionEnabled = false
        floatingNavTitleLabel.alpha = 0.0
        view.addSubview(floatingNavTitleLabel)

        let navTitleCenterX = floatingNavTitleLabel.centerXAnchor.constraint(
            equalTo: view.safeAreaLayoutGuide.centerXAnchor
        )
        navTitleCenterX.priority = .defaultHigh

        NSLayoutConstraint.activate([
            topEdgeFeatherView.topAnchor.constraint(equalTo: view.topAnchor),
            topEdgeFeatherView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topEdgeFeatherView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            featherH,

            floatingBackGlass.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            floatingBackGlass.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            floatingBackGlass.widthAnchor.constraint(equalToConstant: 40),
            floatingBackGlass.heightAnchor.constraint(equalToConstant: 40),

            floatingBackIconView.centerXAnchor.constraint(equalTo: floatingBackGlass.contentView.centerXAnchor, constant: -1),
            floatingBackIconView.centerYAnchor.constraint(equalTo: floatingBackGlass.contentView.centerYAnchor),
            floatingBackIconView.widthAnchor.constraint(equalToConstant: 18),
            floatingBackIconView.heightAnchor.constraint(equalToConstant: 18),

            floatingNavTitleLabel.centerYAnchor.constraint(equalTo: floatingBackGlass.centerYAnchor),
            navTitleCenterX,
            floatingNavTitleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: floatingBackGlass.trailingAnchor, constant: 12),
            floatingNavTitleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 68),
            floatingNavTitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -68),
        ])
    }

    @objc private func handleFloatingBackTapped() {
        MarcoHaptics.light()
        if let nav = navigationController, nav.viewControllers.count > 1 {
            nav.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }

    private func updateHeroLayoutMode() {
        let isCompactVertical = traitCollection.verticalSizeClass == .compact
        compactHeroInfoTopConstraint?.constant = isCompactVertical ? -118 : -74
        let isRegular = traitCollection.horizontalSizeClass == .regular && !isCompactVertical
        guard currentIsRegularHero != isRegular else { return }
        currentIsRegularHero = isRegular
        padPosterCardContainer.isHidden = !isRegular
        NSLayoutConstraint.deactivate(isRegular ? compactHeroConstraints : regularHeroConstraints)
        NSLayoutConstraint.activate(isRegular ? regularHeroConstraints : compactHeroConstraints)
        heroInfoStack.alignment = isRegular ? .leading : .center
        heroMetaLabel.textAlignment = isRegular ? .left : .center
        resumeBannerLabel.textAlignment = isRegular ? .left : .center
        synopsisLabel.textAlignment = isRegular ? .left : .center
        synopsisToggleButton.contentHorizontalAlignment = isRegular ? .left : .center
        mediaBadgeRow.alignment = isRegular ? .left : .center
    }

    private func updateHeroScrimColors() {
        // Light & translucent readability lift behind overlapping title, fading cleanly to .clear
        // at the bottom so heroArtworkMaskLayer dissolves straight into the cinema backdrop with ZERO dark band.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        heroBottomScrimLayer.colors = [
            UIColor.clear.cgColor,
            UIColor.black.withAlphaComponent(0.08).cgColor,
            UIColor.black.withAlphaComponent(0.20).cgColor,
            UIColor.black.withAlphaComponent(0.06).cgColor,
            UIColor.clear.cgColor,
        ]
        CATransaction.commit()
    }

    private func updateTopEdgeFeatherColors() {
        let canvas = MarcoColors.canvasBackground.resolvedColor(with: traitCollection)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topEdgeFeatherLayer.colors = [
            canvas.withAlphaComponent(0.80).cgColor,
            canvas.withAlphaComponent(0.40).cgColor,
            canvas.withAlphaComponent(0.0).cgColor,
        ]
        CATransaction.commit()
    }

    private func updateAtmosphereInkForFadeProgress(_ fadeProgress: CGFloat, forceButtonUpdate: Bool = false) {
        let t = min(max(fadeProgress, 0.0), 1.0)
        let primaryInk = MarcoColors.primaryText.resolvedColor(with: traitCollection)
        let secondaryInk = MarcoColors.secondaryText.resolvedColor(with: traitCollection)
        let tertiaryInk = MarcoColors.tertiaryText.resolvedColor(with: traitCollection)
        let accentInk = MarcoColors.accentTint.resolvedColor(with: traitCollection)

        // Smooth continuous polarity transition:
        // t = 0.0 (deep full-screen cinema backdrop -> crisp luminous white)
        // t = 1.0 (system Light/Dark canvas -> native semantic text colors)
        let chromeInk = AmbientGlowView.interpolateColor(from: .white, to: primaryInk, progress: t)
        floatingBackIconView.tintColor = chromeInk
        floatingNavTitleLabel.textColor = chromeInk

        heroMetaLabel.textColor = AmbientGlowView.interpolateColor(
            from: UIColor.white.withAlphaComponent(0.82),
            to: secondaryInk,
            progress: t
        )
        synopsisLabel.textColor = AmbientGlowView.interpolateColor(
            from: UIColor.white.withAlphaComponent(0.88),
            to: secondaryInk,
            progress: t
        )
        resumeBannerLabel.textColor = AmbientGlowView.interpolateColor(
            from: UIColor.white.withAlphaComponent(0.95),
            to: accentInk,
            progress: t
        )
        synopsisToggleButton.setTitleColor(
            AmbientGlowView.interpolateColor(
                from: UIColor.white.withAlphaComponent(0.92),
                to: accentInk,
                progress: t
            ),
            for: .normal
        )

        let sectionSubtitleInk = AmbientGlowView.interpolateColor(
            from: UIColor.white.withAlphaComponent(0.76),
            to: secondaryInk,
            progress: t
        )
        tier1TitleLabel.textColor = sectionSubtitleInk
        tier2TitleLabel.textColor = sectionSubtitleInk
        seasonTitleLabel.textColor = sectionSubtitleInk
        episodesHeaderLabel.textColor = AmbientGlowView.interpolateColor(
            from: .white,
            to: primaryInk,
            progress: t
        )
        episodesCountLabel.textColor = AmbientGlowView.interpolateColor(
            from: UIColor.white.withAlphaComponent(0.68),
            to: tertiaryInk,
            progress: t
        )

        // Threshold-gated badge & glass button polarity avoids 120Hz button rebuild churn during scroll.
        let overCinemaBackdrop = t < 0.55
        if forceButtonUpdate || overCinemaBackdrop != isHeroOverCinemaBackdrop {
            isHeroOverCinemaBackdrop = overCinemaBackdrop
            floatingBackGlass.overrideUserInterfaceStyle = overCinemaBackdrop ? .dark : .unspecified
            mediaBadgeRow.onDarkBackdrop = overCinemaBackdrop
            primaryPlayButton.setAppearance(overCinemaBackdrop ? .heroWhite : .adaptiveSolid)
            let glassTone: MarcoSecondaryGlassButton.Tone = overCinemaBackdrop ? .onDarkBackdrop : .adaptive
            favoriteButton.setTone(glassTone)
            downloadButton.setTone(glassTone)
            manualScrapeButton.setTone(glassTone)
            aiBriefButton.setTone(glassTone)
        }
    }

    private func updateHeroArtworkGeometry() {
        let width = heroContainer.bounds.width > 1 ? heroContainer.bounds.width : view.bounds.width
        let baseHeight = max(currentHeroStageHeight, 1)
        guard width > 1 else { return }

        let offsetY = scrollView.contentOffset.y
        let overscroll = max(0, -offsetY)
        let stretchedHeight = baseHeight + overscroll

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        heroArtworkContainer.frame = CGRect(
            x: 0,
            y: -overscroll,
            width: width,
            height: stretchedHeight
        )
        let containerBounds = heroArtworkContainer.bounds

        heroPosterImageView.transform = .identity
        if overscroll > 0 {
            heroPosterImageView.frame = containerBounds
            let stretchScale = min(1.0 + (overscroll / baseHeight) * 0.42, 1.32)
            heroPosterImageView.transform = CGAffineTransform(scaleX: stretchScale, y: stretchScale)
        } else {
            // Subtle 0.86x poster scroll parallax (1.0 - 0.86 = 0.14 counter-shift) vs 1.0x foreground depthTitleView
            let parallaxShift = UIAccessibility.isReduceMotionEnabled
                ? 0
                : min(max(0, offsetY), baseHeight) * 0.14
            heroPosterImageView.frame = CGRect(
                x: 0,
                y: parallaxShift,
                width: containerBounds.width,
                height: containerBounds.height
            )
        }

        let topVignetteH = min(max(110, view.safeAreaInsets.top + 52), containerBounds.height * 0.36)
        heroTopVignetteLayer.frame = CGRect(x: 0, y: 0, width: containerBounds.width, height: topVignetteH)

        let bottomScrimH = containerBounds.height * 0.56
        heroBottomScrimLayer.frame = CGRect(
            x: 0,
            y: containerBounds.height - bottomScrimH,
            width: containerBounds.width,
            height: bottomScrimH
        )

        heroArtworkMaskLayer.frame = containerBounds
        CATransaction.commit()
    }

    private func setupStatusBanner() {
        statusBannerCard.backgroundColor = MarcoColors.cardSurface
        statusBannerCard.applyContinuousCorners(MarcoRadii.card)
        statusBannerCard.applyHairlineBorder()

        let wrapper = wrapWithMargins(statusBannerCard)
        wrapper.isHidden = true
        statusBannerWrapper = wrapper
        mainStack.addArrangedSubview(wrapper)

        let vStack = UIStackView()
        vStack.translatesAutoresizingMaskIntoConstraints = false
        vStack.axis = .vertical
        vStack.spacing = 10

        let topRow = UIStackView(arrangedSubviews: [statusSpinner, statusLabel])
        topRow.axis = .horizontal
        topRow.spacing = 8
        topRow.alignment = .center

        statusSpinner.hidesWhenStopped = true
        statusLabel.font = MarcoTypography.cardSubtitle
        statusLabel.textColor = MarcoColors.primaryText
        statusLabel.numberOfLines = 0

        statusActionStack.axis = .horizontal
        statusActionStack.spacing = 10
        statusActionStack.alignment = .center
        statusActionStack.isHidden = true

        let searchBtn = UIButton(type: .system)
        searchBtn.setTitle("去搜索页查找", for: .normal)
        searchBtn.titleLabel?.font = MarcoTypography.caption
        searchBtn.backgroundColor = MarcoColors.accentTint
        searchBtn.setTitleColor(.white, for: .normal)
        searchBtn.applyContinuousCorners(10)
        searchBtn.contentEdgeInsets = UIEdgeInsets(top: 7, left: 12, bottom: 7, right: 12)
        searchBtn.addTarget(self, action: #selector(handleJumpToSearchForTitle), for: .touchUpInside)

        let importSubBtn = UIButton(type: .system)
        importSubBtn.setTitle("导入订阅", for: .normal)
        importSubBtn.titleLabel?.font = MarcoTypography.caption
        importSubBtn.backgroundColor = MarcoColors.subtleFill
        importSubBtn.setTitleColor(MarcoColors.primaryText, for: .normal)
        importSubBtn.applyContinuousCorners(10)
        importSubBtn.contentEdgeInsets = UIEdgeInsets(top: 7, left: 12, bottom: 7, right: 12)
        importSubBtn.addTarget(self, action: #selector(handleOpenSubscriptionImport), for: .touchUpInside)

        let statusSpacer = UIView()
        statusSpacer.translatesAutoresizingMaskIntoConstraints = false
        statusSpacer.heightAnchor.constraint(equalToConstant: 1).isActive = true
        statusActionStack.addArrangedSubview(searchBtn)
        statusActionStack.addArrangedSubview(importSubBtn)
        statusActionStack.addArrangedSubview(statusSpacer)

        vStack.addArrangedSubview(topRow)
        vStack.addArrangedSubview(statusActionStack)
        statusBannerCard.addSubview(vStack)

        NSLayoutConstraint.activate([
            vStack.topAnchor.constraint(equalTo: statusBannerCard.topAnchor, constant: 12),
            vStack.leadingAnchor.constraint(equalTo: statusBannerCard.leadingAnchor, constant: 14),
            vStack.trailingAnchor.constraint(equalTo: statusBannerCard.trailingAnchor, constant: -14),
            vStack.bottomAnchor.constraint(equalTo: statusBannerCard.bottomAnchor, constant: -12),
        ])
    }

    private func setupTier1SourceSwitcher() {
        tier1Section.translatesAutoresizingMaskIntoConstraints = false
        mainStack.addArrangedSubview(tier1Section)

        tier1TitleLabel.translatesAutoresizingMaskIntoConstraints = false
        tier1TitleLabel.text = "片源站点"
        tier1TitleLabel.font = MarcoTypography.cardTitle
        tier1TitleLabel.textColor = MarcoColors.secondaryText
        tier1Section.addSubview(tier1TitleLabel)

        tier1Spinner.translatesAutoresizingMaskIntoConstraints = false
        tier1Spinner.hidesWhenStopped = true
        tier1Spinner.transform = CGAffineTransform(scaleX: 0.72, y: 0.72)
        tier1Section.addSubview(tier1Spinner)

        tier1Scroll.translatesAutoresizingMaskIntoConstraints = false
        tier1Scroll.showsHorizontalScrollIndicator = false
        tier1Section.addSubview(tier1Scroll)

        tier1Stack.translatesAutoresizingMaskIntoConstraints = false
        tier1Stack.axis = .horizontal
        tier1Stack.spacing = 8
        tier1Stack.alignment = .center
        tier1Scroll.addSubview(tier1Stack)

        NSLayoutConstraint.activate([
            tier1TitleLabel.topAnchor.constraint(equalTo: tier1Section.topAnchor),
            tier1TitleLabel.leadingAnchor.constraint(equalTo: tier1Section.safeAreaLayoutGuide.leadingAnchor, constant: 16),

            tier1Spinner.centerYAnchor.constraint(equalTo: tier1TitleLabel.centerYAnchor),
            tier1Spinner.leadingAnchor.constraint(equalTo: tier1TitleLabel.trailingAnchor, constant: 6),

            tier1Scroll.topAnchor.constraint(equalTo: tier1TitleLabel.bottomAnchor, constant: 8),
            tier1Scroll.leadingAnchor.constraint(equalTo: tier1Section.leadingAnchor),
            tier1Scroll.trailingAnchor.constraint(equalTo: tier1Section.trailingAnchor),
            tier1Scroll.heightAnchor.constraint(equalToConstant: 36),
            tier1Scroll.bottomAnchor.constraint(equalTo: tier1Section.bottomAnchor),

            tier1Stack.topAnchor.constraint(equalTo: tier1Scroll.topAnchor),
            tier1Stack.bottomAnchor.constraint(equalTo: tier1Scroll.bottomAnchor),
            tier1Stack.leadingAnchor.constraint(equalTo: tier1Scroll.leadingAnchor, constant: 16),
            tier1Stack.trailingAnchor.constraint(equalTo: tier1Scroll.trailingAnchor, constant: -16),
            tier1Stack.heightAnchor.constraint(equalTo: tier1Scroll.heightAnchor),
        ])
    }

    private func setupTier2LineSwitcher() {
        tier2Section.translatesAutoresizingMaskIntoConstraints = false
        mainStack.addArrangedSubview(tier2Section)

        tier2TitleLabel.translatesAutoresizingMaskIntoConstraints = false
        tier2TitleLabel.text = "播放线路"
        tier2TitleLabel.font = MarcoTypography.cardTitle
        tier2TitleLabel.textColor = MarcoColors.secondaryText
        tier2Section.addSubview(tier2TitleLabel)

        tier2DriveSortButton.translatesAutoresizingMaskIntoConstraints = false
        tier2DriveSortButton.setTitle("网盘排序", for: .normal)
        tier2DriveSortButton.setImage(MarcoSymbols.image("arrow.up.arrow.down", pointSize: 11, weight: .semibold), for: .normal)
        tier2DriveSortButton.titleLabel?.font = MarcoTypography.caption
        tier2DriveSortButton.tintColor = MarcoColors.accentTint
        tier2DriveSortButton.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.12)
        tier2DriveSortButton.applyContinuousCorners(11)
        tier2DriveSortButton.contentEdgeInsets = UIEdgeInsets(top: 4, left: 9, bottom: 4, right: 9)
        tier2DriveSortButton.addTarget(self, action: #selector(handleOpenDrivePrioritySheet), for: .touchUpInside)
        tier2Section.addSubview(tier2DriveSortButton)

        tier2Scroll.translatesAutoresizingMaskIntoConstraints = false
        tier2Scroll.showsHorizontalScrollIndicator = false
        tier2Section.addSubview(tier2Scroll)

        tier2Stack.translatesAutoresizingMaskIntoConstraints = false
        tier2Stack.axis = .horizontal
        tier2Stack.spacing = 8
        tier2Stack.alignment = .center
        tier2Scroll.addSubview(tier2Stack)

        NSLayoutConstraint.activate([
            tier2TitleLabel.topAnchor.constraint(equalTo: tier2Section.topAnchor),
            tier2TitleLabel.leadingAnchor.constraint(equalTo: tier2Section.safeAreaLayoutGuide.leadingAnchor, constant: 16),

            tier2DriveSortButton.centerYAnchor.constraint(equalTo: tier2TitleLabel.centerYAnchor),
            tier2DriveSortButton.trailingAnchor.constraint(equalTo: tier2Section.safeAreaLayoutGuide.trailingAnchor, constant: -16),

            tier2Scroll.topAnchor.constraint(equalTo: tier2TitleLabel.bottomAnchor, constant: 8),
            tier2Scroll.leadingAnchor.constraint(equalTo: tier2Section.leadingAnchor),
            tier2Scroll.trailingAnchor.constraint(equalTo: tier2Section.trailingAnchor),
            tier2Scroll.heightAnchor.constraint(equalToConstant: 36),
            tier2Scroll.bottomAnchor.constraint(equalTo: tier2Section.bottomAnchor),

            tier2Stack.topAnchor.constraint(equalTo: tier2Scroll.topAnchor),
            tier2Stack.bottomAnchor.constraint(equalTo: tier2Scroll.bottomAnchor),
            tier2Stack.leadingAnchor.constraint(equalTo: tier2Scroll.leadingAnchor, constant: 16),
            tier2Stack.trailingAnchor.constraint(equalTo: tier2Scroll.trailingAnchor, constant: -16),
            tier2Stack.heightAnchor.constraint(equalTo: tier2Scroll.heightAnchor),
        ])
    }

    private func setupNoticeBanner() {
        noticeBannerCard.backgroundColor = MarcoColors.ratingGold.withAlphaComponent(0.14)
        noticeBannerCard.applyContinuousCorners(14)
        noticeBannerCard.applyHairlineBorder(color: MarcoColors.ratingGold.withAlphaComponent(0.38))

        let row = UIStackView(arrangedSubviews: [noticeLabel, noticeActionButton])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis = .horizontal
        row.spacing = 10
        row.alignment = .center

        noticeLabel.font = MarcoTypography.caption
        noticeLabel.textColor = MarcoColors.primaryText
        noticeLabel.numberOfLines = 0

        noticeActionButton.setTitle("管理网盘", for: .normal)
        noticeActionButton.titleLabel?.font = MarcoTypography.caption
        noticeActionButton.setTitleColor(MarcoColors.accentTint, for: .normal)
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
        let wrapper = wrapWithMargins(noticeBannerCard)
        wrapper.isHidden = true
        noticeBannerWrapper = wrapper
        mainStack.addArrangedSubview(wrapper)
    }

    private func setupMultiSeasonBar() {
        seasonSection.translatesAutoresizingMaskIntoConstraints = false
        seasonSection.isHidden = true
        mainStack.addArrangedSubview(seasonSection)

        seasonTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        seasonTitleLabel.text = "多季切换"
        seasonTitleLabel.font = MarcoTypography.cardTitle
        seasonTitleLabel.textColor = MarcoColors.secondaryText
        seasonSection.addSubview(seasonTitleLabel)

        seasonScroll.translatesAutoresizingMaskIntoConstraints = false
        seasonScroll.showsHorizontalScrollIndicator = false
        seasonSection.addSubview(seasonScroll)

        seasonStack.translatesAutoresizingMaskIntoConstraints = false
        seasonStack.axis = .horizontal
        seasonStack.spacing = 8
        seasonStack.alignment = .center
        seasonScroll.addSubview(seasonStack)

        NSLayoutConstraint.activate([
            seasonTitleLabel.topAnchor.constraint(equalTo: seasonSection.topAnchor),
            seasonTitleLabel.leadingAnchor.constraint(equalTo: seasonSection.safeAreaLayoutGuide.leadingAnchor, constant: 16),

            seasonScroll.topAnchor.constraint(equalTo: seasonTitleLabel.bottomAnchor, constant: 8),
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
    }

    private func setupDualRowEpisodesSection() {
        episodesSection.translatesAutoresizingMaskIntoConstraints = false
        mainStack.addArrangedSubview(episodesSection)

        // Header + Row 3 controls
        episodesHeaderLabel.font = MarcoTypography.sectionHeader
        episodesHeaderLabel.textColor = MarcoColors.primaryText
        episodesHeaderLabel.text = "选集与分集剧情"

        episodesCountLabel.font = MarcoTypography.caption
        episodesCountLabel.textColor = MarcoColors.tertiaryText

        sortOrderButton.titleLabel?.font = MarcoTypography.caption
        sortOrderButton.setTitleColor(MarcoColors.primaryText, for: .normal)
        sortOrderButton.backgroundColor = MarcoColors.subtleFill
        sortOrderButton.applyContinuousCorners(11)
        sortOrderButton.contentEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)
        sortOrderButton.addTarget(self, action: #selector(handleToggleEpisodeSort), for: .touchUpInside)

        scrapeTriggerButton.setTitle("手动匹配刮削", for: .normal)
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

        // Pagination strip (`1·50`, `51·100` when > 30 episodes)
        paginationScroll.translatesAutoresizingMaskIntoConstraints = false
        paginationScroll.showsHorizontalScrollIndicator = false
        paginationScroll.isHidden = true

        paginationStack.translatesAutoresizingMaskIntoConstraints = false
        paginationStack.axis = .horizontal
        paginationStack.spacing = 8
        paginationStack.alignment = .center
        paginationScroll.addSubview(paginationStack)

        // Row 1: Compact Horizontal Episode Index Pills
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

        // Row 2: Rich 16:9 Horizontal Stills Cards (220pt wide)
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

    // MARK: - Hydration Pipeline (Curated Bypass + Cross-Site Aggregation + Episode Enrichment)

    private var isLiveRoomDetail: Bool {
        if activeSite.isLiveRoomSource {
            return true
        }
        let displayVideo = effectiveVideoForDisplay
        if displayVideo.remarks.contains("直播") {
            return true
        }
        let lines = video.lines
        guard !lines.isEmpty else { return false }
        if lines.allSatisfy({ $0.name.contains("直播") }) {
            return true
        }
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

    private func isCuratedOrDoubanPlaceholder(_ site: CmsSite, video: CmsVideo) -> Bool {
        CuratedDiscoveryService.isCuratedSite(site)
            || site.key == "curated"
            || site.isDoubanSearchUtilitySite
            || CspBridge.isDoubanSite(site)
            || (video.lines.isEmpty && CmsClient.isGenericPlaceholderVodId(video.id))
    }

    private func startHydrationPipeline() {
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            if let rich = SimulatorDemoFixtures.videos.first(where: { $0.id == video.id }) {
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
            applyLineSortingAndScrape()
            populateDemoEpisodeMetadata()
            renderAllSections()
            return
        }
        #endif

        if isCuratedOrDoubanPlaceholder(activeSite, video: video) {
            resolveCuratedOrDoubanAcrossSites()
            return
        }

        fetchDetailForCurrentSite()
        // If `initialSources` already supplied multiple cross-site matches (e.g. from Search),
        // or this is a Live / 综合直播 room, skip redundant cross-site search completely!
        if aggregatedSources.count <= 1 && !isLiveRoomDetail {
            discoverAdditionalCrossSiteSourcesInBackground()
        }
    }

    private func resolveCuratedOrDoubanAcrossSites() {
        isResolvingCurated = true
        curatedResolutionFailed = false
        updateStatusBanner()

        let targetVideo = video
        let sitesPool = store.visibleAvailableSites()
        let cmsClient = store.cmsClient
        let storage = store.storage

        detailTask?.cancel()
        detailTask = Task { [weak self] in
            let resolved = await cmsClient.fetchPlayableDetailAcrossSites(
                video: targetVideo,
                sites: sitesPool,
                storage: storage
            )
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self = self else { return }
                self.isResolvingCurated = false
                if let hit = resolved {
                    self.activeSite = hit.site
                    self.video = hit.detail
                    let identity = WorkAggregationService.extractIdentity(from: hit.detail)
                    let ref = WorkSourceRef(site: hit.site, video: hit.detail, identity: identity, qualityScore: 90)
                    self.activeSourceId = ref.id
                    self.sourceDetailCache[ref.id] = hit.detail
                    if !self.aggregatedSources.contains(where: { $0.id == ref.id }) {
                        self.aggregatedSources.insert(ref, at: 0)
                    }
                    self.loadScrapeOverrides()
                    self.applyLineSortingAndScrape()
                    self.renderAllSections()
                    if !self.isLiveRoomDetail {
                        self.triggerAsyncEpisodeMetadataEnrichment()
                        self.discoverAdditionalCrossSiteSourcesInBackground()
                    }
                } else {
                    self.curatedResolutionFailed = true
                    self.updateStatusBanner()
                }
            }
        }
    }

    private func fetchDetailForCurrentSite() {
        if let cached = sourceDetailCache[activeSourceId], !cached.lines.isEmpty {
            video = cached
            applyLineSortingAndScrape()
            renderAllSections()
            if isLiveRoomDetail {
                aggregationTask?.cancel()
                isDiscoveringSources = false
                tier1Spinner.stopAnimating()
            } else {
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
            do {
                let hydrated = try await cmsClient.fetchDetailWithSameSiteRecovery(
                    site: targetSite,
                    video: targetVideo,
                    storage: storage
                )
                guard !Task.isCancelled else { return }
                await MainActor.run { [weak self] in
                    guard let self = self, self.activeSourceId == targetSourceId else { return }
                    self.video = hydrated
                    self.sourceDetailCache[targetSourceId] = hydrated
                    self.applyLineSortingAndScrape()
                    self.renderAllSections()
                    if self.isLiveRoomDetail {
                        self.aggregationTask?.cancel()
                        self.isDiscoveringSources = false
                        self.tier1Spinner.stopAnimating()
                    } else {
                        self.triggerAsyncEpisodeMetadataEnrichment()
                    }
                }
            } catch {
                // Keep initial preview metadata cleanly without breaking UI.
            }
        }
    }

    private func discoverAdditionalCrossSiteSourcesInBackground() {
        guard !isLiveRoomDetail else {
            aggregationTask?.cancel()
            isDiscoveringSources = false
            tier1Spinner.stopAnimating()
            return
        }
        let query = CspBridge.searchTitleForVideo(video)
        guard !query.isEmpty else { return }
        let targetIdentity = WorkAggregationService.extractIdentity(from: video)
        let baseVideo = video
        let currentSiteKey = activeSite.key
        let existingKeys = Set(aggregatedSources.map(\.siteIdentityKey))

        let candidateSites = store.visibleAvailableSites().filter { site in
            site.supported
                && site.searchable
                && !site.isBannerNoticeSite
                && !site.isPickerHiddenUtilitySite
                && !site.isDoubanSearchUtilitySite
                && !CuratedDiscoveryService.isCuratedSite(site)
                && site.key != currentSiteKey
                && !existingKeys.contains("\(site.subscriptionId):\(site.key)")
        }
        guard !candidateSites.isEmpty else { return }

        isDiscoveringSources = true
        tier1Spinner.startAnimating()

        let cappedSites = Array(candidateSites.prefix(10))
        let cmsClient = store.cmsClient
        let storage = store.storage

        aggregationTask?.cancel()
        aggregationTask = Task { [weak self] in
            await withTaskGroup(of: (sameWork: [WorkSourceRef], seasons: [SiblingSeasonItem]).self) { group in
                var nextIdx = 0
                let maxConcurrent = 4

                func enqueue() {
                    guard nextIdx < cappedSites.count else { return }
                    let site = cappedSites[nextIdx]
                    nextIdx += 1
                    group.addTask {
                        guard let hits = try? await cmsClient.search(site: site, keyword: query, page: 1, storage: storage) else {
                            return ([], [])
                        }
                        var refs: [WorkSourceRef] = []
                        var seasons: [SiblingSeasonItem] = []
                        for hit in hits {
                            let candId = WorkAggregationService.extractIdentity(from: hit)
                            if WorkAggregationService.isSameWorkIdentity(targetIdentity, candId) {
                                refs.append(WorkSourceRef(site: site, video: hit, identity: candId))
                            } else if let seasonMatch = WorkAggregationService.isSameFranchiseSeasonCandidate(base: baseVideo, candidate: hit),
                                      let sNum = seasonMatch.seasonNumber
                            {
                                seasons.append(SiblingSeasonItem(seasonNumber: sNum, label: seasonMatch.label, site: site, video: hit))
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
                            for ref in batch.sameWork where !self.aggregatedSources.contains(where: { $0.id == ref.id }) {
                                self.aggregatedSources.append(ref)
                                changedSources = true
                            }
                            var changedSeasons = false
                            for s in batch.seasons where !self.siblingSeasons.contains(where: { $0.seasonNumber == s.seasonNumber }) {
                                self.siblingSeasons.append(s)
                                changedSeasons = true
                            }
                            if changedSources {
                                self.rebuildTier1SourcePills()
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
                self?.isDiscoveringSources = false
                self?.tier1Spinner.stopAnimating()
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

    // MARK: - Line Sorting, Override Application & Episode Ordering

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
        selectPreferredLineIndex()
        rebuildEpisodeOrderingForCurrentLine()
    }

    private func selectPreferredLineIndex() {
        guard !video.lines.isEmpty else {
            selectedLineIndex = 0
            return
        }
        if let hist = matchingWatchHistory(),
           let matched = video.lines.firstIndex(where: {
               (!hist.lineId.isEmpty && $0.id == hist.lineId) || (!hist.line.isEmpty && $0.name == hist.line)
           })
        {
            selectedLineIndex = matched
            return
        }
        let prefLine = store.storage.preferences().preferredLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if !prefLine.isEmpty, let idx = video.lines.firstIndex(where: { $0.name == prefLine }) {
            selectedLineIndex = idx
            return
        }
        selectedLineIndex = min(max(0, selectedLineIndex), video.lines.count - 1)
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

        // Seed baseline local metadata from filenames if remote metadata not yet present.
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
        if let explicit = autoResumeHistory { return explicit }
        return store.storage.watchHistory().first {
            store.storage.matchesSiteKey($0.site, site: activeSite) && $0.id == video.id
        }
    }

    // MARK: - Section Rendering

    private func renderAllSections() {
        renderHeroSection()
        updateStatusBanner()
        rebuildTier1SourcePills()
        rebuildTier2LinePills()
        updateNoticeBanner()
        rebuildMultiSeasonBar()
        renderEpisodesSection()
        renderCastSection()
    }

    private func applyCinemaBackdropColor(_ color: UIColor?, animated: Bool) {
        ambientGlowView.isHidden = false
        ambientGlowView.configureFullScreenCinemaBackdrop(
            fadeSpan: cinemaBackdropFadeSpan,
            animated: false
        )
        ambientGlowView.setDominantColor(color, animated: animated)
        let fadeProgress = ambientGlowView.updateCinemaBackdropScrollOffset(scrollView.contentOffset.y)
        updateAtmosphereInkForFadeProgress(fadeProgress)
    }

    private func applyResolvedHeroArtwork(
        _ image: UIImage,
        sourceUrl: String?,
        headers: [String: String],
        isPrivate: Bool,
        isRegular: Bool,
        expectedGen: UInt64,
        crossfade: Bool,
        animateBackdrop: Bool
    ) {
        guard heroArtworkLoadGeneration == expectedGen else { return }
        let isSameImage = (heroPosterImageView.image === image)
        hasLoadedRealHeroArtwork = true
        if !isRegular || currentPosterImage == nil {
            currentPosterImage = image
        }
        if !isSameImage {
            if crossfade && !UIAccessibility.isReduceMotionEnabled {
                UIView.transition(
                    with: heroPosterImageView,
                    duration: 0.22,
                    options: [.transitionCrossDissolve, .allowUserInteraction]
                ) {
                    self.heroPosterImageView.image = image
                }
            } else {
                heroPosterImageView.image = image
            }
        }
        PosterImageLoader.shared.cinemaBackdropColor(
            for: image,
            urlString: sourceUrl,
            headers: headers,
            isPrivate: isPrivate
        ) { [weak self] backdropColor in
            guard let self = self, self.heroArtworkLoadGeneration == expectedGen else { return }
            self.applyCinemaBackdropColor(backdropColor, animated: animateBackdrop)
        }
    }

    private func applyResolvedPadPoster(_ image: UIImage, expectedGen: UInt64, crossfade: Bool) {
        guard heroArtworkLoadGeneration == expectedGen else { return }
        currentPosterImage = image
        guard padPosterImageView.image !== image else { return }
        if crossfade && !UIAccessibility.isReduceMotionEnabled {
            UIView.transition(
                with: padPosterImageView,
                duration: 0.22,
                options: [.transitionCrossDissolve, .allowUserInteraction]
            ) {
                self.padPosterImageView.image = image
            }
        } else {
            padPosterImageView.image = image
        }
    }

    private func renderHeroSection() {
        let displayVideo = effectiveVideoForDisplay
        let isPrivate = activeSite.isEffectivelyPrivate || store.isPrivacySpaceUnlocked
        let siteHeaders = activeSite.headers
        let isRegular = traitCollection.horizontalSizeClass == .regular
        let isCompactVertical = traitCollection.verticalSizeClass == .compact
        let tmdbApiKey = isPrivate ? "" : store.storage.tmdbApiKey()

        let safeWidth = max(view.bounds.width - view.safeAreaInsets.left - view.safeAreaInsets.right, 240)
        let titleMaxWidth: CGFloat = isRegular
            ? min(max(safeWidth - 260, 260), 460)
            : min(max(safeWidth - 40, 240), isCompactVertical ? 460 : 340)
        let titleMaxHeight: CGFloat = isCompactVertical ? 56 : (isRegular ? 84 : 74)
        depthTitleView.configure(
            video: displayVideo,
            override: activeSeriesOverride,
            headers: siteHeaders,
            tmdbApiKey: tmdbApiKey,
            isPrivate: isPrivate,
            maxWidth: titleMaxWidth,
            maxHeight: titleMaxHeight,
            alignment: isRegular ? .left : .center
        )
        depthTitleView.accessibilityLabel = displayVideo.title

        floatingNavTitleLabel.text = displayVideo.title
        navigationItem.title = ""
        updateFloatingChromeForScroll()

        mediaBadgeRow.alignment = isRegular ? .left : .center
        mediaBadgeRow.configure(
            video: displayVideo,
            line: currentActiveLine,
            maxBadges: 7,
            compact: false
        )

        var metaParts: [String] = []
        if !displayVideo.year.isEmpty { metaParts.append(displayVideo.year) }
        if !displayVideo.area.isEmpty { metaParts.append(displayVideo.area) }
        if !displayVideo.director.isEmpty { metaParts.append("导演 \(displayVideo.director)") }
        if !displayVideo.tag.isEmpty { metaParts.append(displayVideo.tag) }
        heroMetaLabel.text = metaParts.joined(separator: " · ")
        heroMetaLabel.isHidden = metaParts.isEmpty

        if let hist = matchingWatchHistory() {
            let pct = Int((hist.progressFraction * 100).rounded())
            let epLabel = hist.episode.isEmpty ? "第 \(hist.index + 1) 集" : hist.episode
            primaryPlayButton.setContent(title: "继续观看 \(epLabel)", symbolName: "play.fill")
            resumeBannerLabel.text = pct > 0 ? "上次观看至 \(epLabel) · 已看 \(pct)%" : "上次观看：\(epLabel)"
            resumeBannerLabel.isHidden = false
        } else {
            primaryPlayButton.setContent(title: "立即播放", symbolName: "play.fill")
            resumeBannerLabel.isHidden = true
        }

        let isFav = store.storage.isFavorite(site: activeSite.key, id: video.id)
        favoriteButton.setContent(
            title: isFav ? "已收藏" : "收藏",
            symbolName: isFav ? "heart.fill" : "heart"
        )
        aiBriefButton.isHidden = isPrivate

        let rawSynopsis = displayVideo.description.trimmingCharacters(in: .whitespacesAndNewlines)
        synopsisLabel.text = rawSynopsis.isEmpty ? "暂无剧情简介" : rawSynopsis
        synopsisLabel.numberOfLines = isSynopsisExpanded ? 0 : 2
        let needsToggle = rawSynopsis.count > 44
        synopsisToggleButton.isHidden = !needsToggle
        synopsisToggleButton.setTitle(isSynopsisExpanded ? "收起简介" : "展开全部", for: .normal)
        heroInfoStack.setCustomSpacing(needsToggle ? 4 : 14, after: synopsisLabel)
        heroInfoStack.setCustomSpacing(14, after: synopsisToggleButton)

        // Full-bleed Ultra-HD Hero Artwork (unified 2600px for both iPhone & iPad with auto UHD crossfade)
        posterToken?.cancel()
        posterToken = nil
        padPosterToken?.cancel()
        padPosterToken = nil
        heroArtworkLoadGeneration &+= 1
        let expectedGen = heroArtworkLoadGeneration
        hasLoadedRealHeroArtwork = false

        let cleanPosterUrl = displayVideo.poster.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBackdropUrl = resolvedSeriesBackdropFallbackUrl
        let primaryHeroUrl: String
        let secondaryHeroUrl: String?
        if isRegular {
            primaryHeroUrl = !cleanBackdropUrl.isEmpty ? cleanBackdropUrl : cleanPosterUrl
            secondaryHeroUrl = (!cleanPosterUrl.isEmpty && cleanPosterUrl != primaryHeroUrl) ? cleanPosterUrl : nil
        } else {
            primaryHeroUrl = !cleanPosterUrl.isEmpty ? cleanPosterUrl : cleanBackdropUrl
            secondaryHeroUrl = (!cleanBackdropUrl.isEmpty && cleanBackdropUrl != primaryHeroUrl) ? cleanBackdropUrl : nil
        }

        let heroMaxPx: CGFloat = 2600
        let heroPlaceholder = PosterImageLoader.makeStudioPlaceholder(
            title: displayVideo.title,
            subtitle: displayVideo.remarks,
            seed: displayVideo.id,
            aspectRatio: isRegular ? (16.0 / 9.0) : (2.0 / 3.0),
            includeText: false
        )

        let cachedUhdHero = PosterImageLoader.shared.cachedImage(
            urlString: primaryHeroUrl,
            headers: siteHeaders,
            isPrivate: isPrivate,
            title: displayVideo.title,
            year: displayVideo.year,
            preferHighRes: true,
            maxPixelDimension: heroMaxPx
        )
        let cachedHeroPreview: UIImage? = cachedUhdHero ?? PosterImageLoader.shared.cachedImage(
            urlString: primaryHeroUrl,
            headers: siteHeaders,
            isPrivate: isPrivate,
            title: displayVideo.title,
            year: displayVideo.year
        )

        if let initialHero = cachedHeroPreview {
            hasLoadedRealHeroArtwork = true
            heroPosterImageView.image = initialHero
            if !isRegular || currentPosterImage == nil {
                currentPosterImage = initialHero
            }
            if let cachedBackdrop = PosterImageLoader.shared.cachedCinemaBackdropColor(
                for: primaryHeroUrl,
                headers: siteHeaders,
                isPrivate: isPrivate
            ) {
                applyCinemaBackdropColor(cachedBackdrop, animated: false)
            } else {
                PosterImageLoader.shared.cinemaBackdropColor(
                    for: initialHero,
                    urlString: primaryHeroUrl,
                    headers: siteHeaders,
                    isPrivate: isPrivate
                ) { [weak self] backdropColor in
                    guard let self = self, self.heroArtworkLoadGeneration == expectedGen else { return }
                    self.applyCinemaBackdropColor(backdropColor, animated: false)
                }
            }
        } else {
            heroPosterImageView.image = heroPlaceholder
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let backdropColor = MarcoDominantColorExtractor.extractCinemaBackdropColor(from: heroPlaceholder)
                DispatchQueue.main.async {
                    guard let self = self,
                          self.heroArtworkLoadGeneration == expectedGen,
                          !self.hasLoadedRealHeroArtwork
                    else { return }
                    self.applyCinemaBackdropColor(backdropColor, animated: false)
                }
            }
        }

        posterToken = PosterImageLoader.shared.loadImage(
            urlString: primaryHeroUrl,
            headers: siteHeaders,
            isPrivate: isPrivate,
            title: displayVideo.title,
            year: displayVideo.year,
            preferHighRes: true,
            maxPixelDimension: heroMaxPx,
            onHighResUpgrade: { [weak self] upgradedImg in
                self?.applyResolvedHeroArtwork(
                    upgradedImg,
                    sourceUrl: nil,
                    headers: siteHeaders,
                    isPrivate: isPrivate,
                    isRegular: isRegular,
                    expectedGen: expectedGen,
                    crossfade: true,
                    animateBackdrop: true
                )
            }
        ) { [weak self] img in
            guard let self = self, self.heroArtworkLoadGeneration == expectedGen else { return }
            if let img = img {
                let shouldCrossfade = (self.heroPosterImageView.image !== img)
                self.applyResolvedHeroArtwork(
                    img,
                    sourceUrl: primaryHeroUrl,
                    headers: siteHeaders,
                    isPrivate: isPrivate,
                    isRegular: isRegular,
                    expectedGen: expectedGen,
                    crossfade: shouldCrossfade,
                    animateBackdrop: shouldCrossfade
                )
            } else if let fallbackUrl = secondaryHeroUrl {
                self.posterToken = PosterImageLoader.shared.loadImage(
                    urlString: fallbackUrl,
                    headers: siteHeaders,
                    isPrivate: isPrivate,
                    title: displayVideo.title,
                    year: displayVideo.year,
                    preferHighRes: true,
                    maxPixelDimension: heroMaxPx,
                    onHighResUpgrade: { [weak self] upgradedFallback in
                        self?.applyResolvedHeroArtwork(
                            upgradedFallback,
                            sourceUrl: nil,
                            headers: siteHeaders,
                            isPrivate: isPrivate,
                            isRegular: isRegular,
                            expectedGen: expectedGen,
                            crossfade: true,
                            animateBackdrop: true
                        )
                    }
                ) { [weak self] fallbackImg in
                    guard let self = self,
                          self.heroArtworkLoadGeneration == expectedGen,
                          let fallbackImg = fallbackImg
                    else { return }
                    let shouldCrossfade = (self.heroPosterImageView.image !== fallbackImg)
                    self.applyResolvedHeroArtwork(
                        fallbackImg,
                        sourceUrl: fallbackUrl,
                        headers: siteHeaders,
                        isPrivate: isPrivate,
                        isRegular: isRegular,
                        expectedGen: expectedGen,
                        crossfade: shouldCrossfade,
                        animateBackdrop: shouldCrossfade
                    )
                }
            }
        }

        // iPad Regular crisp 2:3 Ultra-HD poster artwork overlay (2600px)
        if isRegular {
            let cachedUhdPadPoster = PosterImageLoader.shared.cachedImage(
                urlString: cleanPosterUrl,
                headers: siteHeaders,
                isPrivate: isPrivate,
                title: displayVideo.title,
                year: displayVideo.year,
                preferHighRes: true,
                maxPixelDimension: heroMaxPx
            )
            let cachedPadPreview = cachedUhdPadPoster ?? PosterImageLoader.shared.cachedImage(
                urlString: cleanPosterUrl,
                headers: siteHeaders,
                isPrivate: isPrivate,
                title: displayVideo.title,
                year: displayVideo.year
            )

            if let cachedPadPoster = cachedPadPreview {
                currentPosterImage = cachedPadPoster
                padPosterImageView.image = cachedPadPoster
            } else {
                padPosterImageView.image = PosterImageLoader.makeStudioPlaceholder(
                    title: displayVideo.title,
                    subtitle: displayVideo.remarks,
                    seed: displayVideo.id,
                    aspectRatio: 2.0 / 3.0,
                    includeText: false
                )
            }

            padPosterToken = PosterImageLoader.shared.loadImage(
                urlString: cleanPosterUrl,
                headers: siteHeaders,
                isPrivate: isPrivate,
                title: displayVideo.title,
                year: displayVideo.year,
                preferHighRes: true,
                maxPixelDimension: heroMaxPx,
                onHighResUpgrade: { [weak self] upgradedImg in
                    self?.applyResolvedPadPoster(upgradedImg, expectedGen: expectedGen, crossfade: true)
                }
            ) { [weak self] img in
                guard let self = self, let img = img else { return }
                let shouldCrossfade = (self.padPosterImageView.image !== img)
                self.applyResolvedPadPoster(img, expectedGen: expectedGen, crossfade: shouldCrossfade)
            }
        }
    }

    private func updateStatusBanner() {
        if isResolvingCurated {
            statusBannerWrapper?.isHidden = false
            statusBannerCard.isHidden = false
            statusSpinner.startAnimating()
            statusLabel.text = "正在跨站检索《\(video.title)》的可播放片源…"
            statusActionStack.isHidden = true
        } else if curatedResolutionFailed {
            statusBannerWrapper?.isHidden = false
            statusBannerCard.isHidden = false
            statusSpinner.stopAnimating()
            statusLabel.text = "当前已启用片源中暂未直接匹配到《\(video.title)》，可前往搜索页手动检索或检查订阅源。"
            statusActionStack.isHidden = false
        } else {
            statusSpinner.stopAnimating()
            statusBannerCard.isHidden = true
            statusBannerWrapper?.isHidden = true
        }
    }

    private func rebuildTier1SourcePills() {
        for sub in tier1Stack.arrangedSubviews {
            tier1Stack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }
        let shouldShow = !aggregatedSources.isEmpty
        tier1Section.isHidden = !shouldShow
        tier1TitleLabel.text = aggregatedSources.count > 1 ? "片源站点（共 \(aggregatedSources.count) 个）" : "当前片源站点"

        for ref in aggregatedSources {
            let isSelected = ref.id == activeSourceId
            let chip = UIButton(type: .system)
            var title = ref.sourceLabel
            if let cached = sourceDetailCache[ref.id], !cached.lines.isEmpty {
                title += " · \(cached.lines.count)线"
            } else if !ref.video.remarks.isEmpty {
                let firstPart = ref.video.remarks.components(separatedBy: "·").first ?? ref.video.remarks
                let shortRemark = String(firstPart.trimmingCharacters(in: .whitespacesAndNewlines).prefix(8))
                    .trimmingCharacters(in: CharacterSet(charactersIn: " ·•/|-"))
                if !shortRemark.isEmpty {
                    title += " · \(shortRemark)"
                }
            }
            chip.setTitle(title, for: .normal)
            chip.titleLabel?.font = UIFont.systemFont(ofSize: 12.5, weight: isSelected ? .bold : .medium)
            chip.setTitleColor(isSelected ? .white : MarcoColors.primaryText, for: .normal)
            chip.backgroundColor = isSelected ? MarcoColors.accentTint : MarcoColors.cardSurface
            chip.applyContinuousCorners(16)
            if !isSelected {
                chip.applyHairlineBorder()
            }
            chip.contentEdgeInsets = UIEdgeInsets(top: 7, left: 13, bottom: 7, right: 13)
            chip.addAction(UIAction { [weak self] _ in
                self?.switchToSource(ref)
            }, for: .touchUpInside)
            tier1Stack.addArrangedSubview(chip)
        }
    }

    private func rebuildTier2LinePills() {
        for sub in tier2Stack.arrangedSubviews {
            tier2Stack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }
        tier2Section.isHidden = video.lines.isEmpty

        for (idx, line) in video.lines.enumerated() {
            let isSelected = idx == selectedLineIndex
            let driveKey = line.netdiskDriveKey
            let chip = UIButton(type: .system)

            var labelText = line.name
            if let dk = driveKey {
                let shortDrive = IOSDrivePrioritySheetViewController.driveShortName(for: dk)
                let logged = store.storage.isNetdiskLoggedIn(dk)
                let prefix = logged ? "● \(shortDrive)" : "○ \(shortDrive)"
                if !labelText.contains(shortDrive) {
                    labelText = "\(prefix) · \(labelText)"
                } else {
                    labelText = "\(logged ? "●" : "○") \(labelText)"
                }
            }
            labelText += "（\(line.episodes.count)集）"

            chip.setTitle(labelText, for: .normal)
            chip.titleLabel?.font = UIFont.systemFont(ofSize: 12.5, weight: isSelected ? .bold : .medium)
            if isSelected {
                let brandBg = driveKey.map { IOSDrivePrioritySheetViewController.driveBrandColor(for: $0) } ?? MarcoColors.accentTint
                chip.backgroundColor = brandBg
                chip.setTitleColor(.white, for: .normal)
            } else {
                chip.backgroundColor = MarcoColors.cardSurface
                chip.setTitleColor(MarcoColors.primaryText, for: .normal)
                chip.applyHairlineBorder()
            }
            chip.applyContinuousCorners(16)
            chip.contentEdgeInsets = UIEdgeInsets(top: 7, left: 12, bottom: 7, right: 12)
            chip.addAction(UIAction { [weak self] _ in
                self?.selectLine(at: idx)
            }, for: .touchUpInside)
            tier2Stack.addArrangedSubview(chip)
        }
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
                    SiblingSeasonItem(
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

        // Range pagination chips when > 30 episodes (`1·50`, `51·100` or `1·30`, `31·N`)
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
                }, for: .touchUpInside)
                paginationStack.addArrangedSubview(chip)
            }
        } else {
            paginationScroll.isHidden = true
        }

        pillsCollectionView.reloadData()
        stillsCollectionView.reloadData()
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

    // MARK: - User Actions & Switching

    private func switchToSource(_ ref: WorkSourceRef) {
        guard ref.id != activeSourceId else { return }
        MarcoHaptics.selection()
        let nextVideo = sourceDetailCache[ref.id] ?? ref.video
        if nextVideo.poster != video.poster {
            currentPosterImage = nil
        }
        activeSourceId = ref.id
        activeSite = ref.site
        video = nextVideo
        selectedLineIndex = 0
        selectedPage = 0
        focusedVisibleIndex = 0
        loadScrapeOverrides()
        applyLineSortingAndScrape()
        renderAllSections()
        fetchDetailForCurrentSite()
    }

    private func switchToSiblingSeason(_ item: SiblingSeasonItem) {
        guard !(item.video.id == video.id && item.site.key == activeSite.key) else { return }
        MarcoHaptics.selection()
        if item.video.poster != video.poster {
            currentPosterImage = nil
        }
        activeSite = item.site
        video = item.video
        let ref = WorkSourceRef(site: item.site, video: item.video, identity: WorkAggregationService.extractIdentity(from: item.video))
        activeSourceId = ref.id
        if !aggregatedSources.contains(where: { $0.id == ref.id }) {
            aggregatedSources.insert(ref, at: 0)
        }
        selectedLineIndex = 0
        selectedPage = 0
        focusedVisibleIndex = 0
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
        rebuildTier2LinePills()
        updateNoticeBanner()
        rebuildMultiSeasonBar()
        renderEpisodesSection()
        mediaBadgeRow.configure(video: effectiveVideoForDisplay, line: currentActiveLine, maxBadges: 7, compact: false)
    }

    @objc private func toggleSynopsisExpansion() {
        MarcoHaptics.light()
        isSynopsisExpanded.toggle()
        synopsisLabel.numberOfLines = isSynopsisExpanded ? 0 : 2
        synopsisToggleButton.setTitle(isSynopsisExpanded ? "收起简介" : "展开全部", for: .normal)
        if UIAccessibility.isReduceMotionEnabled {
            view.layoutIfNeeded()
        } else {
            UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
                self.view.layoutIfNeeded()
            }
        }
    }

    @objc private func handleToggleEpisodeSort() {
        MarcoHaptics.selection()
        isDescending.toggle()
        store.storage.updatePreferences { $0.episodesDescending = isDescending }
        selectedPage = 0
        focusedVisibleIndex = 0
        rebuildEpisodeOrderingForCurrentLine()
        renderEpisodesSection()
    }

    @objc private func handlePlayPrimary() {
        MarcoHaptics.medium()
        guard let line = currentActiveLine, !line.episodes.isEmpty else {
            showAlert(title: "暂无可播放线路", message: "当前片源未返回有效的播放线路，可切换上方其他片源站点或前往搜索页。")
            return
        }
        let hist = matchingWatchHistory()
        let epIdx = min(max(0, hist?.index ?? (orderedEpisodeIndices.first ?? 0)), line.episodes.count - 1)
        let posMs = hist?.resumePosition ?? 0
        launchPlayer(lineIndex: selectedLineIndex, episodeIndex: epIdx, startPositionMs: posMs)
    }

    private func launchPlayer(lineIndex: Int, episodeIndex: Int, startPositionMs: Int) {
        let displayVideo = effectiveVideoForDisplay
        let liveMode = isLiveRoomDetail
        store.presentPlayer(
            from: self,
            video: displayVideo,
            site: activeSite,
            lines: video.lines,
            initialLineIndex: lineIndex,
            initialEpisodeIndex: episodeIndex,
            startPositionMs: liveMode ? 0 : startPositionMs,
            isLive: liveMode,
            liveChannelName: liveMode ? displayVideo.title : nil
        )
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
        renderHeroSection()

        if let window = view.window {
            FavoritePostcardFlightOverlay.play(
                in: window,
                video: effectiveVideoForDisplay,
                posterImage: currentPosterImage ?? heroPosterImageView.image,
                isFavorite: nowFav
            )
        }
    }

    @objc private func handleOpenDrivePrioritySheet() {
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

    @objc private func handleOpenAiWatchBrief() {
        MarcoHaptics.selection()
        guard !activeSite.isEffectivelyPrivate && !store.isPrivacySpaceUnlocked else {
            showAlert(title: "隐私保护", message: "隐私空间已自动熔断外部 AI 网络调用。")
            return
        }
        guard store.isAiLabUnlocked else {
            showAlert(title: "AI 观影实验室未解锁", message: "请先前往「设置 → AI 观影实验室」输入口令解锁后再使用无剧透观影导览。")
            return
        }
        let aiCfg = store.storage.aiConfig()
        guard aiCfg.enabled && aiCfg.spoilerFreeRecapEnabled else {
            showAlert(title: "AI 观影导览未开启", message: "请前往「设置 → AI 观影实验室」开启 AI 观影能力与「无剧透观影导览」。")
            return
        }

        let loading = UIAlertController(title: "AI 观影导览", message: "正在生成无剧透观影看点…", preferredStyle: .alert)
        present(loading, animated: true)

        let displayVideo = effectiveVideoForDisplay
        let aiService = store.aiService
        Task {
            do {
                let res = try await aiService.complete(
                    systemPrompt: "你是一位克制专业的影评人，请用不超过120字的中文生成无剧透观影导览。",
                    userPrompt: "片名：\(displayVideo.title)\n年份：\(displayVideo.year)\n类型：\(displayVideo.tag)\n简介：\(displayVideo.description)",
                    preferFastModel: true,
                    isPrivateSpace: false
                )
                await MainActor.run {
                    loading.message = res.text
                    loading.addAction(UIAlertAction(title: "关闭", style: .default))
                }
            } catch {
                await MainActor.run {
                    loading.message = error.localizedDescription
                    loading.addAction(UIAlertAction(title: "关闭", style: .default))
                }
            }
        }
    }

    @objc private func handleJumpToSearchForTitle() {
        MarcoHaptics.selection()
        handleActorSelected(effectiveDisplayTitle)
    }

    @objc private func handleOpenConfigCenter() {
        MarcoHaptics.selection()
        ConfigCenterViewController.presentSheet(from: self, store: store)
    }

    @objc private func handleOpenSubscriptionImport() {
        MarcoHaptics.selection()
        AddResourceLibraryViewController.presentSubscriptionImportSheet(from: self, store: store) { [weak self] in
            guard let self = self else { return }
            if self.curatedResolutionFailed {
                self.resolveCuratedOrDoubanAcrossSites()
            } else {
                self.discoverAdditionalCrossSiteSourcesInBackground()
            }
        }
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

    // MARK: - Dual-Row Linked UICollectionViewDataSource & Delegate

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

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let pageIndices = currentPageEpisodeIndices
        guard indexPath.item < pageIndices.count else { return }
        let origIdx = pageIndices[indexPath.item]

        if collectionView === pillsCollectionView {
            MarcoHaptics.selection()
            if focusedVisibleIndex == indexPath.item {
                // Second tap on already-focused pill launches playback immediately.
                launchPlayer(lineIndex: selectedLineIndex, episodeIndex: origIdx, startPositionMs: 0)
                return
            }
            focusedVisibleIndex = indexPath.item
            pillsCollectionView.reloadData()
            stillsCollectionView.reloadData()
            stillsCollectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: true)
            pillsCollectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: true)
            return
        }

        // Tapping any 16:9 episode still card launches playback directly.
        MarcoHaptics.medium()
        focusedVisibleIndex = indexPath.item
        pillsCollectionView.reloadData()
        launchPlayer(lineIndex: selectedLineIndex, episodeIndex: origIdx, startPositionMs: 0)
    }

    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === self.scrollView else { return }
        let offsetY = scrollView.contentOffset.y
        updateHeroArtworkGeometry()
        depthTitleView.applyVerticalParallax(offsetY)
        let fadeProgress = ambientGlowView.updateCinemaBackdropScrollOffset(offsetY)
        updateFloatingChromeForScroll(fadeProgress: fadeProgress)
    }

    private func updateFloatingChromeForScroll(fadeProgress: CGFloat? = nil) {
        let progress = fadeProgress ?? ambientGlowView.currentBackdropFadeProgress
        let featherAlpha = min(max((progress - 0.35) / 0.65, 0.0), 1.0)
        topEdgeFeatherView.alpha = featherAlpha

        isBackButtonOverHero = progress < 0.5
        updateAtmosphereInkForFadeProgress(progress)

        let shouldShowTitle: Bool
        if depthTitleView.bounds.height > 0, depthTitleView.superview != nil {
            let titleFrameInView = depthTitleView.convert(depthTitleView.bounds, to: view)
            shouldShowTitle = titleFrameInView.maxY < view.safeAreaInsets.top + 48
        } else {
            shouldShowTitle = false
        }

        if shouldShowTitle != isNavTitleVisible {
            isNavTitleVisible = shouldShowTitle
            let targetAlpha: CGFloat = shouldShowTitle ? 1.0 : 0.0
            if UIAccessibility.isReduceMotionEnabled {
                floatingNavTitleLabel.alpha = targetAlpha
            } else {
                UIView.animate(
                    withDuration: 0.18,
                    delay: 0,
                    options: [.beginFromCurrentState, .allowUserInteraction]
                ) {
                    self.floatingNavTitleLabel.alpha = targetAlpha
                }
            }
        }
        if navigationItem.title != "" {
            navigationItem.title = ""
        }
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
    }
}

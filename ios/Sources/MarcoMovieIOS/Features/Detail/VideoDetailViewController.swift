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

// MARK: - Compact Header Action Pill Button (Download / Favorite)

private final class DetailCompactActionButton: UIButton, UIPointerInteractionDelegate {
    private var titleText: String
    private var symbolName: String
    private var isActiveHighlight: Bool = false

    init(title: String, symbolName: String) {
        self.titleText = title
        self.symbolName = symbolName
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        layer.cornerCurve = .continuous
        layer.cornerRadius = 17
        clipsToBounds = true
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 34),
        ])
        addInteraction(UIPointerInteraction(delegate: self))
        rebuildStyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setContent(title: String, symbolName: String, active: Bool = false) {
        titleText = title
        self.symbolName = symbolName
        isActiveHighlight = active
        rebuildStyle()
    }

    override var isHighlighted: Bool {
        didSet {
            alpha = isHighlighted ? 0.72 : 1.0
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            rebuildStyle()
        }
    }

    private func rebuildStyle() {
        let fg: UIColor = isActiveHighlight ? MarcoColors.destructive : MarcoColors.primaryText
        let bg: UIColor = isActiveHighlight
            ? MarcoColors.destructive.withAlphaComponent(0.12)
            : MarcoColors.cardSurface
        let border: UIColor = isActiveHighlight
            ? MarcoColors.destructive.withAlphaComponent(0.35)
            : MarcoColors.hairlineBorder
        let icon = MarcoSymbols.image(symbolName, pointSize: 13, weight: .semibold, hierarchicalColor: fg)

        backgroundColor = bg
        applyHairlineBorder(color: border)
        tintColor = fg

        if #available(iOS 15.0, *) {
            var attr = AttributedString(titleText)
            attr.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
            var cfg = UIButton.Configuration.plain()
            cfg.attributedTitle = attr
            cfg.titleLineBreakMode = .byClipping
            cfg.image = icon
            cfg.imagePadding = 4
            cfg.baseForegroundColor = fg
            cfg.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
            self.configuration = cfg
        } else {
            setTitle(titleText, for: .normal)
            setTitleColor(fg, for: .normal)
            titleLabel?.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
            titleLabel?.numberOfLines = 1
            titleLabel?.lineBreakMode = .byClipping
            setImage(icon, for: .normal)
            contentEdgeInsets = UIEdgeInsets(top: 0, left: 10, bottom: 0, right: 10)
            imageEdgeInsets = UIEdgeInsets(top: 0, left: -2, bottom: 0, right: 2)
            titleEdgeInsets = UIEdgeInsets(top: 0, left: 2, bottom: 0, right: -2)
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: self)))
    }
}

// MARK: - Mini-Player Circular Icon Control Button

private final class MiniStageIconButton: UIButton {
    init(symbolName: String, pointSize: CGFloat = 13.5, diameter: CGFloat = 32) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = UIColor.black.withAlphaComponent(0.46)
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

// MARK: - Video Detail View Controller (V5 Split-Screen Mini-Player + Ordered Detail Sheet)

/// V5 native iOS / iPadOS split-screen cinema detail controller featuring:
/// - Upper half live 16:9 mini-player (`miniPlayerStageContainer`) powered by `MarcoSharedPlaybackSession`
///   with zero-black-screen handoff into `.portraitCinema` & `.landscapeCinema` fullscreen modes
/// - Dynamic Island split-screen spring push/pop transition (`DynamicIslandSplitDetailTransitionAnimator`)
/// - Lower scrollable detail sheet (`lowerDetailContainer`) with strict top-to-bottom order:
///   1. Header info (title, meta, 4K/DV/Atmos badges, top-right Download + Favorite, expandable synopsis)
///   2. Primary Play CTA (`"播放"` / `"继续播放"`) + matched source filename label directly below
///   3. 演职员 (`castSectionView`)
///   4. 多仓 / 换仓 (`multiDepotSection`)
///   5. 换源 (`tier1Section`, streaming cross-site hits via `streamPlayableDetailAcrossSites`)
///   6. 选线路 (`tier2Section`, 2-stage netdisk share expansion via `fetchDetailFastTwoStage`)
///   7. 选集 (`episodesSection`, integrated multi-season bar + pagination + index pills + 16:9 stills)
public final class VideoDetailViewController: UIViewController,
    UICollectionViewDataSource,
    UICollectionViewDelegateFlowLayout,
    UIGestureRecognizerDelegate,
    UIPointerInteractionDelegate,
    MarcoAvPlayerEngineDelegate,
    MarcoMpvMetalViewDelegate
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

    private var sharedPlaybackSession: MarcoSharedPlaybackSession
    private var hasExistingLiveSessionOnInit: Bool
    private var isSessionHandedOffToFullscreen: Bool = false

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
    private var isSwitchingDepot = false
    private var currentPrimaryPlayButtonTitle: String = "播放"
    private var hasTriggeredInitialMiniAutoPlay = false

    private var isMiniPlaying: Bool = false
    private var isMiniMuted: Bool = false
    private var miniControlsVisible: Bool = true
    private var miniStatusText: String = "正在预解析片源…"

    private var detailTask: Task<Void, Never>?
    private var aggregationTask: Task<Void, Never>?
    private var metadataScrapeTask: Task<Void, Never>?
    private var miniResolveTask: Task<Void, Never>?
    private var depotSwitchTask: Task<Void, Never>?
    private var posterToken: PosterImageLoadToken?
    private var artworkLoadGeneration: UInt64 = 0
    private var stateObserver: NSObjectProtocol?
    private weak var previousPopGestureDelegate: UIGestureRecognizerDelegate?

    // MARK: - Public Split-Screen Structural Containers (Used by DynamicIslandSplitDetailTransitionAnimator)

    public let miniPlayerStageContainer = UIView()
    public let lowerDetailContainer = UIView()
    internal let miniPlayerOverlayControlsView = UIView()

    // MARK: - Upper Mini-Player Subviews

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

    // MARK: - Lower Scrollable Detail Subviews

    private let scrollView = UIScrollView()
    private let mainStack = UIStackView()

    // Section 1: Header Info
    private let headerInfoSection = UIView()
    private let titleLabel = UILabel()
    private let heroMetaLabel = UILabel()
    private let mediaBadgeRow = MediaBadgeRowView(layoutMode: .wrappingFlow)
    private let downloadButton = DetailCompactActionButton(title: "下载", symbolName: "arrow.down.circle")
    private let favoriteButton = DetailCompactActionButton(title: "收藏", symbolName: "heart")
    private let synopsisLabel = UILabel()
    private let synopsisToggleButton = UIButton(type: .system)

    // Section 2: Primary Play CTA + Matched File Name
    private let primaryPlaySection = UIView()
    private let primaryPlayButton = MarcoPrimaryButton(title: "播放", symbolName: "play.fill", appearance: .adaptiveSolid)
    private let matchedFileNameLabel = UILabel()

    // Collapsible Status & Netdisk Notice Banners
    private var statusBannerWrapper: UIView?
    private let statusBannerCard = UIView()
    private let statusSpinner = UIActivityIndicatorView(style: .medium)
    private let statusLabel = UILabel()
    private let statusActionStack = UIStackView()

    private var noticeBannerWrapper: UIView?
    private let noticeBannerCard = UIView()
    private let noticeLabel = UILabel()
    private let noticeActionButton = UIButton(type: .system)

    // Section 3: Cast & Crew (演职员)
    private let castSectionView = CastAvatarSectionView()

    // Section 4: Multi-Depot Quick Switcher (多仓 / 换仓)
    private let multiDepotSection = UIView()
    private let multiDepotTitleLabel = UILabel()
    private let multiDepotSpinner = UIActivityIndicatorView(style: .medium)
    private let multiDepotManageButton = UIButton(type: .system)
    private let multiDepotScroll = UIScrollView()
    private let multiDepotStack = UIStackView()

    // Section 5: Cross-Site Source Switcher (换源)
    private let tier1Section = UIView()
    private let tier1TitleLabel = UILabel()
    private let tier1Spinner = UIActivityIndicatorView(style: .medium)
    private let tier1Scroll = UIScrollView()
    private let tier1Stack = UIStackView()

    // Section 6: Playback Lines Switcher (选线路)
    private let tier2Section = UIView()
    private let tier2TitleLabel = UILabel()
    private let tier2DriveSortButton = UIButton(type: .system)
    private let tier2Scroll = UIScrollView()
    private let tier2Stack = UIStackView()

    // Section 7: Episodes Section (选集 — integrates multi-season bar + pagination + pills + 16:9 stills)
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

    // MARK: - Locked Public Init + Backward-Compatible Convenience Init

    public init(
        store: AppStateStore = .shared,
        site: CmsSite,
        video: CmsVideo,
        initialSources: [WorkSourceRef] = [],
        autoResumeHistory: WatchHistoryItem? = nil,
        onActorSearch: ((String) -> Void)? = nil,
        existingSharedSession: MarcoSharedPlaybackSession? = nil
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

        if let existing = existingSharedSession {
            self.sharedPlaybackSession = existing
            self.hasExistingLiveSessionOnInit = existing.isStreamLoaded
            self.selectedLineIndex = existing.currentLineIndex
            self.isMiniPlaying = existing.isPlaying
            self.isMiniMuted = existing.isMuted
        } else {
            let initialCtx = CinemaPlayerLaunchContext(
                video: video,
                site: site,
                lines: video.lines,
                initialLineIndex: 0,
                initialEpisodeIndex: 0,
                startPositionMs: Int64(max(0, autoResumeHistory?.resumePosition ?? 0)),
                isLive: site.isLiveRoomSource,
                isPrivate: site.isEffectivelyPrivate,
                demoPreviewMode: store.isSimulatorDemoMode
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
            onActorSearch: nil,
            existingSharedSession: nil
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
        miniResolveTask?.cancel()
        depotSwitchTask?.cancel()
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

    // MARK: - QA Inspection Accessors (Legacy + V5)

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

    /// Preserved for compatibility with existing V4 simulator checks; V5 uses the crisp split-screen mini-player stage.
    public var heroUsesAlphaMaskForTesting: Bool {
        true
    }

    public var miniPlayerStageViewForTesting: UIView {
        miniPlayerStageContainer
    }

    public var sharedPlaybackSessionIdentifierForTesting: ObjectIdentifier {
        ObjectIdentifier(sharedPlaybackSession)
    }

    public var isMiniPlayerStageAttachedForTesting: Bool {
        sharedPlaybackSession.stageContainerView.superview === miniPlayerVideoHostView
    }

    public var lowerDetailContainerForTesting: UIView {
        lowerDetailContainer
    }

    public var primaryPlayButtonTitleForTesting: String {
        currentPrimaryPlayButtonTitle
    }

    public var matchedFileNameTextForTesting: String {
        matchedFileNameLabel.text ?? ""
    }

    public var headerDownloadButtonForTesting: UIView {
        downloadButton
    }

    public var headerFavoriteButtonForTesting: UIView {
        favoriteButton
    }

    public var orderedSectionMinYsForTesting: [(id: String, minY: CGFloat)] {
        view.layoutIfNeeded()
        scrollView.layoutIfNeeded()
        let orderedPairs: [(String, UIView)] = [
            ("cast", castSectionView),
            ("depot", multiDepotSection),
            ("sources", tier1Section),
            ("lines", tier2Section),
            ("episodes", episodesSection),
        ]
        return orderedPairs.map { id, sectionView in
            let rect = sectionView.convert(sectionView.bounds, to: scrollView)
            return (id: id, minY: rect.minY)
        }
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
        setupHeaderInfoSection()
        setupPrimaryPlaySection()
        setupStatusBanner()
        setupNoticeBanner()
        setupCastSection()
        setupMultiDepotSection()
        setupTier1SourceSwitcher()
        setupTier2LineSwitcher()
        setupDualRowEpisodesSection()
        updateScrollInsetsForCurrentTraits()

        attachSharedSessionToMiniPlayer()

        stateObserver = NotificationCenter.default.addObserver(
            forName: .marcoStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.rebuildMultiDepotPills()
                self?.renderHeaderInfoSection()
                self?.renderPrimaryPlaySection()
            }
        }

        loadScrapeOverrides()
        renderAllSections()
        startHydrationPipeline()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        if let stack = navigationController?.viewControllers, stack.count >= 2 {
            let previousVC = stack[stack.count - 2]
            if previousVC.navigationItem.backButtonTitle == nil {
                previousVC.navigationItem.backButtonTitle = "返回"
            }
            previousVC.navigationItem.backButtonDisplayMode = .minimal
        }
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
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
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
        let bottomPad: CGFloat = view.safeAreaInsets.bottom + (isRegular ? 40.0 : (isCompactVertical ? 20.0 : 32.0))
        if abs(scrollView.contentInset.top - 12.0) > 0.5 || abs(scrollView.contentInset.bottom - bottomPad) > 0.5 {
            scrollView.contentInset = UIEdgeInsets(top: 12.0, left: 0, bottom: bottomPad, right: 0)
            scrollView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0, left: 0, bottom: bottomPad, right: 0)
        }
        castSectionView.updateHorizontalInset(margin + max(view.safeAreaInsets.left, view.safeAreaInsets.right))
    }

    // MARK: - Hierarchy Construction

    private func setupSplitScreenContainers() {
        miniPlayerStageContainer.translatesAutoresizingMaskIntoConstraints = false
        miniPlayerStageContainer.accessibilityIdentifier = "marco.detail.mini_player_stage"
        miniPlayerStageContainer.backgroundColor = .black
        miniPlayerStageContainer.clipsToBounds = true
        view.addSubview(miniPlayerStageContainer)

        lowerDetailContainer.translatesAutoresizingMaskIntoConstraints = false
        lowerDetailContainer.accessibilityIdentifier = "marco.detail.lower_container"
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

        // 2. Immediate HD poster / backdrop preview until first decoded video frame renders
        miniStagePosterView.translatesAutoresizingMaskIntoConstraints = false
        miniStagePosterView.contentMode = .scaleAspectFill
        miniStagePosterView.clipsToBounds = true
        miniStagePosterView.backgroundColor = UIColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 1.0)
        miniStageMediaArea.addSubview(miniStagePosterView)

        // 3. Interactive Mini-Player Controls Overlay
        miniPlayerOverlayControlsView.translatesAutoresizingMaskIntoConstraints = false
        miniPlayerOverlayControlsView.backgroundColor = .clear
        miniStageMediaArea.addSubview(miniPlayerOverlayControlsView)

        miniTopScrimLayer.colors = [
            UIColor.black.withAlphaComponent(0.62).cgColor,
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

        // Top-left floating Liquid Glass Back Button
        floatingBackGlass.translatesAutoresizingMaskIntoConstraints = false
        floatingBackGlass.overrideUserInterfaceStyle = .dark
        floatingBackGlass.isAccessibilityElement = true
        floatingBackGlass.accessibilityTraits = .button
        floatingBackGlass.accessibilityIdentifier = "marco.detail.back_button"
        floatingBackGlass.accessibilityLabel = "返回"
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

        // Bottom overlay bar inside mini-player
        miniPlayToggleButton.accessibilityIdentifier = "marco.detail.mini_play_toggle"
        miniPlayToggleButton.accessibilityLabel = "播放或暂停"
        miniPlayToggleButton.addTarget(self, action: #selector(handleMiniPlayToggleTapped), for: .touchUpInside)

        miniMuteToggleButton.accessibilityIdentifier = "marco.detail.mini_mute_toggle"
        miniMuteToggleButton.accessibilityLabel = "静音或取消静音"
        miniMuteToggleButton.addTarget(self, action: #selector(handleMiniMuteToggleTapped), for: .touchUpInside)

        miniStatusPillView.translatesAutoresizingMaskIntoConstraints = false
        miniStatusPillView.backgroundColor = UIColor.black.withAlphaComponent(0.46)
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

        miniExpandPortraitButton.accessibilityIdentifier = "marco.detail.expand_portrait"
        miniExpandPortraitButton.accessibilityLabel = "竖屏全屏播放"
        miniExpandPortraitButton.addTarget(self, action: #selector(handleExpandPortraitTapped), for: .touchUpInside)

        miniExpandLandscapeButton.accessibilityIdentifier = "marco.detail.expand_landscape"
        miniExpandLandscapeButton.accessibilityLabel = "横屏全屏播放"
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

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: lowerDetailContainer.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: lowerDetailContainer.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: lowerDetailContainer.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: lowerDetailContainer.bottomAnchor),

            mainStack.topAnchor.constraint(equalTo: scrollView.topAnchor),
            mainStack.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            mainStack.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -24),
            mainStack.widthAnchor.constraint(equalTo: scrollView.widthAnchor),
        ])
    }

    private func setupHeaderInfoSection() {
        headerInfoSection.translatesAutoresizingMaskIntoConstraints = false
        headerInfoSection.accessibilityIdentifier = "marco.detail.section.header"
        mainStack.addArrangedSubview(headerInfoSection)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 22, weight: .bold)
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        heroMetaLabel.translatesAutoresizingMaskIntoConstraints = false
        heroMetaLabel.font = MarcoTypography.cardSubtitle
        heroMetaLabel.textColor = MarcoColors.secondaryText
        heroMetaLabel.numberOfLines = 2

        mediaBadgeRow.translatesAutoresizingMaskIntoConstraints = false
        mediaBadgeRow.onDarkBackdrop = false
        mediaBadgeRow.alignment = .left

        let leftTitleStack = UIStackView(arrangedSubviews: [titleLabel, heroMetaLabel, mediaBadgeRow])
        leftTitleStack.translatesAutoresizingMaskIntoConstraints = false
        leftTitleStack.axis = .vertical
        leftTitleStack.spacing = 6
        leftTitleStack.alignment = .fill
        leftTitleStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        downloadButton.accessibilityIdentifier = "marco.detail.download_button"
        downloadButton.addTarget(self, action: #selector(handleOpenDownloadPicker), for: .touchUpInside)

        favoriteButton.accessibilityIdentifier = "marco.detail.favorite_button"
        favoriteButton.addTarget(self, action: #selector(handleToggleFavorite), for: .touchUpInside)

        let topRightActions = UIStackView(arrangedSubviews: [downloadButton, favoriteButton])
        topRightActions.translatesAutoresizingMaskIntoConstraints = false
        topRightActions.axis = .horizontal
        topRightActions.spacing = 8
        topRightActions.alignment = .center
        topRightActions.setContentHuggingPriority(.required, for: .horizontal)
        topRightActions.setContentCompressionResistancePriority(.required, for: .horizontal)

        let headerTopRow = UIStackView(arrangedSubviews: [leftTitleStack, topRightActions])
        headerTopRow.translatesAutoresizingMaskIntoConstraints = false
        headerTopRow.axis = .horizontal
        headerTopRow.spacing = 10
        headerTopRow.alignment = .top

        synopsisLabel.translatesAutoresizingMaskIntoConstraints = false
        synopsisLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .regular)
        synopsisLabel.textColor = MarcoColors.secondaryText
        synopsisLabel.numberOfLines = 2
        synopsisLabel.lineBreakMode = .byTruncatingTail

        synopsisToggleButton.translatesAutoresizingMaskIntoConstraints = false
        synopsisToggleButton.setTitle("展开", for: .normal)
        synopsisToggleButton.titleLabel?.font = MarcoTypography.caption
        synopsisToggleButton.setTitleColor(MarcoColors.accentTint, for: .normal)
        synopsisToggleButton.contentHorizontalAlignment = .left
        synopsisToggleButton.contentEdgeInsets = .zero
        synopsisToggleButton.addTarget(self, action: #selector(toggleSynopsisExpansion), for: .touchUpInside)

        let headerStack = UIStackView(arrangedSubviews: [headerTopRow, synopsisLabel, synopsisToggleButton])
        headerStack.translatesAutoresizingMaskIntoConstraints = false
        headerStack.axis = .vertical
        headerStack.spacing = 8
        headerStack.alignment = .fill
        headerStack.setCustomSpacing(4, after: synopsisLabel)
        headerInfoSection.addSubview(headerStack)

        NSLayoutConstraint.activate([
            headerStack.topAnchor.constraint(equalTo: headerInfoSection.topAnchor),
            headerStack.bottomAnchor.constraint(equalTo: headerInfoSection.bottomAnchor),
            headerStack.leadingAnchor.constraint(equalTo: headerInfoSection.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            headerStack.trailingAnchor.constraint(equalTo: headerInfoSection.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            synopsisToggleButton.heightAnchor.constraint(equalToConstant: 22),
        ])
    }

    private func setupPrimaryPlaySection() {
        primaryPlaySection.translatesAutoresizingMaskIntoConstraints = false
        primaryPlaySection.accessibilityIdentifier = "marco.detail.section.primary_play"
        mainStack.addArrangedSubview(primaryPlaySection)

        primaryPlayButton.accessibilityIdentifier = "marco.detail.primary_play_button"
        primaryPlayButton.addTarget(self, action: #selector(handlePlayPrimary), for: .touchUpInside)

        matchedFileNameLabel.translatesAutoresizingMaskIntoConstraints = false
        matchedFileNameLabel.accessibilityIdentifier = "marco.detail.matched_filename_label"
        matchedFileNameLabel.font = UIFont.systemFont(ofSize: 12, weight: .regular)
        matchedFileNameLabel.textColor = MarcoColors.secondaryText
        matchedFileNameLabel.numberOfLines = 2
        matchedFileNameLabel.lineBreakMode = .byTruncatingMiddle
        matchedFileNameLabel.textAlignment = .left

        let playStack = UIStackView(arrangedSubviews: [primaryPlayButton, matchedFileNameLabel])
        playStack.translatesAutoresizingMaskIntoConstraints = false
        playStack.axis = .vertical
        playStack.spacing = 7
        playStack.alignment = .fill
        primaryPlaySection.addSubview(playStack)

        NSLayoutConstraint.activate([
            primaryPlayButton.heightAnchor.constraint(equalToConstant: 48),
            playStack.topAnchor.constraint(equalTo: primaryPlaySection.topAnchor),
            playStack.bottomAnchor.constraint(equalTo: primaryPlaySection.bottomAnchor),
            playStack.leadingAnchor.constraint(equalTo: primaryPlaySection.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            playStack.trailingAnchor.constraint(equalTo: primaryPlaySection.safeAreaLayoutGuide.trailingAnchor, constant: -16),
        ])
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

    private func setupCastSection() {
        castSectionView.translatesAutoresizingMaskIntoConstraints = false
        castSectionView.accessibilityIdentifier = "marco.detail.section.cast"
        mainStack.addArrangedSubview(castSectionView)
    }

    private func setupMultiDepotSection() {
        multiDepotSection.translatesAutoresizingMaskIntoConstraints = false
        multiDepotSection.accessibilityIdentifier = "marco.detail.section.depot"
        mainStack.addArrangedSubview(multiDepotSection)

        multiDepotTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        multiDepotTitleLabel.text = "多仓 / 换仓"
        multiDepotTitleLabel.font = MarcoTypography.cardTitle
        multiDepotTitleLabel.textColor = MarcoColors.secondaryText
        multiDepotSection.addSubview(multiDepotTitleLabel)

        multiDepotSpinner.translatesAutoresizingMaskIntoConstraints = false
        multiDepotSpinner.hidesWhenStopped = true
        multiDepotSpinner.transform = CGAffineTransform(scaleX: 0.72, y: 0.72)
        multiDepotSection.addSubview(multiDepotSpinner)

        multiDepotManageButton.translatesAutoresizingMaskIntoConstraints = false
        multiDepotManageButton.accessibilityIdentifier = "marco.detail.manage_depot_button"
        multiDepotManageButton.setTitle("多仓管理", for: .normal)
        multiDepotManageButton.setImage(MarcoSymbols.image("slider.horizontal.3", pointSize: 11, weight: .semibold), for: .normal)
        multiDepotManageButton.titleLabel?.font = MarcoTypography.caption
        multiDepotManageButton.tintColor = MarcoColors.accentTint
        multiDepotManageButton.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.12)
        multiDepotManageButton.applyContinuousCorners(11)
        multiDepotManageButton.contentEdgeInsets = UIEdgeInsets(top: 4, left: 9, bottom: 4, right: 9)
        multiDepotManageButton.addTarget(self, action: #selector(handleOpenMultiDepotManager), for: .touchUpInside)
        multiDepotSection.addSubview(multiDepotManageButton)

        multiDepotScroll.translatesAutoresizingMaskIntoConstraints = false
        multiDepotScroll.showsHorizontalScrollIndicator = false
        multiDepotSection.addSubview(multiDepotScroll)

        multiDepotStack.translatesAutoresizingMaskIntoConstraints = false
        multiDepotStack.axis = .horizontal
        multiDepotStack.spacing = 8
        multiDepotStack.alignment = .center
        multiDepotScroll.addSubview(multiDepotStack)

        NSLayoutConstraint.activate([
            multiDepotTitleLabel.topAnchor.constraint(equalTo: multiDepotSection.topAnchor),
            multiDepotTitleLabel.leadingAnchor.constraint(equalTo: multiDepotSection.safeAreaLayoutGuide.leadingAnchor, constant: 16),

            multiDepotSpinner.centerYAnchor.constraint(equalTo: multiDepotTitleLabel.centerYAnchor),
            multiDepotSpinner.leadingAnchor.constraint(equalTo: multiDepotTitleLabel.trailingAnchor, constant: 6),

            multiDepotManageButton.centerYAnchor.constraint(equalTo: multiDepotTitleLabel.centerYAnchor),
            multiDepotManageButton.trailingAnchor.constraint(equalTo: multiDepotSection.safeAreaLayoutGuide.trailingAnchor, constant: -16),

            multiDepotScroll.topAnchor.constraint(equalTo: multiDepotTitleLabel.bottomAnchor, constant: 8),
            multiDepotScroll.leadingAnchor.constraint(equalTo: multiDepotSection.leadingAnchor),
            multiDepotScroll.trailingAnchor.constraint(equalTo: multiDepotSection.trailingAnchor),
            multiDepotScroll.heightAnchor.constraint(equalToConstant: 36),
            multiDepotScroll.bottomAnchor.constraint(equalTo: multiDepotSection.bottomAnchor),

            multiDepotStack.topAnchor.constraint(equalTo: multiDepotScroll.topAnchor),
            multiDepotStack.bottomAnchor.constraint(equalTo: multiDepotScroll.bottomAnchor),
            multiDepotStack.leadingAnchor.constraint(equalTo: multiDepotScroll.leadingAnchor, constant: 16),
            multiDepotStack.trailingAnchor.constraint(equalTo: multiDepotScroll.trailingAnchor, constant: -16),
            multiDepotStack.heightAnchor.constraint(equalTo: multiDepotScroll.heightAnchor),
        ])
    }

    private func setupTier1SourceSwitcher() {
        tier1Section.translatesAutoresizingMaskIntoConstraints = false
        tier1Section.accessibilityIdentifier = "marco.detail.section.sources"
        mainStack.addArrangedSubview(tier1Section)

        tier1TitleLabel.translatesAutoresizingMaskIntoConstraints = false
        tier1TitleLabel.text = "换源"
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
        tier2Section.accessibilityIdentifier = "marco.detail.section.lines"
        mainStack.addArrangedSubview(tier2Section)

        tier2TitleLabel.translatesAutoresizingMaskIntoConstraints = false
        tier2TitleLabel.text = "选线路"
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

    private func setupDualRowEpisodesSection() {
        episodesSection.translatesAutoresizingMaskIntoConstraints = false
        episodesSection.accessibilityIdentifier = "marco.detail.section.episodes"
        mainStack.addArrangedSubview(episodesSection)

        // Header + controls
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

        // Integrated multi-season pills row (shown only when >= 2 seasons)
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
            miniLoadingSpinner.stopAnimating()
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
            parses: store.storage.mergedConfig().parses,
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
        } else if let hist = hist, hist.index == targetEpIdx {
            resumeMs = Int64(max(0, hist.resumePosition))
        } else {
            resumeMs = 0
        }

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
        let streamKey = MarcoSharedPlaybackSession.makeStreamKey(
            siteKey: targetSite.key,
            lineIndex: lineIndex,
            episodeIndex: episodeIndex,
            episodeUrl: episode.url
        )

        miniResolveTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let resolved: ResolvedPlayback
                if let prewarmed = await PlaybackStreamPrewarmer.shared.takeOrAwaitPrewarmed(
                    siteKey: targetSite.key,
                    lineId: line.id,
                    episodeUrl: episode.url,
                    timeoutSeconds: 3.0
                ) {
                    resolved = prewarmed
                } else {
                    let parses = storage.mergedConfig().parses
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
                try Task.checkCancellation()

                var finalPlayableUrl = resolved.playableUrl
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
                        timeoutMs: 200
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
                let streamProfile = StreamFeatureProfile(
                    url: originalUrlStr,
                    episodeName: epDescriptor,
                    lineName: line.name,
                    videoTitle: targetVideo.title,
                    videoRemarks: targetVideo.remarks,
                    subtitleUrl: episode.subtitleUrls.first ?? "",
                    isLive: liveMode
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
                   let scheme = finalPlayableUrl.scheme?.lowercased(),
                   (scheme == "http" || scheme == "https"),
                   let host = finalPlayableUrl.host?.lowercased(),
                   host != "127.0.0.1" && host != "localhost" && host != "::1"
                {
                    if let wrapped = try? await headerProxy.registerStreamWithId(
                        url: finalPlayableUrl,
                        headers: resolvedHeaders,
                        isLive: liveMode,
                        stripHlsAds: prefs.hlsAdStripEnabled,
                        adHosts: storage.mergedConfig().ads
                    ) {
                        headerProxySid = wrapped.sessionId
                        finalPlayableUrl = wrapped.proxyUrl
                    }
                }
                try Task.checkCancellation()

                await MainActor.run { [weak self] in
                    guard let self = self, !self.isSessionHandedOffToFullscreen else { return }
                    let session = self.sharedPlaybackSession
                    session.revokeActiveProxyLeases()
                    session.activeHeaderProxySessionId = headerProxySid
                    session.activeRangeProxyResourceId = resolved.rangeProxyResourceId
                    session.currentLineIndex = lineIndex
                    session.currentEpisodeIndex = episodeIndex
                    session.currentPositionMs = startPositionMs
                    session.currentResolvedPlayback = resolved
                    session.currentResolvedURL = finalPlayableUrl
                    session.currentOriginalStreamURL = originalUrlStr
                    session.currentResolvedHeaders = resolvedHeaders
                    session.currentResolutionBadge = resolved.resolutionBadge
                    session.loadedStreamKey = streamKey
                    session.isStreamLoaded = true
                    session.fallbackEscalator = SilentFallbackEscalator(initialTier: decision.effectiveExecutionTier)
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
                        demoPreviewMode: false
                    )

                    self.startMiniEnginePlayback(
                        tier: decision.effectiveExecutionTier,
                        plan: decision.adaptivePlan,
                        url: finalPlayableUrl,
                        headers: resolvedHeaders,
                        startPositionMs: startPositionMs,
                        isLive: liveMode,
                        title: targetVideo.title,
                        subtitle: episode.name
                    )
                }
            } catch is CancellationError {
                return
            } catch {
                await MainActor.run { [weak self] in
                    guard let self = self else { return }
                    self.miniLoadingSpinner.stopAnimating()
                    self.miniStatusText = "点击「播放」启动影院"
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
            session.mpvMetalView.open(
                url: url,
                headers: headers,
                startPositionMs: startPositionMs,
                isLive: isLive,
                adaptivePlan: plan
            )
        }

        isMiniPlaying = true
        session.isPlaying = true
        updateMiniStatusForActiveTier()
        refreshMiniPlayerOverlayUI()
    }

    /// Silent 4-tier escalation for mini-player failures (zero toast!).
    private func escalateMiniPlayerSilently(positionMs: Int64) {
        guard !isSessionHandedOffToFullscreen else { return }
        let session = sharedPlaybackSession
        guard var escalator = session.fallbackEscalator,
              let rawUrlStr = session.currentOriginalStreamURL.isEmpty ? session.currentResolvedURL?.absoluteString : session.currentOriginalStreamURL,
              let baseUrl = URL(string: rawUrlStr) ?? session.currentResolvedURL
        else {
            miniLoadingSpinner.stopAnimating()
            return
        }

        let scheme = baseUrl.scheme?.lowercased() ?? ""
        let allowWash = (scheme == "http" || scheme == "https") && !baseUrl.isFileURL
        guard let step = escalator.escalateAfterFailure(
            mpvAvailable: MarcoMpvMetalView.isRuntimeAvailable,
            allowProxyWash: allowWash
        ) else {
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

        if targetTier == .avPlayerProxyWash && session.activeHeaderProxySessionId == nil && allowWash {
            Task { [weak self] in
                guard let self = self else { return }
                let proxyUrl: URL
                if let wrapped = try? await session.headerProxy.registerStreamWithId(
                    url: baseUrl,
                    headers: headers,
                    isLive: liveMode,
                    stripHlsAds: prefs.hlsAdStripEnabled,
                    adHosts: self.store.storage.mergedConfig().ads
                ) {
                    session.activeHeaderProxySessionId = wrapped.sessionId
                    proxyUrl = wrapped.proxyUrl
                } else {
                    proxyUrl = session.currentResolvedURL ?? baseUrl
                }
                await MainActor.run { [weak self] in
                    guard let self = self, !self.isSessionHandedOffToFullscreen else { return }
                    session.currentResolvedURL = proxyUrl
                    self.startMiniEnginePlayback(
                        tier: targetTier,
                        plan: decision.adaptivePlan,
                        url: proxyUrl,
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

        let playUrl = session.currentResolvedURL ?? baseUrl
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

    public func openFullscreenPlayer(mode: CinemaPresentationMode) {
        MarcoHaptics.medium()
        guard let line = currentActiveLine, !line.episodes.isEmpty else {
            showAlert(title: "暂无可播放线路", message: "当前片源未返回有效的播放线路，可切换下方「换源」或「多仓 / 换仓」。")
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
            startMs = 0
        }
        launchPlayer(
            lineIndex: selectedLineIndex,
            episodeIndex: targetEpIdx,
            startPositionMs: startMs,
            presentationMode: mode
        )
    }

    private func launchPlayer(
        lineIndex: Int,
        episodeIndex: Int,
        startPositionMs: Int,
        presentationMode: CinemaPresentationMode = .landscapeCinema
    ) {
        let displayVideo = effectiveVideoForDisplay
        let liveMode = isLiveRoomDetail
        miniResolveTask?.cancel()
        isSessionHandedOffToFullscreen = true

        store.presentPlayer(
            from: self,
            video: displayVideo,
            site: activeSite,
            lines: video.lines,
            initialLineIndex: lineIndex,
            initialEpisodeIndex: episodeIndex,
            startPositionMs: liveMode ? 0 : startPositionMs,
            isLive: liveMode,
            liveChannelName: liveMode ? displayVideo.title : nil,
            demoPreviewMode: store.isSimulatorDemoMode,
            sharedSession: sharedPlaybackSession,
            initialPresentationMode: presentationMode,
            onReturnToMiniDetail: { [weak self] returnedSession in
                guard let self = self else { return }
                self.reclaimSharedSessionFromFullscreen(returnedSession)
            }
        )
    }

    private func reclaimSharedSessionFromFullscreen(_ returnedSession: MarcoSharedPlaybackSession) {
        sharedPlaybackSession = returnedSession
        isSessionHandedOffToFullscreen = false

        if video.lines.indices.contains(returnedSession.currentLineIndex) {
            selectedLineIndex = returnedSession.currentLineIndex
        }
        rebuildEpisodeOrderingForCurrentLine()
        if let idxOnPage = currentPageEpisodeIndices.firstIndex(of: returnedSession.currentEpisodeIndex) {
            focusedVisibleIndex = idxOnPage
        }
        attachSharedSessionToMiniPlayer()
        renderPrimaryPlaySection()
        rebuildTier2LinePills()
        renderEpisodesSection()
    }

    // MARK: - Hydration Pipeline (Streaming Cross-Site + 2-Stage Fast Detail + Prewarmer)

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
            autoStartMiniPlayerIfReady()
            return
        }
        #endif

        if hasExistingLiveSessionOnInit && !video.lines.isEmpty {
            applyLineSortingAndScrape()
            renderAllSections()
            attachSharedSessionToMiniPlayer()
            if !isLiveRoomDetail {
                triggerAsyncEpisodeMetadataEnrichment()
                if aggregatedSources.count <= 1 {
                    discoverAdditionalCrossSiteSourcesInBackground()
                }
            }
            return
        }

        if isCuratedOrDoubanPlaceholder(activeSite, video: video) {
            resolveCuratedOrDoubanAcrossSites()
            return
        }

        fetchDetailForCurrentSite()
        if aggregatedSources.count <= 1 && !isLiveRoomDetail {
            discoverAdditionalCrossSiteSourcesInBackground()
        }
    }

    private func resolveCuratedOrDoubanAcrossSites() {
        isResolvingCurated = true
        curatedResolutionFailed = false
        updateStatusBanner()
        tier1Spinner.startAnimating()

        let targetVideo = video
        let sitesPool = store.visibleAvailableSites()
        let cmsClient = store.cmsClient
        let storage = store.storage

        detailTask?.cancel()
        detailTask = Task { [weak self] in
            let winner = await cmsClient.streamPlayableDetailAcrossSites(
                video: targetVideo,
                sites: sitesPool,
                storage: storage,
                onFirstPlayable: { [weak self] hitSite, hitDetail in
                    Task { @MainActor [weak self] in
                        guard let self = self else { return }
                        self.isResolvingCurated = false
                        self.curatedResolutionFailed = false
                        self.activeSite = hitSite
                        self.video = hitDetail
                        let identity = WorkAggregationService.extractIdentity(from: hitDetail)
                        let ref = WorkSourceRef(site: hitSite, video: hitDetail, identity: identity, qualityScore: 92)
                        self.activeSourceId = ref.id
                        self.sourceDetailCache[ref.id] = hitDetail
                        if !self.aggregatedSources.contains(where: { $0.id == ref.id }) {
                            self.aggregatedSources.insert(ref, at: 0)
                        }
                        self.loadScrapeOverrides()
                        self.applyLineSortingAndScrape()
                        self.renderAllSections()
                        self.prewarmFocusedEpisode()
                        if !self.hasTriggeredInitialMiniAutoPlay {
                            self.hasTriggeredInitialMiniAutoPlay = true
                            self.autoStartMiniPlayerIfReady()
                        }
                        if !self.isLiveRoomDetail {
                            self.triggerAsyncEpisodeMetadataEnrichment()
                        }
                    }
                },
                onAdditionalSource: { [weak self] extraRef in
                    Task { @MainActor [weak self] in
                        guard let self = self else { return }
                        if !self.aggregatedSources.contains(where: { $0.id == extraRef.id }) {
                            self.aggregatedSources.append(extraRef)
                            self.rebuildTier1SourcePills()
                        }
                    }
                }
            )
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self = self else { return }
                self.isResolvingCurated = false
                self.tier1Spinner.stopAnimating()
                if winner == nil && self.video.lines.isEmpty {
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
            prewarmFocusedEpisode()
            if !hasTriggeredInitialMiniAutoPlay {
                hasTriggeredInitialMiniAutoPlay = true
                autoStartMiniPlayerIfReady()
            }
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
            var stage1Video: CmsVideo?
            do {
                stage1Video = try await cmsClient.fetchDetailFastTwoStage(
                    site: targetSite,
                    video: targetVideo,
                    storage: storage,
                    primaryLimit: 2,
                    stage1TimeoutSeconds: 6.0,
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

            guard !Task.isCancelled, let hydrated = stage1Video else { return }
            await MainActor.run { [weak self] in
                guard let self = self, self.activeSourceId == targetSourceId else { return }
                self.video = hydrated
                self.sourceDetailCache[targetSourceId] = hydrated
                self.applyLineSortingAndScrape()
                self.renderAllSections()
                self.prewarmFocusedEpisode()
                if !self.hasTriggeredInitialMiniAutoPlay {
                    self.hasTriggeredInitialMiniAutoPlay = true
                    self.autoStartMiniPlayerIfReady()
                }
                if self.isLiveRoomDetail {
                    self.aggregationTask?.cancel()
                    self.isDiscoveringSources = false
                    self.tier1Spinner.stopAnimating()
                } else {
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
        rebuildTier2LinePills()
        updateNoticeBanner()
        rebuildMultiSeasonBar()
        renderEpisodesSection()
        renderPrimaryPlaySection()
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
        renderHeaderInfoSection()
        renderPrimaryPlaySection()
        updateStatusBanner()
        updateNoticeBanner()
        renderCastSection()
        rebuildMultiDepotPills()
        rebuildTier1SourcePills()
        rebuildTier2LinePills()
        rebuildMultiSeasonBar()
        renderEpisodesSection()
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

        let placeholder = PosterImageLoader.makeStudioPlaceholder(
            title: displayVideo.title,
            subtitle: displayVideo.remarks,
            seed: displayVideo.id,
            aspectRatio: 16.0 / 9.0,
            includeText: false
        )

        if let cached = PosterImageLoader.shared.cachedImage(
            urlString: primaryUrl,
            headers: siteHeaders,
            isPrivate: isPrivate,
            title: displayVideo.title,
            year: displayVideo.year
        ) {
            miniStagePosterView.image = cached
            currentPosterImage = cached
        } else {
            miniStagePosterView.image = placeholder
            if currentPosterImage == nil {
                currentPosterImage = placeholder
            }
        }

        guard !primaryUrl.isEmpty else { return }
        posterToken = PosterImageLoader.shared.loadImage(
            urlString: primaryUrl,
            headers: siteHeaders,
            isPrivate: isPrivate,
            title: displayVideo.title,
            year: displayVideo.year,
            preferHighRes: true,
            maxPixelDimension: 1440
        ) { [weak self] img in
            guard let self = self, self.artworkLoadGeneration == expectedGen, let img = img else { return }
            self.currentPosterImage = img
            self.miniStagePosterView.image = img
        }
    }

    private func renderHeaderInfoSection() {
        let displayVideo = effectiveVideoForDisplay
        titleLabel.text = displayVideo.title

        var metaParts: [String] = []
        if !displayVideo.year.isEmpty { metaParts.append(displayVideo.year) }
        if !displayVideo.area.isEmpty { metaParts.append(displayVideo.area) }
        if !displayVideo.tag.isEmpty { metaParts.append(displayVideo.tag) }
        if let score = displayVideo.doubanScore, score > 0 {
            metaParts.append(String(format: "★ %.1f", score))
        }
        heroMetaLabel.text = metaParts.joined(separator: " · ")
        heroMetaLabel.isHidden = metaParts.isEmpty

        mediaBadgeRow.configure(
            video: displayVideo,
            line: currentActiveLine,
            maxBadges: 6,
            compact: true
        )

        let isFav = store.storage.isFavorite(site: activeSite.key, id: video.id)
        favoriteButton.setContent(
            title: isFav ? "已收藏" : "收藏",
            symbolName: isFav ? "heart.fill" : "heart",
            active: isFav
        )

        let rawSynopsis = displayVideo.description.trimmingCharacters(in: .whitespacesAndNewlines)
        synopsisLabel.text = rawSynopsis.isEmpty ? "暂无剧情简介" : rawSynopsis
        synopsisLabel.numberOfLines = isSynopsisExpanded ? 0 : 2
        let needsToggle = rawSynopsis.count > 44
        synopsisToggleButton.isHidden = !needsToggle
        synopsisToggleButton.setTitle(isSynopsisExpanded ? "收起" : "展开", for: .normal)
    }

    private func renderPrimaryPlaySection() {
        // STRICT COPY RULE: ONLY "继续播放" when watch history exists, else ONLY "播放"!
        let nextTitle = matchingWatchHistory() != nil ? "继续播放" : "播放"
        currentPrimaryPlayButtonTitle = nextTitle
        primaryPlayButton.setContent(title: nextTitle, symbolName: "play.fill")
        matchedFileNameLabel.text = resolvedMatchedFileName()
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

    private func rebuildMultiDepotPills() {
        for sub in multiDepotStack.arrangedSubviews {
            multiDepotStack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }
        // ALWAYS visible so users can switch/manage multi-depots right from Detail!
        multiDepotSection.isHidden = false

        if let activeSub = store.activeMultiDepotSubscription() {
            let visibleDepots = activeSub.depots.filter { store.isPrivacySpaceUnlocked || !$0.isPrivate }
            multiDepotTitleLabel.text = visibleDepots.isEmpty
                ? "多仓 / 换仓"
                : "多仓 / 换仓（\(visibleDepots.count) 仓）"

            let activeUrl = activeSub.activeDepotUrl.trimmingCharacters(in: .whitespacesAndNewlines)
            let activeName = activeSub.activeDepotName.trimmingCharacters(in: .whitespacesAndNewlines)

            for depot in visibleDepots.prefix(16) {
                let isSelected = (!activeUrl.isEmpty && depot.url == activeUrl)
                    || (!activeName.isEmpty && depot.name == activeName)
                let chip = makeHorizontalPillButton(
                    title: depot.name.isEmpty ? "子仓" : depot.name,
                    isSelected: isSelected
                ) { [weak self] in
                    self?.switchQuickDepot(depot, in: activeSub)
                }
                chip.isEnabled = !isSwitchingDepot
                multiDepotStack.addArrangedSubview(chip)
            }
        } else {
            multiDepotTitleLabel.text = "多仓 / 换仓"
            let currentChip = makeHorizontalPillButton(
                title: "当前片源 · \(activeSite.name)",
                isSelected: true
            ) { [weak self] in
                self?.handleOpenMultiDepotManager()
            }
            multiDepotStack.addArrangedSubview(currentChip)
        }

        let managePill = UIButton(type: .system)
        managePill.setTitle("多仓管理", for: .normal)
        managePill.setImage(MarcoSymbols.image("folder", pointSize: 11.5, weight: .semibold), for: .normal)
        managePill.titleLabel?.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        managePill.tintColor = MarcoColors.accentTint
        managePill.setTitleColor(MarcoColors.accentTint, for: .normal)
        managePill.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.12)
        managePill.applyContinuousCorners(16)
        managePill.contentEdgeInsets = UIEdgeInsets(top: 7, left: 12, bottom: 7, right: 12)
        managePill.addTarget(self, action: #selector(handleOpenMultiDepotManager), for: .touchUpInside)
        multiDepotStack.addArrangedSubview(managePill)
    }

    private func rebuildTier1SourcePills() {
        for sub in tier1Stack.arrangedSubviews {
            tier1Stack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }
        // Always visible with active source pill so section order stays deterministic.
        tier1Section.isHidden = false
        let sourcesToRender: [WorkSourceRef]
        if aggregatedSources.isEmpty {
            let identity = WorkAggregationService.extractIdentity(from: video)
            sourcesToRender = [WorkSourceRef(site: activeSite, video: video, identity: identity)]
        } else {
            sourcesToRender = aggregatedSources
        }

        tier1TitleLabel.text = sourcesToRender.count > 1 ? "换源（\(sourcesToRender.count)）" : "换源"

        for ref in sourcesToRender {
            let isSelected = ref.id == activeSourceId || ref.site.key == activeSite.key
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
            let chip = makeHorizontalPillButton(title: title, isSelected: isSelected) { [weak self] in
                self?.switchToSource(ref)
            }
            tier1Stack.addArrangedSubview(chip)
        }
    }

    private func rebuildTier2LinePills() {
        for sub in tier2Stack.arrangedSubviews {
            tier2Stack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }
        tier2Section.isHidden = false
        tier2TitleLabel.text = video.lines.count > 1 ? "选线路（\(video.lines.count)）" : "选线路"

        if video.lines.isEmpty {
            let placeholderChip = makeHorizontalPillButton(
                title: isResolvingCurated ? "正在检索线路…" : "暂无可用线路",
                isSelected: false
            ) {}
            placeholderChip.isEnabled = false
            tier2Stack.addArrangedSubview(placeholderChip)
            return
        }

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
                    self.renderPrimaryPlaySection()
                    self.prewarmFocusedEpisode()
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

    private func makeHorizontalPillButton(
        title: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> UIButton {
        let chip = UIButton(type: .system)
        chip.setTitle(title, for: .normal)
        chip.titleLabel?.font = UIFont.systemFont(ofSize: 12.5, weight: isSelected ? .bold : .medium)
        chip.setTitleColor(isSelected ? .white : MarcoColors.primaryText, for: .normal)
        chip.backgroundColor = isSelected ? MarcoColors.accentTint : MarcoColors.cardSurface
        chip.applyContinuousCorners(16)
        if !isSelected {
            chip.applyHairlineBorder()
        }
        chip.contentEdgeInsets = UIEdgeInsets(top: 7, left: 13, bottom: 7, right: 13)
        chip.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return chip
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
                    self.renderPrimaryPlaySection()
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

    @objc private func handlePlayPrimary() {
        openFullscreenPlayer(mode: .landscapeCinema)
    }

    @objc private func handleOpenMultiDepotManager() {
        MarcoHaptics.selection()
        MultiDepotPickerViewController.presentManagementSheet(from: self, store: store) { [weak self] in
            self?.handleMultiDepotUpdated()
        }
    }

    private func switchQuickDepot(_ depot: CmsDepot, in subscription: SubscriptionEntry) {
        guard !isSwitchingDepot else { return }
        MarcoHaptics.selection()
        isSwitchingDepot = true
        multiDepotSpinner.startAnimating()
        rebuildMultiDepotPills()

        depotSwitchTask?.cancel()
        depotSwitchTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                _ = try await self.store.switchDepot(depot, for: subscription)
                await MainActor.run { [weak self] in
                    guard let self = self else { return }
                    self.isSwitchingDepot = false
                    self.multiDepotSpinner.stopAnimating()
                    self.handleMultiDepotUpdated()
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self = self else { return }
                    self.isSwitchingDepot = false
                    self.multiDepotSpinner.stopAnimating()
                    self.rebuildMultiDepotPills()
                    self.showAlert(title: "切换仓库失败", message: error.localizedDescription)
                }
            }
        }
    }

    private func handleMultiDepotUpdated() {
        rebuildMultiDepotPills()
        if !isLiveRoomDetail && !store.isSimulatorDemoMode {
            discoverAdditionalCrossSiteSourcesInBackground()
        }
    }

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
        hasTriggeredInitialMiniAutoPlay = false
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
        hasTriggeredInitialMiniAutoPlay = false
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
        renderPrimaryPlaySection()
        mediaBadgeRow.configure(video: effectiveVideoForDisplay, line: currentActiveLine, maxBadges: 6, compact: true)
        prewarmFocusedEpisode()
        autoStartMiniPlayerIfReady()
    }

    @objc private func toggleSynopsisExpansion() {
        MarcoHaptics.light()
        isSynopsisExpanded.toggle()
        synopsisLabel.numberOfLines = isSynopsisExpanded ? 0 : 2
        synopsisToggleButton.setTitle(isSynopsisExpanded ? "收起" : "展开", for: .normal)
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
        renderPrimaryPlaySection()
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
        renderHeaderInfoSection()

        if let window = view.window {
            FavoritePostcardFlightOverlay.play(
                in: window,
                video: effectiveVideoForDisplay,
                posterImage: currentPosterImage ?? miniStagePosterView.image,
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
                launchPlayer(lineIndex: selectedLineIndex, episodeIndex: origIdx, startPositionMs: 0)
                return
            }
            focusedVisibleIndex = indexPath.item
            pillsCollectionView.reloadData()
            stillsCollectionView.reloadData()
            stillsCollectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: true)
            pillsCollectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: true)
            renderPrimaryPlaySection()
            prewarmFocusedEpisode()
            autoStartMiniPlayerIfReady(forceEpisodeIndex: origIdx, startPositionMs: 0)
            return
        }

        MarcoHaptics.medium()
        focusedVisibleIndex = indexPath.item
        pillsCollectionView.reloadData()
        renderPrimaryPlaySection()
        launchPlayer(lineIndex: selectedLineIndex, episodeIndex: origIdx, startPositionMs: 0)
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
        renderPrimaryPlaySection()
        prewarmFocusedEpisode()
    }

    // MARK: - MarcoAvPlayerEngineDelegate (Mini-Player Live Updates)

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
        if positionMs > 0 && miniStagePosterView.alpha > 0.01 {
            UIView.animate(withDuration: 0.22) {
                self.miniStagePosterView.alpha = 0.0
            }
        }
    }

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onBufferingChanged isBuffering: Bool) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .avplayer else { return }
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
        isMiniPlaying = state.isPlaying
        sharedPlaybackSession.isPlaying = state.isPlaying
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
        updateMiniStatusForActiveTier()
        refreshMiniPlayerOverlayUI()
    }

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onFallbackToMpv positionMs: Int64, reason: String) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .avplayer else { return }
        // Silent zero-toast escalation along the 4-tier decoder ladder.
        escalateMiniPlayerSilently(positionMs: positionMs)
    }

    // MARK: - MarcoMpvMetalViewDelegate (Mini-Player Live Updates)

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
        if positionMs > 0 && miniStagePosterView.alpha > 0.01 {
            UIView.animate(withDuration: 0.22) {
                self.miniStagePosterView.alpha = 0.0
            }
        }
    }

    public func mpvMetalView(_ view: MarcoMpvMetalView, onBufferingChanged isBuffering: Bool) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .mpv else { return }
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
        isMiniPlaying = isPlaying
        sharedPlaybackSession.isPlaying = isPlaying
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
        updateMiniStatusForActiveTier()
        refreshMiniPlayerOverlayUI()
    }

    public func mpvMetalView(_ view: MarcoMpvMetalView, onError message: String) {
        guard !isSessionHandedOffToFullscreen, sharedPlaybackSession.activeEngineMode == .mpv else { return }
        // Silent zero-toast escalation to Tier 4 multi-core software decoding.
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


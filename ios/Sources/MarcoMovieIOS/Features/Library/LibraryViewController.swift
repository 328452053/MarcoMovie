// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Unified Library Hub (Favorites, History Poster Wall + Undo, Collapsible Download Groups, Personal Resource Library)

import MarcoIOSCore
import UIKit

// MARK: - Formatting & Grouping Helpers

private func formatHistoryClock(_ ms: Int) -> String {
    let total = max(0, ms) / 1000
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    if h > 0 {
        return String(format: "%d:%02d:%02d", h, m, s)
    }
    return String(format: "%d:%02d", m, s)
}

private func historyCardSubtitle(_ item: WatchHistoryItem) -> String {
    let epTrim = item.episode.trimmingCharacters(in: .whitespacesAndNewlines)
    let ep = epTrim.isEmpty ? "第 \(item.index + 1) 集" : epTrim
    if item.complete {
        return "\(ep) · 已看完"
    }
    if item.position > 0 {
        return "\(ep) · 看到 \(formatHistoryClock(item.position))"
    }
    return ep
}

private struct LibraryDownloadGroup: Hashable {
    let key: String
    let title: String
    let poster: String
    let siteKey: String
    let siteName: String
    let isPrivate: Bool
    let tasks: [DownloadTask]

    var episodeCount: Int { tasks.count }
    var completedCount: Int { tasks.filter { $0.status == .completed }.count }
    var downloadingCount: Int { tasks.filter { $0.status == .downloading }.count }
    var queuedCount: Int { tasks.filter { $0.status == .queued }.count }
    var pausedCount: Int { tasks.filter { $0.status == .paused }.count }
    var failedCount: Int { tasks.filter { $0.status == .failed }.count }
    var hasActive: Bool { downloadingCount + queuedCount > 0 }
    var allCompleted: Bool { !tasks.isEmpty && completedCount == tasks.count }

    var lineNames: [String] {
        var seen: [String] = []
        for t in tasks {
            let clean = t.lineName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty && !seen.contains(clean) {
                seen.append(clean)
            }
        }
        return seen
    }

    var meanProgress: Double {
        guard !tasks.isEmpty else { return 0 }
        let total = tasks.reduce(0.0) { acc, t in
            acc + (t.status == .completed ? 1.0 : min(max(t.progress, 0), 1))
        }
        return min(max(total / Double(tasks.count), 0), 1)
    }

    var completedBytes: Int64 {
        tasks
            .filter { $0.status == .completed }
            .reduce(0) { $0 + max($1.totalBytes, $1.receivedBytes) }
    }

    var aggregateStatusText: String {
        let total = episodeCount
        let done = completedCount
        if allCompleted {
            if completedBytes > 0 {
                let sz = ByteCountFormatter.string(fromByteCount: completedBytes, countStyle: .file)
                return "已完成 \(done)/\(total) 集 · \(sz)"
            }
            return "已完成 \(done)/\(total) 集 · 可离线播放"
        }
        let pct = Int((meanProgress * 100).rounded())
        var parts: [String] = []
        if downloadingCount > 0 {
            parts.append("下载中")
        } else if queuedCount > 0 {
            parts.append("等待中")
        } else if pausedCount > 0 {
            parts.append("已暂停")
        }
        parts.append("已完成 \(done)/\(total) 集")
        parts.append("\(pct)%")
        if failedCount > 0 {
            parts.append("\(failedCount) 集失败")
        }
        return parts.joined(separator: " · ")
    }

    static func buildGroups(from tasks: [DownloadTask]) -> [LibraryDownloadGroup] {
        var order: [String] = []
        var buckets: [String: [DownloadTask]] = [:]

        for task in tasks {
            let groupKey = identityKey(for: task)
            if buckets[groupKey] == nil {
                order.append(groupKey)
                buckets[groupKey] = [task]
            } else {
                buckets[groupKey]?.append(task)
            }
        }

        return order.compactMap { key -> LibraryDownloadGroup? in
            guard let rawTasks = buckets[key], !rawTasks.isEmpty else { return nil }
            let sorted = rawTasks.sorted { a, b in
                if a.lineName != b.lineName { return a.lineName < b.lineName }
                if a.episodeIndex != b.episodeIndex { return a.episodeIndex < b.episodeIndex }
                return a.createdAt < b.createdAt
            }
            let lead = sorted[0]
            let isPriv = sorted.contains(where: { $0.isPrivate })
            let poster = isPriv ? "" : (sorted.first(where: { !$0.poster.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })?.poster ?? "")
            let resolvedSiteKey = lead.sourceKey.isEmpty ? lead.siteKey : lead.sourceKey
            return LibraryDownloadGroup(
                key: key,
                title: lead.title.isEmpty ? "未命名影片" : lead.title,
                poster: poster,
                siteKey: resolvedSiteKey,
                siteName: lead.siteName,
                isPrivate: isPriv,
                tasks: sorted
            )
        }
    }

    private static func identityKey(for task: DownloadTask) -> String {
        let priv = task.isPrivate ? "priv" : "pub"
        let subId = task.subscriptionId.trimmingCharacters(in: .whitespacesAndNewlines)
        let siteKey = task.sourceKey.isEmpty ? task.siteKey : task.sourceKey
        let siteApi = task.sourceApi.isEmpty ? task.siteApi : task.sourceApi
        let vid = task.videoId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !vid.isEmpty {
            return "v|\(priv)|\(subId)|\(task.siteType)|\(siteApi)|\(siteKey)|\(vid)"
        }
        let title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty {
            return "t|\(priv)|\(subId)|\(task.siteType)|\(siteApi)|\(siteKey)|\(title)"
        }
        return "u|\(task.id)"
    }
}

// MARK: - History 2:3 Poster Wall Cell (1:1 Port of IosHistoryPosterWall)

private final class HistoryPosterWallCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "HistoryPosterWallCell"

    private let posterContainer = UIView()
    private let posterImageView = UIImageView()
    private let placeholderIcon = UIImageView()
    private let scrimView = MarcoScrimOverlayView(
        colors: [UIColor.clear, UIColor.black.withAlphaComponent(0.72)],
        locations: [0.42, 1.0]
    )
    private let episodeBadgeLabel = UILabel()
    private let progressTrack = UIView()
    private let progressFill = UIView()
    private var progressWidthConstraint: NSLayoutConstraint?

    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()

    private var imageToken: PosterImageLoadToken?

    var zoomSourceView: UIView { posterContainer }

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
        posterContainer.translatesAutoresizingMaskIntoConstraints = false
        posterContainer.backgroundColor = MarcoColors.posterPlaceholderBase
        posterContainer.applyContinuousCorners(MarcoRadii.poster)
        posterContainer.applyHairlineBorder()
        contentView.addSubview(posterContainer)

        posterImageView.translatesAutoresizingMaskIntoConstraints = false
        posterImageView.contentMode = .scaleAspectFill
        posterImageView.clipsToBounds = true
        posterContainer.addSubview(posterImageView)

        placeholderIcon.translatesAutoresizingMaskIntoConstraints = false
        placeholderIcon.image = MarcoSymbols.image("film", pointSize: 24, weight: .regular, hierarchicalColor: MarcoColors.tertiaryText)
        placeholderIcon.contentMode = .scaleAspectFit
        posterContainer.addSubview(placeholderIcon)

        scrimView.translatesAutoresizingMaskIntoConstraints = false
        posterContainer.addSubview(scrimView)

        episodeBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        episodeBadgeLabel.font = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        episodeBadgeLabel.textColor = UIColor(white: 1.0, alpha: 0.94)
        episodeBadgeLabel.lineBreakMode = .byTruncatingTail
        posterContainer.addSubview(episodeBadgeLabel)

        progressTrack.translatesAutoresizingMaskIntoConstraints = false
        progressTrack.backgroundColor = UIColor(white: 1.0, alpha: 0.30)
        progressTrack.applyContinuousCorners(1.75)
        posterContainer.addSubview(progressTrack)

        progressFill.translatesAutoresizingMaskIntoConstraints = false
        progressFill.backgroundColor = UIColor(white: 1.0, alpha: 0.95)
        progressFill.applyContinuousCorners(1.75)
        progressTrack.addSubview(progressFill)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = MarcoTypography.cardTitle
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        contentView.addSubview(titleLabel)

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = MarcoTypography.caption
        subtitleLabel.textColor = MarcoColors.secondaryText
        subtitleLabel.numberOfLines = 1
        subtitleLabel.lineBreakMode = .byTruncatingTail
        contentView.addSubview(subtitleLabel)

        let aspect = posterContainer.heightAnchor.constraint(equalTo: posterContainer.widthAnchor, multiplier: 1.5)
        aspect.priority = UILayoutPriority(999)
        let fillW = progressFill.widthAnchor.constraint(equalTo: progressTrack.widthAnchor, multiplier: 0.05)
        progressWidthConstraint = fillW

        NSLayoutConstraint.activate([
            posterContainer.topAnchor.constraint(equalTo: contentView.topAnchor),
            posterContainer.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            posterContainer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            aspect,

            posterImageView.topAnchor.constraint(equalTo: posterContainer.topAnchor),
            posterImageView.leadingAnchor.constraint(equalTo: posterContainer.leadingAnchor),
            posterImageView.trailingAnchor.constraint(equalTo: posterContainer.trailingAnchor),
            posterImageView.bottomAnchor.constraint(equalTo: posterContainer.bottomAnchor),

            scrimView.topAnchor.constraint(equalTo: posterContainer.topAnchor),
            scrimView.leadingAnchor.constraint(equalTo: posterContainer.leadingAnchor),
            scrimView.trailingAnchor.constraint(equalTo: posterContainer.trailingAnchor),
            scrimView.bottomAnchor.constraint(equalTo: posterContainer.bottomAnchor),

            placeholderIcon.centerXAnchor.constraint(equalTo: posterContainer.centerXAnchor),
            placeholderIcon.centerYAnchor.constraint(equalTo: posterContainer.centerYAnchor),

            progressTrack.leadingAnchor.constraint(equalTo: posterContainer.leadingAnchor, constant: 8),
            progressTrack.trailingAnchor.constraint(equalTo: posterContainer.trailingAnchor, constant: -8),
            progressTrack.bottomAnchor.constraint(equalTo: posterContainer.bottomAnchor, constant: -8),
            progressTrack.heightAnchor.constraint(equalToConstant: 3.5),

            progressFill.topAnchor.constraint(equalTo: progressTrack.topAnchor),
            progressFill.leadingAnchor.constraint(equalTo: progressTrack.leadingAnchor),
            progressFill.bottomAnchor.constraint(equalTo: progressTrack.bottomAnchor),
            fillW,

            episodeBadgeLabel.leadingAnchor.constraint(equalTo: posterContainer.leadingAnchor, constant: 8),
            episodeBadgeLabel.trailingAnchor.constraint(equalTo: posterContainer.trailingAnchor, constant: -8),
            episodeBadgeLabel.bottomAnchor.constraint(equalTo: progressTrack.topAnchor, constant: -4),

            titleLabel.topAnchor.constraint(equalTo: posterContainer.bottomAnchor, constant: 7),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 1),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -1),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            subtitleLabel.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        posterImageView.image = nil
        placeholderIcon.isHidden = false
    }

    func configure(item: WatchHistoryItem, headers: [String: String], isPrivate: Bool) {
        titleLabel.text = item.title
        subtitleLabel.text = historyCardSubtitle(item)

        let epTrim = item.episode.trimmingCharacters(in: .whitespacesAndNewlines)
        episodeBadgeLabel.text = epTrim.isEmpty ? "第 \(item.index + 1) 集" : epTrim

        let fraction = item.complete ? 1.0 : min(max(item.progressFraction, 0.0), 1.0)
        let showBar = item.duration > 0 && fraction > 0
        progressTrack.isHidden = !showBar
        if showBar {
            progressWidthConstraint?.isActive = false
            let next = progressFill.widthAnchor.constraint(
                equalTo: progressTrack.widthAnchor,
                multiplier: CGFloat(max(fraction, 0.04))
            )
            next.isActive = true
            progressWidthConstraint = next
        }

        imageToken?.cancel()
        imageToken = nil
        placeholderIcon.isHidden = true

        if let cached = PosterImageLoader.shared.cachedImage(
            urlString: item.poster,
            headers: headers,
            isPrivate: isPrivate,
            title: item.title
        ) {
            posterImageView.image = cached
            return
        }

        posterImageView.image = PosterImageLoader.makeStudioPlaceholder(
            title: item.title,
            subtitle: item.episode,
            seed: item.key,
            aspectRatio: 2.0 / 3.0,
            includeText: false
        )

        if !item.poster.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !item.title.isEmpty {
            imageToken = PosterImageLoader.shared.loadImage(
                urlString: item.poster,
                headers: headers,
                isPrivate: isPrivate,
                title: item.title
            ) { [weak self] img in
                guard let self = self, let img = img else { return }
                self.posterImageView.image = img
            }
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: posterContainer)))
    }
}

// MARK: - Collapsible Download Series Header Cell (1:1 Port of IosDownloadGroupsView)

private final class DownloadSeriesHeaderCell: UICollectionViewCell {
    static let reuseIdentifier = "DownloadSeriesHeaderCell"

    private let card = UIView()
    private let posterImageView = UIImageView()
    private let countBadgeLabel = UILabel()
    private let titleLabel = UILabel()
    private let metaLabel = UILabel()
    private let progressBar = UIProgressView(progressViewStyle: .default)
    private let statusLabel = UILabel()
    private let trailingActionsStack = UIStackView()
    private let toggleAllButton = UIButton(type: .system)
    private let deleteAllButton = UIButton(type: .system)
    private let chevronView = UIImageView()
    private var imageToken: PosterImageLoadToken?

    var onToggleAll: (() -> Void)?
    var onDeleteAll: (() -> Void)?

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
        card.applyContinuousCorners(MarcoRadii.card)
        card.applyHairlineBorder()
        contentView.addSubview(card)

        posterImageView.translatesAutoresizingMaskIntoConstraints = false
        posterImageView.backgroundColor = MarcoColors.posterPlaceholderBase
        posterImageView.contentMode = .scaleAspectFill
        posterImageView.applyContinuousCorners(8)
        card.addSubview(posterImageView)

        countBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        countBadgeLabel.font = UIFont.systemFont(ofSize: 10, weight: .bold)
        countBadgeLabel.textColor = .white
        countBadgeLabel.backgroundColor = MarcoColors.accentTint
        countBadgeLabel.textAlignment = .center
        countBadgeLabel.applyContinuousCorners(8)
        countBadgeLabel.layer.borderWidth = 1.5
        countBadgeLabel.layer.borderColor = MarcoColors.cardSurface.cgColor
        card.addSubview(countBadgeLabel)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = MarcoTypography.bodySemibold
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 1
        card.addSubview(titleLabel)

        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        metaLabel.font = MarcoTypography.caption
        metaLabel.textColor = MarcoColors.secondaryText
        metaLabel.numberOfLines = 1
        card.addSubview(metaLabel)

        progressBar.translatesAutoresizingMaskIntoConstraints = false
        progressBar.trackTintColor = MarcoColors.subtleFill
        card.addSubview(progressBar)

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = MarcoTypography.badge
        statusLabel.numberOfLines = 1
        card.addSubview(statusLabel)

        toggleAllButton.translatesAutoresizingMaskIntoConstraints = false
        toggleAllButton.addTarget(self, action: #selector(handleToggleAll), for: .touchUpInside)

        deleteAllButton.translatesAutoresizingMaskIntoConstraints = false
        deleteAllButton.setImage(
            MarcoSymbols.image("trash", pointSize: 15, weight: .medium, hierarchicalColor: MarcoColors.tertiaryText),
            for: .normal
        )
        deleteAllButton.accessibilityLabel = "删除整部剧集"
        deleteAllButton.addTarget(self, action: #selector(handleDeleteAll), for: .touchUpInside)

        chevronView.translatesAutoresizingMaskIntoConstraints = false
        chevronView.image = MarcoSymbols.image(
            "chevron.right",
            pointSize: 13,
            weight: .semibold,
            hierarchicalColor: MarcoColors.tertiaryText
        )
        chevronView.contentMode = .scaleAspectFit

        trailingActionsStack.translatesAutoresizingMaskIntoConstraints = false
        trailingActionsStack.axis = .horizontal
        trailingActionsStack.spacing = 4
        trailingActionsStack.alignment = .center
        trailingActionsStack.setContentHuggingPriority(.required, for: .horizontal)
        trailingActionsStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        trailingActionsStack.addArrangedSubview(toggleAllButton)
        trailingActionsStack.addArrangedSubview(deleteAllButton)
        trailingActionsStack.addArrangedSubview(chevronView)
        card.addSubview(trailingActionsStack)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            posterImageView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            posterImageView.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            posterImageView.widthAnchor.constraint(equalToConstant: 44),
            posterImageView.heightAnchor.constraint(equalToConstant: 62),

            countBadgeLabel.trailingAnchor.constraint(equalTo: posterImageView.trailingAnchor, constant: 4),
            countBadgeLabel.bottomAnchor.constraint(equalTo: posterImageView.bottomAnchor, constant: 4),
            countBadgeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 20),
            countBadgeLabel.heightAnchor.constraint(equalToConstant: 16),

            trailingActionsStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            trailingActionsStack.centerYAnchor.constraint(equalTo: card.centerYAnchor),

            chevronView.widthAnchor.constraint(equalToConstant: 14),
            chevronView.heightAnchor.constraint(equalToConstant: 14),
            deleteAllButton.widthAnchor.constraint(equalToConstant: 32),
            deleteAllButton.heightAnchor.constraint(equalToConstant: 32),
            toggleAllButton.widthAnchor.constraint(equalToConstant: 34),
            toggleAllButton.heightAnchor.constraint(equalToConstant: 34),

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: posterImageView.trailingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingActionsStack.leadingAnchor, constant: -8),

            metaLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            metaLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            metaLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingActionsStack.leadingAnchor, constant: -8),

            progressBar.topAnchor.constraint(equalTo: metaLabel.bottomAnchor, constant: 8),
            progressBar.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            progressBar.trailingAnchor.constraint(equalTo: trailingActionsStack.leadingAnchor, constant: -10),

            statusLabel.topAnchor.constraint(equalTo: progressBar.bottomAnchor, constant: 5),
            statusLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingActionsStack.leadingAnchor, constant: -8),
            statusLabel.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -11),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageToken?.cancel()
        imageToken = nil
        posterImageView.image = nil
    }

    func configure(group: LibraryDownloadGroup, headers: [String: String], expanded: Bool) {
        titleLabel.text = group.title
        countBadgeLabel.text = " \(group.episodeCount) "

        var metaParts = group.lineNames
        metaParts.append("共 \(group.episodeCount) 集")
        if group.isPrivate { metaParts.append("隐私隔离") }
        metaLabel.text = metaParts.joined(separator: " · ")

        let failedOnly = group.failedCount > 0 && !group.hasActive
        let tint: UIColor = group.allCompleted
            ? MarcoColors.success
            : (failedOnly ? MarcoColors.destructive : MarcoColors.accentTint)
        progressBar.progressTintColor = tint
        progressBar.setProgress(Float(group.meanProgress), animated: false)

        statusLabel.text = group.aggregateStatusText
        statusLabel.textColor = group.allCompleted ? MarcoColors.success : (failedOnly ? MarcoColors.destructive : MarcoColors.secondaryText)

        toggleAllButton.isHidden = group.allCompleted
        if !group.allCompleted {
            let sym = group.hasActive ? "pause.circle.fill" : "arrow.clockwise.circle.fill"
            toggleAllButton.setImage(
                MarcoSymbols.image(sym, pointSize: 22, weight: .medium, hierarchicalColor: MarcoColors.accentTint),
                for: .normal
            )
            toggleAllButton.accessibilityLabel = group.hasActive ? "全部暂停" : "全部继续"
        }

        chevronView.transform = expanded ? CGAffineTransform(rotationAngle: .pi / 2) : .identity

        imageToken?.cancel()
        imageToken = nil

        if let cached = PosterImageLoader.shared.cachedImage(
            urlString: group.poster,
            headers: headers,
            isPrivate: group.isPrivate,
            title: group.title
        ) {
            posterImageView.image = cached
            return
        }

        posterImageView.image = PosterImageLoader.makeStudioPlaceholder(
            title: group.title,
            subtitle: group.siteName,
            seed: group.key,
            aspectRatio: 2.0 / 3.0,
            includeText: false
        )
        if !group.poster.isEmpty || !group.title.isEmpty {
            imageToken = PosterImageLoader.shared.loadImage(
                urlString: group.poster,
                headers: headers,
                isPrivate: group.isPrivate,
                title: group.title
            ) { [weak self] img in
                guard let self = self, let img = img else { return }
                self.posterImageView.image = img
            }
        }
    }

    @objc private func handleToggleAll() {
        MarcoHaptics.selection()
        onToggleAll?()
    }

    @objc private func handleDeleteAll() {
        MarcoHaptics.warning()
        onDeleteAll?()
    }
}

// MARK: - Expanded Individual Episode Download Row Cell

private final class DownloadEpisodeRowCell: UICollectionViewCell {
    static let reuseIdentifier = "DownloadEpisodeRowCell"

    private let card = UIView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let progressBar = UIProgressView(progressViewStyle: .default)
    private let actionButton = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)

    var onActionTapped: (() -> Void)?
    var onDeleteTapped: (() -> Void)?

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
        card.backgroundColor = MarcoColors.elevatedSurface
        card.applyContinuousCorners(12)
        card.applyHairlineBorder()
        contentView.addSubview(card)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = MarcoTypography.cardTitle
        titleLabel.textColor = MarcoColors.primaryText

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = MarcoTypography.caption
        subtitleLabel.textColor = MarcoColors.secondaryText

        progressBar.translatesAutoresizingMaskIntoConstraints = false
        progressBar.progressTintColor = MarcoColors.accentTint
        progressBar.trackTintColor = MarcoColors.subtleFill

        actionButton.translatesAutoresizingMaskIntoConstraints = false
        actionButton.titleLabel?.font = MarcoTypography.badge
        actionButton.setTitleColor(MarcoColors.accentTint, for: .normal)
        actionButton.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.12)
        actionButton.applyContinuousCorners(8)
        actionButton.contentEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)
        actionButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        actionButton.addTarget(self, action: #selector(handleAction), for: .touchUpInside)

        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        deleteButton.setImage(
            MarcoSymbols.image("trash", pointSize: 13.5, weight: .medium, hierarchicalColor: MarcoColors.destructive),
            for: .normal
        )
        deleteButton.addTarget(self, action: #selector(handleDelete), for: .touchUpInside)

        card.addSubview(titleLabel)
        card.addSubview(subtitleLabel)
        card.addSubview(progressBar)
        card.addSubview(actionButton)
        card.addSubview(deleteButton)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            deleteButton.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            deleteButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            deleteButton.widthAnchor.constraint(equalToConstant: 28),
            deleteButton.heightAnchor.constraint(equalToConstant: 28),

            actionButton.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            actionButton.trailingAnchor.constraint(equalTo: deleteButton.leadingAnchor, constant: -6),

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: actionButton.leadingAnchor, constant: -8),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: actionButton.leadingAnchor, constant: -8),

            progressBar.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 7),
            progressBar.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            progressBar.trailingAnchor.constraint(equalTo: actionButton.leadingAnchor, constant: -10),
            progressBar.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10),
        ])
    }

    func configure(task: DownloadTask) {
        titleLabel.text = task.episodeName.isEmpty ? task.title : task.episodeName
        let pct = Int((min(max(task.progress, 0), 1) * 100).rounded())
        progressBar.setProgress(Float(min(max(task.progress, 0), 1)), animated: false)
        progressBar.progressTintColor = task.status == .completed
            ? MarcoColors.success
            : (task.status == .failed ? MarcoColors.destructive : MarcoColors.accentTint)

        let bytes = max(task.receivedBytes, task.totalBytes)
        let sizeSuffix = bytes > 0 ? " · \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))" : ""

        let statusText: String
        let buttonTitle: String
        switch task.status {
        case .completed:
            statusText = "已完成\(sizeSuffix)"
            buttonTitle = "离线播放"
        case .downloading:
            statusText = "缓存中 \(pct)%\(sizeSuffix)"
            buttonTitle = "暂停"
        case .queued:
            statusText = "排队等待中"
            buttonTitle = "暂停"
        case .paused:
            statusText = "已暂停 \(pct)%"
            buttonTitle = "继续"
        case .failed:
            statusText = task.error.isEmpty ? "下载失败" : task.error
            buttonTitle = "重试"
        }
        subtitleLabel.text = statusText
        actionButton.setTitle(buttonTitle, for: .normal)
    }

    @objc private func handleAction() {
        MarcoHaptics.selection()
        onActionTapped?()
    }

    @objc private func handleDelete() {
        MarcoHaptics.warning()
        onDeleteTapped?()
    }
}

// MARK: - Personal Resource Library Tile Cell (Bento Card + Full-Width Quick-Add Strip)

private final class ResourceHubTileCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "ResourceHubTileCell"

    private let card = UIView()
    private let iconBadge = MarcoGradientSquircleView(cornerRadius: 14, iconSize: 36)
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let statusPill = UILabel()

    private var bentoConstraints: [NSLayoutConstraint] = []
    private var stripConstraints: [NSLayoutConstraint] = []
    private var isBentoLayout: Bool = true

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

        iconBadge.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(iconBadge)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = MarcoTypography.bodySemibold
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = MarcoTypography.caption
        subtitleLabel.textColor = MarcoColors.secondaryText
        subtitleLabel.numberOfLines = 1
        subtitleLabel.lineBreakMode = .byTruncatingTail

        statusPill.translatesAutoresizingMaskIntoConstraints = false
        statusPill.font = MarcoTypography.badge
        statusPill.textAlignment = .center
        statusPill.applyContinuousCorners(10)
        statusPill.setContentHuggingPriority(.required, for: .horizontal)
        statusPill.setContentCompressionResistancePriority(.required, for: .horizontal)

        card.addSubview(titleLabel)
        card.addSubview(subtitleLabel)
        card.addSubview(statusPill)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            iconBadge.widthAnchor.constraint(equalToConstant: 52),
            iconBadge.heightAnchor.constraint(equalToConstant: 52),

            statusPill.heightAnchor.constraint(equalToConstant: 22),
        ])

        let bentoSubtitleBottom = subtitleLabel.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -8)
        bentoSubtitleBottom.priority = UILayoutPriority(950)

        bentoConstraints = [
            iconBadge.topAnchor.constraint(equalTo: card.topAnchor, constant: 13),
            iconBadge.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 13),

            statusPill.topAnchor.constraint(equalTo: card.topAnchor, constant: 13),
            statusPill.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            statusPill.leadingAnchor.constraint(greaterThanOrEqualTo: iconBadge.trailingAnchor, constant: 8),

            titleLabel.topAnchor.constraint(equalTo: iconBadge.bottomAnchor, constant: 10),
            titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 13),
            titleLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            bentoSubtitleBottom,
        ]

        let stripSubtitleBottom = subtitleLabel.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -10)
        stripSubtitleBottom.priority = UILayoutPriority(950)

        stripConstraints = [
            iconBadge.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            iconBadge.centerYAnchor.constraint(equalTo: card.centerYAnchor),

            statusPill.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            statusPill.centerYAnchor.constraint(equalTo: card.centerYAnchor),

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            titleLabel.leadingAnchor.constraint(equalTo: iconBadge.trailingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: statusPill.leadingAnchor, constant: -10),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: statusPill.leadingAnchor, constant: -10),
            stripSubtitleBottom,
        ]

        NSLayoutConstraint.activate(bentoConstraints)
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.14, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                self.card.transform = self.isHighlighted
                    ? CGAffineTransform(scaleX: 0.97, y: 0.97)
                    : .identity
                self.card.alpha = self.isHighlighted ? 0.88 : 1.0
            }
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            card.applyHairlineBorder(color: MarcoColors.hairlineBorder.resolvedColor(with: traitCollection))
        }
    }

    private func applyLayoutStyle(bento: Bool) {
        guard bento != isBentoLayout else { return }
        isBentoLayout = bento
        if bento {
            NSLayoutConstraint.deactivate(stripConstraints)
            NSLayoutConstraint.activate(bentoConstraints)
        } else {
            NSLayoutConstraint.deactivate(bentoConstraints)
            NSLayoutConstraint.activate(stripConstraints)
        }
    }

    func configure(
        title: String,
        subtitle: String,
        brand: MarcoResourceBrandIcon,
        statusText: String,
        active: Bool
    ) {
        applyLayoutStyle(bento: true)
        titleLabel.text = title
        subtitleLabel.text = subtitle
        iconBadge.configure(brand: brand, iconSize: 36, cornerRadius: 14)
        applyCardStatus(statusText: statusText, active: active, isDashedAddCard: false)
    }

    func configureCustom(
        title: String,
        subtitle: String,
        symbol: String,
        colorStart: UIColor,
        colorEnd: UIColor,
        statusText: String,
        active: Bool,
        isDashedAddCard: Bool = false
    ) {
        applyLayoutStyle(bento: false)
        titleLabel.text = title
        subtitleLabel.text = subtitle
        let glyph = MarcoSymbols.image(symbol, pointSize: 22, weight: .semibold, hierarchicalColor: .white)
        iconBadge.configure(
            colorStart: colorStart,
            colorEnd: colorEnd,
            image: glyph,
            iconSize: 28,
            cornerRadius: 14
        )
        applyCardStatus(statusText: statusText, active: active, isDashedAddCard: isDashedAddCard)
    }

    private func applyCardStatus(statusText: String, active: Bool, isDashedAddCard: Bool) {
        statusPill.text = "  \(statusText)  "
        if isDashedAddCard {
            card.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.08)
            statusPill.textColor = MarcoColors.accentTint
            statusPill.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.14)
        } else {
            card.backgroundColor = MarcoColors.cardSurface
            statusPill.textColor = active ? MarcoColors.success : MarcoColors.tertiaryText
            statusPill.backgroundColor = active ? MarcoColors.success.withAlphaComponent(0.14) : MarcoColors.subtleFill
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: card)))
    }
}

// MARK: - Unified Library View Controller (FULL REWRITE)

public final class LibraryViewController: UIViewController, UICollectionViewDelegate, UICollectionViewDataSourcePrefetching {
    private enum LibrarySegment: Int, CaseIterable {
        case favorites = 0
        case history = 1
        case downloads = 2
        case personalLibrary = 3

        var title: String {
            switch self {
            case .favorites: return "收藏片单"
            case .history: return "观看历史"
            case .downloads: return "离线下载"
            case .personalLibrary: return "个人资源库"
            }
        }
    }

    private enum SectionKind: Hashable {
        case favorites
        case history
        case downloads
        case personalNetdisks
        case mediaServers
        case quickAdd
    }

    private enum LibraryItem: Hashable {
        case favorite(FavoriteItem)
        case history(WatchHistoryItem)
        case downloadSeriesHeader(LibraryDownloadGroup, Bool)
        case downloadEpisode(DownloadTask)
        case netdisk(NetdiskProvider)
        case emby(EmbyAccount)
        case mediaAccount(MediaLibraryAccount)
        case quickAddResource
    }

    private let store: AppStateStore

    private let inlineHeaderView = MarcoInlinePageHeaderView(title: "我的片库")
    private var compactSegmentTopConstraint: NSLayoutConstraint?
    private var regularSegmentTopConstraint: NSLayoutConstraint?
    private var isRegularHeaderLayoutActive: Bool?

    private let segmentContainer = UIView()
    private var segmentLeadingConstraint: NSLayoutConstraint?
    private var segmentTrailingConstraint: NSLayoutConstraint?
    private var lastSegmentLayoutWidth: CGFloat = 0
    private let segmentedControl = UISegmentedControl(items: LibrarySegment.allCases.map(\.title))
    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<SectionKind, LibraryItem>!

    // Floating Undo Toast Bar for deleted Watch History
    private let undoToastGlass = MarcoGlassSurfaceView(style: .chrome, cornerRadius: MarcoRadii.card)
    private let undoToastLabel = UILabel()
    private let undoToastButton = UIButton(type: .system)
    private var undoToastBottomConstraint: NSLayoutConstraint?
    private var lastDeletedHistory: WatchHistoryItem?
    private var undoHideTask: Task<Void, Never>?

    private var activeSegment: LibrarySegment = .favorites
    private var cachedDownloads: [DownloadTask] = []
    private var expandedSeriesKeys: Set<String> = []
    private var lastGridDensity: String = ""
    private var lastCardSubtitleMode: String = ""

    public var pageTitleTopViewForTesting: UIView {
        inlineHeaderView.isHidden ? view : inlineHeaderView.titleLabelForTesting
    }

    public init(store: AppStateStore = .shared) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        undoHideTask?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Locked Public API

    public func selectSegment(_ index: Int) {
        let clamped = min(max(index, 0), LibrarySegment.allCases.count - 1)
        let target = LibrarySegment(rawValue: clamped) ?? .favorites
        activeSegment = target
        if isViewLoaded {
            segmentedControl.selectedSegmentIndex = clamped
            collectionView.collectionViewLayout.invalidateLayout()
            reloadData()
        }
    }

    public func presentAddResourceLibrary() {
        MarcoHaptics.selection()
        AddResourceLibraryViewController.presentSheet(from: self, store: store)
    }

    // MARK: - Lifecycle

    public override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "我的片库"
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = MarcoColors.canvasBackground

        let initialPrefs = store.storage.preferences()
        lastGridDensity = initialPrefs.gridDensity
        lastCardSubtitleMode = initialPrefs.cardSubtitleMode

        setupSegmentHeader()
        setupCollectionView()
        if #available(iOS 15.0, *) {
            setContentScrollView(collectionView, for: .all)
        }
        setupUndoToastBar()
        configureDataSource()
        observeUpdates()
        applyAdaptiveHeaderLayout(for: traitCollection)
        applyCompactBottomInset()
        updateNavigationBarItems(historyNonEmpty: false)

        segmentedControl.selectedSegmentIndex = activeSegment.rawValue
        reloadData()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshLayoutForAppearancePreferencesIfNeeded()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateSegmentHorizontalInsets()
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            applyAdaptiveHeaderLayout(for: traitCollection)
            applyCompactBottomInset()
            collectionView.collectionViewLayout.invalidateLayout()
        }
    }

    private func applyAdaptiveHeaderLayout(for traits: UITraitCollection) {
        let isRegular = traits.horizontalSizeClass == .regular
        guard isRegular != isRegularHeaderLayoutActive else { return }
        isRegularHeaderLayoutActive = isRegular

        inlineHeaderView.isHidden = isRegular
        compactSegmentTopConstraint?.isActive = !isRegular
        regularSegmentTopConstraint?.isActive = isRegular
    }

    private func updateSegmentHorizontalInsets() {
        let availableWidth = view.safeAreaLayoutGuide.layoutFrame.width
        guard availableWidth > 0, abs(availableWidth - lastSegmentLayoutWidth) > 0.5 else { return }
        lastSegmentLayoutWidth = availableWidth
        let inset: CGFloat = availableWidth > 580 ? max(16, floor((availableWidth - 520) / 2)) : 16
        segmentLeadingConstraint?.constant = inset
        segmentTrailingConstraint?.constant = -inset
    }

    private func applyCompactBottomInset() {
        collectionView.contentInset.bottom = 20
        collectionView.verticalScrollIndicatorInsets.bottom = 20
        undoToastBottomConstraint?.constant = -14
    }

    // MARK: - View Setup

    private func setupSegmentHeader() {
        inlineHeaderView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(inlineHeaderView)

        segmentContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmentContainer)

        segmentedControl.translatesAutoresizingMaskIntoConstraints = false
        segmentedControl.selectedSegmentIndex = activeSegment.rawValue
        segmentedControl.setContentHuggingPriority(.defaultLow, for: .horizontal)
        segmentedControl.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        segmentedControl.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        segmentContainer.addSubview(segmentedControl)

        let guide = view.safeAreaLayoutGuide
        let leadingC = segmentContainer.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16)
        let trailingC = segmentContainer.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16)
        segmentLeadingConstraint = leadingC
        segmentTrailingConstraint = trailingC

        compactSegmentTopConstraint = segmentContainer.topAnchor.constraint(
            equalTo: inlineHeaderView.bottomAnchor,
            constant: 10
        )
        regularSegmentTopConstraint = segmentContainer.topAnchor.constraint(
            equalTo: guide.topAnchor,
            constant: 8
        )

        NSLayoutConstraint.activate([
            inlineHeaderView.topAnchor.constraint(equalTo: guide.topAnchor, constant: 6),
            inlineHeaderView.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
            inlineHeaderView.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),

            leadingC,
            trailingC,
            segmentContainer.heightAnchor.constraint(equalToConstant: 36),

            segmentedControl.topAnchor.constraint(equalTo: segmentContainer.topAnchor),
            segmentedControl.leadingAnchor.constraint(equalTo: segmentContainer.leadingAnchor),
            segmentedControl.trailingAnchor.constraint(equalTo: segmentContainer.trailingAnchor),
            segmentedControl.bottomAnchor.constraint(equalTo: segmentContainer.bottomAnchor),
        ])
    }

    private func setupCollectionView() {
        let layout = UICollectionViewCompositionalLayout { [weak self] sectionIdx, env in
            guard let self = self else { return nil }
            let sections = self.dataSource.snapshot().sectionIdentifiers
            guard sectionIdx < sections.count else { return nil }
            let sectionKind = sections[sectionIdx]
            let isRegular = env.traitCollection.horizontalSizeClass == .regular
            let margin = MarcoSpacing.horizontalMargin(for: env.traitCollection)
            let availW = max(env.container.effectiveContentSize.width - margin * 2, 300)

            switch sectionKind {
            case .favorites, .history:
                let density = self.store.storage.preferences().gridDensity
                let baseCompactCols = density == "comfortable" ? 2 : 3
                let baseRegularCols = density == "compact" ? 6 : (density == "comfortable" ? 4 : 5)
                let cols = isRegular ? max(4, min(6, Int(availW / 162), baseRegularCols)) : baseCompactCols
                let spacing: CGFloat = isRegular ? 16 : 12
                let itemW = (availW - spacing * CGFloat(cols - 1)) / CGFloat(cols)
                let itemH = itemW * 1.5 + (sectionKind == .history ? 46 : 68)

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
                sec.interGroupSpacing = 18
                sec.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: margin, bottom: 20, trailing: margin)
                return sec

            case .downloads:
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .estimated(88))
                )
                let group = NSCollectionLayoutGroup.vertical(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .estimated(88)),
                    subitems: [item]
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.interGroupSpacing = 10
                sec.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: margin, bottom: 20, trailing: margin)
                return sec

            case .personalNetdisks, .mediaServers:
                let cols = isRegular ? (availW >= 780 ? 4 : 3) : 2
                let cardHeight: CGFloat = isRegular ? 128 : 122
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(
                        widthDimension: .fractionalWidth(1.0 / CGFloat(cols)),
                        heightDimension: .absolute(cardHeight)
                    )
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(
                        widthDimension: .fractionalWidth(1.0),
                        heightDimension: .absolute(cardHeight)
                    ),
                    subitem: item,
                    count: cols
                )
                group.interItemSpacing = .fixed(12)
                let sec = NSCollectionLayoutSection(group: group)
                sec.interGroupSpacing = 12
                sec.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: margin, bottom: 18, trailing: margin)
                sec.boundarySupplementaryItems = [
                    NSCollectionLayoutBoundarySupplementaryItem(
                        layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .estimated(38)),
                        elementKind: ShelfHeaderReusableView.elementKind,
                        alignment: .top
                    ),
                ]
                return sec

            case .quickAdd:
                let item = NSCollectionLayoutItem(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(76))
                )
                let group = NSCollectionLayoutGroup.horizontal(
                    layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(76)),
                    subitem: item,
                    count: 1
                )
                let sec = NSCollectionLayoutSection(group: group)
                sec.interGroupSpacing = 12
                sec.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: margin, bottom: 20, trailing: margin)
                return sec
            }
        }

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.delegate = self
        collectionView.prefetchDataSource = self
        collectionView.register(PosterCardCell.self, forCellWithReuseIdentifier: PosterCardCell.reuseIdentifier)
        collectionView.register(HistoryPosterWallCell.self, forCellWithReuseIdentifier: HistoryPosterWallCell.reuseIdentifier)
        collectionView.register(DownloadSeriesHeaderCell.self, forCellWithReuseIdentifier: DownloadSeriesHeaderCell.reuseIdentifier)
        collectionView.register(DownloadEpisodeRowCell.self, forCellWithReuseIdentifier: DownloadEpisodeRowCell.reuseIdentifier)
        collectionView.register(ResourceHubTileCell.self, forCellWithReuseIdentifier: ResourceHubTileCell.reuseIdentifier)
        collectionView.register(
            ShelfHeaderReusableView.self,
            forSupplementaryViewOfKind: ShelfHeaderReusableView.elementKind,
            withReuseIdentifier: ShelfHeaderReusableView.reuseIdentifier
        )
        view.addSubview(collectionView)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: segmentContainer.bottomAnchor, constant: 6),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func setupUndoToastBar() {
        undoToastGlass.translatesAutoresizingMaskIntoConstraints = false
        undoToastGlass.isHidden = true
        undoToastGlass.alpha = 0
        view.addSubview(undoToastGlass)

        undoToastLabel.translatesAutoresizingMaskIntoConstraints = false
        undoToastLabel.font = MarcoTypography.cardTitle
        undoToastLabel.textColor = MarcoColors.primaryText
        undoToastLabel.numberOfLines = 1
        undoToastGlass.contentView.addSubview(undoToastLabel)

        undoToastButton.translatesAutoresizingMaskIntoConstraints = false
        undoToastButton.setTitle("撤销删除", for: .normal)
        undoToastButton.titleLabel?.font = MarcoTypography.bodySemibold
        undoToastButton.setTitleColor(MarcoColors.accentTint, for: .normal)
        undoToastButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        undoToastButton.addTarget(self, action: #selector(handleUndoDeleteHistory), for: .touchUpInside)
        undoToastGlass.contentView.addSubview(undoToastButton)

        let guide = view.safeAreaLayoutGuide
        let bottomC = undoToastGlass.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -14)
        undoToastBottomConstraint = bottomC

        NSLayoutConstraint.activate([
            undoToastGlass.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
            undoToastGlass.leadingAnchor.constraint(greaterThanOrEqualTo: guide.leadingAnchor, constant: 18),
            undoToastGlass.trailingAnchor.constraint(lessThanOrEqualTo: guide.trailingAnchor, constant: -18),
            undoToastGlass.widthAnchor.constraint(lessThanOrEqualToConstant: 420),
            undoToastGlass.heightAnchor.constraint(equalToConstant: 48),
            bottomC,

            undoToastLabel.leadingAnchor.constraint(equalTo: undoToastGlass.contentView.leadingAnchor, constant: 16),
            undoToastLabel.centerYAnchor.constraint(equalTo: undoToastGlass.contentView.centerYAnchor),
            undoToastLabel.trailingAnchor.constraint(lessThanOrEqualTo: undoToastButton.leadingAnchor, constant: -12),

            undoToastButton.trailingAnchor.constraint(equalTo: undoToastGlass.contentView.trailingAnchor, constant: -16),
            undoToastButton.centerYAnchor.constraint(equalTo: undoToastGlass.contentView.centerYAnchor),
        ])
    }

    // MARK: - DataSource & Prefetching

    private func headers(for group: LibraryDownloadGroup) -> [String: String] {
        if let taskHeaders = group.tasks.first?.headers, !taskHeaders.isEmpty {
            return taskHeaders
        }
        return store.headers(forSiteKey: group.siteKey)
    }

    private func favoriteSubtitle(for fav: FavoriteItem, mode: String) -> String? {
        let trimmedRemarks = fav.remarks.trimmingCharacters(in: .whitespacesAndNewlines)
        switch mode {
        case "none":
            return nil
        case "site":
            if let resolved = store.storage.resolveSite(matching: fav.site, in: store.visibleAvailableSites()) {
                let siteName = resolved.name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !siteName.isEmpty {
                    return siteName
                }
            }
            #if DEBUG || targetEnvironment(simulator)
            if store.isSimulatorDemoMode, fav.site == SimulatorDemoFixtures.demoSite.key {
                return SimulatorDemoFixtures.demoSite.name
            }
            #endif
            let cleanSite = fav.site.trimmingCharacters(in: .whitespacesAndNewlines)
            return cleanSite.isEmpty ? (trimmedRemarks.isEmpty ? nil : trimmedRemarks) : cleanSite
        case "year_area":
            if let matched = store.activeSiteHomeVideos.first(where: { $0.id == fav.id }) {
                let parts = [matched.year, matched.area]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                if !parts.isEmpty {
                    return parts.joined(separator: " · ")
                }
            }
            #if DEBUG || targetEnvironment(simulator)
            if store.isSimulatorDemoMode,
               let demoVideo = SimulatorDemoFixtures.videos.first(where: { $0.id == fav.id })
            {
                let parts = [demoVideo.year, demoVideo.area]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                if !parts.isEmpty {
                    return parts.joined(separator: " · ")
                }
            }
            #endif
            if fav.updated > 0 {
                let date = Date(timeIntervalSince1970: TimeInterval(fav.updated) / 1000.0)
                let year = Calendar.current.component(.year, from: date)
                if year >= 2000 {
                    return trimmedRemarks.isEmpty ? "\(year) 收藏" : "\(year) · \(trimmedRemarks)"
                }
            }
            return trimmedRemarks.isEmpty ? nil : trimmedRemarks
        default:
            return trimmedRemarks.isEmpty ? nil : trimmedRemarks
        }
    }

    private func configureDataSource() {
        dataSource = UICollectionViewDiffableDataSource<SectionKind, LibraryItem>(
            collectionView: collectionView
        ) { [weak self] cv, ip, item in
            guard let self = self else { return nil }
            let store = self.store

            switch item {
            case .favorite(let fav):
                let cell = cv.dequeueReusableCell(withReuseIdentifier: PosterCardCell.reuseIdentifier, for: ip) as! PosterCardCell
                let isPriv = store.config.isPrivateSiteKey(fav.site)
                let subtitleMode = store.storage.preferences().cardSubtitleMode
                cell.configure(with: PosterCardModel(
                    id: fav.key,
                    title: fav.title,
                    subtitle: self.favoriteSubtitle(for: fav, mode: subtitleMode),
                    badge: store.isPrivacySpaceUnlocked && isPriv ? "私密" : nil,
                    posterURL: fav.poster,
                    headers: store.headers(forSiteKey: fav.site),
                    isPrivate: isPriv
                ))
                return cell

            case .history(let hist):
                let cell = cv.dequeueReusableCell(withReuseIdentifier: HistoryPosterWallCell.reuseIdentifier, for: ip) as! HistoryPosterWallCell
                cell.configure(
                    item: hist,
                    headers: store.headers(forSiteKey: hist.site),
                    isPrivate: store.config.isPrivateSiteKey(hist.site)
                )
                return cell

            case .downloadSeriesHeader(let group, let expanded):
                let cell = cv.dequeueReusableCell(withReuseIdentifier: DownloadSeriesHeaderCell.reuseIdentifier, for: ip) as! DownloadSeriesHeaderCell
                cell.configure(group: group, headers: self.headers(for: group), expanded: expanded)
                cell.onToggleAll = { [weak self] in self?.toggleDownloadGroup(group) }
                cell.onDeleteAll = { [weak self] in self?.confirmDeleteDownloadGroup(group) }
                return cell

            case .downloadEpisode(let task):
                let cell = cv.dequeueReusableCell(withReuseIdentifier: DownloadEpisodeRowCell.reuseIdentifier, for: ip) as! DownloadEpisodeRowCell
                cell.configure(task: task)
                cell.onActionTapped = { [weak self] in self?.handleDownloadAction(task) }
                cell.onDeleteTapped = { [weak self] in self?.confirmDeleteSingleDownload(task) }
                return cell

            case .netdisk(let provider):
                let cell = cv.dequeueReusableCell(withReuseIdentifier: ResourceHubTileCell.reuseIdentifier, for: ip) as! ResourceHubTileCell
                let loggedIn = store.storage.isNetdiskLoggedIn(provider.rawValue)
                cell.configure(
                    title: provider.displayName,
                    subtitle: loggedIn ? "已登录 · 浏览云盘目录" : "未授权 · 扫码或网页登录",
                    brand: MarcoResourceBrandIcon.from(provider: provider),
                    statusText: loggedIn ? "已登录" : "去登录",
                    active: loggedIn
                )
                return cell

            case .emby(let acc):
                let cell = cv.dequeueReusableCell(withReuseIdentifier: ResourceHubTileCell.reuseIdentifier, for: ip) as! ResourceHubTileCell
                cell.configure(
                    title: acc.label.isEmpty ? "Emby 媒体服务器" : acc.label,
                    subtitle: acc.baseUrl,
                    brand: .emby,
                    statusText: "Emby",
                    active: true
                )
                return cell

            case .mediaAccount(let acc):
                let cell = cv.dequeueReusableCell(withReuseIdentifier: ResourceHubTileCell.reuseIdentifier, for: ip) as! ResourceHubTileCell
                let addr = acc.baseUrl.isEmpty ? (acc.host.isEmpty ? acc.path : "\(acc.host)/\(acc.shareName)") : acc.baseUrl
                cell.configure(
                    title: acc.label.isEmpty ? acc.kind.displayName : acc.label,
                    subtitle: addr.isEmpty ? acc.kind.displayName : addr,
                    brand: MarcoResourceBrandIcon.from(mediaKind: acc.kind),
                    statusText: acc.kind.displayName,
                    active: true
                )
                return cell

            case .quickAddResource:
                let cell = cv.dequeueReusableCell(withReuseIdentifier: ResourceHubTileCell.reuseIdentifier, for: ip) as! ResourceHubTileCell
                cell.configureCustom(
                    title: "添加资源库",
                    subtitle: "Emby / Jellyfin / Plex / WebDAV / SMB / AList / 11 大网盘 / 订阅",
                    symbol: "plus",
                    colorStart: MarcoColors.accentTint,
                    colorEnd: MarcoColors.accentTint.withAlphaComponent(0.75),
                    statusText: "添加",
                    active: true,
                    isDashedAddCard: true
                )
                return cell
            }
        }

        dataSource.supplementaryViewProvider = { [weak self] cv, kind, ip in
            guard kind == ShelfHeaderReusableView.elementKind,
                  let self = self,
                  let header = cv.dequeueReusableSupplementaryView(
                      ofKind: kind,
                      withReuseIdentifier: ShelfHeaderReusableView.reuseIdentifier,
                      for: ip
                  ) as? ShelfHeaderReusableView
            else { return nil }
            let sections = self.dataSource.snapshot().sectionIdentifiers
            guard ip.section < sections.count else { return header }
            switch sections[ip.section] {
            case .personalNetdisks:
                let loggedCount = NetdiskProvider.defaultOrder.filter { self.store.storage.isNetdiskLoggedIn($0.rawValue) }.count
                header.configure(
                    title: "个人网盘（\(loggedCount)/\(NetdiskProvider.defaultOrder.count)）",
                    actionTitle: "配置中心",
                    onAction: { [weak self] in
                        guard let self = self else { return }
                        ConfigCenterViewController.presentSheet(from: self, store: self.store)
                    }
                )
            case .mediaServers:
                let count = self.store.storage.embyAccounts().count + self.store.storage.mediaLibraryAccounts().count
                header.configure(
                    title: "媒体服务器与局域网（\(count)）",
                    actionTitle: "+ 添加",
                    onAction: { [weak self] in self?.presentAddResourceLibrary() }
                )
            default:
                header.configure(title: "")
            }
            return header
        }
    }

    public func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        for indexPath in indexPaths {
            guard let item = dataSource.itemIdentifier(for: indexPath) else { continue }
            switch item {
            case .favorite(let fav):
                PosterImageLoader.shared.prefetch(
                    urlString: fav.poster,
                    headers: store.headers(forSiteKey: fav.site),
                    isPrivate: store.config.isPrivateSiteKey(fav.site),
                    title: fav.title
                )
            case .history(let hist):
                PosterImageLoader.shared.prefetch(
                    urlString: hist.poster,
                    headers: store.headers(forSiteKey: hist.site),
                    isPrivate: store.config.isPrivateSiteKey(hist.site),
                    title: hist.title
                )
            case .downloadSeriesHeader(let group, _):
                PosterImageLoader.shared.prefetch(
                    urlString: group.poster,
                    headers: headers(for: group),
                    isPrivate: group.isPrivate,
                    title: group.title
                )
            default:
                break
            }
        }
    }

    public func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
        for indexPath in indexPaths {
            guard let item = dataSource.itemIdentifier(for: indexPath) else { continue }
            switch item {
            case .favorite(let fav):
                PosterImageLoader.shared.cancelPrefetch(
                    urlString: fav.poster,
                    headers: store.headers(forSiteKey: fav.site),
                    isPrivate: store.config.isPrivateSiteKey(fav.site)
                )
            case .history(let hist):
                PosterImageLoader.shared.cancelPrefetch(
                    urlString: hist.poster,
                    headers: store.headers(forSiteKey: hist.site),
                    isPrivate: store.config.isPrivateSiteKey(hist.site)
                )
            case .downloadSeriesHeader(let group, _):
                PosterImageLoader.shared.cancelPrefetch(
                    urlString: group.poster,
                    headers: headers(for: group),
                    isPrivate: group.isPrivate
                )
            default:
                break
            }
        }
    }

    // MARK: - Observation & Reload

    private func observeUpdates() {
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(handleStateChanged), name: .marcoStateDidChange, object: nil)
        nc.addObserver(self, selector: #selector(handleStateChanged), name: .marcoPrivacyDidChange, object: nil)
        nc.addObserver(self, selector: #selector(handleStateChanged), name: .marcoDownloadsDidChange, object: nil)
    }

    private func refreshLayoutForAppearancePreferencesIfNeeded() {
        guard isViewLoaded, collectionView != nil, dataSource != nil else { return }
        let prefs = store.storage.preferences()
        let densityChanged = prefs.gridDensity != lastGridDensity
        let subtitleChanged = prefs.cardSubtitleMode != lastCardSubtitleMode
        guard densityChanged || subtitleChanged else { return }

        lastGridDensity = prefs.gridDensity
        lastCardSubtitleMode = prefs.cardSubtitleMode

        collectionView.collectionViewLayout.invalidateLayout()
        var snapshot = dataSource.snapshot()
        let itemsToRefresh = snapshot.itemIdentifiers.filter { item in
            switch item {
            case .favorite, .history:
                return true
            default:
                return false
            }
        }
        if !itemsToRefresh.isEmpty {
            if #available(iOS 15.0, *) {
                snapshot.reconfigureItems(itemsToRefresh)
            } else {
                snapshot.reloadItems(itemsToRefresh)
            }
            dataSource.apply(snapshot, animatingDifferences: false)
        }
        collectionView.collectionViewLayout.invalidateLayout()
        collectionView.layoutIfNeeded()
    }

    @objc private func handleStateChanged() {
        refreshLayoutForAppearancePreferencesIfNeeded()
        reloadData()
    }

    @objc private func segmentChanged() {
        MarcoHaptics.selection()
        activeSegment = LibrarySegment(rawValue: segmentedControl.selectedSegmentIndex) ?? .favorites
        collectionView.collectionViewLayout.invalidateLayout()
        reloadData()
    }

    private func reloadData() {
        Task { [weak self] in
            guard let self = self else { return }
            #if DEBUG || targetEnvironment(simulator)
            if self.store.isSimulatorDemoMode {
                self.cachedDownloads = SimulatorDemoFixtures.downloads
                self.applySnapshot()
                return
            }
            #endif
            self.cachedDownloads = await self.store.downloadManager.allTasks(includePrivate: self.store.isPrivacySpaceUnlocked)
            self.applySnapshot()
        }
    }

    private func applySnapshot() {
        var snapshot = NSDiffableDataSourceSnapshot<SectionKind, LibraryItem>()
        var isCurrentEmpty = false

        switch activeSegment {
        case .favorites:
            let items: [FavoriteItem]
            #if DEBUG || targetEnvironment(simulator)
            if store.isSimulatorDemoMode {
                items = SimulatorDemoFixtures.favorites
            } else if store.isPrivacySpaceUnlocked {
                items = store.storage.privateFavorites() + store.storage.favorites()
            } else {
                items = store.storage.favorites().filter { !store.config.isPrivateSiteKey($0.site) }
            }
            #else
            if store.isPrivacySpaceUnlocked {
                items = store.storage.privateFavorites() + store.storage.favorites()
            } else {
                items = store.storage.favorites().filter { !store.config.isPrivateSiteKey($0.site) }
            }
            #endif
            isCurrentEmpty = items.isEmpty
            snapshot.appendSections([.favorites])
            snapshot.appendItems(items.map { .favorite($0) }, toSection: .favorites)

        case .history:
            let items = store.visibleWatchHistory()
            isCurrentEmpty = items.isEmpty
            snapshot.appendSections([.history])
            snapshot.appendItems(items.map { .history($0) }, toSection: .history)

        case .downloads:
            let groups = LibraryDownloadGroup.buildGroups(from: cachedDownloads)
            isCurrentEmpty = groups.isEmpty
            snapshot.appendSections([.downloads])
            var dlItems: [LibraryItem] = []
            for group in groups {
                let expanded = expandedSeriesKeys.contains(group.key)
                dlItems.append(.downloadSeriesHeader(group, expanded))
                if expanded {
                    dlItems.append(contentsOf: group.tasks.map { .downloadEpisode($0) })
                }
            }
            snapshot.appendItems(dlItems, toSection: .downloads)

        case .personalLibrary:
            snapshot.appendSections([.personalNetdisks])
            let drives = NetdiskProvider.defaultOrder
            snapshot.appendItems(drives.map { .netdisk($0) }, toSection: .personalNetdisks)

            var serverItems: [LibraryItem] = store.storage.embyAccounts().map { .emby($0) }
            serverItems.append(contentsOf: store.storage.mediaLibraryAccounts().map { .mediaAccount($0) })
            if !serverItems.isEmpty {
                snapshot.appendSections([.mediaServers])
                snapshot.appendItems(serverItems, toSection: .mediaServers)
            }
            snapshot.appendSections([.quickAdd])
            snapshot.appendItems([.quickAddResource], toSection: .quickAdd)
        }

        dataSource.apply(snapshot, animatingDifferences: false)
        updateNavigationBarItems(historyNonEmpty: activeSegment == .history && !isCurrentEmpty && !store.isSimulatorDemoMode)
        updateEmptyState(isEmpty: isCurrentEmpty)
    }

    private func updateNavigationBarItems(historyNonEmpty: Bool) {
        let addItem = UIBarButtonItem(
            image: MarcoSymbols.image("plus", pointSize: 17, weight: .semibold),
            style: .plain,
            target: self,
            action: #selector(handleAddResourceLibraryTapped)
        )
        addItem.accessibilityLabel = "添加资源库"

        let addGlassBtn = MarcoInlinePageHeaderView.makeGlassActionButton(
            symbol: "plus",
            title: "添加资源",
            accessibilityLabel: "添加资源库"
        ) { [weak self] in
            self?.presentAddResourceLibrary()
        }

        if historyNonEmpty {
            let clearItem = UIBarButtonItem(
                title: "清空",
                style: .plain,
                target: self,
                action: #selector(confirmClearWatchHistory)
            )
            clearItem.tintColor = MarcoColors.destructive
            navigationItem.rightBarButtonItems = [addItem, clearItem]

            let clearGlassBtn = MarcoInlinePageHeaderView.makeGlassActionButton(
                symbol: "trash",
                title: "清空",
                accessibilityLabel: "清空观看历史",
                tintColor: MarcoColors.destructive
            ) { [weak self] in
                self?.confirmClearWatchHistory()
            }
            inlineHeaderView.setTrailingViews([clearGlassBtn, addGlassBtn])
        } else {
            navigationItem.rightBarButtonItems = [addItem]
            inlineHeaderView.setTrailingViews([addGlassBtn])
        }
    }

    @objc private func handleAddResourceLibraryTapped() {
        presentAddResourceLibrary()
    }

    private func updateEmptyState(isEmpty: Bool) {
        guard isEmpty else {
            collectionView.backgroundView = nil
            return
        }
        switch activeSegment {
        case .favorites:
            collectionView.backgroundView = makeEmptyView(
                symbol: "heart.slash",
                title: "暂无收藏片单",
                subtitle: "在影片详情页轻点「收藏」，您喜爱的影视作品将在此以海报墙展示。"
            )
        case .history:
            collectionView.backgroundView = makeEmptyView(
                symbol: "clock",
                title: "暂无观看历史",
                subtitle: "播放任意影片后，观看进度与续播断点将自动记录在这里。"
            )
        case .downloads:
            collectionView.backgroundView = makeEmptyView(
                symbol: "arrow.down.circle",
                title: "暂无离线下载",
                subtitle: "在影片详情页选择剧集离线缓存，同一剧集将自动折叠归组管理。"
            )
        case .personalLibrary:
            collectionView.backgroundView = nil
        }
    }

    private func makeEmptyView(symbol: String, title: String, subtitle: String) -> UIView {
        let container = UIView()
        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 10
        stack.alignment = .center

        let icon = UIImageView(image: MarcoSymbols.image(
            symbol,
            pointSize: 38,
            weight: .regular,
            hierarchicalColor: MarcoColors.tertiaryText
        ))
        icon.contentMode = .scaleAspectFit

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = MarcoTypography.sectionHeader
        titleLabel.textColor = MarcoColors.primaryText
        titleLabel.textAlignment = .center

        let subLabel = UILabel()
        subLabel.text = subtitle
        subLabel.font = MarcoTypography.body
        subLabel.textColor = MarcoColors.secondaryText
        subLabel.textAlignment = .center
        subLabel.numberOfLines = 0

        stack.addArrangedSubview(icon)
        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(subLabel)
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: container.centerYAnchor, constant: -36),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: container.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -32),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 360),
        ])
        return container
    }

    // MARK: - History Deletion + Floating Undo Toast

    private func deleteHistoryWithUndo(_ hist: WatchHistoryItem) {
        lastDeletedHistory = hist
        store.storage.removeWatchHistory(site: hist.site, id: hist.id)
        store.notifyMutatedPublicData()
        reloadData()
        showUndoToast(for: hist.title)
    }

    private func showUndoToast(for title: String) {
        undoHideTask?.cancel()
        undoToastLabel.text = "已删除《\(title)》观看记录"
        undoToastGlass.isHidden = false
        undoToastGlass.transform = CGAffineTransform(translationX: 0, y: 14)
        UIView.animate(withDuration: 0.24, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.undoToastGlass.alpha = 1
            self.undoToastGlass.transform = .identity
        }
        undoHideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            guard !Task.isCancelled else { return }
            self?.hideUndoToast()
        }
    }

    private func hideUndoToast() {
        undoHideTask?.cancel()
        UIView.animate(
            withDuration: 0.20,
            animations: {
                self.undoToastGlass.alpha = 0
                self.undoToastGlass.transform = CGAffineTransform(translationX: 0, y: 10)
            },
            completion: { _ in
                self.undoToastGlass.isHidden = true
                self.undoToastGlass.transform = .identity
            }
        )
    }

    @objc private func handleUndoDeleteHistory() {
        guard let item = lastDeletedHistory else { return }
        MarcoHaptics.success()
        lastDeletedHistory = nil
        hideUndoToast()
        store.storage.upsertWatchHistory(item)
        store.notifyMutatedPublicData()
        reloadData()
    }

    @objc private func confirmClearWatchHistory() {
        let alert = UIAlertController(
            title: "清空观看历史",
            message: "确认清空所有观看记录与续播进度？此操作不可撤销。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "清空", style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            self.store.storage.clearWatchHistory()
            self.store.notifyMutatedPublicData()
            self.reloadData()
        })
        present(alert, animated: true)
    }

    // MARK: - Context Menus

    public func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let item = dataSource.itemIdentifier(for: indexPath) else { return nil }
        switch item {
        case .favorite(let fav):
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                let openAction = UIAction(title: "查看详情", image: UIImage(systemName: "info.circle")) { _ in
                    let cell = collectionView.cellForItem(at: indexPath) as? PosterCardCell
                    self?.openFavorite(fav, sourceView: cell?.zoomSourceView)
                }
                let removeAction = UIAction(title: "取消收藏", image: UIImage(systemName: "heart.slash"), attributes: .destructive) { _ in
                    self?.removeFavoriteItem(fav)
                }
                return UIMenu(title: fav.title, children: [openAction, removeAction])
            }

        case .history(let hist):
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                let cell = collectionView.cellForItem(at: indexPath) as? HistoryPosterWallCell
                let resumeAction = UIAction(title: "继续播放", image: UIImage(systemName: "play.fill")) { _ in
                    self?.openHistory(hist, autoResume: true, sourceView: cell?.zoomSourceView)
                }
                let detailAction = UIAction(title: "查看详情", image: UIImage(systemName: "info.circle")) { _ in
                    self?.openHistory(hist, autoResume: false, sourceView: cell?.zoomSourceView)
                }
                let deleteAction = UIAction(title: "删除记录", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
                    self?.deleteHistoryWithUndo(hist)
                }
                return UIMenu(title: hist.title, children: [resumeAction, detailAction, deleteAction])
            }

        case .downloadSeriesHeader(let group, _):
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                var actions: [UIAction] = []
                if !group.allCompleted {
                    let batchTitle = group.hasActive ? "全部暂停" : "全部继续"
                    let batchIcon = group.hasActive ? "pause.circle" : "arrow.clockwise.circle"
                    actions.append(UIAction(title: batchTitle, image: UIImage(systemName: batchIcon)) { _ in
                        self?.toggleDownloadGroup(group)
                    })
                }
                actions.append(UIAction(title: "删除整部缓存", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
                    self?.confirmDeleteDownloadGroup(group)
                })
                return UIMenu(title: group.title, children: actions)
            }

        case .downloadEpisode(let task):
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                let label: String
                let sym: String
                switch task.status {
                case .completed: label = "离线播放"; sym = "play.fill"
                case .downloading, .queued: label = "暂停下载"; sym = "pause.fill"
                case .paused, .failed: label = "继续下载"; sym = "arrow.clockwise"
                }
                let act = UIAction(title: label, image: UIImage(systemName: sym)) { _ in
                    self?.handleDownloadAction(task)
                }
                let del = UIAction(title: "删除此集缓存", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
                    self?.confirmDeleteSingleDownload(task)
                }
                return UIMenu(title: "\(task.title) · \(task.episodeName)", children: [act, del])
            }

        case .netdisk(let provider):
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                let configAction = UIAction(title: "在配置中心管理", image: UIImage(systemName: "slider.horizontal.3")) { _ in
                    guard let self = self else { return }
                    ConfigCenterViewController.presentSheet(from: self, store: self.store, initialDriveFilter: provider)
                }
                return UIMenu(title: provider.displayName, children: [configAction])
            }

        case .emby(let acc):
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                let del = UIAction(title: "移除 Emby 服务器", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
                    guard let self = self else { return }
                    let next = self.store.storage.embyAccounts().filter { $0.key != acc.key }
                    self.store.storage.saveEmbyAccounts(next)
                    NotificationCenter.default.post(name: .marcoStateDidChange, object: self.store)
                    self.reloadData()
                }
                return UIMenu(title: acc.label, children: [del])
            }

        case .mediaAccount(let acc):
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                let del = UIAction(title: "移除媒体库", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
                    guard let self = self else { return }
                    let next = self.store.storage.mediaLibraryAccounts().filter { $0.id != acc.id }
                    self.store.storage.saveMediaLibraryAccounts(next)
                    NotificationCenter.default.post(name: .marcoStateDidChange, object: self.store)
                    self.reloadData()
                }
                return UIMenu(title: acc.label, children: [del])
            }

        case .quickAddResource:
            return nil
        }
    }

    // MARK: - Selection Handling

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let item = dataSource.itemIdentifier(for: indexPath) else { return }
        MarcoHaptics.selection()

        switch item {
        case .favorite(let fav):
            let cell = collectionView.cellForItem(at: indexPath) as? PosterCardCell
            openFavorite(fav, sourceView: cell?.zoomSourceView)

        case .history(let hist):
            let cell = collectionView.cellForItem(at: indexPath) as? HistoryPosterWallCell
            openHistory(hist, autoResume: true, sourceView: cell?.zoomSourceView)

        case .downloadSeriesHeader(let group, _):
            if expandedSeriesKeys.contains(group.key) {
                expandedSeriesKeys.remove(group.key)
            } else {
                expandedSeriesKeys.insert(group.key)
            }
            applySnapshot()

        case .downloadEpisode(let task):
            handleDownloadAction(task)

        case .netdisk(let provider):
            if store.storage.isNetdiskLoggedIn(provider.rawValue) {
                let browser = NetdiskAndMediaBrowserViewController(
                    mode: .personalNetdisk(
                        provider: provider,
                        folderId: provider.rootFolderId,
                        driveId: "",
                        title: provider.displayName
                    )
                )
                navigationController?.pushViewController(browser, animated: true)
            } else {
                ConfigCenterViewController.presentSheet(from: self, store: store, initialDriveFilter: provider)
            }

        case .emby(let acc):
            let site = CmsSite(
                key: "emby_\(acc.key)",
                name: acc.label.isEmpty ? "Emby" : acc.label,
                type: 3,
                api: "\(ExternalMediaLibraryDispatcher.embyPrefix)\(acc.key)"
            )
            let browser = NetdiskAndMediaBrowserViewController(mode: .mediaLibrary(site: site, categoryId: nil, title: site.name))
            navigationController?.pushViewController(browser, animated: true)

        case .mediaAccount(let acc):
            let prefix: String
            switch acc.kind {
            case .emby: prefix = ExternalMediaLibraryDispatcher.embyPrefix
            case .jellyfin: prefix = ExternalMediaLibraryDispatcher.jellyfinPrefix
            case .plex: prefix = ExternalMediaLibraryDispatcher.plexPrefix
            case .webdav: prefix = ExternalMediaLibraryDispatcher.webdavPrefix
            case .alist: prefix = ExternalMediaLibraryDispatcher.alistPrefix
            case .smb2: prefix = ExternalMediaLibraryDispatcher.smbPrefix
            case .local, .personalCloud: prefix = ExternalMediaLibraryDispatcher.localPrefix
            }
            let site = CmsSite(
                key: "\(acc.kind.rawValue)_\(acc.key)",
                name: acc.label.isEmpty ? acc.kind.displayName : acc.label,
                type: 3,
                api: "\(prefix)\(acc.key)"
            )
            let browser = NetdiskAndMediaBrowserViewController(mode: .mediaLibrary(site: site, categoryId: nil, title: site.name))
            navigationController?.pushViewController(browser, animated: true)

        case .quickAddResource:
            presentAddResourceLibrary()
        }
    }

    // MARK: - Helpers

    private func removeFavoriteItem(_ fav: FavoriteItem) {
        let privFavs = store.storage.privateFavorites()
        if privFavs.contains(where: { $0.key == fav.key }) {
            store.storage.savePrivateFavorites(privFavs.filter { $0.key != fav.key })
            NotificationCenter.default.post(name: .marcoStateDidChange, object: store)
        } else {
            store.storage.removeFavorite(site: fav.site, id: fav.id)
            store.notifyMutatedPublicData()
        }
        reloadData()
    }

    private func openFavorite(_ fav: FavoriteItem, sourceView: UIView?) {
        let site = store.storage.resolveSite(matching: fav.site, in: store.visibleAvailableSites())
            ?? AppStateStore.makeSyntheticPlaybackSite(key: fav.site, name: "收藏片源")
        var video = CmsVideo(id: fav.id, title: fav.title, poster: fav.poster, remarks: fav.remarks)
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode,
           let demoVideo = SimulatorDemoFixtures.videos.first(where: { $0.id == fav.id })
        {
            video = demoVideo
        }
        #endif
        let detail = VideoDetailViewController(store: store, site: site, video: video, autoResumeHistory: nil)
        MarcoZoomTransitionHelper.push(detail, on: navigationController, from: { [weak sourceView] in sourceView })
    }

    private func openHistory(_ hist: WatchHistoryItem, autoResume: Bool, sourceView: UIView?) {
        let site = store.storage.resolveSite(matching: hist.site, in: store.visibleAvailableSites())
            ?? AppStateStore.makeSyntheticPlaybackSite(key: hist.site, name: "续播片源")
        var video = CmsVideo(id: hist.id, title: hist.title, poster: hist.poster)
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode,
           let demoVideo = SimulatorDemoFixtures.videos.first(where: { $0.id == hist.id })
        {
            video = demoVideo
        }
        #endif
        let detail = VideoDetailViewController(
            store: store,
            site: site,
            video: video,
            autoResumeHistory: autoResume ? hist : nil
        )
        MarcoZoomTransitionHelper.push(detail, on: navigationController, from: { [weak sourceView] in sourceView })
    }

    private func toggleDownloadGroup(_ group: LibraryDownloadGroup) {
        let shouldPause = group.hasActive
        Task { [weak self] in
            guard let self = self else { return }
            for task in group.tasks {
                if shouldPause {
                    if task.isActive {
                        await self.store.downloadManager.pause(taskId: task.id)
                    }
                } else {
                    if task.status == .paused || task.status == .failed {
                        await self.store.downloadManager.resume(taskId: task.id)
                    }
                }
            }
            self.reloadData()
        }
    }

    private func confirmDeleteDownloadGroup(_ group: LibraryDownloadGroup) {
        let alert = UIAlertController(
            title: "删除整部离线缓存",
            message: "将删除《\(group.title)》全部 \(group.episodeCount) 集缓存记录及本地媒体文件，确认删除？",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除整部", style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            self.expandedSeriesKeys.remove(group.key)
            Task { [weak self] in
                guard let self = self else { return }
                for task in group.tasks {
                    await self.store.downloadManager.delete(taskId: task.id, removeFiles: true)
                }
                self.reloadData()
            }
        })
        present(alert, animated: true)
    }

    private func confirmDeleteSingleDownload(_ task: DownloadTask) {
        let alert = UIAlertController(
            title: "删除单集缓存",
            message: "将移除《\(task.title)》\(task.episodeName) 的下载记录与本地文件，确认删除？",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            Task { [weak self] in
                guard let self = self else { return }
                await self.store.downloadManager.delete(taskId: task.id, removeFiles: true)
                self.reloadData()
            }
        })
        present(alert, animated: true)
    }

    private func handleDownloadAction(_ task: DownloadTask) {
        switch task.status {
        case .completed:
            let ep = CmsEpisode(name: task.episodeName, url: task.filePath.isEmpty ? task.sourceUrl : task.filePath, headers: task.headers)
            let line = CmsLine(name: task.lineName.isEmpty ? "本地离线" : task.lineName, episodes: [ep])
            let video = CmsVideo(id: task.videoId, title: task.title, poster: task.poster, lines: [line])
            let site = task.sourceSite ?? AppStateStore.makeSyntheticPlaybackSite(key: task.siteKey, name: task.siteName, isPrivate: task.isPrivate)
            store.presentPlayer(from: self, video: video, site: site, lines: [line])
        case .downloading, .queued:
            Task { [weak self] in
                guard let self = self else { return }
                await self.store.downloadManager.pause(taskId: task.id)
                self.reloadData()
            }
        case .paused, .failed:
            Task { [weak self] in
                guard let self = self else { return }
                await self.store.downloadManager.resume(taskId: task.id)
                self.reloadData()
            }
        }
    }
}

// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Live TV (LiveChannelOrganizer, 5-Tier LiveStreamProber, LiveEpgService 24h Schedule, LiveStationBadgeView & Real Inline AVPlayer + PiP Mini-Preview)

import AVKit
import MarcoIOSCore
import UIKit

// MARK: - Channel Card Cell (LiveStationBadgeView + Quality + 5-Tier Latency Pill + Live EPG Progress)

private final class LiveChannelCardCell: UICollectionViewCell, UIPointerInteractionDelegate {
    static let reuseIdentifier = "LiveChannelCardCell"

    private let card = UIView()
    private let stationBadge = LiveStationBadgeView(cornerRadius: 12)
    private let topRowStack = UIStackView()
    private let nameLabel = UILabel()
    private let qualityPill = UILabel()
    private let healthPill = UILabel()
    private let epgLabel = UILabel()
    private let epgProgressTrack = UIView()
    private let epgProgressFill = UIView()
    private var epgProgressWidthConstraint: NSLayoutConstraint?
    private let statusDot = UIView()
    private let metaLabel = UILabel()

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

        stationBadge.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stationBadge)

        topRowStack.translatesAutoresizingMaskIntoConstraints = false
        topRowStack.axis = .horizontal
        topRowStack.spacing = 6
        topRowStack.alignment = .center
        card.addSubview(topRowStack)

        nameLabel.font = MarcoTypography.cardTitle
        nameLabel.textColor = MarcoColors.primaryText
        nameLabel.numberOfLines = 1
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        qualityPill.font = UIFont.systemFont(ofSize: 9.5, weight: .bold)
        qualityPill.textColor = MarcoColors.ratingGold
        qualityPill.backgroundColor = MarcoColors.ratingGold.withAlphaComponent(0.16)
        qualityPill.applyContinuousCorners(5)
        qualityPill.setContentHuggingPriority(.required, for: .horizontal)
        qualityPill.setContentCompressionResistancePriority(.required, for: .horizontal)
        qualityPill.isHidden = true

        let rowSpacer = UIView()
        rowSpacer.setContentHuggingPriority(.fittingSizeLevel, for: .horizontal)
        rowSpacer.setContentCompressionResistancePriority(.fittingSizeLevel, for: .horizontal)

        healthPill.font = MarcoTypography.monospacedDigits(size: 10.5, weight: .semibold, textStyle: .caption2)
        healthPill.textAlignment = .center
        healthPill.applyContinuousCorners(6)
        healthPill.setContentHuggingPriority(.required, for: .horizontal)
        healthPill.setContentCompressionResistancePriority(.required, for: .horizontal)
        healthPill.isHidden = true

        topRowStack.addArrangedSubview(nameLabel)
        topRowStack.addArrangedSubview(qualityPill)
        topRowStack.addArrangedSubview(rowSpacer)
        topRowStack.addArrangedSubview(healthPill)

        epgLabel.translatesAutoresizingMaskIntoConstraints = false
        epgLabel.font = MarcoTypography.caption
        epgLabel.textColor = MarcoColors.secondaryText
        epgLabel.numberOfLines = 1
        epgLabel.lineBreakMode = .byTruncatingTail
        card.addSubview(epgLabel)

        epgProgressTrack.translatesAutoresizingMaskIntoConstraints = false
        epgProgressTrack.backgroundColor = MarcoColors.subtleFill
        epgProgressTrack.applyContinuousCorners(1.5)
        epgProgressTrack.isHidden = true
        card.addSubview(epgProgressTrack)

        epgProgressFill.translatesAutoresizingMaskIntoConstraints = false
        epgProgressFill.backgroundColor = MarcoColors.accentTint
        epgProgressFill.applyContinuousCorners(1.5)
        epgProgressTrack.addSubview(epgProgressFill)

        statusDot.translatesAutoresizingMaskIntoConstraints = false
        statusDot.applyContinuousCorners(3.5)
        card.addSubview(statusDot)

        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        metaLabel.font = MarcoTypography.monospacedDigits(size: 11, weight: .medium, textStyle: .caption2)
        metaLabel.textColor = MarcoColors.tertiaryText
        metaLabel.numberOfLines = 1
        metaLabel.lineBreakMode = .byTruncatingTail
        card.addSubview(metaLabel)

        let epgFillW = epgProgressFill.widthAnchor.constraint(equalTo: epgProgressTrack.widthAnchor, multiplier: 0.05)
        epgProgressWidthConstraint = epgFillW

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            stationBadge.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            stationBadge.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            stationBadge.widthAnchor.constraint(equalToConstant: 48),
            stationBadge.heightAnchor.constraint(equalToConstant: 48),

            topRowStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 11),
            topRowStack.leadingAnchor.constraint(equalTo: stationBadge.trailingAnchor, constant: 12),
            topRowStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            topRowStack.heightAnchor.constraint(greaterThanOrEqualToConstant: 20),

            qualityPill.heightAnchor.constraint(equalToConstant: 17),
            healthPill.heightAnchor.constraint(equalToConstant: 19),

            epgLabel.topAnchor.constraint(equalTo: topRowStack.bottomAnchor, constant: 4),
            epgLabel.leadingAnchor.constraint(equalTo: topRowStack.leadingAnchor),
            epgLabel.trailingAnchor.constraint(equalTo: topRowStack.trailingAnchor),

            epgProgressTrack.topAnchor.constraint(equalTo: epgLabel.bottomAnchor, constant: 5),
            epgProgressTrack.leadingAnchor.constraint(equalTo: topRowStack.leadingAnchor),
            epgProgressTrack.trailingAnchor.constraint(equalTo: topRowStack.trailingAnchor),
            epgProgressTrack.heightAnchor.constraint(equalToConstant: 3),

            epgProgressFill.topAnchor.constraint(equalTo: epgProgressTrack.topAnchor),
            epgProgressFill.leadingAnchor.constraint(equalTo: epgProgressTrack.leadingAnchor),
            epgProgressFill.bottomAnchor.constraint(equalTo: epgProgressTrack.bottomAnchor),
            epgFillW,

            statusDot.leadingAnchor.constraint(equalTo: topRowStack.leadingAnchor),
            statusDot.centerYAnchor.constraint(equalTo: metaLabel.centerYAnchor),
            statusDot.widthAnchor.constraint(equalToConstant: 7),
            statusDot.heightAnchor.constraint(equalToConstant: 7),

            metaLabel.topAnchor.constraint(greaterThanOrEqualTo: epgProgressTrack.bottomAnchor, constant: 6),
            metaLabel.leadingAnchor.constraint(equalTo: statusDot.trailingAnchor, constant: 6),
            metaLabel.trailingAnchor.constraint(lessThanOrEqualTo: topRowStack.trailingAnchor),
            metaLabel.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -11),
        ])
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        stationBadge.prepareForReuse()
    }

    func configure(channel: LiveChannel, schedule: EpgChannelSchedule?, isSelected: Bool) {
        stationBadge.configure(channel: channel)

        nameLabel.text = channel.name
        nameLabel.textColor = isSelected ? MarcoColors.accentTint : MarcoColors.primaryText
        card.backgroundColor = isSelected
            ? MarcoColors.accentTint.withAlphaComponent(0.10)
            : MarcoColors.cardSurface

        let qBadge = channel.qualityBadge.trimmingCharacters(in: .whitespacesAndNewlines)
        if qBadge.isEmpty {
            qualityPill.isHidden = true
            qualityPill.text = nil
        } else {
            qualityPill.isHidden = false
            qualityPill.text = " \(qBadge) "
        }

        let healthColor = LiveHealthVisual.dotColor(for: channel.health)
        statusDot.backgroundColor = healthColor

        if let badge = LiveHealthVisual.badgeText(for: channel) {
            healthPill.isHidden = false
            healthPill.text = "  \(badge)  "
            healthPill.textColor = healthColor
            healthPill.backgroundColor = LiveHealthVisual.pillBackgroundColor(for: channel.health)
        } else {
            healthPill.isHidden = true
            healthPill.text = nil
        }

        if let cur = schedule?.currentProgramme() {
            let nextPart: String = {
                if let nxt = schedule?.nextProgramme() {
                    return " · 稍后：\(nxt.title)"
                }
                return ""
            }()
            epgLabel.text = "正在播出：\(cur.title)\(nextPart)"
            epgProgressTrack.isHidden = false
            let frac = max(0.03, min(1.0, cur.progress()))
            epgProgressWidthConstraint?.isActive = false
            let nextC = epgProgressFill.widthAnchor.constraint(equalTo: epgProgressTrack.widthAnchor, multiplier: CGFloat(frac))
            nextC.isActive = true
            epgProgressWidthConstraint = nextC
        } else {
            epgLabel.text = "\(channel.group) · \(max(1, channel.episodes.count)) 条线路"
            epgProgressTrack.isHidden = true
        }

        let healthDesc = LiveHealthVisual.statusDescription(for: channel, isSelected: isSelected)
        let lineSummary = channel.episodes.count > 1 ? " · \(channel.episodes.count) 线" : ""
        metaLabel.text = "\(healthDesc)\(lineSummary)"
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: card)))
    }
}

// MARK: - 24-Hour EPG Programme Schedule Sheet

private final class LiveEpgScheduleSheetViewController: UITableViewController {
    private let channel: LiveChannel
    private let epgUrls: [String]
    private var schedule: EpgChannelSchedule?
    private var isLoading = false

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        return df
    }()

    init(channel: LiveChannel, epgUrls: [String], initialSchedule: EpgChannelSchedule?) {
        self.channel = channel
        self.epgUrls = epgUrls
        self.schedule = initialSchedule
        super.init(style: .insetGrouped)
        self.title = "\(channel.name) · 节目单"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = MarcoColors.canvasBackground
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "关闭",
            style: .done,
            target: self,
            action: #selector(closeTapped)
        )
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            image: MarcoSymbols.image("arrow.clockwise", pointSize: 15, weight: .medium),
            style: .plain,
            target: self,
            action: #selector(refreshEpgTapped)
        )

        if schedule == nil {
            loadSchedule(forceRefresh: false)
        } else {
            scrollToCurrentProgramme()
        }
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }

    @objc private func refreshEpgTapped() {
        MarcoHaptics.selection()
        loadSchedule(forceRefresh: true)
    }

    private func loadSchedule(forceRefresh: Bool) {
        guard !isLoading else { return }
        isLoading = true
        tableView.reloadData()
        Task { [weak self] in
            guard let self = self else { return }
            if forceRefresh && !self.epgUrls.isEmpty {
                await LiveEpgService.shared.loadEpgSources(self.epgUrls, forceRefresh: true)
            }
            let loaded = await LiveEpgService.shared.schedule(for: self.channel, epgUrls: self.epgUrls)
            self.isLoading = false
            self.schedule = loaded
            self.tableView.reloadData()
            self.scrollToCurrentProgramme()
        }
    }

    private func scrollToCurrentProgramme() {
        guard let progs = schedule?.programmes,
              let curIdx = progs.firstIndex(where: { $0.isActive() })
        else { return }
        let ip = IndexPath(row: curIdx, section: 0)
        DispatchQueue.main.async { [weak self] in
            self?.tableView.scrollToRow(at: ip, at: .middle, animated: false)
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        if isLoading { return "正在加载 24 小时电子节目单…" }
        let count = schedule?.programmes.count ?? 0
        return count > 0 ? "今日节目单（共 \(count) 档）" : "电子节目单（EPG）"
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        max(schedule?.programmes.count ?? 0, 1)
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let progs = schedule?.programmes, !progs.isEmpty else {
            let empty = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
            empty.backgroundColor = MarcoColors.cardSurface
            empty.selectionStyle = .none
            empty.textLabel?.font = MarcoTypography.cardTitle
            empty.textLabel?.textColor = MarcoColors.primaryText
            empty.detailTextLabel?.font = MarcoTypography.caption
            empty.detailTextLabel?.textColor = MarcoColors.secondaryText
            empty.detailTextLabel?.numberOfLines = 0
            if isLoading {
                empty.textLabel?.text = "正在获取节目单…"
                empty.detailTextLabel?.text = "正在解析 XMLTV / DIYP EPG 数据源"
            } else {
                empty.textLabel?.text = "暂无该频道的节目单数据"
                empty.detailTextLabel?.text = epgUrls.isEmpty
                    ? "当前直播源 M3U 头未声明 url-tvg / x-tvg-url 节目单地址。"
                    : "EPG 数据源中未匹配到该频道（tvg-id / 频道名）。"
            }
            return empty
        }

        let prog = progs[indexPath.row]
        let isLive = prog.isActive()
        let startStr = Self.timeFormatter.string(from: prog.start)
        let endStr = Self.timeFormatter.string(from: prog.end)

        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.selectionStyle = .none
        cell.backgroundColor = isLive ? MarcoColors.accentTint.withAlphaComponent(0.12) : MarcoColors.cardSurface
        cell.textLabel?.text = isLive ? "● \(prog.title)" : prog.title
        cell.textLabel?.font = isLive ? MarcoTypography.bodySemibold : MarcoTypography.cardTitle
        cell.textLabel?.textColor = isLive ? MarcoColors.accentTint : MarcoColors.primaryText

        let pctPart = isLive ? " · 正在播出 \(Int((prog.progress() * 100).rounded()))%" : ""
        let descPart = prog.description.isEmpty ? "" : "\n\(prog.description)"
        cell.detailTextLabel?.text = "\(startStr) – \(endStr)\(pctPart)\(descPart)"
        cell.detailTextLabel?.font = MarcoTypography.caption
        cell.detailTextLabel?.textColor = MarcoColors.secondaryText
        cell.detailTextLabel?.numberOfLines = 3
        return cell
    }
}

// MARK: - Standalone Live Source Manager (Add / Edit / Toggle / Delete)

private final class StandaloneLiveManagerViewController: UITableViewController {
    private let store: AppStateStore
    private var entries: [StandaloneLiveSource] = []
    private let onMutated: () -> Void

    init(store: AppStateStore, onMutated: @escaping () -> Void) {
        self.store = store
        self.onMutated = onMutated
        super.init(style: .insetGrouped)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "独立直播源管理"
        tableView.backgroundColor = MarcoColors.canvasBackground

        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "完成",
            style: .done,
            target: self,
            action: #selector(closeTapped)
        )
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            image: MarcoSymbols.image("plus", pointSize: 16, weight: .semibold),
            style: .plain,
            target: self,
            action: #selector(addTapped)
        )
        reloadEntries()
    }

    private func reloadEntries() {
        entries = store.storage.standaloneLiveSources()
        tableView.reloadData()
    }

    private func persistAndNotify() {
        store.storage.saveStandaloneLiveSources(entries)
        store.reloadConfig()
        onMutated()
        tableView.reloadData()
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }

    @objc private func addTapped() {
        promptEditor(existingIndex: nil)
    }

    private func promptEditor(existingIndex: Int?) {
        let existing = existingIndex.map { entries[$0] }
        let alert = UIAlertController(
            title: existing == nil ? "添加独立直播源" : "编辑独立直播源",
            message: "支持您自有的 M3U / M3U8 / TXT 直播频道列表地址。",
            preferredStyle: .alert
        )
        alert.addTextField {
            $0.placeholder = "直播源名称（例如：客厅电视源）"
            $0.text = existing?.name
        }
        alert.addTextField {
            $0.placeholder = "https://iptv.example/playlist.m3u"
            $0.text = existing?.url
            $0.keyboardType = .URL
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        }
        alert.addTextField {
            $0.placeholder = "自定义台标模板（选填，如 https://logo.example/{name}.png）"
            $0.text = existing?.logoTemplate
            $0.keyboardType = .URL
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self = self, let fields = alert?.textFields, fields.count >= 2 else { return }
            let name = fields[0].text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let url = fields[1].text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let logoTpl = fields.count >= 3 ? (fields[2].text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") : ""
            guard !url.isEmpty || !(existing?.inlineContent.isEmpty ?? true) else { return }
            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            if let idx = existingIndex, idx < self.entries.count {
                self.entries[idx].name = name.isEmpty ? "自建直播源" : name
                self.entries[idx].url = url
                self.entries[idx].logoTemplate = logoTpl
                self.entries[idx].updatedAt = nowMs
            } else {
                self.entries.append(StandaloneLiveSource(
                    id: UUID().uuidString,
                    name: name.isEmpty ? "自建直播源" : name,
                    url: url,
                    logoTemplate: logoTpl,
                    enabled: true,
                    updatedAt: nowMs
                ))
            }
            self.persistAndNotify()
        })
        present(alert, animated: true)
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "独立直播源（\(entries.count)）· 轻点编辑名称/地址/台标模板，左滑删除"
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        max(entries.count, 1)
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if entries.isEmpty {
            let emptyCell = UITableViewCell(style: .default, reuseIdentifier: nil)
            emptyCell.backgroundColor = MarcoColors.cardSurface
            emptyCell.selectionStyle = .none
            emptyCell.textLabel?.text = "暂无独立直播源，点击右上角「+」添加"
            emptyCell.textLabel?.font = MarcoTypography.body
            emptyCell.textLabel?.textColor = MarcoColors.secondaryText
            return emptyCell
        }
        let item = entries[indexPath.row]
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.backgroundColor = MarcoColors.cardSurface
        cell.textLabel?.text = item.name
        cell.textLabel?.font = MarcoTypography.cardTitle
        cell.textLabel?.textColor = MarcoColors.primaryText
        cell.detailTextLabel?.text = item.url.isEmpty ? "内联直播列表" : item.url
        cell.detailTextLabel?.font = MarcoTypography.caption
        cell.detailTextLabel?.textColor = MarcoColors.secondaryText
        cell.detailTextLabel?.lineBreakMode = .byTruncatingMiddle

        let toggle = UISwitch()
        toggle.isOn = item.enabled
        toggle.onTintColor = MarcoColors.accentTint
        let targetId = item.id
        toggle.addAction(UIAction { [weak self, weak toggle] _ in
            guard let self = self, let toggle = toggle else { return }
            MarcoHaptics.selection()
            if let idx = self.entries.firstIndex(where: { $0.id == targetId }) {
                self.entries[idx].enabled = toggle.isOn
                self.entries[idx].updatedAt = Int64(Date().timeIntervalSince1970 * 1000)
                self.persistAndNotify()
            }
        }, for: .valueChanged)
        cell.accessoryView = toggle
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard !entries.isEmpty, indexPath.row < entries.count else { return }
        promptEditor(existingIndex: indexPath.row)
    }

    override func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        !entries.isEmpty
    }

    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.row < entries.count else { return }
        entries.remove(at: indexPath.row)
        persistAndNotify()
    }
}

// MARK: - Live TV View Controller (UPGRADED)

public final class LiveTvViewController: UIViewController,
    UICollectionViewDelegate,
    UISearchBarDelegate,
    UISearchResultsUpdating,
    MarcoAvPlayerEngineDelegate {

    private enum GroupSection: Int { case groups }
    private enum ChannelSection: Int { case channels }

    private let store: AppStateStore

    /// Native navigation bar search controller for filtering channels, groups, and EPG programmes (iPad regular).
    private let searchController = UISearchController(searchResultsController: nil)

    /// Compact iPhone inline single-row header & minimal search bar (replaces tall large-title nav bar).
    private let inlineHeaderView = MarcoInlinePageHeaderView(title: "电视直播")
    private let inlineSearchBar = UISearchBar()
    private var compactTopBarTopConstraint: NSLayoutConstraint?
    private var regularTopBarTopConstraint: NSLayoutConstraint?

    /// Live source selector & probe progress bar with deterministic `.required` horizontal bounds.
    private let topBarWrapper = UIView()
    private var topBarLeadingConstraint: NSLayoutConstraint?
    private var topBarTrailingConstraint: NSLayoutConstraint?
    private var lastTopBarLayoutWidth: CGFloat = 0
    private let sourceSegment = UISegmentedControl(items: ["默认直播源"])
    private let sourcePickerButton = UIButton(type: .system)
    private let probeProgressBanner = UIView()
    private let probeProgressLabel = UILabel()
    private let probeProgressBar = UIProgressView(progressViewStyle: .default)
    private var probeBannerHeightConstraint: NSLayoutConstraint?

    /// Compact-only horizontal group strip; Regular-only left sidebar group tree.
    private let compactGroupScroll = UIScrollView()
    private let compactGroupStack = UIStackView()
    private var groupTreeCollectionView: UICollectionView!
    private var groupTreeDataSource: UICollectionViewDiffableDataSource<GroupSection, String>!
    private let dividerView = UIView()

    private var channelsCollectionView: UICollectionView!
    private var channelsDataSource: UICollectionViewDiffableDataSource<ChannelSection, LiveChannel>!

    /// Real inline AVPlayer + AVPictureInPictureController floating mini-preview card.
    private let miniPreviewGlass = MarcoGlassSurfaceView(style: .chrome, cornerRadius: MarcoRadii.card)
    private let miniPlayerHost = UIView()
    private let miniPlayerLayerView = MarcoAvPlayerLayerView()
    private let miniStationFallbackBadge = LiveStationBadgeView(cornerRadius: 8)
    private let miniTitleLabel = UILabel()
    private let miniSubtitleLabel = UILabel()
    private let miniNoticeLabel = UILabel()
    private let miniPlayPauseButton = UIButton(type: .system)
    private let miniPipButton = UIButton(type: .system)
    private let miniEpgButton = UIButton(type: .system)
    private let miniFullscreenButton = UIButton(type: .system)
    private let miniCloseButton = UIButton(type: .system)
    private var miniPreviewBottomConstraint: NSLayoutConstraint?

    private let miniAvEngine = MarcoAvPlayerEngine()
    private var isMiniPlaying = false
    private var isMiniPipActive = false
    private var isMiniPipPossible = false
    private var miniPreviewNeedsMpv = false
    private var miniPreviewTimedOut = false
    private var miniPreviewFallbackReason: String?
    private var miniPreviewTimeoutTask: Task<Void, Never>?
    private var miniPreviewGeneration = 0

    private var compactLayoutConstraints: [NSLayoutConstraint] = []
    private var regularLayoutConstraints: [NSLayoutConstraint] = []
    private var isRegularLayoutActive: Bool?
    private var renderedCompactGroupSignature: [(name: String, count: Int)] = []
    private var compactGroupButtons: [(name: String, button: UIButton)] = []

    private var sources: [LiveSource] = []
    private var selectedSourceIndex = 0
    private var groups: [LiveGroup] = []
    private var activeEpgUrls: [String] = []
    private var epgSchedulesByChannelId: [String: EpgChannelSchedule] = [:]
    private var selectedGroupName: String = ""
    private var filterText: String = ""
    private var activePreviewChannel: LiveChannel?
    private var loadTask: Task<Void, Never>?
    private var probeTask: Task<Void, Never>?
    private var epgLoadTask: Task<Void, Never>?
    private var isProbingChannels = false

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
        loadTask?.cancel()
        probeTask?.cancel()
        epgLoadTask?.cancel()
        miniPreviewTimeoutTask?.cancel()
        miniAvEngine.stop()
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Locked Public API

    public func presentImportLiveSource() {
        addStandaloneLiveSourceTapped()
    }

    public func presentManageLiveSources() {
        openStandaloneLiveManager()
    }

    public func refreshActiveLivePlaylist() {
        MarcoHaptics.selection()
        loadChannelsForActiveSource()
    }

    public func toggleHideUnreachable() {
        MarcoHaptics.selection()
        store.storage.updatePreferences { prefs in
            prefs.liveHideUnreachable.toggle()
        }
        NotificationCenter.default.post(name: .marcoStateDidChange, object: store)
        rebuildNavigationItems()
        applyGroupsAndChannels()
    }

    // MARK: - Lifecycle

    public override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "电视直播"
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = MarcoColors.canvasBackground

        searchController.searchResultsUpdater = self
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = "筛选频道名称、分组或节目名"
        searchController.searchBar.delegate = self
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true

        miniAvEngine.delegate = self
        miniAvEngine.attach(to: miniPlayerLayerView)
        miniAvEngine.setAspectMode(.fill)

        rebuildNavigationItems()
        setupBoundedTopControls()
        setupGroupViews()
        setupChannelsGrid()
        if #available(iOS 15.0, *) {
            setContentScrollView(channelsCollectionView, for: .all)
        }
        setupMiniPreviewBanner()
        applyAdaptiveLayout(for: traitCollection)
        applyCompactBottomInsets()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStateChanged),
            name: .marcoStateDidChange,
            object: nil
        )
        reloadSourcesAndChannels()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateTopBarHorizontalInsets()
    }

    public override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        lastTopBarLayoutWidth = 0
        updateTopBarHorizontalInsets()
        applyCompactBottomInsets()
    }

    public override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { [weak self] _ in
            guard let self = self else { return }
            self.lastTopBarLayoutWidth = 0
            self.updateTopBarHorizontalInsets()
            self.channelsCollectionView?.collectionViewLayout.invalidateLayout()
        })
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        // Pause inline preview when leaving the Live tab unless Picture-in-Picture is actively floating.
        if !isMiniPipActive {
            miniPreviewTimeoutTask?.cancel()
            miniPreviewTimeoutTask = nil
            miniAvEngine.pause()
            isMiniPlaying = false
            updateMiniPreviewControls()
        }
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            applyAdaptiveLayout(for: traitCollection)
            applyCompactBottomInsets()
            channelsCollectionView.collectionViewLayout.invalidateLayout()
        }
    }

    private func updateTopBarHorizontalInsets() {
        let availableWidth = view.safeAreaLayoutGuide.layoutFrame.width
        guard availableWidth > 0, abs(availableWidth - lastTopBarLayoutWidth) > 0.5 else { return }
        lastTopBarLayoutWidth = availableWidth
        let inset: CGFloat = availableWidth > 600 ? max(16, floor((availableWidth - 520) / 2)) : 16
        topBarLeadingConstraint?.constant = inset
        topBarTrailingConstraint?.constant = -inset
    }

    private func applyCompactBottomInsets() {
        let miniVisible = !miniPreviewGlass.isHidden
        let bottomInset: CGFloat = miniVisible ? 132 : 24
        channelsCollectionView.contentInset.bottom = bottomInset
        channelsCollectionView.verticalScrollIndicatorInsets.bottom = bottomInset
        miniPreviewBottomConstraint?.constant = -12
    }

    // MARK: - Navigation Bar Menu

    private func rebuildNavigationItems() {
        let prefs = store.storage.preferences()
        let manageMenu = UIMenu(title: "直播源与分组选项", children: [
            UIAction(title: "添加独立直播源", image: UIImage(systemName: "plus.circle")) { [weak self] _ in
                self?.presentImportLiveSource()
            },
            UIAction(title: "管理独立直播源（编辑 / 启停 / 删除）", image: UIImage(systemName: "slider.horizontal.3")) { [weak self] _ in
                self?.presentManageLiveSources()
            },
            UIAction(title: "刷新当前直播列表", image: UIImage(systemName: "arrow.clockwise")) { [weak self] _ in
                self?.refreshActiveLivePlaylist()
            },
            UIAction(
                title: "智能频道归类（13 大标准分组）",
                image: UIImage(systemName: "sparkles"),
                state: prefs.liveAutoCategorize ? .on : .off
            ) { [weak self] _ in
                guard let self = self else { return }
                self.store.storage.updatePreferences { $0.liveAutoCategorize.toggle() }
                self.rebuildNavigationItems()
                self.loadChannelsForActiveSource()
            },
            UIAction(
                title: "隐藏失效频道",
                image: UIImage(systemName: "eye.slash"),
                state: prefs.liveHideUnreachable ? .on : .off
            ) { [weak self] _ in
                self?.toggleHideUnreachable()
            },
        ])
        let manageItem = UIBarButtonItem(
            title: nil,
            image: MarcoSymbols.image("ellipsis.circle", pointSize: 17, weight: .medium),
            primaryAction: nil,
            menu: manageMenu
        )

        let probeItem: UIBarButtonItem
        if isProbingChannels {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.startAnimating()
            let tap = UITapGestureRecognizer(target: self, action: #selector(toggleChannelProbeTapped))
            spinner.addGestureRecognizer(tap)
            spinner.isUserInteractionEnabled = true
            probeItem = UIBarButtonItem(customView: spinner)
        } else {
            probeItem = UIBarButtonItem(
                image: MarcoSymbols.image("speedometer", pointSize: 16, weight: .medium),
                style: .plain,
                target: self,
                action: #selector(toggleChannelProbeTapped)
            )
            probeItem.accessibilityLabel = "五档测速并智能排序"
        }

        navigationItem.rightBarButtonItems = [manageItem, probeItem]

        let probeGlassBtn: UIView
        if isProbingChannels {
            probeGlassBtn = MarcoInlinePageHeaderView.makeGlassSpinnerButton(
                accessibilityLabel: "停止频道测速",
                tintColor: MarcoColors.accentTint
            ) { [weak self] in
                self?.toggleChannelProbeTapped()
            }
        } else {
            probeGlassBtn = MarcoInlinePageHeaderView.makeGlassActionButton(
                symbol: "speedometer",
                accessibilityLabel: "五档测速并智能排序"
            ) { [weak self] in
                self?.toggleChannelProbeTapped()
            }
        }
        let manageGlassBtn = MarcoInlinePageHeaderView.makeGlassActionButton(
            symbol: "ellipsis",
            accessibilityLabel: "直播源与分组选项",
            menu: manageMenu
        )
        inlineHeaderView.setTrailingViews([probeGlassBtn, manageGlassBtn])
    }

    // MARK: - View Construction

    private func setupBoundedTopControls() {
        inlineHeaderView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(inlineHeaderView)

        inlineSearchBar.translatesAutoresizingMaskIntoConstraints = false
        inlineSearchBar.searchBarStyle = .minimal
        inlineSearchBar.placeholder = "筛选频道名称、分组或节目名"
        inlineSearchBar.returnKeyType = .search
        inlineSearchBar.delegate = self
        inlineSearchBar.searchTextField.backgroundColor = MarcoColors.subtleFill
        inlineSearchBar.searchTextField.layer.cornerRadius = 11
        inlineSearchBar.searchTextField.layer.cornerCurve = .continuous
        inlineSearchBar.searchTextField.clipsToBounds = true
        view.addSubview(inlineSearchBar)

        topBarWrapper.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBarWrapper)

        sourceSegment.translatesAutoresizingMaskIntoConstraints = false
        sourceSegment.selectedSegmentIndex = 0
        sourceSegment.setContentHuggingPriority(.defaultLow, for: .horizontal)
        sourceSegment.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        sourceSegment.addTarget(self, action: #selector(sourceSegmentChanged), for: .valueChanged)
        topBarWrapper.addSubview(sourceSegment)

        sourcePickerButton.translatesAutoresizingMaskIntoConstraints = false
        sourcePickerButton.showsMenuAsPrimaryAction = true
        sourcePickerButton.titleLabel?.font = MarcoTypography.cardTitle
        sourcePickerButton.setTitleColor(MarcoColors.primaryText, for: .normal)
        sourcePickerButton.backgroundColor = MarcoColors.subtleFill
        sourcePickerButton.applyContinuousCorners(10)
        sourcePickerButton.contentEdgeInsets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        sourcePickerButton.isHidden = true
        topBarWrapper.addSubview(sourcePickerButton)

        probeProgressBanner.translatesAutoresizingMaskIntoConstraints = false
        probeProgressBanner.backgroundColor = MarcoColors.subtleFill
        probeProgressBanner.applyContinuousCorners(10)
        probeProgressBanner.clipsToBounds = true
        topBarWrapper.addSubview(probeProgressBanner)

        probeProgressLabel.translatesAutoresizingMaskIntoConstraints = false
        probeProgressLabel.font = MarcoTypography.badge
        probeProgressLabel.textColor = MarcoColors.secondaryText
        probeProgressBanner.addSubview(probeProgressLabel)

        probeProgressBar.translatesAutoresizingMaskIntoConstraints = false
        probeProgressBar.progressTintColor = MarcoColors.accentTint
        probeProgressBar.trackTintColor = MarcoColors.separator
        probeProgressBanner.addSubview(probeProgressBar)

        let probeH = probeProgressBanner.heightAnchor.constraint(equalToConstant: 0)
        probeBannerHeightConstraint = probeH

        let guide = view.safeAreaLayoutGuide
        let leadingC = topBarWrapper.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16)
        let trailingC = topBarWrapper.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16)
        topBarLeadingConstraint = leadingC
        topBarTrailingConstraint = trailingC

        compactTopBarTopConstraint = topBarWrapper.topAnchor.constraint(equalTo: inlineSearchBar.bottomAnchor, constant: 8)
        regularTopBarTopConstraint = topBarWrapper.topAnchor.constraint(equalTo: guide.topAnchor, constant: 6)

        NSLayoutConstraint.activate([
            inlineHeaderView.topAnchor.constraint(equalTo: guide.topAnchor, constant: 6),
            inlineHeaderView.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
            inlineHeaderView.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),

            inlineSearchBar.topAnchor.constraint(equalTo: inlineHeaderView.bottomAnchor, constant: 10),
            inlineSearchBar.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 8),
            inlineSearchBar.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -8),
            inlineSearchBar.heightAnchor.constraint(equalToConstant: 38),

            leadingC,
            trailingC,

            sourceSegment.topAnchor.constraint(equalTo: topBarWrapper.topAnchor),
            sourceSegment.leadingAnchor.constraint(equalTo: topBarWrapper.leadingAnchor),
            sourceSegment.trailingAnchor.constraint(equalTo: topBarWrapper.trailingAnchor),
            sourceSegment.heightAnchor.constraint(equalToConstant: 32),

            sourcePickerButton.topAnchor.constraint(equalTo: topBarWrapper.topAnchor),
            sourcePickerButton.leadingAnchor.constraint(equalTo: topBarWrapper.leadingAnchor),
            sourcePickerButton.trailingAnchor.constraint(equalTo: topBarWrapper.trailingAnchor),
            sourcePickerButton.heightAnchor.constraint(equalToConstant: 32),

            probeProgressBanner.topAnchor.constraint(equalTo: sourceSegment.bottomAnchor, constant: 6),
            probeProgressBanner.leadingAnchor.constraint(equalTo: topBarWrapper.leadingAnchor),
            probeProgressBanner.trailingAnchor.constraint(equalTo: topBarWrapper.trailingAnchor),
            probeH,
            probeProgressBanner.bottomAnchor.constraint(equalTo: topBarWrapper.bottomAnchor),

            probeProgressLabel.topAnchor.constraint(equalTo: probeProgressBanner.topAnchor, constant: 6),
            probeProgressLabel.leadingAnchor.constraint(equalTo: probeProgressBanner.leadingAnchor, constant: 10),
            probeProgressLabel.trailingAnchor.constraint(equalTo: probeProgressBanner.trailingAnchor, constant: -10),

            probeProgressBar.topAnchor.constraint(equalTo: probeProgressLabel.bottomAnchor, constant: 5),
            probeProgressBar.leadingAnchor.constraint(equalTo: probeProgressLabel.leadingAnchor),
            probeProgressBar.trailingAnchor.constraint(equalTo: probeProgressLabel.trailingAnchor),
        ])
    }

    private func setupGroupViews() {
        compactGroupScroll.translatesAutoresizingMaskIntoConstraints = false
        compactGroupScroll.showsHorizontalScrollIndicator = false
        view.addSubview(compactGroupScroll)

        compactGroupStack.translatesAutoresizingMaskIntoConstraints = false
        compactGroupStack.axis = .horizontal
        compactGroupStack.spacing = 8
        compactGroupStack.alignment = .center
        compactGroupScroll.addSubview(compactGroupStack)

        NSLayoutConstraint.activate([
            compactGroupStack.topAnchor.constraint(equalTo: compactGroupScroll.topAnchor),
            compactGroupStack.bottomAnchor.constraint(equalTo: compactGroupScroll.bottomAnchor),
            compactGroupStack.leadingAnchor.constraint(equalTo: compactGroupScroll.leadingAnchor, constant: 16),
            compactGroupStack.trailingAnchor.constraint(equalTo: compactGroupScroll.trailingAnchor, constant: -16),
            compactGroupStack.heightAnchor.constraint(equalTo: compactGroupScroll.heightAnchor),
        ])

        var listCfg = UICollectionLayoutListConfiguration(appearance: .sidebar)
        listCfg.backgroundColor = .clear
        let groupLayout = UICollectionViewCompositionalLayout.list(using: listCfg)
        groupTreeCollectionView = UICollectionView(frame: .zero, collectionViewLayout: groupLayout)
        groupTreeCollectionView.translatesAutoresizingMaskIntoConstraints = false
        groupTreeCollectionView.backgroundColor = .clear
        groupTreeCollectionView.delegate = self
        view.addSubview(groupTreeCollectionView)

        let groupReg = UICollectionView.CellRegistration<UICollectionViewListCell, String> { [weak self] cell, _, name in
            var content = cell.defaultContentConfiguration()
            content.text = name
            let count = self?.groups.first(where: { $0.name == name })?.channels.count ?? 0
            content.secondaryText = "\(count) 个频道"
            content.textProperties.font = MarcoTypography.cardTitle
            content.secondaryTextProperties.font = MarcoTypography.caption
            content.secondaryTextProperties.color = MarcoColors.secondaryText
            let isFailed = name == LiveChannelOrganizer.failedGroupName
            content.image = MarcoSymbols.image(
                isFailed ? "exclamationmark.triangle" : "tv",
                pointSize: 14,
                weight: .medium,
                hierarchicalColor: isFailed ? MarcoColors.destructive : MarcoColors.accentTint
            )
            cell.contentConfiguration = content
        }
        groupTreeDataSource = UICollectionViewDiffableDataSource<GroupSection, String>(
            collectionView: groupTreeCollectionView
        ) { cv, ip, item in
            cv.dequeueConfiguredReusableCell(using: groupReg, for: ip, item: item)
        }

        dividerView.translatesAutoresizingMaskIntoConstraints = false
        dividerView.backgroundColor = MarcoColors.separator
        view.addSubview(dividerView)
    }

    private func setupChannelsGrid() {
        let layout = UICollectionViewCompositionalLayout { _, env in
            let isRegular = env.traitCollection.horizontalSizeClass == .regular
            let availW = max(env.container.effectiveContentSize.width - 32, 280)
            let cols: Int = isRegular ? max(2, min(3, Int(availW / 260))) : 1
            let spacing: CGFloat = 12

            let item = NSCollectionLayoutItem(
                layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0 / CGFloat(cols)), heightDimension: .absolute(104))
            )
            let group = NSCollectionLayoutGroup.horizontal(
                layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0), heightDimension: .absolute(104)),
                subitem: item,
                count: cols
            )
            group.interItemSpacing = .fixed(spacing)

            let section = NSCollectionLayoutSection(group: group)
            section.interGroupSpacing = 10
            section.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 16, bottom: 20, trailing: 16)
            return section
        }

        channelsCollectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        channelsCollectionView.translatesAutoresizingMaskIntoConstraints = false
        channelsCollectionView.backgroundColor = .clear
        channelsCollectionView.keyboardDismissMode = .onDrag
        channelsCollectionView.delegate = self
        channelsCollectionView.register(LiveChannelCardCell.self, forCellWithReuseIdentifier: LiveChannelCardCell.reuseIdentifier)
        view.addSubview(channelsCollectionView)

        channelsDataSource = UICollectionViewDiffableDataSource<ChannelSection, LiveChannel>(
            collectionView: channelsCollectionView
        ) { [weak self] cv, ip, channel in
            let cell = cv.dequeueReusableCell(
                withReuseIdentifier: LiveChannelCardCell.reuseIdentifier,
                for: ip
            ) as! LiveChannelCardCell
            let sched = self?.epgSchedulesByChannelId[channel.id]
            cell.configure(
                channel: channel,
                schedule: sched,
                isSelected: self?.activePreviewChannel?.id == channel.id
            )
            return cell
        }
    }

    private func setupMiniPreviewBanner() {
        miniPreviewGlass.translatesAutoresizingMaskIntoConstraints = false
        miniPreviewGlass.isHidden = true
        view.addSubview(miniPreviewGlass)

        // Real 16:9 AVPlayerLayer host thumbnail with station badge fallback underneath
        miniPlayerHost.translatesAutoresizingMaskIntoConstraints = false
        miniPlayerHost.backgroundColor = .black
        miniPlayerHost.applyContinuousCorners(10)
        miniPlayerHost.clipsToBounds = true
        let previewTap = UITapGestureRecognizer(target: self, action: #selector(openActivePreviewFullscreen))
        miniPlayerHost.addGestureRecognizer(previewTap)
        miniPreviewGlass.contentView.addSubview(miniPlayerHost)

        miniStationFallbackBadge.translatesAutoresizingMaskIntoConstraints = false
        miniPlayerHost.addSubview(miniStationFallbackBadge)

        miniPlayerLayerView.translatesAutoresizingMaskIntoConstraints = false
        miniPlayerLayerView.backgroundColor = .clear
        miniPlayerHost.addSubview(miniPlayerLayerView)

        miniTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        miniTitleLabel.font = MarcoTypography.cardTitle
        miniTitleLabel.textColor = MarcoColors.primaryText
        miniTitleLabel.numberOfLines = 1

        miniSubtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        miniSubtitleLabel.font = MarcoTypography.caption
        miniSubtitleLabel.textColor = MarcoColors.secondaryText
        miniSubtitleLabel.numberOfLines = 1

        miniNoticeLabel.translatesAutoresizingMaskIntoConstraints = false
        miniNoticeLabel.font = UIFont.systemFont(ofSize: 10.5, weight: .medium)
        miniNoticeLabel.textColor = MarcoColors.ratingGold
        miniNoticeLabel.numberOfLines = 2
        miniNoticeLabel.isHidden = true

        let infoStack = UIStackView(arrangedSubviews: [miniTitleLabel, miniSubtitleLabel, miniNoticeLabel])
        infoStack.translatesAutoresizingMaskIntoConstraints = false
        infoStack.axis = .vertical
        infoStack.spacing = 2
        miniPreviewGlass.contentView.addSubview(infoStack)

        configureMiniControlButton(miniPlayPauseButton, symbol: "pause.fill", tint: MarcoColors.primaryText, bg: MarcoColors.subtleFill)
        miniPlayPauseButton.addTarget(self, action: #selector(toggleMiniPlayPauseTapped), for: .touchUpInside)

        configureMiniControlButton(miniPipButton, symbol: "pip.enter", tint: MarcoColors.accentTint, bg: MarcoColors.accentTint.withAlphaComponent(0.14))
        miniPipButton.accessibilityLabel = "开启画中画"
        miniPipButton.addTarget(self, action: #selector(startMiniPipTapped), for: .touchUpInside)

        miniEpgButton.translatesAutoresizingMaskIntoConstraints = false
        miniEpgButton.setTitle("节目单", for: .normal)
        miniEpgButton.titleLabel?.font = MarcoTypography.badge
        miniEpgButton.setTitleColor(MarcoColors.primaryText, for: .normal)
        miniEpgButton.backgroundColor = MarcoColors.subtleFill
        miniEpgButton.applyContinuousCorners(9)
        miniEpgButton.contentEdgeInsets = UIEdgeInsets(top: 5, left: 9, bottom: 5, right: 9)
        miniEpgButton.addTarget(self, action: #selector(openActiveChannelEpgTapped), for: .touchUpInside)

        miniFullscreenButton.translatesAutoresizingMaskIntoConstraints = false
        miniFullscreenButton.setTitle("全屏", for: .normal)
        miniFullscreenButton.titleLabel?.font = MarcoTypography.badge
        miniFullscreenButton.setTitleColor(MarcoColors.primaryActionForeground, for: .normal)
        miniFullscreenButton.backgroundColor = MarcoColors.primaryActionFill
        miniFullscreenButton.applyContinuousCorners(9)
        miniFullscreenButton.contentEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)
        miniFullscreenButton.addTarget(self, action: #selector(openActivePreviewFullscreen), for: .touchUpInside)

        miniCloseButton.translatesAutoresizingMaskIntoConstraints = false
        miniCloseButton.setImage(
            MarcoSymbols.image("xmark.circle.fill", pointSize: 19, weight: .medium, hierarchicalColor: MarcoColors.tertiaryText),
            for: .normal
        )
        miniCloseButton.addTarget(self, action: #selector(dismissMiniPreview), for: .touchUpInside)

        let controlsRow = UIStackView(arrangedSubviews: [miniPlayPauseButton, miniPipButton, miniEpgButton, miniFullscreenButton])
        controlsRow.translatesAutoresizingMaskIntoConstraints = false
        controlsRow.axis = .horizontal
        controlsRow.spacing = 6
        controlsRow.alignment = .center
        miniPreviewGlass.contentView.addSubview(controlsRow)
        miniPreviewGlass.contentView.addSubview(miniCloseButton)

        let guide = view.safeAreaLayoutGuide
        let widthPref = miniPreviewGlass.widthAnchor.constraint(equalTo: guide.widthAnchor, constant: -24)
        widthPref.priority = .defaultHigh
        let bottomC = miniPreviewGlass.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -12)
        miniPreviewBottomConstraint = bottomC

        let topBelowInfoPref = controlsRow.topAnchor.constraint(equalTo: infoStack.bottomAnchor, constant: 8)
        topBelowInfoPref.priority = .defaultHigh
        let topBelowPlayerPref = controlsRow.topAnchor.constraint(equalTo: miniPlayerHost.bottomAnchor, constant: 8)
        topBelowPlayerPref.priority = .defaultLow

        NSLayoutConstraint.activate([
            bottomC,
            miniPreviewGlass.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
            widthPref,
            miniPreviewGlass.leadingAnchor.constraint(greaterThanOrEqualTo: guide.leadingAnchor, constant: 12),
            miniPreviewGlass.trailingAnchor.constraint(lessThanOrEqualTo: guide.trailingAnchor, constant: -12),
            miniPreviewGlass.widthAnchor.constraint(lessThanOrEqualToConstant: 480),

            miniPlayerHost.topAnchor.constraint(equalTo: miniPreviewGlass.contentView.topAnchor, constant: 10),
            miniPlayerHost.leadingAnchor.constraint(equalTo: miniPreviewGlass.contentView.leadingAnchor, constant: 10),
            miniPlayerHost.widthAnchor.constraint(equalToConstant: 96),
            miniPlayerHost.heightAnchor.constraint(equalToConstant: 54),

            miniStationFallbackBadge.centerXAnchor.constraint(equalTo: miniPlayerHost.centerXAnchor),
            miniStationFallbackBadge.centerYAnchor.constraint(equalTo: miniPlayerHost.centerYAnchor),
            miniStationFallbackBadge.widthAnchor.constraint(equalToConstant: 42),
            miniStationFallbackBadge.heightAnchor.constraint(equalToConstant: 42),

            miniPlayerLayerView.topAnchor.constraint(equalTo: miniPlayerHost.topAnchor),
            miniPlayerLayerView.leadingAnchor.constraint(equalTo: miniPlayerHost.leadingAnchor),
            miniPlayerLayerView.trailingAnchor.constraint(equalTo: miniPlayerHost.trailingAnchor),
            miniPlayerLayerView.bottomAnchor.constraint(equalTo: miniPlayerHost.bottomAnchor),

            miniCloseButton.topAnchor.constraint(equalTo: miniPreviewGlass.contentView.topAnchor, constant: 8),
            miniCloseButton.trailingAnchor.constraint(equalTo: miniPreviewGlass.contentView.trailingAnchor, constant: -8),
            miniCloseButton.widthAnchor.constraint(equalToConstant: 26),
            miniCloseButton.heightAnchor.constraint(equalToConstant: 26),

            infoStack.topAnchor.constraint(equalTo: miniPreviewGlass.contentView.topAnchor, constant: 10),
            infoStack.leadingAnchor.constraint(equalTo: miniPlayerHost.trailingAnchor, constant: 10),
            infoStack.trailingAnchor.constraint(equalTo: miniCloseButton.leadingAnchor, constant: -6),

            controlsRow.topAnchor.constraint(greaterThanOrEqualTo: infoStack.bottomAnchor, constant: 8),
            controlsRow.topAnchor.constraint(greaterThanOrEqualTo: miniPlayerHost.bottomAnchor, constant: 8),
            topBelowInfoPref,
            topBelowPlayerPref,
            controlsRow.leadingAnchor.constraint(equalTo: miniPlayerHost.leadingAnchor),
            controlsRow.trailingAnchor.constraint(lessThanOrEqualTo: miniPreviewGlass.contentView.trailingAnchor, constant: -10),
            controlsRow.bottomAnchor.constraint(equalTo: miniPreviewGlass.contentView.bottomAnchor, constant: -10),

            miniPlayPauseButton.widthAnchor.constraint(equalToConstant: 32),
            miniPlayPauseButton.heightAnchor.constraint(equalToConstant: 28),
            miniPipButton.widthAnchor.constraint(equalToConstant: 32),
            miniPipButton.heightAnchor.constraint(equalToConstant: 28),
            miniEpgButton.heightAnchor.constraint(equalToConstant: 28),
            miniFullscreenButton.heightAnchor.constraint(equalToConstant: 28),
        ])

        let pixelW = 1.0 / max(UIScreen.main.scale, 1.0)
        compactLayoutConstraints = [
            compactGroupScroll.topAnchor.constraint(equalTo: topBarWrapper.bottomAnchor, constant: 8),
            compactGroupScroll.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            compactGroupScroll.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            compactGroupScroll.heightAnchor.constraint(equalToConstant: 34),

            channelsCollectionView.topAnchor.constraint(equalTo: compactGroupScroll.bottomAnchor, constant: 6),
            channelsCollectionView.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            channelsCollectionView.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            channelsCollectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ]
        if let compactTop = compactTopBarTopConstraint {
            compactLayoutConstraints.insert(compactTop, at: 0)
        }

        regularLayoutConstraints = [
            groupTreeCollectionView.topAnchor.constraint(equalTo: topBarWrapper.bottomAnchor, constant: 8),
            groupTreeCollectionView.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            groupTreeCollectionView.widthAnchor.constraint(equalToConstant: 224),
            groupTreeCollectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            dividerView.topAnchor.constraint(equalTo: topBarWrapper.bottomAnchor, constant: 8),
            dividerView.leadingAnchor.constraint(equalTo: groupTreeCollectionView.trailingAnchor),
            dividerView.widthAnchor.constraint(equalToConstant: pixelW),
            dividerView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            channelsCollectionView.topAnchor.constraint(equalTo: topBarWrapper.bottomAnchor, constant: 8),
            channelsCollectionView.leadingAnchor.constraint(equalTo: dividerView.trailingAnchor),
            channelsCollectionView.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            channelsCollectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ]
        if let regularTop = regularTopBarTopConstraint {
            regularLayoutConstraints.insert(regularTop, at: 0)
        }
    }

    private func configureMiniControlButton(_ btn: UIButton, symbol: String, tint: UIColor, bg: UIColor) {
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.setImage(MarcoSymbols.image(symbol, pointSize: 13, weight: .semibold, hierarchicalColor: tint), for: .normal)
        btn.backgroundColor = bg
        btn.applyContinuousCorners(9)
    }

    private func applyAdaptiveLayout(for traits: UITraitCollection) {
        let isRegular = traits.horizontalSizeClass == .regular
        guard isRegular != isRegularLayoutActive else { return }
        isRegularLayoutActive = isRegular

        NSLayoutConstraint.deactivate(isRegular ? compactLayoutConstraints : regularLayoutConstraints)
        NSLayoutConstraint.activate(isRegular ? regularLayoutConstraints : compactLayoutConstraints)

        inlineHeaderView.isHidden = isRegular
        inlineSearchBar.isHidden = isRegular
        navigationItem.searchController = isRegular ? searchController : nil
        if isRegular {
            searchController.searchBar.text = filterText
        } else {
            inlineSearchBar.text = filterText
        }

        compactGroupScroll.isHidden = isRegular
        groupTreeCollectionView.isHidden = !isRegular
        dividerView.isHidden = !isRegular
    }

    // MARK: - Data Loading, LiveChannelOrganizer & LiveEpgService

    @objc private func handleStateChanged() {
        reloadSourcesAndChannels()
    }

    @objc private func sourceSegmentChanged() {
        MarcoHaptics.selection()
        selectedSourceIndex = max(0, sourceSegment.selectedSegmentIndex)
        loadChannelsForActiveSource()
    }

    private func reloadSourcesAndChannels() {
        probeTask?.cancel()
        epgLoadTask?.cancel()
        isProbingChannels = false
        hideProbeProgressBanner()
        rebuildNavigationItems()

        sources = store.visibleLiveSources()
        sourceSegment.removeAllSegments()
        if sources.isEmpty {
            sourceSegment.isHidden = false
            sourcePickerButton.isHidden = true
            sourceSegment.insertSegment(withTitle: "暂无直播源", at: 0, animated: false)
            sourceSegment.selectedSegmentIndex = 0
            sourceSegment.isEnabled = false
            groups = []
            activeEpgUrls = []
            applyGroupsAndChannels()
            return
        }

        selectedSourceIndex = min(max(0, selectedSourceIndex), sources.count - 1)

        if sources.count <= 4 {
            sourceSegment.isHidden = false
            sourcePickerButton.isHidden = true
            sourceSegment.isEnabled = true
            for (idx, src) in sources.enumerated() {
                sourceSegment.insertSegment(withTitle: src.name, at: idx, animated: false)
            }
            sourceSegment.selectedSegmentIndex = selectedSourceIndex
        } else {
            sourceSegment.isHidden = true
            sourcePickerButton.isHidden = false
            rebuildSourcePickerMenu()
        }
        loadChannelsForActiveSource()
    }

    private func rebuildSourcePickerMenu() {
        guard selectedSourceIndex < sources.count else { return }
        let active = sources[selectedSourceIndex]
        sourcePickerButton.setTitle("直播源：\(active.name)（\(selectedSourceIndex + 1)/\(sources.count)） ▾", for: .normal)
        sourcePickerButton.menu = UIMenu(
            title: "切换直播源（共 \(sources.count) 个）",
            children: sources.enumerated().map { idx, src in
                let label = src.group.isEmpty ? src.name : "\(src.name) · \(src.group)"
                return UIAction(title: label, state: idx == selectedSourceIndex ? .on : .off) { [weak self] _ in
                    guard let self = self else { return }
                    MarcoHaptics.selection()
                    self.selectedSourceIndex = idx
                    self.rebuildSourcePickerMenu()
                    self.loadChannelsForActiveSource()
                }
            }
        )
    }

    private func activeStandaloneLogoTemplate(for source: LiveSource) -> String {
        guard source.subscriptionId.hasPrefix("standalone_live:") else { return "" }
        let id = String(source.subscriptionId.dropFirst("standalone_live:".count))
        return store.storage.standaloneLiveSources().first(where: { $0.id == id })?.logoTemplate ?? ""
    }

    private func loadChannelsForActiveSource() {
        loadTask?.cancel()
        probeTask?.cancel()
        epgLoadTask?.cancel()
        isProbingChannels = false
        hideProbeProgressBanner()
        rebuildNavigationItems()

        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            let organized = LiveChannelOrganizer.organize(
                SimulatorDemoFixtures.liveGroups,
                autoCategorize: store.storage.preferences().liveAutoCategorize,
                mergeDuplicates: true
            )
            groups = organized
            activeEpgUrls = []
            if selectedGroupName.isEmpty || !groups.contains(where: { $0.name == selectedGroupName }) {
                selectedGroupName = groups.first?.name ?? ""
            }
            if activePreviewChannel == nil, let first = groups.first?.channels.first {
                activePreviewChannel = first
                miniPlayerLayerView.isHidden = true
                updateMiniPreviewBanner()
            }
            applyGroupsAndChannels()
            return
        }
        #endif

        guard selectedSourceIndex < sources.count else {
            groups = []
            activeEpgUrls = []
            applyGroupsAndChannels()
            return
        }
        let source = sources[selectedSourceIndex]
        let logoTemplate = activeStandaloneLogoTemplate(for: source)
        let autoCategorize = store.storage.preferences().liveAutoCategorize

        loadTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let parsed = try await self.store.cmsClient.fetchLivePlaylistWithMetadata(source: source)
                guard !Task.isCancelled else { return }
                let organized = LiveChannelOrganizer.organize(
                    parsed.groups,
                    autoCategorize: autoCategorize,
                    mergeDuplicates: true,
                    logoTemplate: logoTemplate
                )
                self.groups = organized
                self.activeEpgUrls = parsed.epgUrls
                self.epgSchedulesByChannelId = [:]
                if self.selectedGroupName.isEmpty || !organized.contains(where: { $0.name == self.selectedGroupName }) {
                    self.selectedGroupName = organized.first?.name ?? ""
                }
                self.applyGroupsAndChannels()
                self.preloadEpgForVisibleGroup()
            } catch {
                guard !Task.isCancelled else { return }
                self.groups = []
                self.activeEpgUrls = []
                self.applyGroupsAndChannels()
            }
        }
    }

    private func preloadEpgForVisibleGroup() {
        epgLoadTask?.cancel()
        guard !activeEpgUrls.isEmpty else { return }
        let epgUrls = activeEpgUrls
        let visibleChannels = groups.first(where: { $0.name == selectedGroupName })?.channels ?? []
        guard !visibleChannels.isEmpty else { return }

        epgLoadTask = Task { [weak self] in
            await LiveEpgService.shared.loadEpgSources(epgUrls)
            guard !Task.isCancelled, let self = self else { return }
            var loadedMap: [String: EpgChannelSchedule] = [:]
            for ch in visibleChannels.prefix(40) {
                if Task.isCancelled { return }
                if let sched = await LiveEpgService.shared.schedule(for: ch, epgUrls: epgUrls) {
                    loadedMap[ch.id] = sched
                }
            }
            guard !Task.isCancelled, !loadedMap.isEmpty else { return }
            for (k, v) in loadedMap {
                self.epgSchedulesByChannelId[k] = v
            }
            self.applyGroupsAndChannels()
            self.updateMiniPreviewBanner()
        }
    }

    // MARK: - 5-Tier LiveStreamProber

    @objc private func toggleChannelProbeTapped() {
        MarcoHaptics.selection()
        if isProbingChannels {
            probeTask?.cancel()
            isProbingChannels = false
            hideProbeProgressBanner()
            rebuildNavigationItems()
            return
        }
        startFiveTierProbe()
    }

    private func showProbeProgressBanner(text: String, fraction: Float) {
        probeProgressLabel.text = text
        probeProgressBar.setProgress(fraction, animated: true)
        if probeBannerHeightConstraint?.constant != 38 {
            probeBannerHeightConstraint?.constant = 38
            UIView.animate(withDuration: 0.2) { self.view.layoutIfNeeded() }
        }
    }

    private func hideProbeProgressBanner() {
        probeBannerHeightConstraint?.constant = 0
        probeProgressBar.setProgress(0, animated: false)
    }

    private func startFiveTierProbe() {
        guard !groups.isEmpty else { return }
        probeTask?.cancel()
        isProbingChannels = true
        rebuildNavigationItems()

        let currentGroups = groups
        let autoCategorize = store.storage.preferences().liveAutoCategorize
        let logoTpl = selectedSourceIndex < sources.count ? activeStandaloneLogoTemplate(for: sources[selectedSourceIndex]) : ""
        let totalCount = currentGroups.reduce(0) { $0 + $1.channels.count }

        // Mark channels as checking visually before probe completes
        for gIdx in groups.indices {
            for cIdx in groups[gIdx].channels.indices {
                groups[gIdx].channels[cIdx].health = .checking
            }
        }
        applyGroupsAndChannels()
        showProbeProgressBanner(text: "五档并发测速中 0/\(totalCount)…", fraction: 0.02)

        probeTask = Task { [weak self] in
            guard let self = self else { return }
            let organized = await LiveStreamProber.probeAndOrganize(
                currentGroups,
                concurrency: 8,
                timeout: 3.2,
                maxLinesPerChannel: 4,
                autoCategorize: autoCategorize,
                logoTemplate: logoTpl,
                onProgress: { [weak self] progress in
                    Task { @MainActor [weak self] in
                        guard let self = self, self.isProbingChannels else { return }
                        self.showProbeProgressBanner(
                            text: "测速 \(progress.completedChannels)/\(progress.totalChannels) · 可用 \(progress.reachableChannels) · 失效 \(progress.unreachableChannels)",
                            fraction: Float(progress.fraction)
                        )
                    }
                }
            )
            guard !Task.isCancelled else { return }
            self.groups = organized
            if !organized.contains(where: { $0.name == self.selectedGroupName }) {
                self.selectedGroupName = organized.first?.name ?? ""
            }
            self.isProbingChannels = false
            self.hideProbeProgressBanner()
            self.rebuildNavigationItems()
            self.applyGroupsAndChannels()
            MarcoHaptics.success()
        }
    }

    // MARK: - Snapshot & Groups

    private func applyGroupsAndChannels() {
        let hideUnreachable = store.storage.preferences().liveHideUnreachable
        let displayGroups = hideUnreachable
            ? groups.filter { $0.name != LiveChannelOrganizer.failedGroupName }
            : groups

        if !displayGroups.isEmpty && !displayGroups.contains(where: { $0.name == selectedGroupName }) {
            selectedGroupName = displayGroups.first?.name ?? ""
        }

        // Update regular sidebar tree
        var gSnap = NSDiffableDataSourceSnapshot<GroupSection, String>()
        gSnap.appendSections([.groups])
        gSnap.appendItems(displayGroups.map(\.name), toSection: .groups)
        groupTreeDataSource.apply(gSnap, animatingDifferences: false) { [weak self] in
            guard let self = self,
                  let ip = self.groupTreeDataSource.indexPath(for: self.selectedGroupName)
            else { return }
            self.groupTreeCollectionView.selectItem(at: ip, animated: false, scrollPosition: [])
        }

        // Update compact group pills (only rebuild when `(groupName, count)` signature changes)
        let nextGroupSignature = displayGroups.map { (name: $0.name, count: $0.channels.count) }
        let groupSignatureMatches = nextGroupSignature.count == renderedCompactGroupSignature.count
            && zip(nextGroupSignature, renderedCompactGroupSignature).allSatisfy { lhs, rhs in
                lhs.name == rhs.name && lhs.count == rhs.count
            }

        if groupSignatureMatches {
            for entry in compactGroupButtons {
                let selected = entry.name == selectedGroupName
                entry.button.setTitleColor(
                    selected ? MarcoColors.primaryActionForeground : MarcoColors.primaryText,
                    for: .normal
                )
                entry.button.backgroundColor = selected ? MarcoColors.primaryActionFill : MarcoColors.subtleFill
            }
        } else {
            renderedCompactGroupSignature = nextGroupSignature
            compactGroupButtons.removeAll(keepingCapacity: true)
            for v in compactGroupStack.arrangedSubviews {
                compactGroupStack.removeArrangedSubview(v)
                v.removeFromSuperview()
            }
            for grp in displayGroups {
                let selected = grp.name == selectedGroupName
                let btn = UIButton(type: .system)
                btn.setTitle("\(grp.name) (\(grp.channels.count))", for: .normal)
                btn.titleLabel?.font = MarcoTypography.caption
                btn.setTitleColor(selected ? MarcoColors.primaryActionForeground : MarcoColors.primaryText, for: .normal)
                btn.backgroundColor = selected ? MarcoColors.primaryActionFill : MarcoColors.subtleFill
                btn.applyContinuousCorners(14)
                btn.contentEdgeInsets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
                let targetGroupName = grp.name
                btn.addAction(UIAction { [weak self] _ in
                    MarcoHaptics.selection()
                    self?.selectedGroupName = targetGroupName
                    self?.applyGroupsAndChannels()
                    self?.preloadEpgForVisibleGroup()
                }, for: .touchUpInside)
                compactGroupStack.addArrangedSubview(btn)
                compactGroupButtons.append((name: grp.name, button: btn))
            }
        }

        // Filter channels
        var baseChannels: [LiveChannel]
        if !filterText.isEmpty {
            let lower = filterText.lowercased()
            baseChannels = displayGroups.flatMap(\.channels).filter { ch in
                if ch.name.lowercased().contains(lower) || ch.group.lowercased().contains(lower) {
                    return true
                }
                if let prog = epgSchedulesByChannelId[ch.id]?.currentProgramme()?.title.lowercased(),
                   prog.contains(lower)
                {
                    return true
                }
                return false
            }
        } else {
            baseChannels = displayGroups.first(where: { $0.name == selectedGroupName })?.channels ?? []
        }
        if hideUnreachable {
            baseChannels = baseChannels.filter { $0.health != .unreachable }
        }

        var cSnap = NSDiffableDataSourceSnapshot<ChannelSection, LiveChannel>()
        cSnap.appendSections([.channels])
        cSnap.appendItems(baseChannels, toSection: .channels)
        channelsDataSource.apply(cSnap, animatingDifferences: false)

        if baseChannels.isEmpty && groups.isEmpty {
            let emptyContainer = UIView()
            let empty = UILabel()
            empty.translatesAutoresizingMaskIntoConstraints = false
            empty.text = "暂无直播源。点击右上角「···」添加您自有的 M3U / TXT 直播源地址，或导入包含直播的订阅源。"
            empty.font = MarcoTypography.body
            empty.textColor = MarcoColors.secondaryText
            empty.textAlignment = .center
            empty.numberOfLines = 0
            emptyContainer.addSubview(empty)
            NSLayoutConstraint.activate([
                empty.centerXAnchor.constraint(equalTo: emptyContainer.centerXAnchor),
                empty.centerYAnchor.constraint(equalTo: emptyContainer.centerYAnchor, constant: -24),
                empty.leadingAnchor.constraint(greaterThanOrEqualTo: emptyContainer.leadingAnchor, constant: 28),
                empty.trailingAnchor.constraint(lessThanOrEqualTo: emptyContainer.trailingAnchor, constant: -28),
                empty.widthAnchor.constraint(lessThanOrEqualToConstant: 360),
            ])
            channelsCollectionView.backgroundView = emptyContainer
        } else {
            channelsCollectionView.backgroundView = nil
        }
    }

    private func updateSelectedChannelCells(previousId: String?, currentId: String?) {
        guard previousId != currentId else { return }
        let affectedIds = Set([previousId, currentId].compactMap { $0 })
        guard !affectedIds.isEmpty else { return }

        for indexPath in channelsCollectionView.indexPathsForVisibleItems {
            guard let ch = channelsDataSource.itemIdentifier(for: indexPath),
                  affectedIds.contains(ch.id),
                  let cell = channelsCollectionView.cellForItem(at: indexPath) as? LiveChannelCardCell
            else {
                continue
            }
            cell.configure(
                channel: ch,
                schedule: epgSchedulesByChannelId[ch.id],
                isSelected: ch.id == currentId
            )
        }
    }

    private func updateVisibleChannelCell(channelId: String) {
        for indexPath in channelsCollectionView.indexPathsForVisibleItems {
            guard let ch = channelsDataSource.itemIdentifier(for: indexPath),
                  ch.id == channelId,
                  let cell = channelsCollectionView.cellForItem(at: indexPath) as? LiveChannelCardCell
            else {
                continue
            }
            cell.configure(
                channel: ch,
                schedule: epgSchedulesByChannelId[ch.id],
                isSelected: activePreviewChannel?.id == ch.id
            )
        }
    }

    // MARK: - Inline Real MarcoAvPlayerEngine & Honest libmpv Notice

    private static func isAvPlayerCompatible(urlString: String) -> Bool {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
        else {
            return false
        }
        let pathLower = url.path.lowercased()
        let unsupportedExts = [".flv", ".mkv", ".avi", ".rmvb", ".wmv"]
        if unsupportedExts.contains(where: { pathLower.hasSuffix($0) }) {
            return false
        }
        return true
    }

    private func cancelMiniPreviewTimeout() {
        miniPreviewTimeoutTask?.cancel()
        miniPreviewTimeoutTask = nil
    }

    private func startInlineMiniPreview(for channel: LiveChannel) {
        let previousId = activePreviewChannel?.id
        cancelMiniPreviewTimeout()
        miniPreviewGeneration += 1
        let generation = miniPreviewGeneration

        activePreviewChannel = channel
        miniPreviewNeedsMpv = false
        miniPreviewTimedOut = false
        miniPreviewFallbackReason = nil
        isMiniPlaying = false
        isMiniPipPossible = false

        miniStationFallbackBadge.configure(channel: channel)
        updateSelectedChannelCells(previousId: previousId, currentId: channel.id)

        let firstEp = channel.episodes.first
        let rawUrl = firstEp?.url ?? channel.urls.first ?? ""
        let headers = firstEp?.headers ?? [:]

        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode || rawUrl.hasPrefix("demo://") {
            miniAvEngine.stop()
            miniPlayerLayerView.isHidden = true
            miniPreviewNeedsMpv = false
            updateMiniPreviewBanner()
            return
        }
        #endif

        if Self.isAvPlayerCompatible(urlString: rawUrl), let streamURL = URL(string: rawUrl) {
            miniPlayerLayerView.isHidden = false
            miniAvEngine.attach(to: miniPlayerLayerView)
            miniAvEngine.open(
                url: streamURL,
                headers: headers,
                startPositionMs: 0,
                isLive: true,
                title: channel.name,
                subtitle: channel.group,
                autoPlay: true
            )
            isMiniPlaying = true

            // Guard slow/stalled live streams with a 6-second preview timeout so the UI never hangs.
            miniPreviewTimeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                guard !Task.isCancelled,
                      let self = self,
                      self.miniPreviewGeneration == generation,
                      !self.miniAvEngine.state.isReady,
                      !self.miniAvEngine.state.isPlaying
                else {
                    return
                }
                self.miniAvEngine.stop()
                self.miniPlayerLayerView.isHidden = true
                self.isMiniPlaying = false
                self.miniPreviewTimedOut = true
                self.miniPreviewFallbackReason = "点击全屏播放"
                self.updateMiniPreviewBanner()
            }
        } else {
            miniAvEngine.stop()
            miniPlayerLayerView.isHidden = true
            miniPreviewNeedsMpv = true
            miniPreviewFallbackReason = "此频道流需使用 libmpv 全屏解码；iOS 原生画中画仅支持 AVPlayer / HLS 流。"
        }

        updateMiniPreviewBanner()

        // Fetch EPG on demand for the active channel if not loaded yet
        if epgSchedulesByChannelId[channel.id] == nil && !activeEpgUrls.isEmpty {
            let epgUrls = activeEpgUrls
            Task { [weak self] in
                guard let self = self else { return }
                if let sched = await LiveEpgService.shared.schedule(for: channel, epgUrls: epgUrls) {
                    self.epgSchedulesByChannelId[channel.id] = sched
                    self.updateMiniPreviewBanner()
                    self.updateVisibleChannelCell(channelId: channel.id)
                }
            }
        }
    }

    private func updateMiniPreviewBanner() {
        guard let ch = activePreviewChannel else {
            miniPreviewGlass.isHidden = true
            applyCompactBottomInsets()
            return
        }
        miniPreviewGlass.isHidden = false
        miniStationFallbackBadge.configure(channel: ch)
        miniTitleLabel.text = ch.name

        if let cur = epgSchedulesByChannelId[ch.id]?.currentProgramme() {
            miniSubtitleLabel.text = "正在播出：\(cur.title)"
        } else {
            miniSubtitleLabel.text = "\(ch.group) · \(max(1, ch.episodes.count)) 条线路"
        }

        if miniPreviewNeedsMpv {
            miniNoticeLabel.isHidden = false
            miniNoticeLabel.text = miniPreviewFallbackReason ?? "此流需使用 libmpv 解码，iOS 原生画中画仅支持 AVPlayer / HLS。"
        } else if miniPreviewTimedOut {
            miniNoticeLabel.isHidden = false
            miniNoticeLabel.text = "点击全屏播放"
        } else {
            miniNoticeLabel.isHidden = true
            miniNoticeLabel.text = nil
        }

        updateMiniPreviewControls()
        applyCompactBottomInsets()
    }

    private func updateMiniPreviewControls() {
        let previewDisabled = miniPreviewNeedsMpv || miniPreviewTimedOut
        let playSym = isMiniPlaying ? "pause.fill" : "play.fill"
        miniPlayPauseButton.setImage(
            MarcoSymbols.image(playSym, pointSize: 13, weight: .semibold, hierarchicalColor: MarcoColors.primaryText),
            for: .normal
        )
        miniPlayPauseButton.isEnabled = !previewDisabled
        miniPlayPauseButton.alpha = previewDisabled ? 0.45 : 1.0

        let pipSym = isMiniPipActive ? "pip.exit" : "pip.enter"
        let pipTint: UIColor = previewDisabled ? MarcoColors.tertiaryText : MarcoColors.accentTint
        miniPipButton.setImage(
            MarcoSymbols.image(pipSym, pointSize: 13, weight: .semibold, hierarchicalColor: pipTint),
            for: .normal
        )
        miniPipButton.alpha = previewDisabled ? 0.45 : 1.0

        miniFullscreenButton.setTitle(miniPreviewNeedsMpv ? "全屏 (mpv)" : "全屏", for: .normal)
    }

    // MARK: - MarcoAvPlayerEngineDelegate

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onPositionUpdate positionMs: Int64, durationMs: Int64, bufferedMs: Int64) {}

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onBufferingChanged isBuffering: Bool) {}

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onPlaybackStateChanged state: MarcoAvPlayerState) {
        if state.isReady || state.isPlaying {
            cancelMiniPreviewTimeout()
            miniPreviewTimedOut = false
        }
        isMiniPlaying = state.isPlaying
        isMiniPipActive = state.isPipActive
        isMiniPipPossible = state.isPipPossible
        updateMiniPreviewControls()
    }

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onTracksUpdated audioTracks: [MarcoMediaTrack], subtitleTracks: [MarcoMediaTrack]) {}

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onSubtitleCue lines: [String], hasNativeSamples: Bool) {}

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onPipStateChanged isActive: Bool, isPossible: Bool, phase: String, error: String?) {
        isMiniPipActive = isActive
        isMiniPipPossible = isPossible
        updateMiniPreviewControls()
    }

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onAirPlayChanged isActive: Bool, deviceName: String) {}

    public func avPlayerEngineDidComplete(_ engine: MarcoAvPlayerEngine) {}

    public func avPlayerEngine(_ engine: MarcoAvPlayerEngine, onFallbackToMpv positionMs: Int64, reason: String) {
        cancelMiniPreviewTimeout()
        miniAvEngine.stop()
        miniPlayerLayerView.isHidden = true
        isMiniPlaying = false
        miniPreviewTimedOut = false
        miniPreviewNeedsMpv = true
        miniPreviewFallbackReason = "当前频道流需 libmpv 全屏解码（\(reason)）；iOS 原生画中画仅支持 AVPlayer / HLS。"
        updateMiniPreviewBanner()
    }

    // MARK: - Search, Context Menu & Selection

    public func updateSearchResults(for searchController: UISearchController) {
        let next = (searchController.searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard next != filterText else { return }
        filterText = next
        applyGroupsAndChannels()
    }

    public func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        let next = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard next != filterText else { return }
        filterText = next
        applyGroupsAndChannels()
    }

    public func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
    }

    public func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        searchBar.text = ""
        searchBar.resignFirstResponder()
        guard !filterText.isEmpty else { return }
        filterText = ""
        applyGroupsAndChannels()
    }

    public func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard collectionView === channelsCollectionView,
              let channel = channelsDataSource.itemIdentifier(for: indexPath)
        else { return nil }

        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let playAction = UIAction(title: "全屏播放", image: UIImage(systemName: "play.fill")) { _ in
                self?.playLiveChannelFullscreen(channel)
            }
            let previewAction = UIAction(title: "小窗实时预览", image: UIImage(systemName: "pip")) { _ in
                self?.startInlineMiniPreview(for: channel)
            }
            let epgAction = UIAction(title: "查看 24 小时节目单", image: UIImage(systemName: "list.bullet.rectangle")) { _ in
                self?.presentEpgSheet(for: channel)
            }
            return UIMenu(title: channel.name, children: [playAction, previewAction, epgAction])
        }
    }

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        MarcoHaptics.selection()
        if collectionView === groupTreeCollectionView {
            guard let name = groupTreeDataSource.itemIdentifier(for: indexPath) else { return }
            selectedGroupName = name
            applyGroupsAndChannels()
            preloadEpgForVisibleGroup()
            return
        }
        guard let channel = channelsDataSource.itemIdentifier(for: indexPath) else { return }
        if activePreviewChannel?.id == channel.id {
            playLiveChannelFullscreen(channel)
        } else {
            startInlineMiniPreview(for: channel)
        }
    }

    @objc private func toggleMiniPlayPauseTapped() {
        guard !miniPreviewNeedsMpv, !miniPreviewTimedOut else { return }
        MarcoHaptics.selection()
        miniAvEngine.togglePlayPause()
    }

    @objc private func startMiniPipTapped() {
        MarcoHaptics.selection()
        if miniPreviewNeedsMpv {
            let alert = UIAlertController(
                title: "画中画仅支持 AVPlayer / HLS",
                message: "当前频道流协议或编码需要 libmpv 全屏解码，iOS 系统原生画中画仅支持 AVPlayer 兼容流。请轻点「全屏 (mpv)」观看。",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "全屏播放", style: .default) { [weak self] _ in
                self?.openActivePreviewFullscreen()
            })
            alert.addAction(UIAlertAction(title: "好的", style: .cancel))
            present(alert, animated: true)
            return
        }

        if isMiniPipActive {
            miniAvEngine.stopPictureInPicture()
            return
        }
        let started = miniAvEngine.startPictureInPicture()
        if !started {
            let alert = UIAlertController(
                title: "暂无法开启画中画",
                message: AVPictureInPictureController.isPictureInPictureSupported()
                    ? "请等待小窗视频画面缓冲就绪后再轻点画中画，或确认流为标准 HLS / MP4。"
                    : "当前设备环境不支持系统画中画。",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "好的", style: .default))
            present(alert, animated: true)
        }
    }

    @objc private func openActiveChannelEpgTapped() {
        guard let ch = activePreviewChannel else { return }
        MarcoHaptics.selection()
        presentEpgSheet(for: ch)
    }

    private func presentEpgSheet(for channel: LiveChannel) {
        let vc = LiveEpgScheduleSheetViewController(
            channel: channel,
            epgUrls: activeEpgUrls,
            initialSchedule: epgSchedulesByChannelId[channel.id]
        )
        let options = MarcoModalOptions(
            detents: [.medium, .large],
            preferredFormSheetSize: CGSize(width: 480, height: 600),
            wrapInNavigationController: true
        )
        MarcoModalPresenter.present(vc, from: self, options: options)
    }

    @objc private func openActivePreviewFullscreen() {
        guard let ch = activePreviewChannel else { return }
        playLiveChannelFullscreen(ch)
    }

    @objc private func dismissMiniPreview() {
        MarcoHaptics.light()
        cancelMiniPreviewTimeout()
        let previousId = activePreviewChannel?.id
        miniAvEngine.stop()
        isMiniPlaying = false
        isMiniPipActive = false
        miniPreviewTimedOut = false
        activePreviewChannel = nil
        updateMiniPreviewBanner()
        updateSelectedChannelCells(previousId: previousId, currentId: nil)
    }

    private func playLiveChannelFullscreen(_ channel: LiveChannel) {
        // Stop inline preview before presenting full-screen cinema player to prevent dual audio streams.
        cancelMiniPreviewTimeout()
        miniAvEngine.stop()
        isMiniPlaying = false
        updateMiniPreviewControls()

        let hideUnreachable = store.storage.preferences().liveHideUnreachable
        let displayGroups = hideUnreachable
            ? groups.filter { $0.name != LiveChannelOrganizer.failedGroupName }
            : groups
        var flatChannels = displayGroups.flatMap(\.channels)
        if hideUnreachable {
            flatChannels = flatChannels.filter { $0.health != .unreachable }
        }
        let resolvedIndex: Int
        if let foundIdx = flatChannels.firstIndex(where: { $0.id == channel.id }) {
            resolvedIndex = foundIdx
        } else {
            flatChannels.insert(channel, at: 0)
            resolvedIndex = 0
        }

        let line = CmsLine(id: channel.id, name: channel.name, episodes: channel.episodes)
        let video = CmsVideo(
            id: channel.id,
            title: channel.name,
            poster: channel.logo,
            remarks: channel.group,
            lines: [line]
        )
        let site = AppStateStore.makeSyntheticPlaybackSite(key: "live_tv", name: "电视直播")
        let context = CinemaPlayerLaunchContext(
            video: video,
            site: site,
            lines: [line],
            initialLineIndex: 0,
            initialEpisodeIndex: 0,
            startPositionMs: 0,
            isLive: true,
            isPrivate: false,
            liveChannelName: channel.name,
            directStreamURL: nil,
            directHeaders: [:],
            demoPreviewMode: store.isSimulatorDemoMode,
            liveFlatChannels: flatChannels,
            liveChannelIndex: resolvedIndex,
            liveEpgUrls: activeEpgUrls
        )
        let player = CinemaPlayerViewController(
            context: context,
            cmsClient: store.cmsClient,
            storage: store.storage,
            danmuService: store.danmuService,
            castService: store.castService
        )
        player.modalPresentationStyle = .fullScreen
        MarcoModalPresenter.topPresenter(from: self).present(player, animated: true)
    }

    // MARK: - Standalone Live Source Management

    @objc private func addStandaloneLiveSourceTapped() {
        let alert = UIAlertController(
            title: "添加独立直播源",
            message: "支持您自有的 M3U / M3U8 / TXT 直播频道列表地址。",
            preferredStyle: .alert
        )
        alert.addTextField { $0.placeholder = "直播源名称（例如：客厅电视源）" }
        alert.addTextField {
            $0.placeholder = "https://iptv.example/live.m3u"
            $0.keyboardType = .URL
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self = self else { return }
            let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let url = alert?.textFields?.last?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !url.isEmpty else { return }
            var list = self.store.storage.standaloneLiveSources()
            list.append(StandaloneLiveSource(
                id: UUID().uuidString,
                name: name.isEmpty ? "自建直播源" : name,
                url: url,
                updatedAt: Int64(Date().timeIntervalSince1970 * 1000)
            ))
            self.store.storage.saveStandaloneLiveSources(list)
            self.store.reloadConfig()
            self.reloadSourcesAndChannels()
        })
        present(alert, animated: true)
    }

    private func openStandaloneLiveManager() {
        let manager = StandaloneLiveManagerViewController(store: store) { [weak self] in
            self?.reloadSourcesAndChannels()
        }
        let options = MarcoModalOptions(
            detents: [.medium, .large],
            preferredFormSheetSize: CGSize(width: 500, height: 580),
            wrapInNavigationController: true
        )
        MarcoModalPresenter.present(manager, from: self, options: options)
    }
}

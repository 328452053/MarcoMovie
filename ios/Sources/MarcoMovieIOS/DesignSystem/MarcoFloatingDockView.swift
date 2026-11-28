// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Floating Liquid Glass Dock (4-Tab Pill + Detached Search Circle + Scroll-Shrink Morph)

import MarcoIOSCore
import UIKit

// MARK: - Dock Long-Press Menu Actions

public enum MarcoDockMenuAction: String, Sendable {
    // Home
    case refreshHome
    case switchSource
    case switchDepot
    case scrollToTop
    // Live
    case importLive
    case manageLive
    case refreshLive
    case toggleHideUnreachable
    // Library
    case libraryFavorites
    case libraryHistory
    case libraryDownloads
    case libraryPersonal
    case libraryAdd
    // Settings
    case openConfigCenter
    case settingsSources
    case settingsNetdisk
    case settingsCloudSync
    case settingsAiLab
    // Search
    case searchAggregate
    case searchSwitchSource
    case searchClearHistory
}

// MARK: - Internal Tab Slot View

private final class MarcoDockTabSlotView: UIView, UIContextMenuInteractionDelegate {
    let section: AppSection
    let iconView = UIImageView()
    let titleLabel = UILabel()
    private let stack = UIStackView()

    var menuProvider: (() -> UIMenu?)?

    init(section: AppSection, identifier: String) {
        self.section = section
        super.init(frame: .zero)
        accessibilityIdentifier = identifier
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = section.title
        backgroundColor = .clear
        isOpaque = false

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 2
        stack.alignment = .center
        stack.isUserInteractionEnabled = false
        addSubview(stack)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconView.isUserInteractionEnabled = false

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = section.title
        titleLabel.font = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 1
        titleLabel.isUserInteractionEnabled = false

        stack.addArrangedSubview(iconView)
        stack.addArrangedSubview(titleLabel)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 2),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -2),
            iconView.widthAnchor.constraint(equalToConstant: 21),
            iconView.heightAnchor.constraint(equalToConstant: 21),
        ])

        addInteraction(UIContextMenuInteraction(delegate: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateSelected(_ selected: Bool, tint: UIColor, inactive: UIColor) {
        let color = selected ? tint : inactive
        let symbol = selected ? section.selectedSymbolName : section.symbolName
        iconView.image = MarcoSymbols.image(
            symbol,
            pointSize: 18,
            weight: selected ? .semibold : .medium,
            hierarchicalColor: color
        )
        iconView.tintColor = color
        titleLabel.textColor = color
        if selected {
            accessibilityTraits = [.button, .selected]
        } else {
            accessibilityTraits = .button
        }
    }

    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let menu = menuProvider?() else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            menu
        }
    }
}

// MARK: - Floating Liquid Glass Dock

/// iPhone floating Liquid Glass navigation dock featuring:
/// - Left 62pt capsule hosting strictly 4 tabs (`主页 / 直播 / 片库 / 设置`) with interactive spring lens
///   and continuous horizontal pan-slide scrubbing across tab boundaries.
/// - 10pt optical spacing inside `MarcoGlassContainerView(spacing: 10)`.
/// - Right detached 62x62pt circular Search glass button (`搜索`).
/// - Smooth scroll-shrink morph (`collapseProgress: 0...1`) into a compact 56x56pt bottom-right
///   circular glass Brand Logo button.
/// - Per-tab & Search `UIContextMenuInteraction` long-press menus compatible with iOS 14–26+.
public final class MarcoFloatingDockView: UIView, UIGestureRecognizerDelegate, UIContextMenuInteractionDelegate {
    public static let expandedHeight: CGFloat = 62
    public static let collapsedDiameter: CGFloat = 56
    public static let pillSpacing: CGFloat = 10

    public var onSelectTab: ((AppSection) -> Void)?
    public var onSelectSearch: (() -> Void)?
    public var onCollapsedLogoTapped: (() -> Void)?
    public var onMenuAction: ((MarcoDockMenuAction) -> Void)?

    public private(set) var selectedTab: AppSection = .home
    public var isSearchSelected: Bool = false {
        didSet {
            if oldValue != isSearchSelected {
                updateSelectionVisuals(animated: true)
            }
        }
    }

    /// Scroll-shrink morph progress (`0.0` = fully expanded dock, `1.0` = compact 56x56 bottom-right logo circle).
    public var collapseProgress: CGFloat = 0 {
        didSet {
            let clamped = min(max(collapseProgress, 0), 1)
            if clamped != collapseProgress {
                collapseProgress = clamped
                return
            }
            applyCollapseTransform()
        }
    }

    private let glassContainer = MarcoGlassContainerView(spacing: MarcoFloatingDockView.pillSpacing)
    private let expandedGroupView = UIView()
    private let tabCapsuleSurface = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let selectionLensView = UIView()
    private let tabStackView = UIStackView()
    private var tabSlots: [MarcoDockTabSlotView] = []

    private let searchCircleSurface = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let searchIconView = UIImageView()

    private let collapsedCircleSurface = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let collapsedLogoView = UIImageView()

    private var isPanScrubbing = false
    private var scrubContinuousIndex: CGFloat = 0
    private var lastScrubIndex: Int = 0

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupHierarchy()
        updateSelectionVisuals(animated: false)
        applyCollapseTransform()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: Self.expandedHeight)
    }

    private func setupHierarchy() {
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = false
        accessibilityIdentifier = "marco.dock.container"

        glassContainer.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glassContainer)

        expandedGroupView.translatesAutoresizingMaskIntoConstraints = false
        expandedGroupView.backgroundColor = .clear
        expandedGroupView.clipsToBounds = false
        glassContainer.contentView.addSubview(expandedGroupView)

        // Left 4-tab capsule
        tabCapsuleSurface.translatesAutoresizingMaskIntoConstraints = false
        tabCapsuleSurface.layer.shadowColor = UIColor.black.cgColor
        tabCapsuleSurface.layer.shadowOffset = CGSize(width: 0, height: 8)
        tabCapsuleSurface.layer.shadowRadius = 20
        expandedGroupView.addSubview(tabCapsuleSurface)

        selectionLensView.isUserInteractionEnabled = false
        selectionLensView.layer.cornerCurve = .continuous
        tabCapsuleSurface.contentView.addSubview(selectionLensView)

        tabStackView.translatesAutoresizingMaskIntoConstraints = false
        tabStackView.axis = .horizontal
        tabStackView.distribution = .fillEqually
        tabStackView.alignment = .fill
        tabCapsuleSurface.contentView.addSubview(tabStackView)

        let tabSpecs: [(AppSection, String)] = [
            (.home, "marco.dock.tab.home"),
            (.live, "marco.dock.tab.live"),
            (.library, "marco.dock.tab.library"),
            (.settings, "marco.dock.tab.settings"),
        ]
        for (section, identifier) in tabSpecs {
            let slot = MarcoDockTabSlotView(section: section, identifier: identifier)
            slot.menuProvider = { [weak self] in
                self?.makeMenu(for: section)
            }
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleTabTapped(_:)))
            slot.addGestureRecognizer(tap)
            tabSlots.append(slot)
            tabStackView.addArrangedSubview(slot)
        }

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleTabPan(_:)))
        pan.delegate = self
        tabCapsuleSurface.contentView.addGestureRecognizer(pan)

        // Right detached circular Search glass button (62x62)
        searchCircleSurface.translatesAutoresizingMaskIntoConstraints = false
        searchCircleSurface.layer.shadowColor = UIColor.black.cgColor
        searchCircleSurface.layer.shadowOffset = CGSize(width: 0, height: 8)
        searchCircleSurface.layer.shadowRadius = 20
        searchCircleSurface.isAccessibilityElement = true
        searchCircleSurface.accessibilityTraits = .button
        searchCircleSurface.accessibilityLabel = "搜索"
        searchCircleSurface.accessibilityIdentifier = "marco.dock.search"
        expandedGroupView.addSubview(searchCircleSurface)

        searchIconView.translatesAutoresizingMaskIntoConstraints = false
        searchIconView.contentMode = .scaleAspectFit
        searchIconView.isUserInteractionEnabled = false
        searchCircleSurface.contentView.addSubview(searchIconView)

        let searchTap = UITapGestureRecognizer(target: self, action: #selector(handleSearchTapped))
        searchCircleSurface.addGestureRecognizer(searchTap)
        searchCircleSurface.addInteraction(UIContextMenuInteraction(delegate: self))

        // Collapsed bottom-right 56x56 circular Brand Logo glass button
        collapsedCircleSurface.translatesAutoresizingMaskIntoConstraints = false
        collapsedCircleSurface.layer.shadowColor = UIColor.black.cgColor
        collapsedCircleSurface.layer.shadowOffset = CGSize(width: 0, height: 8)
        collapsedCircleSurface.layer.shadowRadius = 18
        collapsedCircleSurface.isAccessibilityElement = true
        collapsedCircleSurface.accessibilityTraits = .button
        collapsedCircleSurface.accessibilityLabel = "展开导航栏"
        collapsedCircleSurface.accessibilityIdentifier = "marco.dock.collapsed_logo"
        glassContainer.contentView.addSubview(collapsedCircleSurface)

        collapsedLogoView.translatesAutoresizingMaskIntoConstraints = false
        collapsedLogoView.image = UIImage(named: "BrandLogoMark")
            ?? MarcoSymbols.image("film.stack.fill", pointSize: 22, weight: .semibold, hierarchicalColor: MarcoColors.accentTint)
        collapsedLogoView.contentMode = .scaleAspectFit
        collapsedLogoView.isUserInteractionEnabled = false
        collapsedCircleSurface.contentView.addSubview(collapsedLogoView)

        let collapsedTap = UITapGestureRecognizer(target: self, action: #selector(handleCollapsedLogoTap))
        collapsedCircleSurface.addGestureRecognizer(collapsedTap)

        NSLayoutConstraint.activate([
            glassContainer.topAnchor.constraint(equalTo: topAnchor),
            glassContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
            glassContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
            glassContainer.bottomAnchor.constraint(equalTo: bottomAnchor),
            glassContainer.heightAnchor.constraint(equalToConstant: Self.expandedHeight),

            expandedGroupView.topAnchor.constraint(equalTo: glassContainer.contentView.topAnchor),
            expandedGroupView.leadingAnchor.constraint(equalTo: glassContainer.contentView.leadingAnchor),
            expandedGroupView.trailingAnchor.constraint(equalTo: glassContainer.contentView.trailingAnchor),
            expandedGroupView.bottomAnchor.constraint(equalTo: glassContainer.contentView.bottomAnchor),

            tabCapsuleSurface.topAnchor.constraint(equalTo: expandedGroupView.topAnchor),
            tabCapsuleSurface.leadingAnchor.constraint(equalTo: expandedGroupView.leadingAnchor),
            tabCapsuleSurface.bottomAnchor.constraint(equalTo: expandedGroupView.bottomAnchor),
            tabCapsuleSurface.heightAnchor.constraint(equalToConstant: Self.expandedHeight),

            tabStackView.topAnchor.constraint(equalTo: tabCapsuleSurface.contentView.topAnchor, constant: 4),
            tabStackView.bottomAnchor.constraint(equalTo: tabCapsuleSurface.contentView.bottomAnchor, constant: -4),
            tabStackView.leadingAnchor.constraint(equalTo: tabCapsuleSurface.contentView.leadingAnchor, constant: 6),
            tabStackView.trailingAnchor.constraint(equalTo: tabCapsuleSurface.contentView.trailingAnchor, constant: -6),

            searchCircleSurface.leadingAnchor.constraint(equalTo: tabCapsuleSurface.trailingAnchor, constant: Self.pillSpacing),
            searchCircleSurface.trailingAnchor.constraint(equalTo: expandedGroupView.trailingAnchor),
            searchCircleSurface.centerYAnchor.constraint(equalTo: expandedGroupView.centerYAnchor),
            searchCircleSurface.widthAnchor.constraint(equalToConstant: Self.expandedHeight),
            searchCircleSurface.heightAnchor.constraint(equalToConstant: Self.expandedHeight),

            searchIconView.centerXAnchor.constraint(equalTo: searchCircleSurface.contentView.centerXAnchor),
            searchIconView.centerYAnchor.constraint(equalTo: searchCircleSurface.contentView.centerYAnchor),
            searchIconView.widthAnchor.constraint(equalToConstant: 23),
            searchIconView.heightAnchor.constraint(equalToConstant: 23),

            collapsedCircleSurface.trailingAnchor.constraint(equalTo: glassContainer.contentView.trailingAnchor),
            collapsedCircleSurface.centerYAnchor.constraint(equalTo: glassContainer.contentView.centerYAnchor),
            collapsedCircleSurface.widthAnchor.constraint(equalToConstant: Self.collapsedDiameter),
            collapsedCircleSurface.heightAnchor.constraint(equalToConstant: Self.collapsedDiameter),

            collapsedLogoView.centerXAnchor.constraint(equalTo: collapsedCircleSurface.contentView.centerXAnchor),
            collapsedLogoView.centerYAnchor.constraint(equalTo: collapsedCircleSurface.contentView.centerYAnchor),
            collapsedLogoView.widthAnchor.constraint(equalToConstant: 32),
            collapsedLogoView.heightAnchor.constraint(equalToConstant: 32),
        ])

        applyShadowsAndPalette()
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        layoutSelectionLens(animated: false)
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            applyShadowsAndPalette()
            updateSelectionVisuals(animated: false)
        }
    }

    /// Pass touches in transparent gaps cleanly through to the scroll view underneath.
    public override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01 else { return nil }
        if collapseProgress >= 0.5 {
            let local = convert(point, to: collapsedCircleSurface)
            if collapsedCircleSurface.bounds.contains(local) {
                return collapsedCircleSurface.hitTest(local, with: event)
            }
            return nil
        }
        let tabPoint = convert(point, to: tabCapsuleSurface)
        if tabCapsuleSurface.bounds.contains(tabPoint) {
            return tabCapsuleSurface.hitTest(tabPoint, with: event)
        }
        let searchPoint = convert(point, to: searchCircleSurface)
        if searchCircleSurface.bounds.contains(searchPoint) {
            return searchCircleSurface.hitTest(searchPoint, with: event)
        }
        return nil
    }

    // MARK: - Public Controls

    public func setSelectedTab(_ section: AppSection, animated: Bool = true) {
        let resolved: AppSection = AppSection.compactTabs.contains(section) ? section : .home
        selectedTab = resolved
        isSearchSelected = (section == .search)
        if let idx = AppSection.compactTabs.firstIndex(of: resolved) {
            scrubContinuousIndex = CGFloat(idx)
            lastScrubIndex = idx
        }
        updateSelectionVisuals(animated: animated)
    }

    public func setCollapseProgress(_ progress: CGFloat, animated: Bool) {
        let clamped = min(max(progress, 0), 1)
        if !animated || UIAccessibility.isReduceMotionEnabled {
            collapseProgress = clamped
            return
        }
        UIView.animate(
            withDuration: 0.34,
            delay: 0,
            usingSpringWithDamping: 0.84,
            initialSpringVelocity: 0.2,
            options: [.allowUserInteraction, .beginFromCurrentState]
        ) {
            self.collapseProgress = clamped
        }
    }

    // MARK: - Selection Lens & Collapse Transforms

    private func applyShadowsAndPalette() {
        let isDark = traitCollection.userInterfaceStyle == .dark
        let shadowOpacity: Float = isDark ? 0.42 : 0.14
        tabCapsuleSurface.layer.shadowOpacity = shadowOpacity
        searchCircleSurface.layer.shadowOpacity = shadowOpacity
        collapsedCircleSurface.layer.shadowOpacity = shadowOpacity

        selectionLensView.backgroundColor = isDark
            ? UIColor.white.withAlphaComponent(0.14)
            : UIColor.black.withAlphaComponent(0.08)
    }

    private func updateSelectionVisuals(animated: Bool) {
        let activeTint = MarcoColors.accentTint
        let inactiveTint = MarcoColors.secondaryText
        let activeIndex = isPanScrubbing
            ? lastScrubIndex
            : (AppSection.compactTabs.firstIndex(of: selectedTab) ?? 0)

        for (idx, slot) in tabSlots.enumerated() {
            let isSelected = !isSearchSelected && idx == activeIndex
            slot.updateSelected(isSelected, tint: activeTint, inactive: inactiveTint)
        }

        let searchColor = isSearchSelected ? activeTint : MarcoColors.primaryText
        searchIconView.image = MarcoSymbols.image(
            "magnifyingglass",
            pointSize: 20,
            weight: isSearchSelected ? .bold : .semibold,
            hierarchicalColor: searchColor
        )
        searchIconView.tintColor = searchColor
        searchCircleSurface.accessibilityTraits = isSearchSelected ? [.button, .selected] : .button

        selectionLensView.alpha = isSearchSelected ? 0.0 : 1.0
        layoutSelectionLens(animated: animated)
    }

    private func layoutSelectionLens(animated: Bool) {
        let containerBounds = tabStackView.frame
        guard containerBounds.width > 0, !tabSlots.isEmpty else { return }
        let slotWidth = containerBounds.width / CGFloat(tabSlots.count)
        let targetIndex: CGFloat
        if isPanScrubbing {
            targetIndex = min(max(scrubContinuousIndex, 0), CGFloat(tabSlots.count - 1))
        } else {
            targetIndex = CGFloat(AppSection.compactTabs.firstIndex(of: selectedTab) ?? 0)
        }

        let insetX: CGFloat = 2
        let targetFrame = CGRect(
            x: containerBounds.minX + targetIndex * slotWidth + insetX,
            y: containerBounds.minY,
            width: max(slotWidth - insetX * 2, 32),
            height: containerBounds.height
        )

        let applyFrame = {
            self.selectionLensView.frame = targetFrame
            self.selectionLensView.layer.cornerRadius = targetFrame.height * 0.5
            self.selectionLensView.transform = self.isPanScrubbing
                ? CGAffineTransform(scaleX: 1.04, y: 1.04)
                : .identity
        }

        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.34,
                delay: 0,
                usingSpringWithDamping: 0.78,
                initialSpringVelocity: 0.35,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: applyFrame
            )
        } else {
            applyFrame()
        }
    }

    private func applyCollapseTransform() {
        let p = collapseProgress
        let expandedAlpha = max(0, min(1, 1.0 - p * 1.45))
        let expandedScale = 1.0 - 0.14 * p
        let shiftX = 24.0 * p

        expandedGroupView.alpha = expandedAlpha
        expandedGroupView.transform = CGAffineTransform(translationX: shiftX, y: 0)
            .scaledBy(x: expandedScale, y: expandedScale)
        expandedGroupView.isUserInteractionEnabled = (p < 0.5)

        let collapsedAlpha = max(0, min(1, (p - 0.25) / 0.75))
        let collapsedScale = 0.72 + 0.28 * p
        collapsedCircleSurface.alpha = collapsedAlpha
        collapsedCircleSurface.transform = CGAffineTransform(scaleX: collapsedScale, y: collapsedScale)
        collapsedCircleSurface.isUserInteractionEnabled = (p >= 0.5)
    }

    // MARK: - Gestures (Tap & Continuous Pan-Slide Scrubbing)

    @objc private func handleTabTapped(_ gesture: UITapGestureRecognizer) {
        guard let slot = gesture.view as? MarcoDockTabSlotView else { return }
        MarcoHaptics.selection()
        MarcoSymbols.bounce(slot.iconView)
        setSelectedTab(slot.section, animated: true)
        onSelectTab?(slot.section)
    }

    @objc private func handleTabPan(_ gesture: UIPanGestureRecognizer) {
        let trackBounds = tabStackView.bounds
        guard trackBounds.width > 0, !tabSlots.isEmpty else { return }
        let slotWidth = trackBounds.width / CGFloat(tabSlots.count)
        let loc = gesture.location(in: tabStackView)
        let rawContinuous = (loc.x / slotWidth) - 0.5
        let clampedContinuous = min(max(rawContinuous, 0), CGFloat(tabSlots.count - 1))
        let nearestIdx = min(max(Int(round(clampedContinuous)), 0), tabSlots.count - 1)

        switch gesture.state {
        case .began:
            isPanScrubbing = true
            isSearchSelected = false
            scrubContinuousIndex = clampedContinuous
            lastScrubIndex = nearestIdx
            MarcoHaptics.light()
            updateSelectionVisuals(animated: true)
        case .changed:
            scrubContinuousIndex = clampedContinuous
            if nearestIdx != lastScrubIndex {
                lastScrubIndex = nearestIdx
                MarcoHaptics.selection()
            }
            updateSelectionVisuals(animated: false)
        case .ended, .cancelled, .failed:
            isPanScrubbing = false
            let finalSection = tabSlots[nearestIdx].section
            setSelectedTab(finalSection, animated: true)
            onSelectTab?(finalSection)
        default:
            break
        }
    }

    @objc private func handleSearchTapped() {
        MarcoHaptics.selection()
        MarcoSymbols.bounce(searchIconView)
        isSearchSelected = true
        onSelectSearch?()
    }

    @objc private func handleCollapsedLogoTap() {
        MarcoHaptics.light()
        onCollapsedLogoTapped?()
    }

    public override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if let pan = gestureRecognizer as? UIPanGestureRecognizer {
            let velocity = pan.velocity(in: tabCapsuleSurface)
            return abs(velocity.x) > abs(velocity.y)
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    // MARK: - Search Long-Press Menu (`UIContextMenuInteractionDelegate`)

    public func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard interaction.view === searchCircleSurface else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            self?.makeSearchMenu()
        }
    }

    // MARK: - Exact Per-Tab Long-Press Menus

    private func makeMenu(for section: AppSection) -> UIMenu? {
        let store = AppStateStore.shared
        switch section {
        case .home:
            let refresh = UIAction(
                title: "刷新首页",
                image: UIImage(systemName: "arrow.clockwise")
            ) { [weak self] _ in self?.onMenuAction?(.refreshHome) }
            let switchSource = UIAction(
                title: "切换片源",
                image: UIImage(systemName: "arrow.triangle.2.circlepath")
            ) { [weak self] _ in self?.onMenuAction?(.switchSource) }
            let switchDepot = UIAction(
                title: "切换子仓库",
                image: UIImage(systemName: "folder.badge.gearshape")
            ) { [weak self] _ in self?.onMenuAction?(.switchDepot) }
            let top = UIAction(
                title: "回到顶部",
                image: UIImage(systemName: "arrow.up.to.line")
            ) { [weak self] _ in self?.onMenuAction?(.scrollToTop) }
            return UIMenu(title: "主页", children: [refresh, switchSource, switchDepot, top])

        case .live:
            let hideUnreachable = store.storage.preferences().liveHideUnreachable
            let importLive = UIAction(
                title: "导入直播源",
                image: UIImage(systemName: "plus.circle")
            ) { [weak self] _ in self?.onMenuAction?(.importLive) }
            let manageLive = UIAction(
                title: "管理直播源",
                image: UIImage(systemName: "antenna.radiowaves.left.and.right")
            ) { [weak self] _ in self?.onMenuAction?(.manageLive) }
            let refreshLive = UIAction(
                title: "刷新频道",
                image: UIImage(systemName: "arrow.clockwise")
            ) { [weak self] _ in self?.onMenuAction?(.refreshLive) }
            let toggleUnreachable = UIAction(
                title: hideUnreachable ? "显示失效频道" : "隐藏失效频道",
                image: UIImage(systemName: hideUnreachable ? "eye.fill" : "eye.slash"),
                state: hideUnreachable ? .on : .off
            ) { [weak self] _ in self?.onMenuAction?(.toggleHideUnreachable) }
            return UIMenu(title: "电视直播", children: [importLive, manageLive, refreshLive, toggleUnreachable])

        case .library:
            let fav = UIAction(
                title: "收藏片单",
                image: UIImage(systemName: "heart.fill")
            ) { [weak self] _ in self?.onMenuAction?(.libraryFavorites) }
            let hist = UIAction(
                title: "观看历史",
                image: UIImage(systemName: "clock.fill")
            ) { [weak self] _ in self?.onMenuAction?(.libraryHistory) }
            let dl = UIAction(
                title: "离线下载",
                image: UIImage(systemName: "arrow.down.circle.fill")
            ) { [weak self] _ in self?.onMenuAction?(.libraryDownloads) }
            let personal = UIAction(
                title: "个人资源库",
                image: UIImage(systemName: "folder.fill")
            ) { [weak self] _ in self?.onMenuAction?(.libraryPersonal) }
            let addLib = UIAction(
                title: "+ 添加资源库",
                image: UIImage(systemName: "plus.circle")
            ) { [weak self] _ in self?.onMenuAction?(.libraryAdd) }
            let primaryGroup = UIMenu(title: "", options: .displayInline, children: [fav, hist, dl, personal])
            return UIMenu(title: "我的片库", children: [primaryGroup, addLib])

        case .settings:
            let configCenter = UIAction(
                title: "配置中心",
                image: UIImage(systemName: "slider.horizontal.3")
            ) { [weak self] _ in self?.onMenuAction?(.openConfigCenter) }
            let sources = UIAction(
                title: "片源与订阅管理",
                image: UIImage(systemName: "globe")
            ) { [weak self] _ in self?.onMenuAction?(.settingsSources) }
            let netdisk = UIAction(
                title: "网盘账号",
                image: UIImage(systemName: "cloud.fill")
            ) { [weak self] _ in self?.onMenuAction?(.settingsNetdisk) }
            let cloudSync = UIAction(
                title: "云同步与快传",
                image: UIImage(systemName: "icloud.and.arrow.up")
            ) { [weak self] _ in self?.onMenuAction?(.settingsCloudSync) }
            let aiLab = UIAction(
                title: "AI 观影实验室",
                image: UIImage(systemName: "sparkles")
            ) { [weak self] _ in self?.onMenuAction?(.settingsAiLab) }
            return UIMenu(title: "设置", children: [configCenter, sources, netdisk, cloudSync, aiLab])

        case .search, .discover:
            return nil
        }
    }

    private func makeSearchMenu() -> UIMenu {
        let aggregate = UIAction(
            title: "聚合搜索",
            image: UIImage(systemName: "magnifyingglass")
        ) { [weak self] _ in self?.onMenuAction?(.searchAggregate) }
        let switchSource = UIAction(
            title: "切换片源",
            image: UIImage(systemName: "arrow.triangle.2.circlepath")
        ) { [weak self] _ in self?.onMenuAction?(.searchSwitchSource) }
        let clearHistory = UIAction(
            title: "清空搜索历史",
            image: UIImage(systemName: "trash"),
            attributes: .destructive
        ) { [weak self] _ in self?.onMenuAction?(.searchClearHistory) }
        return UIMenu(title: "搜索", children: [aggregate, switchSource, clearHistory])
    }
}

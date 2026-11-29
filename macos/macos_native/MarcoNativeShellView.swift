// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

// MARK: - Spatial Cinema Design Tokens & Window Drag Helper

enum MarcoCinemaMetrics {
  static let topBarHeight: CGFloat = 64
  static let topBarClearance: CGFloat = 78
  static let horizontalGutter: CGFloat = 36
  static let posterCornerRadius: CGFloat = 14
}

private final class MarcoMovableHostNSView: NSView {
  override var mouseDownCanMoveWindow: Bool { true }

  override func mouseDown(with event: NSEvent) {
    if event.clickCount == 2 {
      window?.performZoom(nil)
      return
    }
    window?.performDrag(with: event)
  }
}

@MainActor
struct MarcoWindowDragRegion: NSViewRepresentable {
  func makeNSView(context: Context) -> NSView {
    let view = MarcoMovableHostNSView()
    view.wantsLayer = false
    return view
  }

  func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: - Root Native macOS Spatial Cinema Shell (Sidebar-Less, Full-Bleed)

@MainActor
struct MarcoNativeRootView: View {
  @ObservedObject var store: MarcoAppStore
  @Environment(\.colorScheme) private var colorScheme
  @State private var isWindowFullScreen = false
  @State private var lastSpaceSection: MarcoSidebarSection = .favorites

  private var isImmersiveStageActive: Bool {
    if store.presentedDetailTarget != nil { return true }
    if store.selectedSection == .discover && !store.sites.isEmpty && store.settings.showHeroBanner {
      return true
    }
    return false
  }

  var body: some View {
    ZStack(alignment: .top) {
      MarcoCinemaCanvasBackground(ambientColor: store.ambientGlowColor)
        .ignoresSafeArea()

      Group {
        if let detailTarget = store.presentedDetailTarget {
          MarcoDetailView(store: store, target: detailTarget)
            .id(detailTarget.id)
            .transition(.opacity.combined(with: .scale(scale: 0.992)))
        } else {
          activeSectionContent
            .transition(.opacity)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .ignoresSafeArea(.container, edges: .top)

      if store.activePlaybackRequest == nil {
        MarcoCinemaTopBar(
          store: store,
          isFullScreen: isWindowFullScreen,
          overImmersiveHero: isImmersiveStageActive,
          lastSpaceSection: $lastSpaceSection
        )
        .zIndex(50)
      }

      if let playReq = store.activePlaybackRequest {
        MarcoNativePlayerView(store: store, request: playReq)
          .id(playReq.id)
          .transition(.opacity)
          .zIndex(120)
          .ignoresSafeArea()
      }

      if let toast = store.toastMessage {
        VStack {
          Spacer()
          MarcoToastCapsuleView(message: toast, isError: store.toastIsError)
            .padding(.bottom, 28)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .zIndex(220)
        .allowsHitTesting(false)
      }

      hiddenKeyboardShortcutButtons
    }
    .animation(.spring(response: 0.34, dampingFraction: 0.84), value: store.presentedDetailTarget)
    .animation(.easeInOut(duration: 0.20), value: store.selectedSection)
    .animation(.easeInOut(duration: 0.22), value: store.toastMessage)
    .modifier(MarcoRootSheetsModifier(store: store))
    .onChange(of: store.selectedSection) { _, next in
      if MarcoSidebarSection.librarySections.contains(next) {
        lastSpaceSection = next
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { _ in
      isWindowFullScreen = true
    }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { _ in
      isWindowFullScreen = false
    }
    .task {
      isWindowFullScreen = store.mainWindow?.styleMask.contains(.fullScreen) ?? false
      if !store.isBootstrapped {
        await store.bootstrap()
      }
    }
  }

  @ViewBuilder
  private var activeSectionContent: some View {
    switch store.selectedSection {
    case .discover:
      MarcoDiscoverView(store: store)
    case .categories:
      MarcoCategoriesView(store: store)
    case .live:
      MarcoLiveView(store: store)
    case .search:
      MarcoSearchView(store: store)
    case .favorites, .history, .downloads, .netdisk:
      MarcoSpaceHubContainerView(store: store)
    }
  }

  private var hiddenKeyboardShortcutButtons: some View {
    HStack(spacing: 0) {
      ForEach(MarcoSidebarSection.allCases) { section in
        Button("") {
          store.presentedDetailTarget = nil
          store.selectedSection = section
        }
        .keyboardShortcut(section.shortcutKey, modifiers: [.command])
      }
      if store.presentedDetailTarget != nil && store.activePlaybackRequest == nil {
        Button("") {
          store.presentedDetailTarget = nil
        }
        .keyboardShortcut("[", modifiers: [.command])
      }
    }
    .frame(width: 0, height: 0)
    .opacity(0)
    .allowsHitTesting(false)
  }
}

// MARK: - Poster-Adaptive Ambient Cinema Canvas Background (Persistent Hover Memory)

@MainActor
struct MarcoCinemaCanvasBackground: View {
  let ambientColor: Color
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    ZStack {
      if colorScheme == .dark {
        LinearGradient(
          colors: [
            Color(red: 0.036, green: 0.041, blue: 0.062),
            Color(red: 0.046, green: 0.054, blue: 0.080),
            Color(red: 0.030, green: 0.034, blue: 0.052),
          ],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )

        RadialGradient(
          colors: [
            ambientColor.opacity(0.34),
            ambientColor.opacity(0.14),
            Color.clear,
          ],
          center: UnitPoint(x: 0.50, y: 0.08),
          startRadius: 20,
          endRadius: 880
        )

        RadialGradient(
          colors: [
            ambientColor.opacity(0.20),
            ambientColor.opacity(0.06),
            Color.clear,
          ],
          center: UnitPoint(x: 0.85, y: 0.72),
          startRadius: 30,
          endRadius: 640
        )

        LinearGradient(
          colors: [
            ambientColor.opacity(0.10),
            Color.clear,
            ambientColor.opacity(0.08),
          ],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )
      } else {
        LinearGradient(
          colors: [
            Color(red: 0.956, green: 0.964, blue: 0.982),
            Color(red: 0.928, green: 0.938, blue: 0.964),
          ],
          startPoint: .top,
          endPoint: .bottom
        )

        RadialGradient(
          colors: [
            ambientColor.opacity(0.22),
            ambientColor.opacity(0.08),
            Color.clear,
          ],
          center: UnitPoint(x: 0.50, y: 0.08),
          startRadius: 30,
          endRadius: 820
        )

        RadialGradient(
          colors: [
            ambientColor.opacity(0.14),
            Color.clear,
          ],
          center: UnitPoint(x: 0.82, y: 0.75),
          startRadius: 20,
          endRadius: 580
        )
      }
    }
    .animation(.easeInOut(duration: 0.65), value: ambientColor)
  }
}

// MARK: - Floating Spatial Glass Top Bar (True Centered Pill Dock + Immersive Official Brand Logo)

private enum MarcoPrimaryTopTab: String, CaseIterable, Identifiable {
  case discover
  case categories
  case live
  case search
  case space

  var id: String { rawValue }

  var title: String {
    switch self {
    case .discover: return "探索"
    case .categories: return "片库"
    case .live: return "直播"
    case .search: return "搜索"
    case .space: return "空间"
    }
  }

  var symbol: String {
    switch self {
    case .discover: return "sparkles.tv"
    case .categories: return "square.grid.2x2"
    case .live: return "dot.radiowaves.left.and.right"
    case .search: return "magnifyingglass"
    case .space: return "rectangle.stack"
    }
  }
}

@MainActor
struct MarcoCinemaTopBar: View {
  @ObservedObject var store: MarcoAppStore
  let isFullScreen: Bool
  let overImmersiveHero: Bool
  @Binding var lastSpaceSection: MarcoSidebarSection

  @Environment(\.colorScheme) private var colorScheme
  @Namespace private var topTabNamespace
  @State private var logoTapCount = 0
  @State private var lastLogoTapDate: Date = .distantPast
  @State private var backHovered = false
  @State private var showSitePopover = false
  @State private var showDepotPopover = false
  @State private var showQuickAddPopover = false

  private var activeTopTab: MarcoPrimaryTopTab {
    switch store.selectedSection {
    case .discover: return .discover
    case .categories: return .categories
    case .live: return .live
    case .search: return .search
    case .favorites, .history, .downloads, .netdisk: return .space
    }
  }

  private var activeDownloadCount: Int {
    store.downloads.filter { $0.isActive }.count
  }

  private var isAnyNetdiskLoggedIn: Bool {
    store.netdiskStatus.contains(where: \.loggedIn)
  }

  private var useLightInk: Bool {
    overImmersiveHero || colorScheme == .dark
  }

  var body: some View {
    ZStack(alignment: .top) {
      // Seamless progressive atmospheric scrim — zero hard divider lines
      LinearGradient(
        colors: topScrimColors,
        startPoint: .top,
        endPoint: .bottom
      )
      .frame(height: 86)
      .allowsHitTesting(false)

      MarcoWindowDragRegion()
        .frame(height: MarcoCinemaMetrics.topBarHeight)

      // ZStack pins centerNavigationPillDock to exact mathematical window center
      ZStack {
        HStack(spacing: 12) {
          leadingCluster
          Spacer(minLength: 12)
          trailingControlCluster
        }

        centerNavigationPillDock
      }
      .padding(.leading, isFullScreen ? 26 : 84)
      .padding(.trailing, 24)
      .padding(.top, isFullScreen ? 12 : 10)
      .padding(.bottom, 10)
    }
    .ignoresSafeArea(.container, edges: .top)
  }

  private var topScrimColors: [Color] {
    if overImmersiveHero {
      return [
        Color.black.opacity(0.62),
        Color.black.opacity(0.28),
        Color.clear,
      ]
    }
    if colorScheme == .dark {
      return [
        Color(red: 0.035, green: 0.040, blue: 0.060).opacity(0.90),
        Color(red: 0.035, green: 0.040, blue: 0.060).opacity(0.50),
        Color.clear,
      ]
    }
    return [
      Color.white.opacity(0.88),
      Color.white.opacity(0.52),
      Color.clear,
    ]
  }

  private var leadingCluster: some View {
    HStack(spacing: 10) {
      if store.presentedDetailTarget != nil {
        Button {
          store.presentedDetailTarget = nil
        } label: {
          HStack(spacing: 5) {
            Image(systemName: "chevron.left")
              .font(.system(size: 11.5, weight: .bold))
            Text("返回")
              .font(.system(size: 12.5, weight: .semibold))
          }
          .foregroundStyle(useLightInk ? Color.white : Color.primary)
          .padding(.horizontal, 12)
          .frame(height: 32)
          .background(.ultraThinMaterial, in: Capsule())
          .overlay(
            Capsule()
              .strokeBorder(
                Color.white.opacity(backHovered ? 0.36 : 0.16),
                lineWidth: 0.85
              )
          )
          .scaleEffect(backHovered ? 1.03 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { backHovered = $0 }
        .animation(.spring(response: 0.22, dampingFraction: 0.80), value: backHovered)
        .help("返回上一页 (⌘[)")
      }

      // Immersive non-button official brand mark + full "Marco Movie" typography
      // ONLY triggers Privacy Space on 5 rapid taps — no button capsule or click navigation
      MarcoImmersiveBrandWordmark(useLightInk: useLightInk, overHero: overImmersiveHero)
        .contentShape(Rectangle())
        .onTapGesture {
          handleSecretBrandTap()
        }

      if store.privacyStatus.unlocked {
        Button {
          Task { await store.lockPrivacySpace() }
        } label: {
          HStack(spacing: 5) {
            Image(systemName: "lock.open.fill")
              .font(.system(size: 10, weight: .semibold))
            Text("隐私空间 · 锁定")
              .font(.system(size: 11, weight: .semibold))
          }
          .foregroundStyle(Color(red: 0.86, green: 0.72, blue: 1.0))
          .padding(.horizontal, 10)
          .frame(height: 28)
          .background(Color.purple.opacity(0.24), in: Capsule())
          .overlay(
            Capsule()
              .strokeBorder(Color.purple.opacity(0.55), lineWidth: 0.9)
          )
        }
        .buttonStyle(.plain)
        .help("立即锁定并退出隐私空间")
      }
    }
  }

  private var centerNavigationPillDock: some View {
    HStack(spacing: 3) {
      ForEach(MarcoPrimaryTopTab.allCases) { tab in
        let isSelected = (activeTopTab == tab && store.presentedDetailTarget == nil)
        Button {
          selectTopTab(tab)
        } label: {
          HStack(spacing: 6) {
            Image(systemName: tab.symbol)
              .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
            Text(tab.title)
              .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
            if tab == .space && activeDownloadCount > 0 {
              Text("\(activeDownloadCount)")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Color.cyan.opacity(0.88), in: Capsule())
            }
          }
          .foregroundStyle(tabLabelColor(isSelected: isSelected))
          .padding(.horizontal, 14)
          .frame(height: 30)
          .background {
            if isSelected {
              Capsule()
                .fill(
                  useLightInk
                    ? Color.white.opacity(0.20)
                    : Color.black.opacity(0.10)
                )
                .overlay(
                  Capsule()
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8)
                )
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                .matchedGeometryEffect(id: "marcoActiveTopPill", in: topTabNamespace)
            }
          }
          .contentShape(Capsule())
        }
        .buttonStyle(.plain)
      }
    }
    .padding(4)
    .background(.ultraThinMaterial, in: Capsule())
    .overlay(
      Capsule()
        .strokeBorder(
          LinearGradient(
            colors: [
              Color.white.opacity(0.24),
              Color.white.opacity(0.08),
            ],
            startPoint: .top,
            endPoint: .bottom
          ),
          lineWidth: 0.9
        )
    )
    .shadow(color: .black.opacity(0.22), radius: 14, y: 6)
  }

  private func tabLabelColor(isSelected: Bool) -> Color {
    if useLightInk {
      return isSelected ? .white : Color.white.opacity(0.72)
    }
    return isSelected ? .primary : .secondary
  }

  private func selectTopTab(_ tab: MarcoPrimaryTopTab) {
    withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
      store.presentedDetailTarget = nil
      switch tab {
      case .discover:
        store.selectedSection = .discover
      case .categories:
        store.selectedSection = .categories
      case .live:
        store.selectedSection = .live
      case .search:
        store.selectedSection = .search
      case .space:
        store.selectedSection = MarcoSidebarSection.librarySections.contains(lastSpaceSection)
          ? lastSpaceSection
          : .favorites
      }
    }
  }

  private var trailingControlCluster: some View {
    HStack(spacing: 7) {
      if !store.depots.isEmpty {
        depotPopoverButton
      }

      sitePopoverButton

      MarcoTopBarIconOrb(
        symbol: isAnyNetdiskLoggedIn ? "icloud.fill" : "icloud",
        badgeColor: isAnyNetdiskLoggedIn ? .green : nil,
        brightForeground: useLightInk,
        tooltip: "4K 网盘授权中心"
      ) {
        store.openNetdiskCenter()
      }

      Button {
        showQuickAddPopover.toggle()
      } label: {
        MarcoTopBarIconOrbLabel(
          symbol: "plus",
          badgeColor: nil,
          brightForeground: useLightInk,
          isHovered: showQuickAddPopover
        )
      }
      .buttonStyle(.plain)
      .help("添加片源 / 多仓 / Emby")
      .popover(isPresented: $showQuickAddPopover, arrowEdge: .bottom) {
        MarcoQuickAddPopover(store: store) {
          showQuickAddPopover = false
        }
      }

      MarcoTopBarIconOrb(
        symbol: "arrow.clockwise",
        badgeColor: nil,
        brightForeground: useLightInk,
        tooltip: "刷新当前视图 (⌘R)"
      ) {
        MarcoMenuActionTarget.shared.refreshCurrentPage(nil)
      }

      MarcoTopBarIconOrb(
        symbol: "gearshape",
        badgeColor: nil,
        brightForeground: useLightInk,
        tooltip: "偏好设置 (⌘,)"
      ) {
        MarcoPreferencesWindowController.shared.show(store: store, pane: .general)
      }
    }
  }

  private var depotPopoverButton: some View {
    Button {
      showDepotPopover.toggle()
    } label: {
      HStack(spacing: 5) {
        if store.isSwitchingDepot {
          ProgressView()
            .controlSize(.mini)
            .scaleEffect(0.72)
        } else {
          Image(systemName: "shippingbox.fill")
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(Color.cyan)
        }
        Text(store.activeDepotName.isEmpty ? "多仓" : store.activeDepotName)
          .font(.system(size: 11.5, weight: .medium))
          .foregroundStyle(useLightInk ? Color.white.opacity(0.92) : Color.primary)
          .lineLimit(1)
          .frame(maxWidth: 88, alignment: .leading)
        Image(systemName: "chevron.down")
          .font(.system(size: 8.5, weight: .bold))
          .foregroundStyle(useLightInk ? Color.white.opacity(0.55) : Color.secondary)
      }
      .padding(.horizontal, 11)
      .frame(height: 32)
      .background(.ultraThinMaterial, in: Capsule())
      .overlay(
        Capsule()
          .strokeBorder(
            Color.white.opacity(showDepotPopover ? 0.38 : 0.16),
            lineWidth: 0.85
          )
      )
    }
    .buttonStyle(.plain)
    .disabled(store.isSwitchingDepot)
    .help("切换多仓子仓库或批量合并线路")
    .popover(isPresented: $showDepotPopover, arrowEdge: .bottom) {
      MarcoDepotPickerPopover(store: store) {
        showDepotPopover = false
      }
    }
  }

  private var sitePopoverButton: some View {
    Button {
      showSitePopover.toggle()
    } label: {
      HStack(spacing: 6) {
        Circle()
          .fill(
            store.activeSite == nil
              ? Color.gray.opacity(0.6)
              : (store.activeSite?.supported == true ? Color.green : Color.orange)
          )
          .frame(width: 6.5, height: 6.5)
        Text(store.activeSite?.name ?? "选择片源")
          .font(.system(size: 11.5, weight: .medium))
          .foregroundStyle(useLightInk ? Color.white.opacity(0.92) : Color.primary)
          .lineLimit(1)
          .frame(maxWidth: 108, alignment: .leading)
        Image(systemName: "chevron.down")
          .font(.system(size: 8.5, weight: .bold))
          .foregroundStyle(useLightInk ? Color.white.opacity(0.55) : Color.secondary)
      }
      .padding(.horizontal, 11)
      .frame(height: 32)
      .background(.ultraThinMaterial, in: Capsule())
      .overlay(
        Capsule()
          .strokeBorder(
            Color.white.opacity(showSitePopover ? 0.38 : 0.16),
            lineWidth: 0.85
          )
      )
    }
    .buttonStyle(.plain)
    .help("切换当前浏览片源与线路")
    .popover(isPresented: $showSitePopover, arrowEdge: .bottom) {
      MarcoSourcePickerPopover(store: store) {
        showSitePopover = false
      }
    }
  }

  private func handleSecretBrandTap() {
    let now = Date()
    if now.timeIntervalSince(lastLogoTapDate) > 1.8 {
      logoTapCount = 1
    } else {
      logoTapCount += 1
    }
    lastLogoTapDate = now
    if logoTapCount >= 5 {
      logoTapCount = 0
      if store.privacyStatus.unlocked {
        Task { await store.lockPrivacySpace() }
      } else {
        store.showPrivacyPinSheet = true
      }
    }
  }
}

// MARK: - Modern macOS Spatial Glass Source Switcher Popover

@MainActor
struct MarcoSourcePickerPopover: View {
  @ObservedObject var store: MarcoAppStore
  let onDismiss: () -> Void

  @State private var query = ""
  @State private var filterTab = "all"

  private var filteredSites: [MarcoSite] {
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return store.sites.filter { site in
      let matchesTab: Bool
      switch filterTab {
      case "ok":
        matchesTab = site.supported
      case "script":
        matchesTab = site.isPython || site.isDrpy || site.isCatPaw || site.type == 3
      case "emby":
        matchesTab = site.isEmby
      default:
        matchesTab = true
      }
      guard matchesTab else { return false }
      guard !q.isEmpty else { return true }
      return site.name.lowercased().contains(q)
        || site.group.lowercased().contains(q)
        || site.key.lowercased().contains(q)
    }
  }

  private var groupedSites: [(group: String, items: [MarcoSite])] {
    var order: [String] = []
    var dict: [String: [MarcoSite]] = [:]
    for site in filteredSites {
      let g = site.group.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "默认分组" : site.group
      if dict[g] == nil {
        order.append(g)
        dict[g] = []
      }
      dict[g]?.append(site)
    }
    return order.map { ($0, dict[$0] ?? []) }
  }

  var body: some View {
    VStack(spacing: 0) {
      // Header + Search + Filter Pills
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          VStack(alignment: .leading, spacing: 2) {
            Text("切换浏览片源")
              .font(.system(size: 15, weight: .bold))
            Text("共 \(store.sites.count) 条片源线路 · 当前：\(store.activeSite?.name ?? "未选择")")
              .font(.system(size: 11.5))
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
          Spacer()
          Text("\(filteredSites.count) 项")
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.08), in: Capsule())
        }

        HStack(spacing: 8) {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
          TextField("搜索片源名称或分组…", text: $query)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
          if !query.isEmpty {
            Button {
              query = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8)
        )

        HStack(spacing: 6) {
          ForEach(
            [
              ("all", "全部"),
              ("ok", "正常可用"),
              ("script", "Py / 脚本"),
              ("emby", "Emby"),
            ],
            id: \.0
          ) { id, label in
            let selected = filterTab == id
            Button {
              withAnimation(.easeInOut(duration: 0.16)) {
                filterTab = id
              }
            } label: {
              Text(label)
                .font(.system(size: 12, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? Color.white : Color.primary.opacity(0.80))
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(
                  selected ? Color.accentColor : Color.primary.opacity(0.07),
                  in: Capsule()
                )
            }
            .buttonStyle(.plain)
          }
          Spacer()
        }
      }
      .padding(16)

      Divider().opacity(0.5)

      if filteredSites.isEmpty {
        VStack(spacing: 10) {
          Spacer()
          Image(systemName: "sparkle.magnifyingglass")
            .font(.system(size: 26, weight: .light))
            .foregroundStyle(.secondary)
          Text(store.sites.isEmpty ? "尚未添加任何片源" : "未找到匹配的片源")
            .font(.system(size: 13.5, weight: .medium))
            .foregroundStyle(.secondary)
          Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView(.vertical, showsIndicators: true) {
          LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(groupedSites, id: \.group) { section in
              VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                  Text(section.group)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(.secondary)
                  Text("\(section.items.count)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 2)

                LazyVGrid(
                  columns: [
                    GridItem(.flexible(), spacing: 8),
                    GridItem(.flexible(), spacing: 8),
                  ],
                  spacing: 8
                ) {
                  ForEach(section.items) { site in
                    MarcoSourcePickerTile(
                      site: site,
                      isSelected: site.key == store.selectedSiteKey
                    ) {
                      onDismiss()
                      Task { await store.selectSite(site.key) }
                    }
                  }
                }
              }
            }
          }
          .padding(14)
        }
      }

      Divider().opacity(0.5)

      HStack(spacing: 8) {
        Button {
          onDismiss()
          store.showSubscriptionManagerSheet = true
        } label: {
          Label("管理订阅", systemImage: "slider.horizontal.3")
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Color.primary.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)

        Button {
          onDismiss()
          store.showImportConfigSheet = true
        } label: {
          Label("导入源 / 多仓", systemImage: "plus.circle")
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Color.primary.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)

        Spacer()

        Button {
          onDismiss()
          store.showEmbyConnectSheet = true
        } label: {
          Label("连接 Emby", systemImage: "server.rack")
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Color.primary.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 10)
    }
    .frame(width: 500, height: 520)
  }
}

@MainActor
private struct MarcoSourcePickerTile: View {
  let site: MarcoSite
  let isSelected: Bool
  let action: () -> Void

  @State private var isHovered = false

  private var kindTag: String? {
    if site.isEmby { return "Emby" }
    if site.isPython { return "Py" }
    if site.isDrpy { return "DRPY" }
    if site.isCatPaw { return "CatPaw" }
    if !site.supported { return "受限" }
    return nil
  }

  var body: some View {
    Button(action: action) {
      HStack(spacing: 8) {
        Circle()
          .fill(site.supported ? Color.green : Color.orange)
          .frame(width: 7, height: 7)

        Text(site.name)
          .font(.system(size: 13.5, weight: isSelected ? .bold : .medium))
          .foregroundStyle(isSelected ? Color.white : Color.primary)
          .lineLimit(1)

        Spacer(minLength: 4)

        if let tag = kindTag {
          Text(tag)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(isSelected ? Color.white.opacity(0.92) : (site.supported ? Color.secondary : Color.orange))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
              isSelected ? Color.white.opacity(0.20) : Color.primary.opacity(0.07),
              in: Capsule()
            )
        }

        if isSelected {
          Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.white)
        }
      }
      .padding(.horizontal, 12)
      .frame(height: 40)
      .background(
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .fill(
            isSelected
              ? Color.accentColor
              : Color.primary.opacity(isHovered ? 0.11 : 0.055)
          )
      )
      .overlay(
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .strokeBorder(
            isSelected
              ? Color.white.opacity(0.28)
              : Color.primary.opacity(isHovered ? 0.16 : 0.06),
            lineWidth: 0.8
          )
      )
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
  }
}

// MARK: - Modern macOS Spatial Glass Multi-Depot Picker Popover

@MainActor
struct MarcoDepotPickerPopover: View {
  @ObservedObject var store: MarcoAppStore
  let onDismiss: () -> Void

  @State private var query = ""

  private var filteredDepots: [MarcoDepot] {
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !q.isEmpty else { return store.depots }
    return store.depots.filter {
      $0.name.lowercased().contains(q) || $0.url.lowercased().contains(q)
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 11) {
        HStack {
          VStack(alignment: .leading, spacing: 2) {
            Text("多仓子仓库切换")
              .font(.system(size: 15, weight: .bold))
            Text("共 \(store.depots.count) 个子仓 · 支持一键切换或批量合并")
              .font(.system(size: 11.5))
              .foregroundStyle(.secondary)
          }
          Spacer()
          Image(systemName: "shippingbox.fill")
            .font(.system(size: 16))
            .foregroundStyle(Color.cyan)
        }

        HStack(spacing: 8) {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
          TextField("搜索子仓库名称…", text: $query)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
          if !query.isEmpty {
            Button {
              query = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
      }
      .padding(16)

      Divider().opacity(0.5)

      ScrollView(.vertical, showsIndicators: true) {
        LazyVGrid(
          columns: [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
          ],
          spacing: 8
        ) {
          ForEach(filteredDepots) { depot in
            let isCurrent = (!store.activeDepotUrl.isEmpty && depot.url == store.activeDepotUrl)
              || (store.activeDepotUrl.isEmpty && depot.name == store.activeDepotName)
            MarcoDepotPickerTile(depot: depot, isSelected: isCurrent) {
              onDismiss()
              Task { await store.switchDepot(depot) }
            }
          }
        }
        .padding(14)
      }

      Divider().opacity(0.5)

      HStack(spacing: 8) {
        Button {
          onDismiss()
          store.openMultiDepotManager(subscriptionId: nil)
        } label: {
          Label("批量合并多个子仓…", systemImage: "square.stack.3d.up")
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Color.accentColor.opacity(0.16), in: Capsule())
            .foregroundStyle(Color.accentColor)
        }
        .buttonStyle(.plain)

        Spacer()

        Button {
          onDismiss()
          store.showSubscriptionManagerSheet = true
        } label: {
          Label("管理订阅", systemImage: "slider.horizontal.3")
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Color.primary.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 10)
    }
    .frame(width: 460, height: 460)
  }
}

@MainActor
private struct MarcoDepotPickerTile: View {
  let depot: MarcoDepot
  let isSelected: Bool
  let action: () -> Void
  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 8) {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "shippingbox")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(isSelected ? Color.white : Color.cyan)
        Text(depot.name)
          .font(.system(size: 13.5, weight: isSelected ? .bold : .medium))
          .foregroundStyle(isSelected ? Color.white : Color.primary)
          .lineLimit(1)
        Spacer(minLength: 2)
      }
      .padding(.horizontal, 12)
      .frame(height: 40)
      .background(
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .fill(isSelected ? Color.accentColor : Color.primary.opacity(isHovered ? 0.11 : 0.055))
      )
      .overlay(
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .strokeBorder(
            isSelected ? Color.white.opacity(0.28) : Color.primary.opacity(isHovered ? 0.16 : 0.06),
            lineWidth: 0.8
          )
      )
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
  }
}

// MARK: - Modern macOS Quick Add Action Popover

@MainActor
struct MarcoQuickAddPopover: View {
  @ObservedObject var store: MarcoAppStore
  let onDismiss: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("添加与配置")
        .font(.system(size: 13, weight: .bold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
        .padding(.bottom, 2)

      MarcoQuickAddActionRow(
        symbol: "link.badge.plus",
        tint: .cyan,
        title: "导入片源 / 多仓 / .py 脚本",
        subtitle: "支持 JSON、多仓 dc、DRPY、Python、T4 与本地备份"
      ) {
        onDismiss()
        store.showImportConfigSheet = true
      }

      MarcoQuickAddActionRow(
        symbol: "server.rack",
        tint: .green,
        title: "连接 Emby 媒体服务器",
        subtitle: "支持 HTTP/HTTPS 4K DirectPlay 与进度同步"
      ) {
        onDismiss()
        store.showEmbyConnectSheet = true
      }

      MarcoQuickAddActionRow(
        symbol: "externaldrive.badge.icloud",
        tint: .blue,
        title: "4K 网盘中心与一键 Cookie 同步",
        subtitle: "支持夸克、UC、百度、阿里、115、迅雷、光鸭、天翼等"
      ) {
        onDismiss()
        store.openNetdiskCenter()
      }

      if !store.depots.isEmpty {
        MarcoQuickAddActionRow(
          symbol: "square.stack.3d.up",
          tint: .purple,
          title: "合并多个多仓线路",
          subtitle: "从已有多仓中勾选多个子仓合并分组"
        ) {
          onDismiss()
          store.openMultiDepotManager(subscriptionId: nil)
        }
      }
    }
    .padding(14)
    .frame(width: 316)
  }
}

@MainActor
private struct MarcoQuickAddActionRow: View {
  let symbol: String
  let tint: Color
  let title: String
  let subtitle: String
  let action: () -> Void
  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 12) {
        ZStack {
          RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(tint.opacity(0.16))
            .frame(width: 36, height: 36)
          Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(tint)
        }
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(.primary)
          Text(subtitle)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        Spacer(minLength: 4)
        Image(systemName: "chevron.right")
          .font(.system(size: 10.5, weight: .semibold))
          .foregroundStyle(.tertiary)
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 9)
      .background(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .fill(Color.primary.opacity(isHovered ? 0.09 : 0.04))
      )
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
  }
}

// MARK: - Top Bar Glass Orbs & Official Immersive Brand Wordmark

@MainActor
private struct MarcoTopBarIconOrbLabel: View {
  let symbol: String
  let badgeColor: Color?
  let brightForeground: Bool
  var isHovered: Bool = false

  var body: some View {
    ZStack(alignment: .topTrailing) {
      Image(systemName: symbol)
        .font(.system(size: 12.5, weight: .semibold))
        .foregroundStyle(brightForeground ? Color.white.opacity(0.92) : Color.primary)
        .frame(width: 32, height: 32)
        .background(.ultraThinMaterial, in: Circle())
        .overlay(
          Circle()
            .strokeBorder(
              Color.white.opacity(isHovered ? 0.38 : 0.15),
              lineWidth: 0.85
            )
        )
        .scaleEffect(isHovered ? 1.05 : 1.0)

      if let badge = badgeColor {
        Circle()
          .fill(badge)
          .frame(width: 7, height: 7)
          .overlay(Circle().stroke(Color.black.opacity(0.45), lineWidth: 1))
          .offset(x: -2, y: 2)
      }
    }
  }
}

@MainActor
private struct MarcoTopBarIconOrb: View {
  let symbol: String
  let badgeColor: Color?
  let brightForeground: Bool
  let tooltip: String
  let action: () -> Void
  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      MarcoTopBarIconOrbLabel(
        symbol: symbol,
        badgeColor: badgeColor,
        brightForeground: brightForeground,
        isHovered: isHovered
      )
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
    .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isHovered)
    .help(tooltip)
  }
}

/// Official Marco Movie brand lockup matching website & Apple theme visual identity:
/// metallic film-ribbon mark + two-tone "Marco Movie" editorial SF Pro typography,
/// rendered seamlessly without button capsule chrome.
@MainActor
struct MarcoImmersiveBrandWordmark: View {
  let useLightInk: Bool
  var overHero: Bool = false
  var iconSize: CGFloat = 24
  var fontSize: CGFloat = 16.5

  private var primaryInk: Color {
    useLightInk
      ? Color(red: 0.973, green: 0.980, blue: 0.988) // #F8FAFC
      : Color(red: 0.067, green: 0.067, blue: 0.078) // #111114
  }

  private var secondaryInk: Color {
    useLightInk
      ? Color(red: 0.847, green: 0.878, blue: 0.933) // #D8E0EE
      : Color(red: 0.388, green: 0.388, blue: 0.424) // #63636C
  }

  var body: some View {
    HStack(spacing: 8) {
      MarcoBrandLogoGlyph(size: iconSize)
        .shadow(color: .black.opacity(overHero ? 0.35 : 0.12), radius: 6, y: 2)

      (
        Text("Marco")
          .font(.system(size: fontSize, weight: .bold, design: .default))
          .foregroundColor(primaryInk)
        + Text(" Movie")
          .font(.system(size: fontSize, weight: .semibold, design: .default))
          .foregroundColor(secondaryInk)
      )
      .tracking(-0.4)
      .lineLimit(1)
      .fixedSize()
      .shadow(color: overHero ? Color.black.opacity(0.55) : Color.clear, radius: 8, y: 1)
    }
    .padding(.horizontal, 4)
    .frame(height: 32)
  }
}

@MainActor
struct MarcoBrandLogoGlyph: View {
  var size: CGFloat = 24

  var body: some View {
    Group {
      if let logoImg = Self.loadBundledLogo() {
        Image(nsImage: logoImg)
          .resizable()
          .interpolation(.high)
          .scaledToFit()
          .frame(width: size, height: size)
          .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
      } else {
        ZStack {
          RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            .fill(
              LinearGradient(
                colors: [
                  Color(red: 0.16, green: 0.18, blue: 0.22),
                  Color(red: 0.11, green: 0.13, blue: 0.16),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
              )
            )
            .overlay(
              RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8)
            )
          Text("M")
            .font(.system(size: size * 0.56, weight: .heavy, design: .default))
            .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
      }
    }
  }

  private static func loadBundledLogo() -> NSImage? {
    let candidates: [URL?] = [
      Bundle.main.url(forResource: "logo_mark", withExtension: "png", subdirectory: "Frameworks/App.framework/Resources/flutter_assets/assets"),
      Bundle.main.url(forResource: "logo_mark", withExtension: "png"),
      Bundle.main.resourceURL?.appendingPathComponent("AppIcon.icns"),
    ]
    for candidate in candidates {
      if let url = candidate, let img = NSImage(contentsOf: url), img.isValid {
        return img
      }
    }
    return NSApp.applicationIconImage
  }
}

// MARK: - Unified Space Hub Container (Favorites / History / Downloads / Netdisk)

@MainActor
struct MarcoSpaceHubContainerView: View {
  @ObservedObject var store: MarcoAppStore
  @Namespace private var spaceSubTabNamespace

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 14) {
        HStack(spacing: 4) {
          ForEach(MarcoSidebarSection.librarySections) { sub in
            let isSelected = store.selectedSection == sub
            Button {
              withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                store.selectedSection = sub
              }
            } label: {
              HStack(spacing: 6) {
                Image(systemName: sub.symbolName)
                  .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                Text(sub.title)
                  .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                if let countBadge = badgeText(for: sub) {
                  Text(countBadge)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Color.primary.opacity(0.08), in: Capsule())
                }
              }
              .foregroundStyle(isSelected ? Color.primary : Color.secondary)
              .padding(.horizontal, 14)
              .frame(height: 32)
              .background {
                if isSelected {
                  Capsule()
                    .fill(Color.primary.opacity(0.12))
                    .overlay(
                      Capsule()
                        .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8)
                    )
                    .matchedGeometryEffect(id: "marcoSpaceSubPill", in: spaceSubTabNamespace)
                }
              }
              .contentShape(Capsule())
            }
            .buttonStyle(.plain)
          }
        }
        .padding(4)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
          Capsule()
            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
        )

        Spacer()
      }
      .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
      .padding(.top, MarcoCinemaMetrics.topBarClearance)
      .padding(.bottom, 8)

      Group {
        switch store.selectedSection {
        case .favorites:
          MarcoFavoritesView(store: store)
        case .history:
          MarcoHistoryView(store: store)
        case .downloads:
          MarcoDownloadsView(store: store)
        case .netdisk:
          MarcoNetdiskLibraryView(store: store)
        default:
          MarcoFavoritesView(store: store)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  private func badgeText(for section: MarcoSidebarSection) -> String? {
    switch section {
    case .favorites:
      return store.favorites.isEmpty ? nil : "\(store.favorites.count)"
    case .history:
      return store.history.isEmpty ? nil : "\(store.history.count)"
    case .downloads:
      return store.downloads.isEmpty ? nil : "\(store.downloads.count)"
    case .netdisk:
      let loggedInCount = store.netdiskStatus.filter(\.loggedIn).count
      return loggedInCount > 0 ? "\(loggedInCount) 已连" : nil
    default:
      return nil
    }
  }
}

// MARK: - Root Modal Sheets Modifier

@MainActor
private struct MarcoRootSheetsModifier: ViewModifier {
  @ObservedObject var store: MarcoAppStore

  func body(content: Content) -> some View {
    content
      .sheet(isPresented: $store.showImportConfigSheet) {
        MarcoImportConfigSheet(store: store)
      }
      .sheet(isPresented: $store.showEmbyConnectSheet) {
        MarcoEmbyConnectSheet(store: store)
      }
      .sheet(isPresented: $store.showSubscriptionManagerSheet) {
        MarcoSubscriptionManagerSheet(store: store)
      }
      .sheet(isPresented: $store.showMultiDepotSheet) {
        MarcoMultiDepotSheet(store: store)
      }
      .sheet(isPresented: $store.showNetdiskSheet) {
        MarcoNetdiskCenterSheet(store: store, initialDrive: store.netdiskInitialDrive)
      }
      .sheet(isPresented: $store.showPrivacyPinSheet) {
        MarcoPrivacyPinSheet(store: store)
      }
      .sheet(isPresented: $store.showOfficialNoticeSheet) {
        MarcoOfficialNoticeSheet(store: store)
          .interactiveDismissDisabled(true)
      }
      .sheet(isPresented: $store.showUpdateSheet) {
        MarcoUpdateSheet(store: store)
      }
      .sheet(isPresented: $store.showAuthorContactSheet) {
        MarcoAuthorContactSheet()
      }
  }
}

// MARK: - Spatial Glass Toast Capsule

@MainActor
private struct MarcoToastCapsuleView: View {
  let message: String
  let isError: Bool

  var body: some View {
    HStack(spacing: 9) {
      Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
        .foregroundStyle(isError ? Color.orange : Color.green)
        .font(.system(size: 13.5, weight: .semibold))
      Text(message)
        .font(.system(size: 12.5, weight: .medium))
        .foregroundStyle(.primary)
        .lineLimit(2)
    }
    .padding(.horizontal, 18)
    .padding(.vertical, 10)
    .background(.ultraThinMaterial, in: Capsule())
    .overlay(
      Capsule()
        .strokeBorder(
          isError ? Color.orange.opacity(0.45) : Color.white.opacity(0.22),
          lineWidth: 0.9
        )
    )
    .shadow(color: .black.opacity(0.30), radius: 18, y: 8)
  }
}

// MARK: - High-FPS Native HD Poster & Hero Backdrop Image View (Zero GeometryReader Overhead)

@MainActor
struct MarcoPosterImageView: View {
  let urlString: String
  var headers: [String: String] = [:]
  var title: String = ""
  var year: String = ""
  var videoId: String = ""
  var siteKey: String = ""
  var preferHd: Bool = false
  var isLandscape: Bool = false
  var cornerRadius: CGFloat = 12
  var contentMode: ContentMode = .fill
  var alignment: Alignment = .center
  var smartHeroFraming: Bool = false
  var placeholderSymbol: String? = nil
  var onDominantColor: ((Color) -> Void)? = nil
  var onImageAspectKnown: ((Bool) -> Void)? = nil

  @State private var loadedImage: NSImage?

  private var identityKey: String {
    MarcoPosterImageCache.shared.cacheKey(
      urlString: urlString,
      title: title,
      year: year,
      preferHd: preferHd,
      isLandscape: isLandscape
    )
  }

  private func isPortraitImage(_ img: NSImage) -> Bool {
    let w = img.size.width
    let h = img.size.height
    guard w > 1, h > 1 else { return false }
    return h > w * 1.04
  }

  var body: some View {
    let syncCached = MarcoPosterImageCache.shared.cachedImage(
      for: urlString,
      title: title,
      year: year,
      preferHd: preferHd,
      isLandscape: isLandscape
    )
    let activeImage = loadedImage ?? syncCached

    ZStack {
      posterPlaceholder

      if let img = activeImage {
        if smartHeroFraming && isPortraitImage(img) {
          // Never brutally zoom-crop a vertical poster across a 1400pt widescreen Hero stage:
          // paint a lush blurred cinema atmosphere backdrop so heads & titles are never clipped.
          Color.clear
            .overlay {
              Image(nsImage: img)
                .resizable()
                .interpolation(.medium)
                .aspectRatio(contentMode: .fill)
                .blur(radius: 34)
                .scaleEffect(1.16)
                .opacity(0.72)
            }
            .clipped()
        } else {
          Color.clear
            .overlay(alignment: alignment) {
              Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: contentMode)
            }
            .clipped()
        }
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    .task(id: identityKey) {
      let key = identityKey
      if let hit = MarcoPosterImageCache.shared.cachedImage(
        for: urlString,
        title: title,
        year: year,
        preferHd: preferHd,
        isLandscape: isLandscape
      ) {
        loadedImage = hit
        onImageAspectKnown?(isPortraitImage(hit))
        if let cb = onDominantColor {
          let nsCol = await MarcoPosterImageCache.shared.extractDominantColorAsync(for: key, image: hit)
          guard !Task.isCancelled else { return }
          cb(Color(nsColor: nsCol))
        }
        return
      }

      loadedImage = nil
      let fetched = await MarcoPosterImageCache.shared.load(
        urlString: urlString,
        headers: headers,
        title: title,
        year: year,
        videoId: videoId,
        siteKey: siteKey,
        preferHd: preferHd,
        isLandscape: isLandscape
      )
      guard !Task.isCancelled else { return }
      loadedImage = fetched
      if let img = fetched {
        onImageAspectKnown?(isPortraitImage(img))
        if let cb = onDominantColor {
          let nsCol = await MarcoPosterImageCache.shared.extractDominantColorAsync(for: key, image: img)
          guard !Task.isCancelled else { return }
          cb(Color(nsColor: nsCol))
        }
      }
    }
  }

  private var posterPlaceholder: some View {
    let seed = abs(title.hashValue ^ urlString.hashValue)
    let hueA = Double(seed % 360) / 360.0
    let hueB = Double((seed / 7 + 42) % 360) / 360.0
    return ZStack {
      LinearGradient(
        colors: [
          Color(hue: hueA, saturation: 0.32, brightness: 0.17),
          Color(hue: hueB, saturation: 0.40, brightness: 0.10),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )

      VStack(spacing: 6) {
        Image(systemName: placeholderSymbol ?? (isLandscape ? "sparkles.tv" : "film.stack"))
          .font(.system(size: isLandscape ? 24 : 20, weight: .light))
          .foregroundStyle(Color.white.opacity(0.28))
        if placeholderSymbol == nil && !title.isEmpty && !isLandscape {
          Text(title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.42))
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .padding(.horizontal, 10)
        }
      }
    }
  }
}

// MARK: - 120fps Spatial Hover Poster Card (Zero Blue Border, Zero Clipping, Persistent Ambient Glow)

@MainActor
struct MarcoVideoCardView: View {
  @ObservedObject var store: MarcoAppStore
  let video: MarcoVideo
  var resolveCurated: Bool = false
  var showSiteBadge: Bool = false
  var fixedWidth: CGFloat? = nil

  @State private var isHovered = false
  @State private var cachedAccent: Color? = nil

  private var subtitleText: String {
    switch store.settings.cardSubtitleMode.lowercased() {
    case "none":
      return ""
    case "year_area":
      return [video.year, video.area]
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
    default:
      if !video.remarks.isEmpty { return video.remarks }
      return [video.year, video.area]
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
    }
  }

  private var scoreBadgeText: String? {
    if let db = video.doubanScore, db > 0 {
      return String(format: "%.1f", db)
    }
    if let rt = video.rtScore, rt > 0 {
      return "\(rt)%"
    }
    return nil
  }

  private var topRightBadgeText: String? {
    if showSiteBadge && !video.siteName.isEmpty {
      return video.siteName
    }
    if let firstBadge = video.badges.first, !firstBadge.isEmpty {
      return firstBadge
    }
    if !video.remarks.isEmpty && !video.remarks.hasPrefix("豆瓣") && !video.remarks.hasPrefix("新鲜度") {
      return video.remarks
    }
    return nil
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ZStack {
        MarcoPosterImageView(
          urlString: video.poster,
          headers: video.posterHeaders,
          title: video.title,
          year: video.year,
          videoId: video.id,
          siteKey: video.siteKey,
          cornerRadius: MarcoCinemaMetrics.posterCornerRadius,
          onDominantColor: { detected in
            cachedAccent = detected
            if isHovered {
              store.updateAmbientGlow(detected)
            }
          }
        )

        LinearGradient(
          colors: [
            Color.clear,
            Color.clear,
            Color.black.opacity(isHovered ? 0.44 : 0.22),
          ],
          startPoint: .center,
          endPoint: .bottom
        )
        .clipShape(RoundedRectangle(cornerRadius: MarcoCinemaMetrics.posterCornerRadius, style: .continuous))
        .allowsHitTesting(false)

        VStack(spacing: 0) {
          HStack(alignment: .top, spacing: 6) {
            if let score = scoreBadgeText {
              HStack(spacing: 3) {
                Image(systemName: "star.fill")
                  .font(.system(size: 8.5, weight: .bold))
                  .foregroundStyle(Color(red: 1.0, green: 0.82, blue: 0.28))
                Text(score)
                  .font(.system(size: 10.5, weight: .bold, design: .rounded))
                  .foregroundStyle(.white)
              }
              .padding(.horizontal, 7)
              .padding(.vertical, 3.5)
              .background(Color.black.opacity(0.64), in: Capsule())
              .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.6))
            }

            Spacer(minLength: 4)

            if let badge = topRightBadgeText {
              Text(badge)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.95))
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(Color.black.opacity(0.64), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.6))
            }
          }

          Spacer()

          HStack {
            Spacer()
            ZStack {
              Circle()
                .fill(Color.black.opacity(0.58))
                .frame(width: 34, height: 34)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.42), lineWidth: 0.9))
              Image(systemName: "play.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .offset(x: 1)
            }
            .scaleEffect(isHovered ? 1.0 : 0.78)
            .opacity(isHovered ? 1.0 : 0.0)
          }
        }
        .padding(9)
        .allowsHitTesting(false)
      }
      .aspectRatio(0.70, contentMode: .fit)
      .overlay(
        RoundedRectangle(cornerRadius: MarcoCinemaMetrics.posterCornerRadius, style: .continuous)
          .strokeBorder(
            Color.white.opacity(isHovered ? 0.38 : 0.12),
            lineWidth: isHovered ? 1.15 : 0.8
          )
      )
      .shadow(
        color: (cachedAccent ?? Color.black).opacity(isHovered ? 0.42 : 0.22),
        radius: isHovered ? 18 : 7,
        x: 0,
        y: isHovered ? 12 : 4
      )
      .scaleEffect(isHovered ? 1.048 : 1.0)
      .offset(y: isHovered ? -6 : 0)

      VStack(alignment: .leading, spacing: 3) {
        Text(video.title)
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(isHovered ? Color.primary : Color.primary.opacity(0.92))
          .lineLimit(1)

        if !subtitleText.isEmpty {
          Text(subtitleText)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }
      .padding(.horizontal, 2)
      .offset(y: isHovered ? -2 : 0)
    }
    .frame(width: fixedWidth)
    .contentShape(Rectangle())
    .zIndex(isHovered ? 30 : 0)
    .onHover { hovering in
      withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
        isHovered = hovering
      }
      if hovering {
        if let col = cachedAccent {
          store.updateAmbientGlow(col)
        } else {
          store.updateAmbientGlowFromPoster(
            urlString: video.poster,
            title: video.title,
            year: video.year
          )
        }
      }
      // Note: intentionally retain last hovered poster's ambient glow when cursor moves to empty space
    }
    .onTapGesture {
      activateCard()
    }
    .contextMenu {
      Button {
        activateCard()
      } label: {
        Label("查看影片详情", systemImage: "info.circle")
      }

      Button {
        store.presentedDetailTarget = nil
        store.selectedSection = .search
        Task { await store.startGlobalSearch(video.title) }
      } label: {
        Label("跨源搜索「\(video.title)」", systemImage: "magnifyingglass")
      }

      let effectiveSiteKey = video.siteKey.isEmpty ? (store.activeSite?.key ?? "") : video.siteKey
      if !resolveCurated && !video.id.hasPrefix("curated:") && !effectiveSiteKey.isEmpty {
        let fav = store.favorites.contains { $0.videoId == video.id && $0.site == effectiveSiteKey }
        Button {
          Task { await store.toggleFavorite(siteKey: effectiveSiteKey, video: video) }
        } label: {
          Label(fav ? "取消收藏" : "加入收藏", systemImage: fav ? "star.slash" : "star")
        }
      }
    }
  }

  private func activateCard() {
    let isCurated = resolveCurated || video.id.hasPrefix("curated:") || video.siteKey == "__curated_discovery__"
    store.openDetail(video: video, resolveCurated: isCurated)
  }
}

// MARK: - Spatial Glass Empty State Card

@MainActor
struct MarcoEmptyStateCard: View {
  let symbol: String
  let title: String
  let message: String
  var actionTitle: String? = nil
  var action: (() -> Void)? = nil

  var body: some View {
    VStack(spacing: 16) {
      ZStack {
        Circle()
          .fill(Color.primary.opacity(0.08))
          .frame(width: 68, height: 68)
          .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.9))
        Image(systemName: symbol)
          .font(.system(size: 28, weight: .light))
          .foregroundStyle(.secondary)
      }

      VStack(spacing: 6) {
        Text(title)
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(.primary)
        Text(message)
          .font(.system(size: 13))
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .frame(maxWidth: 430)
      }

      if let actionTitle = actionTitle, let action = action {
        Button(action: action) {
          Text(actionTitle)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.black)
            .padding(.horizontal, 20)
            .padding(.vertical, 9)
            .background(Color.white, in: Capsule())
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
      }
    }
    .padding(.horizontal, 32)
    .padding(.vertical, 38)
    .frame(maxWidth: 540)
    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 20, style: .continuous)
        .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.9)
    )
    .shadow(color: .black.opacity(0.20), radius: 18, y: 8)
  }
}

// MARK: - Shared Layout & Date Helpers

enum MarcoGridLayoutHelper {
  static func columns(for density: String) -> [GridItem] {
    switch density.lowercased() {
    case "comfortable":
      return [GridItem(.adaptive(minimum: 192, maximum: 248), spacing: 24)]
    case "compact":
      return [GridItem(.adaptive(minimum: 136, maximum: 178), spacing: 18)]
    default:
      return [GridItem(.adaptive(minimum: 162, maximum: 214), spacing: 22)]
    }
  }
}

enum MarcoDateFormatterHelper {
  private static let formatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "zh_CN")
    f.dateFormat = "yyyy-MM-dd HH:mm"
    return f
  }()

  static func formatTimestamp(_ raw: Int) -> String {
    guard raw > 0 else { return "" }
    let seconds = raw > 10_000_000_000 ? Double(raw) / 1000.0 : Double(raw)
    let date = Date(timeIntervalSince1970: seconds)
    return formatter.string(from: date)
  }
}

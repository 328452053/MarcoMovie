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
      MarcoCinemaCanvasBackground()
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
        MarcoNativePlayerOverlay(store: store, request: playReq)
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

// MARK: - Ambient Cinema Canvas Background

@MainActor
struct MarcoCinemaCanvasBackground: View {
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    ZStack {
      if colorScheme == .dark {
        LinearGradient(
          colors: [
            Color(red: 0.038, green: 0.043, blue: 0.064),
            Color(red: 0.052, green: 0.060, blue: 0.088),
            Color(red: 0.034, green: 0.038, blue: 0.056),
          ],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )
        RadialGradient(
          colors: [
            Color(red: 0.14, green: 0.19, blue: 0.34).opacity(0.22),
            Color.clear,
          ],
          center: .top,
          startRadius: 20,
          endRadius: 680
        )
      } else {
        LinearGradient(
          colors: [
            Color(red: 0.955, green: 0.962, blue: 0.980),
            Color(red: 0.925, green: 0.936, blue: 0.962),
          ],
          startPoint: .top,
          endPoint: .bottom
        )
      }
    }
  }
}

// MARK: - Floating Spatial Glass Top Bar (Replaces Sidebar & NSToolbar)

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
  @State private var brandHovered = false
  @State private var backHovered = false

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

  var body: some View {
    ZStack(alignment: .top) {
      // Seamless progressive atmospheric scrim — zero hard divider lines
      LinearGradient(
        colors: topScrimColors,
        startPoint: .top,
        endPoint: .bottom
      )
      .frame(height: 92)
      .allowsHitTesting(false)

      MarcoWindowDragRegion()
        .frame(height: MarcoCinemaMetrics.topBarHeight)

      HStack(spacing: 12) {
        leadingCluster

        Spacer(minLength: 8)

        centerNavigationPillDock

        Spacer(minLength: 8)

        trailingControlCluster
      }
      .padding(.leading, isFullScreen ? 26 : 86)
      .padding(.trailing, 24)
      .padding(.top, isFullScreen ? 12 : 10)
      .padding(.bottom, 10)
    }
    .ignoresSafeArea(.container, edges: .top)
  }

  private var topScrimColors: [Color] {
    if overImmersiveHero {
      return [
        Color.black.opacity(0.68),
        Color.black.opacity(0.34),
        Color.clear,
      ]
    }
    if colorScheme == .dark {
      return [
        Color(red: 0.035, green: 0.040, blue: 0.060).opacity(0.92),
        Color(red: 0.035, green: 0.040, blue: 0.060).opacity(0.55),
        Color.clear,
      ]
    }
    return [
      Color.white.opacity(0.90),
      Color.white.opacity(0.55),
      Color.clear,
    ]
  }

  private var leadingCluster: some View {
    HStack(spacing: 8) {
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
          .foregroundStyle(overImmersiveHero || colorScheme == .dark ? Color.white : Color.primary)
          .padding(.horizontal, 12)
          .frame(height: 34)
          .background(.ultraThinMaterial, in: Capsule())
          .overlay(
            Capsule()
              .strokeBorder(
                Color.white.opacity(backHovered ? 0.36 : 0.16),
                lineWidth: 0.9
              )
          )
          .scaleEffect(backHovered ? 1.03 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { backHovered = $0 }
        .animation(.spring(response: 0.24, dampingFraction: 0.78), value: backHovered)
        .help("返回上一页 (⌘[)")
      }

      Button {
        handleSecretBrandTap()
      } label: {
        HStack(spacing: 8) {
          MarcoBrandLogoGlyph(size: 22)
          Text("Marco")
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .tracking(0.3)
            .foregroundStyle(overImmersiveHero || colorScheme == .dark ? Color.white : Color.primary)
        }
        .padding(.horizontal, 11)
        .frame(height: 34)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
          Capsule()
            .strokeBorder(
              Color.white.opacity(brandHovered ? 0.30 : 0.14),
              lineWidth: 0.8
            )
        )
        .scaleEffect(brandHovered ? 1.02 : 1.0)
      }
      .buttonStyle(.plain)
      .onHover { brandHovered = $0 }
      .animation(.spring(response: 0.25, dampingFraction: 0.80), value: brandHovered)
      .help("Marco Movie · 连续点击 5 次可进入隐私空间")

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
          .frame(height: 30)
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
                  overImmersiveHero || colorScheme == .dark
                    ? Color.white.opacity(0.19)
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
    .shadow(color: .black.opacity(0.24), radius: 14, y: 6)
  }

  private func tabLabelColor(isSelected: Bool) -> Color {
    if overImmersiveHero || colorScheme == .dark {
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
        depotMenuPill
      }

      siteMenuPill

      MarcoTopBarIconOrb(
        symbol: isAnyNetdiskLoggedIn ? "icloud.fill" : "icloud",
        badgeColor: isAnyNetdiskLoggedIn ? .green : nil,
        brightForeground: overImmersiveHero || colorScheme == .dark,
        tooltip: "4K 网盘授权中心"
      ) {
        store.showNetdiskSheet = true
      }

      Menu {
        Button {
          store.showImportConfigSheet = true
        } label: {
          Label("导入配置 / 多仓 / 订阅…", systemImage: "link.badge.plus")
        }
        Button {
          store.showEmbyConnectSheet = true
        } label: {
          Label("连接 Emby 媒体服务器…", systemImage: "server.rack")
        }
        if !store.depots.isEmpty {
          Divider()
          Button {
            store.openMultiDepotManager(subscriptionId: nil)
          } label: {
            Label("合并多个多仓线路…", systemImage: "shippingbox")
          }
        }
      } label: {
        MarcoTopBarIconOrbLabel(
          symbol: "plus",
          badgeColor: nil,
          brightForeground: overImmersiveHero || colorScheme == .dark
        )
      }
      .menuStyle(.borderlessButton)
      .menuIndicator(.hidden)
      .fixedSize()
      .help("添加片源 / 多仓 / Emby")

      MarcoTopBarIconOrb(
        symbol: "arrow.clockwise",
        badgeColor: nil,
        brightForeground: overImmersiveHero || colorScheme == .dark,
        tooltip: "刷新当前视图 (⌘R)"
      ) {
        MarcoMenuActionTarget.shared.refreshCurrentPage(nil)
      }

      MarcoTopBarIconOrb(
        symbol: "gearshape",
        badgeColor: nil,
        brightForeground: overImmersiveHero || colorScheme == .dark,
        tooltip: "偏好设置 (⌘,)"
      ) {
        MarcoPreferencesWindowController.shared.show(store: store, pane: .general)
      }
    }
  }

  private var depotMenuPill: some View {
    Menu {
      Section("多仓线路切换") {
        ForEach(store.depots) { depot in
          let isCurrent = (!store.activeDepotUrl.isEmpty && depot.url == store.activeDepotUrl)
            || (store.activeDepotUrl.isEmpty && depot.name == store.activeDepotName)
          Button {
            Task { await store.switchDepot(depot) }
          } label: {
            if isCurrent {
              Label(depot.name, systemImage: "checkmark")
            } else {
              Text(depot.name)
            }
          }
        }
      }
      Divider()
      Button {
        store.openMultiDepotManager(subscriptionId: nil)
      } label: {
        Label("搜索与合并多个子仓…", systemImage: "magnifyingglass")
      }
      Button {
        store.showSubscriptionManagerSheet = true
      } label: {
        Label("管理订阅与仓库…", systemImage: "slider.horizontal.3")
      }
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
          .foregroundStyle(overImmersiveHero || colorScheme == .dark ? Color.white.opacity(0.92) : Color.primary)
          .lineLimit(1)
          .frame(maxWidth: 96, alignment: .leading)
        Image(systemName: "chevron.down")
          .font(.system(size: 8.5, weight: .bold))
          .foregroundStyle(overImmersiveHero || colorScheme == .dark ? Color.white.opacity(0.55) : Color.secondary)
      }
      .padding(.horizontal, 11)
      .frame(height: 32)
      .background(.ultraThinMaterial, in: Capsule())
      .overlay(
        Capsule()
          .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
      )
    }
    .menuStyle(.borderlessButton)
    .menuIndicator(.hidden)
    .fixedSize()
    .disabled(store.isSwitchingDepot)
    .help("切换多仓子仓库或批量合并线路")
  }

  private var siteMenuPill: some View {
    Menu {
      if store.sites.isEmpty {
        Text("暂无可用片源")
      } else {
        let grouped = Dictionary(grouping: store.sites) { site in
          site.group.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "默认分组" : site.group
        }
        ForEach(grouped.keys.sorted(), id: \.self) { groupName in
          Section(groupName) {
            ForEach(grouped[groupName] ?? []) { site in
              Button {
                Task { await store.selectSite(site.key) }
              } label: {
                let prefix = site.key == store.selectedSiteKey ? "✓ " : ""
                let suffix = site.isEmby ? " [Emby]" : (site.supported ? "" : " [受限]")
                Text("\(prefix)\(site.name)\(suffix)")
              }
            }
          }
        }
      }
      Divider()
      Button {
        store.showSubscriptionManagerSheet = true
      } label: {
        Label("管理订阅与片源排序…", systemImage: "list.bullet.rectangle")
      }
      Button {
        store.showImportConfigSheet = true
      } label: {
        Label("导入配置源…", systemImage: "plus.circle")
      }
      Button {
        store.showEmbyConnectSheet = true
      } label: {
        Label("连接 Emby…", systemImage: "server.rack")
      }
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
          .foregroundStyle(overImmersiveHero || colorScheme == .dark ? Color.white.opacity(0.92) : Color.primary)
          .lineLimit(1)
          .frame(maxWidth: 112, alignment: .leading)
        Image(systemName: "chevron.down")
          .font(.system(size: 8.5, weight: .bold))
          .foregroundStyle(overImmersiveHero || colorScheme == .dark ? Color.white.opacity(0.55) : Color.secondary)
      }
      .padding(.horizontal, 11)
      .frame(height: 32)
      .background(.ultraThinMaterial, in: Capsule())
      .overlay(
        Capsule()
          .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
      )
    }
    .menuStyle(.borderlessButton)
    .menuIndicator(.hidden)
    .fixedSize()
    .help("切换当前浏览片源")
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
      store.showPrivacyPinSheet = true
    } else if store.presentedDetailTarget != nil || store.selectedSection != .discover {
      if logoTapCount == 1 {
        store.presentedDetailTarget = nil
        store.selectedSection = .discover
      }
    }
  }
}

// MARK: - Top Bar Glass Orbs & Brand Glyph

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
              Color.white.opacity(isHovered ? 0.36 : 0.15),
              lineWidth: 0.8
            )
        )
        .scaleEffect(isHovered ? 1.06 : 1.0)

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
          .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
      } else {
        ZStack {
          RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(
              LinearGradient(
                colors: [
                  Color(red: 0.24, green: 0.56, blue: 0.98),
                  Color(red: 0.48, green: 0.28, blue: 0.94),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
              )
            )
          Image(systemName: "play.fill")
            .font(.system(size: size * 0.44, weight: .bold))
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
        MarcoNetdiskCenterSheet(store: store)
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
    .shadow(color: .black.opacity(0.32), radius: 18, y: 8)
  }
}

// MARK: - Native HD Poster & Landscape Backdrop Image View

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
  var placeholderSymbol: String? = nil
  var onDominantColor: ((Color) -> Void)? = nil

  @State private var loadedImage: NSImage?
  @State private var didFinishAttempt = false

  private var identityKey: String {
    MarcoPosterImageCache.shared.cacheKey(
      urlString: urlString,
      title: title,
      year: year,
      preferHd: preferHd,
      isLandscape: isLandscape
    )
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

    GeometryReader { proxy in
      ZStack {
        posterPlaceholder(size: proxy.size)

        if let img = activeImage {
          Image(nsImage: img)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: contentMode)
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .transition(.opacity)
        }
      }
      .frame(width: proxy.size.width, height: proxy.size.height)
    }
    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    .task(id: identityKey) {
      if let hit = MarcoPosterImageCache.shared.cachedImage(
        for: urlString,
        title: title,
        year: year,
        preferHd: preferHd,
        isLandscape: isLandscape
      ) {
        loadedImage = hit
        didFinishAttempt = true
        if let cb = onDominantColor {
          let nsCol = MarcoPosterImageCache.shared.dominantColor(for: identityKey, image: hit)
          cb(Color(nsColor: nsCol))
        }
        return
      }

      loadedImage = nil
      didFinishAttempt = false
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
      withAnimation(.easeOut(duration: 0.24)) {
        loadedImage = fetched
        didFinishAttempt = true
      }
      if let img = fetched, let cb = onDominantColor {
        let nsCol = MarcoPosterImageCache.shared.dominantColor(for: identityKey, image: img)
        cb(Color(nsColor: nsCol))
      }
    }
  }

  @ViewBuilder
  private func posterPlaceholder(size: CGSize) -> some View {
    let seed = abs(title.hashValue ^ urlString.hashValue)
    let hueA = Double(seed % 360) / 360.0
    let hueB = Double((seed / 7 + 42) % 360) / 360.0
    ZStack {
      LinearGradient(
        colors: [
          Color(hue: hueA, saturation: 0.34, brightness: 0.18),
          Color(hue: hueB, saturation: 0.42, brightness: 0.10),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )

      VStack(spacing: 6) {
        Image(systemName: placeholderSymbol ?? (isLandscape ? "sparkles.tv" : "film.stack"))
          .font(.system(size: min(26, max(15, size.width * 0.14)), weight: .light))
          .foregroundStyle(Color.white.opacity(0.28))
        if placeholderSymbol == nil && !title.isEmpty && size.width >= 96 && !isLandscape {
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

// MARK: - Silky Spatial Hover Poster Card (Zero Blue Border, Zero Clipping)

@MainActor
struct MarcoVideoCardView: View {
  @ObservedObject var store: MarcoAppStore
  let video: MarcoVideo
  var resolveCurated: Bool = false
  var showSiteBadge: Bool = false
  var fixedWidth: CGFloat? = nil

  @State private var isHovered = false
  @State private var hoverUnitPoint: CGPoint = .zero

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
      GeometryReader { geo in
        ZStack {
          MarcoPosterImageView(
            urlString: video.poster,
            headers: video.posterHeaders,
            title: video.title,
            year: video.year,
            videoId: video.id,
            siteKey: video.siteKey,
            cornerRadius: MarcoCinemaMetrics.posterCornerRadius
          )

          // Bottom legibility gradient for badges & play button
          LinearGradient(
            colors: [
              Color.clear,
              Color.black.opacity(isHovered ? 0.46 : 0.22),
            ],
            startPoint: .center,
            endPoint: .bottom
          )
          .clipShape(RoundedRectangle(cornerRadius: MarcoCinemaMetrics.posterCornerRadius, style: .continuous))
          .allowsHitTesting(false)

          // Cursor-tracked specular glass sheen (tvOS / macOS Spatial Glass feel)
          if isHovered {
            RadialGradient(
              colors: [
                Color.white.opacity(0.18),
                Color.white.opacity(0.04),
                Color.clear,
              ],
              center: UnitPoint(
                x: min(0.92, max(0.08, (hoverUnitPoint.x + 1.0) * 0.5)),
                y: min(0.92, max(0.08, (hoverUnitPoint.y + 1.0) * 0.5))
              ),
              startRadius: 6,
              endRadius: max(geo.size.width, geo.size.height) * 0.78
            )
            .clipShape(RoundedRectangle(cornerRadius: MarcoCinemaMetrics.posterCornerRadius, style: .continuous))
            .allowsHitTesting(false)
          }

          // Top & bottom floating glass badges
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
                .background(Color.black.opacity(0.62), in: Capsule())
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
                  .background(Color.black.opacity(0.62), in: Capsule())
                  .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.6))
              }
            }

            Spacer()

            HStack {
              Spacer()
              ZStack {
                Circle()
                  .fill(.ultraThinMaterial)
                  .frame(width: 34, height: 34)
                  .overlay(Circle().strokeBorder(Color.white.opacity(0.38), lineWidth: 0.9))
                Image(systemName: "play.fill")
                  .font(.system(size: 12, weight: .bold))
                  .foregroundStyle(.white)
                  .offset(x: 1)
              }
              .shadow(color: .black.opacity(0.38), radius: 8, y: 4)
              .scaleEffect(isHovered ? 1.0 : 0.72)
              .opacity(isHovered ? 1.0 : 0.0)
            }
          }
          .padding(9)
          .allowsHitTesting(false)
        }
        // Subtle crisp white specular glass rim — ZERO neon blue outline!
        .overlay(
          RoundedRectangle(cornerRadius: MarcoCinemaMetrics.posterCornerRadius, style: .continuous)
            .strokeBorder(
              LinearGradient(
                colors: [
                  Color.white.opacity(isHovered ? 0.42 : 0.15),
                  Color.white.opacity(isHovered ? 0.12 : 0.04),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
              ),
              lineWidth: isHovered ? 1.15 : 0.8
            )
        )
        .shadow(
          color: Color.black.opacity(isHovered ? 0.50 : 0.24),
          radius: isHovered ? 20 : 8,
          x: 0,
          y: isHovered ? 14 : 5
        )
        .scaleEffect(isHovered ? 1.055 : 1.0)
        .offset(y: isHovered ? -7 : 0)
        .rotation3DEffect(
          .degrees(isHovered ? 3.2 : 0.0),
          axis: (x: -hoverUnitPoint.y, y: hoverUnitPoint.x, z: 0),
          perspective: 0.58
        )
        .onContinuousHover(coordinateSpace: .local) { phase in
          switch phase {
          case .active(let pt):
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)
            let nx = min(1.0, max(-1.0, ((pt.x / w) - 0.5) * 2.0))
            let ny = min(1.0, max(-1.0, ((pt.y / h) - 0.5) * 2.0))
            hoverUnitPoint = CGPoint(x: nx, y: ny)
            if !isHovered {
              withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
                isHovered = true
              }
            }
          case .ended:
            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
              isHovered = false
              hoverUnitPoint = .zero
            }
          }
        }
      }
      .aspectRatio(0.70, contentMode: .fit)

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
      .animation(.spring(response: 0.28, dampingFraction: 0.78), value: isHovered)
    }
    .frame(width: fixedWidth)
    .contentShape(Rectangle())
    .zIndex(isHovered ? 30 : 0)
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
          .fill(.ultraThinMaterial)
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

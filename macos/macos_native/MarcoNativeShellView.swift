// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Foundation
import SwiftUI

// MARK: - Main Native macOS 14+ Application Shell

@MainActor
struct MarcoNativeRootView: View {
  @ObservedObject var store: MarcoAppStore
  @State private var columnVisibility: NavigationSplitViewVisibility = .all

  private var sidebarSelectionBinding: Binding<MarcoSidebarSection?> {
    Binding<MarcoSidebarSection?>(
      get: { store.selectedSection },
      set: { newValue in
        guard let section = newValue else { return }
        if store.presentedDetailTarget != nil {
          store.presentedDetailTarget = nil
        }
        store.selectedSection = section
      }
    )
  }

  private var navigationBarTitle: String {
    if let target = store.presentedDetailTarget {
      let title = store.detailPayload?.video.title ?? target.title
      return title.isEmpty ? "影片详情" : title
    }
    return store.selectedSection.title
  }

  private var groupedSites: [(group: String, sites: [MarcoSite])] {
    var order: [String] = []
    var buckets: [String: [MarcoSite]] = [:]
    for site in store.sites {
      let key = site.group.isEmpty ? "默认分组" : site.group
      if buckets[key] == nil {
        order.append(key)
        buckets[key] = []
      }
      buckets[key]?.append(site)
    }
    return order.compactMap { key in
      guard let list = buckets[key], !list.isEmpty else { return nil }
      return (group: key, sites: list)
    }
  }

  var body: some View {
    ZStack {
      NavigationSplitView(columnVisibility: $columnVisibility) {
        sidebarColumn
          .navigationSplitViewColumnWidth(min: 204, ideal: 224, max: 260)
      } detail: {
        detailColumn
      }
      .navigationSplitViewStyle(.balanced)

      if let req = store.activePlaybackRequest {
        MarcoNativePlayerView(store: store, request: req)
          .id(req.id)
          .transition(.opacity)
          .zIndex(50)
      }

      if let toast = store.toastMessage, !toast.isEmpty {
        VStack {
          Spacer()
          MarcoToastCapsuleView(message: toast, isError: store.toastIsError)
            .padding(.bottom, 26)
        }
        .allowsHitTesting(false)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .zIndex(80)
      }
    }
    .animation(.easeInOut(duration: 0.2), value: store.activePlaybackRequest != nil)
    .animation(.easeInOut(duration: 0.18), value: store.presentedDetailTarget?.id)
    .animation(.easeInOut(duration: 0.2), value: store.toastMessage)
    .task {
      if !store.isBootstrapped && !store.isLoadingBootstrap {
        await store.bootstrap()
      }
    }
    .onAppear {
      syncWindowToolbarVisibility(isPlaying: store.activePlaybackRequest != nil)
    }
    .onChange(of: store.activePlaybackRequest != nil) { _, isPlaying in
      syncWindowToolbarVisibility(isPlaying: isPlaying)
    }
    .onChange(of: store.selectedSection) { _, newSection in
      handleSectionActivated(newSection)
    }
    .modifier(MarcoRootSheetsModifier(store: store))
  }

  // MARK: - Sidebar Column

  private var sidebarColumn: some View {
    VStack(spacing: 0) {
      MarcoBrandHeaderView(store: store)

      List(selection: sidebarSelectionBinding) {
        Section("浏览") {
          ForEach(MarcoSidebarSection.browseSections) { section in
            Label(section.title, systemImage: section.symbolName)
              .tag(section)
          }
        }

        Section("片库") {
          ForEach(MarcoSidebarSection.librarySections) { section in
            sidebarLibraryRow(section)
              .tag(section)
          }
        }
      }
      .listStyle(.sidebar)

      Divider()

      MarcoSidebarFooterView(store: store)
    }
  }

  @ViewBuilder
  private func sidebarLibraryRow(_ section: MarcoSidebarSection) -> some View {
    switch section {
    case .downloads:
      if store.activeDownloadCount > 0 {
        Label(section.title, systemImage: section.symbolName)
          .badge(store.activeDownloadCount)
      } else {
        Label(section.title, systemImage: section.symbolName)
      }
    case .netdisk:
      if store.loggedInNetdiskCount > 0 {
        Label(section.title, systemImage: section.symbolName)
          .badge(store.loggedInNetdiskCount)
      } else {
        Label(section.title, systemImage: section.symbolName)
      }
    default:
      Label(section.title, systemImage: section.symbolName)
    }
  }

  // MARK: - Detail Column & Native macOS Toolbar

  private var detailColumn: some View {
    ZStack {
      mainSectionContent
        .frame(maxWidth: .infinity, maxHeight: .infinity)

      if let target = store.presentedDetailTarget {
        MarcoDetailView(store: store, target: target)
          .id(target.id)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(Color(nsColor: .windowBackgroundColor))
          .transition(.opacity)
          .zIndex(20)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(nsColor: .windowBackgroundColor))
    .navigationTitle(navigationBarTitle)
    .toolbar {
      if store.activePlaybackRequest == nil && store.presentedDetailTarget != nil {
        ToolbarItem(placement: .navigation) {
          Button {
            store.presentedDetailTarget = nil
          } label: {
            Label("返回", systemImage: "chevron.left")
          }
          .help("返回上一页")
        }
      }

      if store.activePlaybackRequest == nil {
        ToolbarItemGroup(placement: .primaryAction) {
          if !store.depots.isEmpty {
            multiDepotToolbarMenu
          }

          sourceSwitcherToolbarMenu

          Button {
            handleToolbarRefresh()
          } label: {
            Label("刷新", systemImage: "arrow.clockwise")
          }
          .help("刷新当前页面 (⌘R)")

          Button {
            store.showImportConfigSheet = true
          } label: {
            Label("导入配置源", systemImage: "plus.circle")
          }
          .help("导入配置源 (⌘I)")

          Button {
            store.showNetdiskSheet = true
          } label: {
            ZStack(alignment: .topTrailing) {
              Image(systemName: store.loggedInNetdiskCount > 0 ? "icloud.fill" : "icloud")
                .foregroundStyle(store.loggedInNetdiskCount > 0 ? Color.accentColor : Color.primary)
              if store.loggedInNetdiskCount > 0 {
                Circle()
                  .fill(Color.green)
                  .frame(width: 6, height: 6)
                  .offset(x: 2, y: -2)
              }
            }
          }
          .help(
            store.loggedInNetdiskCount > 0
              ? "4K 网盘管理（已登录 \(store.loggedInNetdiskCount) 个账号）"
              : "4K 网盘账号管理"
          )

          Button {
            MarcoPreferencesWindowController.shared.show(store: store, pane: .general)
          } label: {
            Label("偏好设置", systemImage: "gearshape")
          }
          .help("打开偏好设置 (⌘,)")
        }
      }
    }
  }

  @ViewBuilder
  private var mainSectionContent: some View {
    switch store.selectedSection {
    case .discover:
      MarcoDiscoverView(store: store)
    case .categories:
      MarcoCategoriesView(store: store)
    case .live:
      MarcoLiveView(store: store)
    case .search:
      MarcoSearchView(store: store)
    case .favorites:
      MarcoFavoritesView(store: store)
    case .history:
      MarcoHistoryView(store: store)
    case .downloads:
      MarcoDownloadsView(store: store)
    case .netdisk:
      MarcoNetdiskLibraryView(store: store)
    }
  }

  private var groupedDepots: [(title: String, subId: String, items: [MarcoDepot])] {
    var order: [String] = []
    var buckets: [String: [MarcoDepot]] = [:]
    for depot in store.depots {
      let sid = depot.subscriptionId
      if buckets[sid] == nil {
        order.append(sid)
        buckets[sid] = []
      }
      buckets[sid]?.append(depot)
    }
    return order.compactMap { sid in
      guard let items = buckets[sid], !items.isEmpty else { return nil }
      let subName = store.subscriptions.first(where: { $0.id == sid })?.name ?? ""
      let title = subName.isEmpty ? "多仓目录" : subName
      return (title: title, subId: sid, items: items)
    }
  }

  private var multiDepotToolbarMenu: some View {
    Menu {
      Button {
        store.openMultiDepotManager(subscriptionId: nil)
      } label: {
        Label("管理与勾选合并子仓 (\(store.depots.count))…", systemImage: "shippingbox.and.arrow.backward")
      }

      Divider()

      if groupedDepots.count <= 1 {
        ForEach(store.depots) { depot in
          depotMenuRow(depot)
        }
      } else {
        ForEach(groupedDepots, id: \.subId) { group in
          Section(group.title) {
            ForEach(group.items) { depot in
              depotMenuRow(depot)
            }
          }
        }
      }
    } label: {
      HStack(spacing: 5) {
        if store.isSwitchingDepot {
          ProgressView()
            .controlSize(.small)
        } else {
          Image(systemName: "shippingbox.fill")
            .foregroundStyle(Color.accentColor)
        }
        Text(
          store.activeDepotName.isEmpty
            ? "多仓 (\(store.depots.count))"
            : store.activeDepotName
        )
        .lineLimit(1)
        .frame(maxWidth: 132, alignment: .leading)
      }
    }
    .disabled(store.isSwitchingDepot)
    .help("快速切换多仓子仓库或批量合并多个子仓（共 \(store.depots.count) 个）")
  }

  private func depotMenuRow(_ depot: MarcoDepot) -> some View {
    let active = store.isDepotActive(depot)
    return Button {
      Task { await store.switchDepot(depot) }
    } label: {
      HStack {
        Text(depot.name)
        if active {
          Image(systemName: "checkmark")
        }
      }
    }
  }

  private var sourceSwitcherToolbarMenu: some View {
    Menu {
      if store.sites.isEmpty {
        Text("暂无已配置片源")
      } else {
        ForEach(groupedSites, id: \.group) { bucket in
          Section(bucket.group) {
            ForEach(bucket.sites) { site in
              Button {
                Task { await store.selectSite(site.key) }
              } label: {
                HStack {
                  Text(siteMenuTitle(site))
                  if site.key == store.selectedSiteKey {
                    Image(systemName: "checkmark")
                  }
                }
              }
            }
          }
        }
      }

      if !store.depots.isEmpty {
        Divider()
        Menu(
          store.activeDepotName.isEmpty
            ? "切换多仓 (\(store.depots.count))"
            : "多仓：\(store.activeDepotName)"
        ) {
          Button {
            store.openMultiDepotManager(subscriptionId: nil)
          } label: {
            Label("管理与勾选合并子仓…", systemImage: "shippingbox.and.arrow.backward")
          }
          Divider()
          ForEach(store.depots) { depot in
            depotMenuRow(depot)
          }
        }
      }

      Divider()

      Button {
        store.showSubscriptionManagerSheet = true
      } label: {
        Label("管理订阅…", systemImage: "square.stack.3d.up")
      }

      Button {
        store.showImportConfigSheet = true
      } label: {
        Label("导入配置源…", systemImage: "plus.circle")
      }

      Button {
        store.showEmbyConnectSheet = true
      } label: {
        Label("连接 Emby 媒体库…", systemImage: "server.rack")
      }
    } label: {
      HStack(spacing: 6) {
        Image(systemName: sourceLeadingSymbol)
          .foregroundStyle(store.activeSite?.supported == false ? Color.orange : Color.accentColor)
        Text(store.activeSite?.name ?? "选择片源")
          .lineLimit(1)
          .frame(maxWidth: 160, alignment: .leading)
      }
    }
    .help("切换当前浏览片源与多仓")
  }

  private var sourceLeadingSymbol: String {
    guard let site = store.activeSite else { return "square.stack.3d.up" }
    if site.isEmby { return "server.rack" }
    if site.isPrivate { return "lock.shield" }
    if !site.supported { return "exclamationmark.triangle" }
    return "play.tv"
  }

  private func siteMenuTitle(_ site: MarcoSite) -> String {
    var tags: [String] = []
    if site.isEmby { tags.append("Emby") }
    if site.isPrivate { tags.append("隐私") }
    if !site.supported {
      tags.append("受限")
    } else if site.searchable {
      tags.append("可搜")
    }
    if tags.isEmpty {
      return site.name
    }
    return "\(site.name) [\(tags.joined(separator: "/"))]"
  }

  private func syncWindowToolbarVisibility(isPlaying: Bool) {
    guard let win = store.mainWindow else { return }
    win.toolbar?.isVisible = !isPlaying
    win.titlebarAppearsTransparent = isPlaying
    let storeRef = store
    Task { @MainActor [weak win] in
      await Task.yield()
      guard let win = win else { return }
      let active = storeRef.activePlaybackRequest != nil
      win.toolbar?.isVisible = !active
      win.titlebarAppearsTransparent = active
    }
  }

  private func handleSectionActivated(_ section: MarcoSidebarSection) {
    switch section {
    case .categories:
      if store.categoryVideos.isEmpty && !store.isLoadingCategory {
        let catId = store.selectedCategoryId.isEmpty
          ? (store.homeCategories.first?.id ?? "")
          : store.selectedCategoryId
        if !catId.isEmpty {
          Task { await store.loadCategory(categoryId: catId, reset: true) }
        }
      }
    case .live:
      if store.liveGroups.isEmpty && !store.isLoadingLive && !store.lives.isEmpty {
        Task { await store.loadLiveGroups(forceRefresh: false) }
      }
    case .netdisk:
      let quarkLoggedIn = store.netdiskStatus.first(where: { $0.drive == "quark" })?.loggedIn == true
      if quarkLoggedIn && store.quarkFiles.isEmpty && !store.isLoadingQuarkFiles {
        Task { await store.loadQuarkOwnedFolder(folderId: "0") }
      }
    default:
      break
    }
  }

  private func handleToolbarRefresh() {
    if let target = store.presentedDetailTarget {
      Task { await store.loadDetail(for: target) }
      return
    }
    switch store.selectedSection {
    case .discover:
      Task {
        async let home: Void = store.loadHome(forceRefresh: true)
        async let curated: Void = store.loadCuratedModules(forceRefresh: true)
        _ = await (home, curated)
      }
    case .categories:
      let catId = store.selectedCategoryId.isEmpty ? (store.homeCategories.first?.id ?? "") : store.selectedCategoryId
      if !catId.isEmpty {
        Task { await store.loadCategory(categoryId: catId, reset: true) }
      } else {
        Task { await store.loadHome(forceRefresh: true) }
      }
    case .live:
      Task { await store.loadLiveGroups(forceRefresh: true) }
    case .search:
      if !store.searchQuery.isEmpty {
        Task { await store.startGlobalSearch(store.searchQuery) }
      }
    case .netdisk:
      let currentFolderId = store.quarkFolderStack.last?.id ?? "0"
      Task { await store.loadQuarkOwnedFolder(folderId: currentFolderId) }
    default:
      Task { await store.bootstrap() }
    }
  }
}

// MARK: - Sidebar Brand Header & Footer

@MainActor
struct MarcoBrandHeaderView: View {
  @ObservedObject var store: MarcoAppStore

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 10) {
        ZStack {
          RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(
              LinearGradient(
                colors: [
                  Color(red: 0.17, green: 0.44, blue: 0.96),
                  Color(red: 0.36, green: 0.25, blue: 0.92),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
              )
            )
            .frame(width: 32, height: 32)
            .shadow(color: Color.accentColor.opacity(0.28), radius: 4, y: 2)

          Text("M")
            .font(.system(size: 17, weight: .heavy, design: .rounded))
            .foregroundStyle(Color.white)
        }

        VStack(alignment: .leading, spacing: 1) {
          Text("Marco Movie")
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(.primary)
            .lineLimit(1)
          Text("macOS 原生桌面端")
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }

        Spacer(minLength: 0)
      }
      .contentShape(Rectangle())
      .onTapGesture {
        store.handleBrandLogoTap()
      }
      .help("Marco Movie")

      if store.privacyStatus.unlocked {
        HStack(spacing: 6) {
          HStack(spacing: 4) {
            Image(systemName: "lock.open.fill")
              .font(.system(size: 10, weight: .semibold))
            Text("隐私空间")
              .font(.system(size: 11, weight: .semibold))
          }
          .foregroundStyle(Color.purple)

          Spacer(minLength: 4)

          Button {
            Task { await store.lockPrivacySpace() }
          } label: {
            Text("退出")
              .font(.system(size: 11, weight: .medium))
          }
          .buttonStyle(.borderless)
          .foregroundStyle(Color.purple)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.purple.opacity(0.14))
        )
        .overlay(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .stroke(Color.purple.opacity(0.32), lineWidth: 0.8)
        )
      }
    }
    .padding(.horizontal, 14)
    .padding(.top, 12)
    .padding(.bottom, 10)
  }
}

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

@MainActor
private struct MarcoSidebarFooterView: View {
  @ObservedObject var store: MarcoAppStore

  var body: some View {
    VStack(spacing: 8) {
      Button {
        if !store.depots.isEmpty {
          store.openMultiDepotManager(subscriptionId: nil)
        } else {
          store.showSubscriptionManagerSheet = true
        }
      } label: {
        HStack(spacing: 7) {
          Circle()
            .fill(store.activeSite != nil ? Color.green : Color.secondary.opacity(0.5))
            .frame(width: 7, height: 7)
          VStack(alignment: .leading, spacing: 1) {
            Text(store.activeSite?.name ?? "未配置片源")
              .font(.system(size: 11.5, weight: .medium))
              .foregroundStyle(.primary)
              .lineLimit(1)
            if !store.depots.isEmpty {
              let label = store.activeDepotName.isEmpty ? "已导入多仓" : store.activeDepotName
              Text("\(label) · \(store.depots.count) 仓")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            } else if !store.activeDepotName.isEmpty {
              Text("多仓：\(store.activeDepotName)")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
          }
          Spacer(minLength: 0)
          Image(systemName: "chevron.right")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.primary.opacity(0.05))
        )
      }
      .buttonStyle(.plain)
      .help(!store.depots.isEmpty ? "点击切换或批量合并多仓子仓库" : "点击管理订阅与当前片源")

      Button {
        MarcoPreferencesWindowController.shared.show(store: store, pane: .general)
      } label: {
        HStack(spacing: 7) {
          Image(systemName: "gearshape")
            .font(.system(size: 12.5))
          Text("偏好设置")
            .font(.system(size: 12.5, weight: .medium))
          Spacer(minLength: 0)
          Text("⌘,")
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
  }
}

// MARK: - Floating Capsule Toast

@MainActor
private struct MarcoToastCapsuleView: View {
  let message: String
  let isError: Bool

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
        .foregroundStyle(isError ? Color.orange : Color.green)
        .font(.system(size: 13.5, weight: .semibold))
      Text(message)
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.primary)
        .lineLimit(2)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .background(.regularMaterial, in: Capsule())
    .overlay(
      Capsule()
        .stroke(
          isError ? Color.orange.opacity(0.4) : Color.primary.opacity(0.12),
          lineWidth: 0.8
        )
    )
    .shadow(color: Color.black.opacity(0.18), radius: 14, y: 6)
  }
}

// MARK: - Shared Reusable UI Components

@MainActor
struct MarcoPosterImageView: View {
  let urlString: String
  var headers: [String: String] = [:]
  var cornerRadius: CGFloat = 10
  var contentMode: ContentMode = .fill
  var placeholderSymbol: String = "film"

  @State private var loadedImage: NSImage?

  private var displayImage: NSImage? {
    if let img = loadedImage {
      return img
    }
    let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    return MarcoPosterImageCache.shared.cachedImage(for: trimmed)
  }

  var body: some View {
    GeometryReader { proxy in
      ZStack {
        LinearGradient(
          colors: [
            Color.primary.opacity(0.07),
            Color.primary.opacity(0.03),
          ],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )

        if let nsImage = displayImage {
          Image(nsImage: nsImage)
            .resizable()
            .aspectRatio(contentMode: contentMode)
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        } else {
          Image(systemName: placeholderSymbol)
            .font(.system(size: max(16, min(32, proxy.size.width * 0.22)), weight: .light))
            .foregroundStyle(.tertiary)
        }
      }
      .frame(width: proxy.size.width, height: proxy.size.height)
    }
    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    .task(id: urlString) {
      let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else {
        loadedImage = nil
        return
      }
      if let cached = MarcoPosterImageCache.shared.cachedImage(for: trimmed) {
        loadedImage = cached
        return
      }
      loadedImage = nil
      let img = await MarcoPosterImageCache.shared.load(urlString: trimmed, headers: headers)
      if !Task.isCancelled {
        loadedImage = img
      }
    }
  }
}

@MainActor
struct MarcoVideoCardView: View {
  @ObservedObject var store: MarcoAppStore
  let video: MarcoVideo
  var resolveCurated: Bool = false
  var showSiteBadge: Bool = false

  @State private var isHovered = false

  private var effectiveSiteKey: String {
    video.siteKey.isEmpty ? (store.activeSite?.key ?? "") : video.siteKey
  }

  private var isFavorited: Bool {
    store.favorites.contains { fav in
      fav.videoId == video.id && (effectiveSiteKey.isEmpty || fav.site == effectiveSiteKey)
    }
  }

  private var subtitleText: String {
    switch store.settings.cardSubtitleMode.lowercased() {
    case "none", "hidden", "off":
      return ""
    case "site":
      return video.siteName
    case "meta", "year_area":
      let parts = [video.year, video.area, video.tag].filter { !$0.isEmpty }
      return parts.isEmpty ? video.remarks : parts.joined(separator: " · ")
    default:
      if !video.remarks.isEmpty {
        return video.remarks
      }
      let parts = [video.year, video.area].filter { !$0.isEmpty }
      if !parts.isEmpty {
        return parts.joined(separator: " · ")
      }
      return video.siteName
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      ZStack {
        Color.clear
          .aspectRatio(2.0 / 3.0, contentMode: .fit)
          .overlay(
            MarcoPosterImageView(
              urlString: video.poster,
              headers: video.posterHeaders,
              cornerRadius: 0
            )
          )
          .overlay(alignment: .bottom) {
            LinearGradient(
              colors: [Color.clear, Color.black.opacity(0.55)],
              startPoint: .top,
              endPoint: .bottom
            )
            .frame(height: 52)
          }
          .overlay(alignment: .topLeading) {
            if let score = video.doubanScore, score > 0 {
              Text(String(format: "%.1f", score))
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(Color.orange.opacity(0.92), in: Capsule())
                .padding(7)
            } else if let rt = video.rtScore, rt > 0 {
              Text("\(rt)%")
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(Color.red.opacity(0.88), in: Capsule())
                .padding(7)
            }
          }
          .overlay(alignment: .topTrailing) {
            if showSiteBadge && !video.siteName.isEmpty {
              Text(video.siteName)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(Color.black.opacity(0.66), in: Capsule())
                .padding(7)
            }
          }
          .overlay(alignment: .bottomTrailing) {
            if !video.remarks.isEmpty {
              Text(video.remarks)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.96))
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .padding(7)
            }
          }
          .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
              .stroke(
                isHovered ? Color.accentColor.opacity(0.8) : Color.primary.opacity(0.08),
                lineWidth: isHovered ? 1.5 : 0.8
              )
          )
          .shadow(
            color: Color.black.opacity(isHovered ? 0.22 : 0.09),
            radius: isHovered ? 12 : 5,
            y: isHovered ? 6 : 2
          )
      }

      VStack(alignment: .leading, spacing: 2) {
        Text(video.title.isEmpty ? "未命名影片" : video.title)
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(.primary)
          .lineLimit(1)

        if !subtitleText.isEmpty {
          Text(subtitleText)
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }
      .padding(.horizontal, 2)
    }
    .scaleEffect(isHovered ? 1.02 : 1.0)
    .animation(.easeOut(duration: 0.16), value: isHovered)
    .contentShape(Rectangle())
    .onHover { hovering in
      isHovered = hovering
    }
    .onTapGesture {
      store.openDetail(video: video, resolveCurated: resolveCurated)
    }
    .contextMenu {
      Button {
        store.openDetail(video: video, resolveCurated: resolveCurated)
      } label: {
        Label("查看详情", systemImage: "info.circle")
      }

      if !effectiveSiteKey.isEmpty && effectiveSiteKey != "__curated_discovery__" {
        Button {
          Task { await store.toggleFavorite(siteKey: effectiveSiteKey, video: video) }
        } label: {
          Label(isFavorited ? "取消收藏" : "加入收藏", systemImage: isFavorited ? "star.slash" : "star")
        }
      }

      if !video.title.isEmpty {
        Divider()
        Button {
          store.presentedDetailTarget = nil
          store.selectedSection = .search
          Task { await store.startGlobalSearch(video.title) }
        } label: {
          Label("全站搜索同名影片", systemImage: "magnifyingglass")
        }
      }
    }
  }
}

@MainActor
struct MarcoEmptyStateCard: View {
  let symbol: String
  let title: String
  let message: String
  var actionTitle: String? = nil
  var action: (() -> Void)? = nil

  var body: some View {
    VStack(spacing: 14) {
      Image(systemName: symbol)
        .font(.system(size: 38, weight: .light))
        .foregroundStyle(.secondary)

      VStack(spacing: 5) {
        Text(title)
          .font(.headline)
          .foregroundStyle(.primary)
        Text(message)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .frame(maxWidth: 420)
      }

      if let actionTitle = actionTitle, let action = action {
        Button(actionTitle, action: action)
          .buttonStyle(.borderedProminent)
          .controlSize(.regular)
          .padding(.top, 4)
      }
    }
    .padding(.horizontal, 28)
    .padding(.vertical, 34)
    .frame(maxWidth: 520)
    .background(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .fill(Color(nsColor: .controlBackgroundColor).opacity(0.65))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .stroke(Color.primary.opacity(0.08), lineWidth: 0.8)
    )
  }
}

// MARK: - Shared Layout & Date Helpers

enum MarcoGridLayoutHelper {
  static func columns(for density: String) -> [GridItem] {
    switch density.lowercased() {
    case "comfortable":
      return [GridItem(.adaptive(minimum: 190, maximum: 245), spacing: 18)]
    case "compact":
      return [GridItem(.adaptive(minimum: 130, maximum: 175), spacing: 12)]
    default:
      return [GridItem(.adaptive(minimum: 156, maximum: 210), spacing: 16)]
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

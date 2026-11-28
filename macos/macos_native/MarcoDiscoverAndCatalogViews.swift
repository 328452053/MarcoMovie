// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Foundation
import SwiftUI

// MARK: - Discover Home View

@MainActor
struct MarcoDiscoverView: View {
  @ObservedObject var store: MarcoAppStore

  private var heroCandidate: (video: MarcoVideo, isCurated: Bool)? {
    if let first = store.homeVideos.first {
      return (first, false)
    }
    if let curated = store.curatedModules.first?.videos.first {
      return (curated, true)
    }
    return nil
  }

  var body: some View {
    if store.sites.isEmpty {
      MarcoFirstRunWelcomeView(store: store)
    } else {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 28) {
          if store.settings.showHeroBanner, let hero = heroCandidate {
            MarcoHeroBillboardView(
              store: store,
              video: hero.video,
              resolveCurated: hero.isCurated
            )
          }

          if store.settings.showContinueWatching && !store.history.isEmpty {
            continueWatchingShelf
          }

          if store.settings.showCuratedDiscovery && !store.curatedModules.isEmpty {
            ForEach(store.curatedModules) { module in
              if !module.videos.isEmpty {
                curatedShelf(module)
              }
            }
          }

          activeSourceCatalogSection
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  // MARK: - Continue Watching Shelf

  private var continueWatchingShelf: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .firstTextBaseline) {
        Label("继续观看", systemImage: "clock.arrow.circlepath")
          .font(.title3.weight(.bold))
        Spacer()
        Button {
          store.selectedSection = .history
        } label: {
          HStack(spacing: 3) {
            Text("查看全部")
            Image(systemName: "chevron.right")
              .font(.caption.weight(.semibold))
          }
          .font(.subheadline)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
      }

      ScrollView(.horizontal, showsIndicators: false) {
        LazyHStack(spacing: 14) {
          ForEach(Array(store.history.prefix(12).enumerated()), id: \.offset) { _, item in
            MarcoContinueWatchingCard(item: item) {
              store.openDetailFromHistory(item)
            }
          }
        }
        .padding(.vertical, 2)
      }
    }
  }

  // MARK: - Curated Discovery Shelf

  private func curatedShelf(_ module: MarcoCuratedModule) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .center, spacing: 8) {
        Text(module.title)
          .font(.title3.weight(.bold))
        if !module.badgeText.isEmpty {
          Text(module.badgeText)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.accentColor.opacity(0.14), in: Capsule())
        }
        if !module.subtitle.isEmpty {
          Text(module.subtitle)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        Spacer()
      }

      ScrollView(.horizontal, showsIndicators: false) {
        LazyHStack(spacing: 14) {
          ForEach(Array(module.videos.enumerated()), id: \.offset) { _, video in
            MarcoVideoCardView(store: store, video: video, resolveCurated: true)
              .frame(width: 152)
          }
        }
        .padding(.vertical, 2)
      }
    }
  }

  // MARK: - Active Source Catalog Grid

  private var activeSourceCatalogSection: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .center, spacing: 10) {
        VStack(alignment: .leading, spacing: 2) {
          HStack(spacing: 8) {
            Text(store.activeSite?.name ?? "片源目录")
              .font(.title3.weight(.bold))
            if !store.homeVideos.isEmpty {
              Text("\(store.homeVideos.count) 部")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color.primary.opacity(0.06), in: Capsule())
            }
            if let site = store.activeSite, !site.supported {
              Text(site.unsupportedReason.isEmpty ? "兼容受限" : site.unsupportedReason)
                .font(.caption.weight(.medium))
                .foregroundStyle(Color.orange)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color.orange.opacity(0.14), in: Capsule())
            }
          }
          if let hint = store.activeSite?.playbackHint, !hint.isEmpty {
            Text(hint)
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }

        Spacer()

        if !store.homeCategories.isEmpty {
          Button {
            store.selectedSection = .categories
          } label: {
            Label("分类筛选", systemImage: "square.grid.2x2")
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
        }

        Button {
          Task { await store.loadHome(forceRefresh: true) }
        } label: {
          if store.isLoadingHome {
            ProgressView()
              .controlSize(.small)
          } else {
            Label("刷新", systemImage: "arrow.clockwise")
          }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .disabled(store.isLoadingHome)
      }

      if let err = store.homeError, !err.isEmpty {
        HStack(spacing: 12) {
          Image(systemName: "exclamationmark.triangle.fill")
            .foregroundStyle(Color.orange)
            .font(.title3)
          VStack(alignment: .leading, spacing: 2) {
            Text("片源首页加载失败")
              .font(.subheadline.weight(.semibold))
            Text(err)
              .font(.caption)
              .foregroundStyle(.secondary)
              .lineLimit(3)
          }
          Spacer()
          Button("重试") {
            Task { await store.loadHome(forceRefresh: true) }
          }
          .buttonStyle(.borderedProminent)
          .controlSize(.small)
        }
        .padding(14)
        .background(
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.orange.opacity(0.10))
        )
        .overlay(
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(Color.orange.opacity(0.32), lineWidth: 0.8)
        )
      }

      if store.isLoadingHome && store.homeVideos.isEmpty {
        HStack {
          Spacer()
          VStack(spacing: 10) {
            ProgressView()
              .controlSize(.regular)
            Text("正在加载片源首页…")
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }
          .padding(.vertical, 48)
          Spacer()
        }
      } else if store.homeVideos.isEmpty {
        HStack {
          Spacer()
          MarcoEmptyStateCard(
            symbol: "film.stack",
            title: "当前片源暂无首页内容",
            message: "可尝试刷新首页、切换上方工具栏中的其他片源，或直接进入「分类」与「全局搜索」。",
            actionTitle: "重新加载"
          ) {
            Task { await store.loadHome(forceRefresh: true) }
          }
          .padding(.vertical, 24)
          Spacer()
        }
      } else {
        LazyVGrid(
          columns: MarcoGridLayoutHelper.columns(for: store.settings.gridDensity),
          spacing: 18
        ) {
          ForEach(Array(store.homeVideos.enumerated()), id: \.offset) { _, video in
            MarcoVideoCardView(store: store, video: video)
          }
        }
      }
    }
  }
}

// MARK: - First-Run Welcome Empty State

@MainActor
private struct MarcoFirstRunWelcomeView: View {
  @ObservedObject var store: MarcoAppStore

  var body: some View {
    ScrollView {
      VStack(spacing: 28) {
        VStack(spacing: 14) {
          ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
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
              .frame(width: 68, height: 68)
              .shadow(color: Color.accentColor.opacity(0.3), radius: 14, y: 6)

            Text("M")
              .font(.system(size: 36, weight: .heavy, design: .rounded))
              .foregroundStyle(Color.white)
          }

          Text("欢迎使用 Marco Movie")
            .font(.largeTitle.weight(.bold))

          Text("本软件仅提供通用媒体目录解析与本地播放能力，不内置、不提供、不托管任何影视或直播内容。")
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(
              RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.8))
            )
            .overlay(
              RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.8)
            )
            .frame(maxWidth: 600)
        }
        .padding(.top, 24)

        LazyVGrid(
          columns: [
            GridItem(.flexible(), spacing: 16),
            GridItem(.flexible(), spacing: 16),
          ],
          spacing: 16
        ) {
          MarcoWelcomeActionTile(
            symbol: "plus.circle.fill",
            tint: Color.accentColor,
            title: "导入配置源",
            subtitle: "支持订阅链接、多仓配置、JSON / TVBox 与本地文件"
          ) {
            store.showImportConfigSheet = true
          }

          MarcoWelcomeActionTile(
            symbol: "server.rack",
            tint: Color.green,
            title: "连接 Emby 媒体库",
            subtitle: "直连个人 Emby 服务器，原生同步海报与续播进度"
          ) {
            store.showEmbyConnectSheet = true
          }

          MarcoWelcomeActionTile(
            symbol: "arrow.triangle.2.circlepath.icloud",
            tint: Color.purple,
            title: "多端同步 / 恢复备份",
            subtitle: "通过 WebDAV、局域网快传或本地备份快速迁移配置"
          ) {
            MarcoPreferencesWindowController.shared.show(store: store, pane: .sync)
          }

          MarcoWelcomeActionTile(
            symbol: "externaldrive.badge.icloud",
            tint: Color.orange,
            title: "4K 网盘账号登录",
            subtitle: "登录夸克、UC、百度或阿里云盘解锁 4K 原画直放"
          ) {
            store.showNetdiskSheet = true
          }
        }
        .frame(maxWidth: 740)
      }
      .padding(.horizontal, 32)
      .padding(.vertical, 36)
      .frame(maxWidth: .infinity)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

@MainActor
private struct MarcoWelcomeActionTile: View {
  let symbol: String
  let tint: Color
  let title: String
  let subtitle: String
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      HStack(alignment: .top, spacing: 14) {
        ZStack {
          RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(tint.opacity(0.14))
            .frame(width: 44, height: 44)
          Image(systemName: symbol)
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(tint)
        }

        VStack(alignment: .leading, spacing: 5) {
          Text(title)
            .font(.headline)
            .foregroundStyle(.primary)
          Text(subtitle)
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }

        Spacer(minLength: 4)

        Image(systemName: "chevron.right")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.tertiary)
          .padding(.top, 4)
      }
      .padding(18)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        RoundedRectangle(cornerRadius: 14, style: .continuous)
          .fill(Color(nsColor: .controlBackgroundColor).opacity(isHovered ? 0.95 : 0.72))
      )
      .overlay(
        RoundedRectangle(cornerRadius: 14, style: .continuous)
          .stroke(
            isHovered ? tint.opacity(0.55) : Color.primary.opacity(0.08),
            lineWidth: isHovered ? 1.2 : 0.8
          )
      )
      .shadow(color: Color.black.opacity(isHovered ? 0.12 : 0.04), radius: isHovered ? 10 : 4, y: 3)
    }
    .buttonStyle(.plain)
    .onHover { hovering in
      isHovered = hovering
    }
    .animation(.easeOut(duration: 0.15), value: isHovered)
  }
}

// MARK: - Hero Featured Billboard

@MainActor
private struct MarcoHeroBillboardView: View {
  @ObservedObject var store: MarcoAppStore
  let video: MarcoVideo
  let resolveCurated: Bool

  private var metaItems: [String] {
    var items: [String] = []
    if !video.year.isEmpty { items.append(video.year) }
    if !video.area.isEmpty { items.append(video.area) }
    if !video.tag.isEmpty { items.append(video.tag) }
    if !video.remarks.isEmpty { items.append(video.remarks) }
    return items
  }

  private var effectiveSiteKey: String {
    video.siteKey.isEmpty ? (store.activeSite?.key ?? "") : video.siteKey
  }

  private var isFavorited: Bool {
    store.favorites.contains { $0.videoId == video.id && $0.site == effectiveSiteKey }
  }

  var body: some View {
    ZStack {
      MarcoPosterImageView(
        urlString: video.poster,
        headers: video.posterHeaders,
        cornerRadius: 0
      )
      .blur(radius: 28)
      .scaleEffect(1.12)
      .overlay(
        LinearGradient(
          colors: [
            Color.black.opacity(0.84),
            Color.black.opacity(0.62),
            Color.black.opacity(0.36),
          ],
          startPoint: .leading,
          endPoint: .trailing
        )
      )

      HStack(alignment: .center, spacing: 26) {
        VStack(alignment: .leading, spacing: 12) {
          HStack(spacing: 8) {
            Text(resolveCurated ? "精选推荐" : "今日焦点")
              .font(.system(size: 11, weight: .bold))
              .foregroundStyle(Color.white)
              .padding(.horizontal, 9)
              .padding(.vertical, 3.5)
              .background(Color.accentColor, in: Capsule())

            if let score = video.doubanScore, score > 0 {
              Text("豆瓣 \(String(format: "%.1f", score))")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(Color.orange.opacity(0.9), in: Capsule())
            }

            if !video.siteName.isEmpty {
              Text(video.siteName)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.85))
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(Color.white.opacity(0.16), in: Capsule())
            }
          }

          Text(video.title)
            .font(.system(size: 30, weight: .bold))
            .foregroundStyle(Color.white)
            .lineLimit(2)

          if !metaItems.isEmpty {
            HStack(spacing: 8) {
              ForEach(Array(metaItems.prefix(4).enumerated()), id: \.offset) { _, tag in
                Text(tag)
                  .font(.system(size: 12, weight: .medium))
                  .foregroundStyle(Color.white.opacity(0.88))
                  .padding(.horizontal, 8)
                  .padding(.vertical, 3)
                  .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
              }
            }
          }

          if !video.description.isEmpty {
            Text(video.description)
              .font(.callout)
              .foregroundStyle(Color.white.opacity(0.82))
              .lineLimit(3)
              .frame(maxWidth: 560, alignment: .leading)
          } else if !video.actor.isEmpty {
            Text("主演：\(video.actor)")
              .font(.callout)
              .foregroundStyle(Color.white.opacity(0.8))
              .lineLimit(2)
              .frame(maxWidth: 560, alignment: .leading)
          }

          HStack(spacing: 12) {
            Button {
              store.openDetail(video: video, resolveCurated: resolveCurated)
            } label: {
              Label("立即播放 / 查看详情", systemImage: "play.fill")
                .font(.system(size: 13.5, weight: .semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            if !effectiveSiteKey.isEmpty && !resolveCurated {
              Button {
                Task { await store.toggleFavorite(siteKey: effectiveSiteKey, video: video) }
              } label: {
                Label(isFavorited ? "已收藏" : "加入收藏", systemImage: isFavorited ? "star.fill" : "star")
                  .foregroundStyle(Color.white)
              }
              .buttonStyle(.bordered)
              .controlSize(.large)
              .tint(Color.white.opacity(0.85))
            }
          }
          .padding(.top, 4)
        }

        Spacer(minLength: 12)

        MarcoPosterImageView(
          urlString: video.poster,
          headers: video.posterHeaders,
          cornerRadius: 12
        )
        .frame(width: 156, height: 234)
        .overlay(
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(Color.white.opacity(0.22), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.42), radius: 16, y: 8)
      }
      .padding(.horizontal, 28)
      .padding(.vertical, 24)
    }
    .frame(height: 296)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .stroke(Color.primary.opacity(0.1), lineWidth: 0.8)
    )
    .shadow(color: Color.black.opacity(0.16), radius: 14, y: 6)
  }
}

// MARK: - Continue Watching Landscape Card

@MainActor
private struct MarcoContinueWatchingCard: View {
  let item: MarcoHistoryItem
  let onTap: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: onTap) {
      HStack(spacing: 12) {
        MarcoPosterImageView(urlString: item.poster, cornerRadius: 8)
          .frame(width: 68, height: 98)

        VStack(alignment: .leading, spacing: 6) {
          Text(item.title.isEmpty ? "未命名影片" : item.title)
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(.primary)
            .lineLimit(2)

          Text(item.episode.isEmpty ? "继续观看" : item.episode)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(Color.accentColor)
            .lineLimit(1)

          Spacer(minLength: 4)

          VStack(alignment: .leading, spacing: 4) {
            ProgressView(value: item.progressFraction)
              .progressViewStyle(.linear)
              .tint(Color.accentColor)

            HStack {
              Text(MarcoFormatters.duration(Double(item.positionMs) / 1000.0))
              if item.durationMs > 0 {
                Text("/")
                Text(MarcoFormatters.duration(Double(item.durationMs) / 1000.0))
              }
            }
            .font(.system(size: 10.5, design: .monospaced))
            .foregroundStyle(.secondary)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(10)
      .frame(width: 266, height: 118)
      .background(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .fill(Color(nsColor: .controlBackgroundColor).opacity(isHovered ? 0.96 : 0.72))
      )
      .overlay(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .stroke(
            isHovered ? Color.accentColor.opacity(0.65) : Color.primary.opacity(0.08),
            lineWidth: isHovered ? 1.2 : 0.8
          )
      )
    }
    .buttonStyle(.plain)
    .onHover { hovering in
      isHovered = hovering
    }
    .animation(.easeOut(duration: 0.14), value: isHovered)
  }
}

// MARK: - Categories View

@MainActor
struct MarcoCategoriesView: View {
  @ObservedObject var store: MarcoAppStore

  private let areaOptions = ["", "中国大陆", "中国香港", "中国台湾", "美国", "日本", "韩国", "英国", "法国", "其他"]
  private let yearOptions = ["", "2026", "2025", "2024", "2023", "2022", "2021", "2020", "2019", "更早"]

  private var hasActiveFilters: Bool {
    !store.categoryAreaFilter.isEmpty || !store.categoryYearFilter.isEmpty
  }

  var body: some View {
    VStack(spacing: 0) {
      filterHeaderBar
      Divider()
      categoryGridBody
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .task(id: store.selectedSiteKey) {
      await ensureInitialCategoryLoaded()
    }
  }

  private var filterHeaderBar: some View {
    VStack(alignment: .leading, spacing: 10) {
      if !store.homeCategories.isEmpty {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 8) {
            ForEach(store.homeCategories) { cat in
              let isSelected = store.selectedCategoryId == cat.id
              Button {
                Task { await store.loadCategory(categoryId: cat.id, reset: true) }
              } label: {
                Text(cat.name)
                  .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                  .foregroundStyle(isSelected ? Color.white : Color.primary)
                  .padding(.horizontal, 13)
                  .padding(.vertical, 6)
                  .background(
                    Capsule()
                      .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06))
                  )
              }
              .buttonStyle(.plain)
            }
          }
          .padding(.horizontal, 24)
        }
      }

      HStack(spacing: 14) {
        HStack(spacing: 6) {
          Text("地区")
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
          Picker("地区", selection: $store.categoryAreaFilter) {
            ForEach(areaOptions, id: \.self) { area in
              Text(area.isEmpty ? "全部地区" : area).tag(area)
            }
          }
          .labelsHidden()
          .frame(width: 112)
          .onChange(of: store.categoryAreaFilter) { _, _ in
            reloadCurrentCategory()
          }
        }

        HStack(spacing: 6) {
          Text("年份")
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
          Picker("年份", selection: $store.categoryYearFilter) {
            ForEach(yearOptions, id: \.self) { year in
              Text(year.isEmpty ? "全部年份" : year).tag(year)
            }
          }
          .labelsHidden()
          .frame(width: 104)
          .onChange(of: store.categoryYearFilter) { _, _ in
            reloadCurrentCategory()
          }
        }

        if hasActiveFilters {
          Button("重置筛选") {
            store.categoryAreaFilter = ""
            store.categoryYearFilter = ""
            reloadCurrentCategory()
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
        }

        Spacer()

        if !store.categoryVideos.isEmpty {
          Text("共 \(store.categoryVideos.count) 部 · 第 \(store.categoryPage)/\(max(1, store.categoryPageCount)) 页")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      .padding(.horizontal, 24)
    }
    .padding(.vertical, 12)
    .background(Color(nsColor: .controlBackgroundColor).opacity(0.4))
  }

  @ViewBuilder
  private var categoryGridBody: some View {
    if store.sites.isEmpty {
      VStack {
        Spacer()
        MarcoEmptyStateCard(
          symbol: "square.grid.2x2",
          title: "尚未配置片源",
          message: "请先导入配置源或连接 Emby 媒体库，即可按分类、地区和年份浏览目录。",
          actionTitle: "导入配置源"
        ) {
          store.showImportConfigSheet = true
        }
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if store.homeCategories.isEmpty && !store.isLoadingHome {
      VStack {
        Spacer()
        MarcoEmptyStateCard(
          symbol: "tray",
          title: "当前片源暂无分类列表",
          message: "可刷新首页获取分类，或切换至其他片源浏览。",
          actionTitle: "刷新分类"
        ) {
          Task {
            await store.loadHome(forceRefresh: true)
            await ensureInitialCategoryLoaded()
          }
        }
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if store.isLoadingCategory && store.categoryVideos.isEmpty {
      VStack(spacing: 12) {
        Spacer()
        ProgressView("正在加载分类内容…")
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if store.categoryVideos.isEmpty {
      VStack {
        Spacer()
        MarcoEmptyStateCard(
          symbol: "line.3.horizontal.decrease.circle",
          title: "该分类下暂无符合条件的影片",
          message: "尝试切换其他分类，或重置地区与年份筛选条件。",
          actionTitle: hasActiveFilters ? "重置筛选" : "重新加载"
        ) {
          if hasActiveFilters {
            store.categoryAreaFilter = ""
            store.categoryYearFilter = ""
          }
          reloadCurrentCategory()
        }
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      ScrollView {
        LazyVStack(spacing: 22) {
          LazyVGrid(
            columns: MarcoGridLayoutHelper.columns(for: store.settings.gridDensity),
            spacing: 18
          ) {
            ForEach(Array(store.categoryVideos.enumerated()), id: \.offset) { _, video in
              MarcoVideoCardView(store: store, video: video)
            }
          }

          paginationFooter
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
      }
    }
  }

  @ViewBuilder
  private var paginationFooter: some View {
    if store.isLoadingCategory {
      HStack(spacing: 8) {
        ProgressView()
          .controlSize(.small)
        Text("正在加载更多…")
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
      .padding(.vertical, 14)
    } else if store.categoryPage < store.categoryPageCount && !store.selectedCategoryId.isEmpty {
      Button {
        Task { await store.loadCategory(categoryId: store.selectedCategoryId, reset: false) }
      } label: {
        Label("加载更多（第 \(store.categoryPage + 1) 页）", systemImage: "arrow.down.circle")
      }
      .buttonStyle(.bordered)
      .padding(.vertical, 10)
      .onAppear {
        if !store.isLoadingCategory && store.categoryPage < store.categoryPageCount {
          Task { await store.loadCategory(categoryId: store.selectedCategoryId, reset: false) }
        }
      }
    } else {
      Text("已显示全部内容")
        .font(.caption)
        .foregroundStyle(.tertiary)
        .padding(.vertical, 10)
    }
  }

  private func reloadCurrentCategory() {
    let targetId = store.selectedCategoryId.isEmpty
      ? (store.homeCategories.first?.id ?? "")
      : store.selectedCategoryId
    guard !targetId.isEmpty else { return }
    Task { await store.loadCategory(categoryId: targetId, reset: true) }
  }

  private func ensureInitialCategoryLoaded() async {
    guard !store.sites.isEmpty else { return }
    if store.homeCategories.isEmpty && !store.isLoadingHome {
      await store.loadHome(forceRefresh: false)
    }
    guard store.categoryVideos.isEmpty && !store.isLoadingCategory else { return }
    let targetId = store.selectedCategoryId.isEmpty
      ? (store.homeCategories.first?.id ?? "")
      : store.selectedCategoryId
    if !targetId.isEmpty {
      await store.loadCategory(categoryId: targetId, reset: true)
    }
  }
}

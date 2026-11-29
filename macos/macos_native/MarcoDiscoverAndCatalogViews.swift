// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Combine
import Foundation
import SwiftUI

// MARK: - Spatial Cinema Discover Home View

private struct MarcoHeroShowcaseEntry: Identifiable, Equatable {
  let id: String
  let video: MarcoVideo
  let resolveCurated: Bool
  let badgeLabel: String

  static func == (lhs: MarcoHeroShowcaseEntry, rhs: MarcoHeroShowcaseEntry) -> Bool {
    lhs.id == rhs.id
  }
}

@MainActor
struct MarcoDiscoverView: View {
  @ObservedObject var store: MarcoAppStore

  private var showcaseEntries: [MarcoHeroShowcaseEntry] {
    var result: [MarcoHeroShowcaseEntry] = []
    var seenTitles = Set<String>()

    func appendUnique(_ video: MarcoVideo, curated: Bool, badge: String) {
      let key = video.title.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !key.isEmpty, !seenTitles.contains(key) else { return }
      seenTitles.insert(key)
      result.append(
        MarcoHeroShowcaseEntry(
          id: "\(curated ? "c" : "s"):\(video.siteKey):\(video.id)",
          video: video,
          resolveCurated: curated,
          badgeLabel: badge
        )
      )
    }

    // Interleave active source highlights with rich curated cinema picks
    for video in store.homeVideos.prefix(3) {
      appendUnique(video, curated: false, badge: "片源热映")
      if result.count >= 6 { return result }
    }
    for module in store.curatedModules.prefix(4) {
      if let first = module.videos.first {
        appendUnique(first, curated: true, badge: module.title)
        if result.count >= 6 { return result }
      }
    }
    for video in store.homeVideos.dropFirst(3).prefix(4) {
      appendUnique(video, curated: false, badge: "今日焦点")
      if result.count >= 6 { return result }
    }
    return result
  }

  var body: some View {
    if store.sites.isEmpty {
      MarcoFirstRunWelcomeView(store: store)
    } else {
      ScrollView(.vertical, showsIndicators: false) {
        LazyVStack(alignment: .leading, spacing: 26) {
          if store.settings.showHeroBanner, !showcaseEntries.isEmpty {
            MarcoImmersiveHeroStage(
              store: store,
              entries: showcaseEntries
            )
          } else {
            Spacer()
              .frame(height: MarcoCinemaMetrics.topBarClearance)
          }

          if store.settings.showContinueWatching && !store.history.isEmpty {
            MarcoContinueWatchingShelf(store: store)
          }

          if store.settings.showCuratedDiscovery && !store.curatedModules.isEmpty {
            ForEach(store.curatedModules) { module in
              if !module.videos.isEmpty {
                MarcoCuratedShelfView(store: store, module: module)
              }
            }
          }

          activeSourceCatalogSection
            .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
            .padding(.top, 6)
        }
        .padding(.bottom, 48)
      }
      .ignoresSafeArea(.container, edges: .top)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  // MARK: - Active Source Latest Catalog Grid

  private var activeSourceCatalogSection: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack(alignment: .center, spacing: 12) {
        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 8) {
            Text(store.activeSite.map { "\($0.name) · 最新片库" } ?? "最新片库")
              .font(.system(size: 20, weight: .bold))
              .foregroundStyle(.primary)

            if store.isLoadingHome {
              ProgressView()
                .controlSize(.small)
            }
          }
          Text("来自当前激活片源的实时更新目录")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }

        Spacer()

        if !store.homeCategories.isEmpty {
          Button {
            store.selectedSection = .categories
          } label: {
            HStack(spacing: 5) {
              Text("浏览全部分类")
                .font(.system(size: 12, weight: .semibold))
              Image(systemName: "arrow.right")
                .font(.system(size: 10.5, weight: .bold))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.15), lineWidth: 0.8))
          }
          .buttonStyle(.plain)
        }
      }

      if !store.homeCategories.isEmpty {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 8) {
            ForEach(store.homeCategories.prefix(16)) { cat in
              MarcoQuickCategoryCapsule(title: cat.name) {
                store.selectedCategoryId = cat.id
                store.selectedSection = .categories
                Task { await store.loadCategory(categoryId: cat.id, reset: true) }
              }
            }
          }
          .padding(.vertical, 4)
        }
        .scrollClipDisabled()
      }

      if let err = store.homeError, store.homeVideos.isEmpty {
        HStack {
          Spacer()
          MarcoEmptyStateCard(
            symbol: "wifi.exclamationmark",
            title: "当前片源加载异常",
            message: err,
            actionTitle: "重试加载"
          ) {
            Task { await store.loadHome(forceRefresh: true) }
          }
          Spacer()
        }
        .padding(.vertical, 24)
      } else if store.isLoadingHome && store.homeVideos.isEmpty {
        HStack {
          Spacer()
          VStack(spacing: 12) {
            ProgressView()
            Text("正在同步片源首页内容…")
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
            title: "该片源暂未返回首页推荐",
            message: "有些搜索专用源或网盘源不提供首页列表，可直接前往「搜索」或切换其他子仓线路。",
            actionTitle: "前往全局搜索"
          ) {
            store.selectedSection = .search
          }
          Spacer()
        }
        .padding(.vertical, 24)
      } else {
        LazyVGrid(
          columns: MarcoGridLayoutHelper.columns(for: store.settings.gridDensity),
          spacing: 24
        ) {
          ForEach(Array(store.homeVideos.enumerated()), id: \.offset) { _, video in
            MarcoVideoCardView(store: store, video: video)
          }
        }
        .padding(.vertical, 10)
      }
    }
  }
}

// MARK: - Full-Bleed Immersive Hero Stage (Multi-Film Showcase)

@MainActor
private struct MarcoImmersiveHeroStage: View {
  @ObservedObject var store: MarcoAppStore
  let entries: [MarcoHeroShowcaseEntry]

  @Environment(\.colorScheme) private var colorScheme
  @State private var activeIndex: Int = 0
  @State private var isHoveringStage = false
  @State private var heroIsPortraitOnly = false
  @State private var playBtnHovered = false
  @State private var favBtnHovered = false
  @State private var searchBtnHovered = false

  private let rotationTimer = Timer.publish(every: 7.5, on: .main, in: .common).autoconnect()

  private var safeIndex: Int {
    guard !entries.isEmpty else { return 0 }
    return min(max(0, activeIndex), entries.count - 1)
  }

  private var current: MarcoHeroShowcaseEntry {
    entries[safeIndex]
  }

  private var effectiveSiteKey: String {
    current.video.siteKey.isEmpty ? (store.activeSite?.key ?? "") : current.video.siteKey
  }

  private var isFavorited: Bool {
    store.favorites.contains { $0.videoId == current.video.id && $0.site == effectiveSiteKey }
  }

  private var metadataTokens: [String] {
    var out: [String] = []
    if !current.video.year.isEmpty { out.append(current.video.year) }
    if !current.video.area.isEmpty { out.append(current.video.area) }
    if !current.video.tag.isEmpty { out.append(current.video.tag) }
    if !current.video.remarks.isEmpty && !current.video.remarks.hasPrefix("豆瓣") {
      out.append(current.video.remarks)
    }
    return Array(out.prefix(4))
  }

  private var synopsisLine: String {
    let desc = current.video.description.trimmingCharacters(in: .whitespacesAndNewlines)
    if !desc.isEmpty { return desc }
    let cast = current.video.actor.trimmingCharacters(in: .whitespacesAndNewlines)
    if !cast.isEmpty { return "主演：\(cast)" }
    return "高清流媒体与 4K 网盘原盘智能聚合播放，支持硬件解码与实时弹幕。"
  }

  var body: some View {
    ZStack(alignment: .bottomLeading) {
      // Soft atmospheric header backdrop above the framed artwork so the top bar blends seamlessly
      LinearGradient(
        colors: [
          store.ambientGlowColor.opacity(0.45),
          Color.black.opacity(0.60),
        ],
        startPoint: .top,
        endPoint: .bottom
      )
      .allowsHitTesting(false)

      // Shifted downward below the 64pt floating top bar so heads & key artwork are never cut off!
      MarcoPosterImageView(
        urlString: current.video.poster,
        headers: current.video.posterHeaders,
        title: current.video.title,
        year: current.video.year,
        videoId: current.video.id,
        siteKey: current.video.siteKey,
        preferHd: true,
        isLandscape: true,
        cornerRadius: 0,
        alignment: .top,
        smartHeroFraming: true,
        onDominantColor: { detected in
          store.updateAmbientGlow(detected)
        },
        onImageAspectKnown: { isPortrait in
          heroIsPortraitOnly = isPortrait
        }
      )
      .id(current.id)
      .padding(.top, 64)
      .mask(
        LinearGradient(
          stops: [
            .init(color: .clear, location: 0.0),
            .init(color: .black.opacity(0.75), location: 0.14),
            .init(color: .black, location: 0.24),
            .init(color: .black, location: 0.88),
            .init(color: .clear, location: 1.0),
          ],
          startPoint: .top,
          endPoint: .bottom
        )
      )
      .scaleEffect(isHoveringStage ? 1.025 : 1.0)
      .animation(.easeOut(duration: 0.9), value: isHoveringStage)
      .animation(.easeInOut(duration: 0.42), value: current.id)

      // Multi-directional cinema lighting & canvas fade scrims
      LinearGradient(
        colors: [
          Color.black.opacity(0.84),
          Color.black.opacity(0.50),
          Color.black.opacity(0.14),
          Color.black.opacity(0.24),
        ],
        startPoint: .leading,
        endPoint: .trailing
      )
      .allowsHitTesting(false)

      LinearGradient(
        colors: [
          Color.black.opacity(0.32),
          Color.clear,
          Color.black.opacity(0.52),
          canvasFadeBottomColor,
        ],
        startPoint: .top,
        endPoint: .bottom
      )
      .allowsHitTesting(false)

      // Foreground Editorial Lockup + Showcase Selector
      HStack(alignment: .bottom, spacing: 28) {
        VStack(alignment: .leading, spacing: 14) {
          HStack(spacing: 8) {
            HStack(spacing: 5) {
              Image(systemName: "sparkles")
                .font(.system(size: 10, weight: .bold))
              Text(current.badgeLabel)
                .font(.system(size: 11, weight: .bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4.5)
            .background(Color.white.opacity(0.18), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8))

            if let db = current.video.doubanScore, db > 0 {
              HStack(spacing: 4) {
                Image(systemName: "star.fill")
                  .font(.system(size: 9.5, weight: .bold))
                Text("豆瓣 \(String(format: "%.1f", db))")
                  .font(.system(size: 11, weight: .bold, design: .rounded))
              }
              .foregroundStyle(Color(red: 1.0, green: 0.85, blue: 0.34))
              .padding(.horizontal, 10)
              .padding(.vertical, 4.5)
              .background(Color.black.opacity(0.50), in: Capsule())
              .overlay(Capsule().strokeBorder(Color(red: 1.0, green: 0.85, blue: 0.34).opacity(0.38), lineWidth: 0.8))
            }

            if let rt = current.video.rtScore, rt > 0 {
              Text("新鲜度 \(rt)%")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Color(red: 1.0, green: 0.56, blue: 0.48))
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(Color.black.opacity(0.50), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
            }
          }

          Text(current.video.title)
            .font(.system(size: 40, weight: .heavy))
            .foregroundStyle(.white)
            .lineLimit(2)
            .shadow(color: .black.opacity(0.55), radius: 14, y: 6)

          if !metadataTokens.isEmpty {
            HStack(spacing: 8) {
              ForEach(Array(metadataTokens.enumerated()), id: \.offset) { idx, token in
                if idx > 0 {
                  Circle()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: 3.5, height: 3.5)
                }
                Text(token)
                  .font(.system(size: 13, weight: .medium))
                  .foregroundStyle(Color.white.opacity(0.88))
              }
            }
          }

          Text(synopsisLine)
            .font(.system(size: 13.5))
            .lineSpacing(3)
            .foregroundStyle(Color.white.opacity(0.78))
            .lineLimit(2)
            .frame(maxWidth: 560, alignment: .leading)

          HStack(spacing: 12) {
            Button {
              store.openDetail(video: current.video, resolveCurated: current.resolveCurated)
            } label: {
              HStack(spacing: 8) {
                Image(systemName: "play.fill")
                  .font(.system(size: 13, weight: .bold))
                Text("立即播放")
                  .font(.system(size: 14, weight: .bold))
              }
              .foregroundStyle(.black)
              .padding(.horizontal, 24)
              .frame(height: 42)
              .background(Color.white, in: Capsule())
              .shadow(color: .white.opacity(playBtnHovered ? 0.30 : 0.12), radius: playBtnHovered ? 16 : 8, y: 4)
              .scaleEffect(playBtnHovered ? 1.04 : 1.0)
            }
            .buttonStyle(.plain)
            .onHover { playBtnHovered = $0 }
            .animation(.spring(response: 0.24, dampingFraction: 0.76), value: playBtnHovered)

            if !effectiveSiteKey.isEmpty && !current.resolveCurated {
              Button {
                Task { await store.toggleFavorite(siteKey: effectiveSiteKey, video: current.video) }
              } label: {
                HStack(spacing: 6) {
                  Image(systemName: isFavorited ? "star.fill" : "star")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(isFavorited ? Color.yellow : Color.white)
                  Text(isFavorited ? "已收藏" : "收藏")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                }
                .padding(.horizontal, 18)
                .frame(height: 42)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                  Capsule()
                    .strokeBorder(Color.white.opacity(favBtnHovered ? 0.42 : 0.22), lineWidth: 0.9)
                )
                .scaleEffect(favBtnHovered ? 1.04 : 1.0)
              }
              .buttonStyle(.plain)
              .onHover { favBtnHovered = $0 }
              .animation(.spring(response: 0.24, dampingFraction: 0.76), value: favBtnHovered)
            }

            Button {
              store.presentedDetailTarget = nil
              store.selectedSection = .search
              Task { await store.startGlobalSearch(current.video.title) }
            } label: {
              HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                  .font(.system(size: 12.5, weight: .semibold))
                Text("全网搜源")
                  .font(.system(size: 13, weight: .semibold))
              }
              .foregroundStyle(.white.opacity(0.92))
              .padding(.horizontal, 16)
              .frame(height: 42)
              .background(.ultraThinMaterial, in: Capsule())
              .overlay(
                Capsule()
                  .strokeBorder(Color.white.opacity(searchBtnHovered ? 0.42 : 0.20), lineWidth: 0.9)
              )
              .scaleEffect(searchBtnHovered ? 1.04 : 1.0)
            }
            .buttonStyle(.plain)
            .onHover { searchBtnHovered = $0 }
            .animation(.spring(response: 0.24, dampingFraction: 0.76), value: searchBtnHovered)
          }
          .padding(.top, 4)
        }

        Spacer(minLength: 20)

        VStack(alignment: .trailing, spacing: 14) {
          if heroIsPortraitOnly {
            // When only a vertical poster exists, showcase it uncropped cleanly below the top bar
            MarcoPosterImageView(
              urlString: current.video.poster,
              headers: current.video.posterHeaders,
              title: current.video.title,
              year: current.video.year,
              videoId: current.video.id,
              siteKey: current.video.siteKey,
              preferHd: true,
              cornerRadius: 16
            )
            .frame(width: 176, height: 254)
            .overlay(
              RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.32), lineWidth: 1.0)
            )
            .shadow(color: .black.opacity(0.55), radius: 24, y: 12)
          }

          if entries.count > 1 {
            showcaseCarouselStrip
          }
        }
      }
      .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
      .padding(.top, 96)
      .padding(.bottom, 34)
    }
    .frame(height: 560)
    .clipped()
    .onHover { isHoveringStage = $0 }
    .onReceive(rotationTimer) { _ in
      guard entries.count > 1,
            !isHoveringStage,
            store.presentedDetailTarget == nil,
            store.activePlaybackRequest == nil else {
        return
      }
      withAnimation(.easeInOut(duration: 0.45)) {
        activeIndex = (safeIndex + 1) % entries.count
      }
    }
    .onChange(of: entries.first?.id) { _, _ in
      if activeIndex >= entries.count {
        activeIndex = 0
      }
    }
  }

  private var canvasFadeBottomColor: Color {
    colorScheme == .dark
      ? Color(red: 0.038, green: 0.043, blue: 0.064)
      : Color(red: 0.955, green: 0.962, blue: 0.980)
  }

  private var showcaseCarouselStrip: some View {
    VStack(alignment: .trailing, spacing: 10) {
      HStack(spacing: 8) {
        ForEach(Array(entries.enumerated()), id: \.element.id) { idx, entry in
          let isSelected = idx == safeIndex
          Button {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
              activeIndex = idx
            }
          } label: {
            VStack(alignment: .leading, spacing: 0) {
              Spacer()
              Text(entry.video.title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                  LinearGradient(
                    colors: [.clear, .black.opacity(0.82)],
                    startPoint: .top,
                    endPoint: .bottom
                  )
                )
            }
            .frame(width: isSelected ? 112 : 76, height: isSelected ? 66 : 50)
            .background {
              MarcoPosterImageView(
                urlString: entry.video.poster,
                headers: entry.video.posterHeaders,
                title: entry.video.title,
                year: entry.video.year,
                videoId: entry.video.id,
                siteKey: entry.video.siteKey,
                cornerRadius: 10
              )
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
              RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                  Color.white.opacity(isSelected ? 0.82 : 0.22),
                  lineWidth: isSelected ? 1.5 : 0.8
                )
            )
            .opacity(isSelected ? 1.0 : 0.68)
            .shadow(color: .black.opacity(isSelected ? 0.45 : 0.20), radius: isSelected ? 12 : 5, y: 4)
          }
          .buttonStyle(.plain)
        }
      }
    }
  }
}

// MARK: - Unclipped Curated Discovery Shelf

@MainActor
private struct MarcoCuratedShelfView: View {
  @ObservedObject var store: MarcoAppStore
  let module: MarcoCuratedModule
  @State private var scrollTargetIndex: Int = 0

  var body: some View {
    ScrollViewReader { reader in
      VStack(alignment: .leading, spacing: 4) {
        HStack(alignment: .center, spacing: 10) {
          Text(module.title)
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(.primary)

          if !module.badgeText.isEmpty {
            Text(module.badgeText)
              .font(.system(size: 10.5, weight: .bold))
              .foregroundStyle(.white)
              .padding(.horizontal, 8)
              .padding(.vertical, 3)
              .background(
                LinearGradient(
                  colors: [
                    Color(red: 0.24, green: 0.52, blue: 0.96),
                    Color(red: 0.46, green: 0.30, blue: 0.92),
                  ],
                  startPoint: .leading,
                  endPoint: .trailing
                ),
                in: Capsule()
              )
          }

          if !module.subtitle.isEmpty {
            Text(module.subtitle)
              .font(.system(size: 12.5))
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }

          Spacer()

          if module.videos.count > 5 {
            HStack(spacing: 6) {
              MarcoShelfArrowButton(symbol: "chevron.left") {
                let next = max(0, scrollTargetIndex - 4)
                scrollTargetIndex = next
                withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                  reader.scrollTo("\(module.id)_\(next)", anchor: .leading)
                }
              }
              MarcoShelfArrowButton(symbol: "chevron.right") {
                let next = min(max(0, module.videos.count - 1), scrollTargetIndex + 4)
                scrollTargetIndex = next
                withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                  reader.scrollTo("\(module.id)_\(next)", anchor: .leading)
                }
              }
            }
          }
        }
        .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)

        ScrollView(.horizontal, showsIndicators: false) {
          LazyHStack(spacing: 18) {
            ForEach(Array(module.videos.enumerated()), id: \.offset) { idx, video in
              MarcoVideoCardView(
                store: store,
                video: video,
                resolveCurated: true,
                fixedWidth: 162
              )
              .id("\(module.id)_\(idx)")
            }
          }
          .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
          .padding(.vertical, 18)
        }
        .scrollClipDisabled()
      }
    }
  }
}

// MARK: - Unclipped Continue Watching Shelf & Card

@MainActor
private struct MarcoContinueWatchingShelf: View {
  @ObservedObject var store: MarcoAppStore

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(alignment: .center) {
        HStack(spacing: 8) {
          Image(systemName: "play.circle.fill")
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Color.cyan)
          Text("继续观看")
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(.primary)
        }

        Spacer()

        Button {
          store.selectedSection = .history
        } label: {
          HStack(spacing: 4) {
            Text("全部记录")
              .font(.system(size: 12, weight: .semibold))
            Image(systemName: "chevron.right")
              .font(.system(size: 10, weight: .bold))
          }
          .foregroundStyle(.secondary)
          .padding(.horizontal, 12)
          .padding(.vertical, 6)
          .background(.ultraThinMaterial, in: Capsule())
          .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
      }
      .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)

      ScrollView(.horizontal, showsIndicators: false) {
        LazyHStack(spacing: 16) {
          ForEach(Array(store.history.prefix(12).enumerated()), id: \.offset) { _, item in
            MarcoContinueWatchingCard(store: store, item: item) {
              store.openDetailFromHistory(item)
            } onRemove: {
              Task { await store.removeHistoryItem(item) }
            }
          }
        }
        .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
        .padding(.vertical, 16)
      }
      .scrollClipDisabled()
    }
  }
}

@MainActor
private struct MarcoContinueWatchingCard: View {
  @ObservedObject var store: MarcoAppStore
  let item: MarcoHistoryItem
  let onTap: () -> Void
  let onRemove: () -> Void

  @Environment(\.colorScheme) private var colorScheme
  @State private var isHovered = false
  @State private var cardAccent: Color? = nil

  var body: some View {
    Button(action: onTap) {
      HStack(spacing: 14) {
        ZStack {
          MarcoPosterImageView(
            urlString: item.poster,
            title: item.title,
            videoId: item.videoId,
            siteKey: item.site,
            cornerRadius: 10,
            onDominantColor: { detected in
              cardAccent = detected
              if isHovered {
                store.updateAmbientGlow(detected)
              }
            }
          )
          .frame(width: 72, height: 102)

          if isHovered {
            Circle()
              .fill(Color.black.opacity(0.62))
              .frame(width: 30, height: 30)
              .overlay(
                Image(systemName: "play.fill")
                  .font(.system(size: 11, weight: .bold))
                  .foregroundStyle(.white)
                  .offset(x: 1)
              )
              .transition(.scale.combined(with: .opacity))
          }
        }

        VStack(alignment: .leading, spacing: 6) {
          Text(item.title.isEmpty ? "未命名影片" : item.title)
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(.primary)
            .lineLimit(2)

          Text(item.episode.isEmpty ? "继续播放" : item.episode)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(Color.cyan)
            .lineLimit(1)

          Spacer(minLength: 4)

          VStack(alignment: .leading, spacing: 5) {
            ZStack(alignment: .leading) {
              Capsule()
                .fill(Color.primary.opacity(0.14))
              Capsule()
                .fill(
                  LinearGradient(
                    colors: [Color.cyan, Color.blue],
                    startPoint: .leading,
                    endPoint: .trailing
                  )
                )
                .frame(width: max(6, 174 * CGFloat(item.progressFraction)))
            }
            .frame(width: 174, height: 4)

            HStack(spacing: 4) {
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
      .padding(12)
      .frame(width: 284, height: 126)
      .background(
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(
            colorScheme == .dark
              ? Color.white.opacity(isHovered ? 0.11 : 0.065)
              : Color.black.opacity(isHovered ? 0.08 : 0.045)
          )
      )
      .overlay(
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .strokeBorder(
            Color.white.opacity(isHovered ? 0.34 : 0.12),
            lineWidth: isHovered ? 1.1 : 0.8
          )
      )
      .shadow(
        color: .black.opacity(isHovered ? 0.34 : 0.14),
        radius: isHovered ? 14 : 6,
        y: isHovered ? 8 : 3
      )
      .scaleEffect(isHovered ? 1.03 : 1.0)
      .offset(y: isHovered ? -4 : 0)
    }
    .buttonStyle(.plain)
    .zIndex(isHovered ? 20 : 0)
    .onHover { hovering in
      withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
        isHovered = hovering
      }
      if hovering {
        if let col = cardAccent {
          store.updateAmbientGlow(col)
        } else {
          store.updateAmbientGlowFromPoster(urlString: item.poster, title: item.title)
        }
      }
    }
    .contextMenu {
      Button(action: onTap) {
        Label("继续观看", systemImage: "play.fill")
      }
      Divider()
      Button(role: .destructive, action: onRemove) {
        Label("移除该条历史记录", systemImage: "trash")
      }
    }
  }
}

@MainActor
private struct MarcoShelfArrowButton: View {
  let symbol: String
  let action: () -> Void
  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(isHovered ? Color.primary : Color.secondary)
        .frame(width: 28, height: 28)
        .background(Color.primary.opacity(isHovered ? 0.14 : 0.08), in: Circle())
        .overlay(
          Circle()
            .strokeBorder(Color.white.opacity(isHovered ? 0.28 : 0.10), lineWidth: 0.8)
        )
        .scaleEffect(isHovered ? 1.06 : 1.0)
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
    .animation(.spring(response: 0.20, dampingFraction: 0.80), value: isHovered)
  }
}

@MainActor
private struct MarcoQuickCategoryCapsule: View {
  let title: String
  let action: () -> Void
  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(isHovered ? Color.primary : Color.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 6.5)
        .background(Color.primary.opacity(isHovered ? 0.14 : 0.075), in: Capsule())
        .overlay(
          Capsule()
            .strokeBorder(Color.white.opacity(isHovered ? 0.28 : 0.10), lineWidth: 0.8)
        )
        .scaleEffect(isHovered ? 1.03 : 1.0)
    }
    .buttonStyle(.plain)
    .onHover { isHovered = $0 }
    .animation(.spring(response: 0.20, dampingFraction: 0.80), value: isHovered)
  }
}

// MARK: - First-Run Spatial Cinema Onboarding

@MainActor
private struct MarcoFirstRunWelcomeView: View {
  @ObservedObject var store: MarcoAppStore

  var body: some View {
    ScrollView(.vertical, showsIndicators: false) {
      VStack(spacing: 34) {
        Spacer()
          .frame(height: MarcoCinemaMetrics.topBarClearance + 24)

        VStack(spacing: 16) {
          MarcoBrandLogoGlyph(size: 76)
            .shadow(color: .blue.opacity(0.35), radius: 24, y: 10)

          Text("Marco Movie")
            .font(.system(size: 36, weight: .heavy, design: .rounded))
            .tracking(0.5)

          Text("纯原生 macOS 空间影院 · 支持 TVBox 多仓、Emby 直连与 4K 原盘流媒体")
            .font(.system(size: 15))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 560)
        }

        HStack(spacing: 18) {
          MarcoWelcomeActionTile(
            symbol: "shippingbox.and.arrow.backward.fill",
            accent: .cyan,
            title: "导入订阅 / 多仓接口",
            subtitle: "支持单仓、多仓目录 (/tv/dc)、Base64 与本地 JSON 一键解析"
          ) {
            store.showImportConfigSheet = true
          }

          MarcoWelcomeActionTile(
            symbol: "server.rack",
            accent: .indigo,
            title: "连接 Emby 媒体库",
            subtitle: "直连家庭 NAS / Emby 影院，享受原画海报墙与无损硬解"
          ) {
            store.showEmbyConnectSheet = true
          }

          MarcoWelcomeActionTile(
            symbol: "icloud.fill",
            accent: .blue,
            title: "4K 网盘原盘直连",
            subtitle: "授权夸克、UC、百度、阿里云盘，秒播杜比视界与蓝光原盘"
          ) {
            store.showNetdiskSheet = true
          }
        }
        .frame(maxWidth: 880)
        .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)

        if !store.curatedModules.isEmpty {
          VStack(alignment: .leading, spacing: 22) {
            ForEach(store.curatedModules.prefix(2)) { module in
              if !module.videos.isEmpty {
                MarcoCuratedShelfView(store: store, module: module)
              }
            }
          }
          .padding(.top, 10)
        }
      }
      .padding(.bottom, 54)
      .frame(maxWidth: .infinity)
    }
  }
}

@MainActor
private struct MarcoWelcomeActionTile: View {
  let symbol: String
  let accent: Color
  let title: String
  let subtitle: String
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: 14) {
        ZStack {
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(accent.opacity(0.18))
            .frame(width: 44, height: 44)
          Image(systemName: symbol)
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(accent)
        }

        VStack(alignment: .leading, spacing: 6) {
          Text(title)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(.primary)
          Text(subtitle)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
        }

        Spacer(minLength: 4)

        HStack(spacing: 4) {
          Text("立即配置")
            .font(.system(size: 12, weight: .semibold))
          Image(systemName: "arrow.right")
            .font(.system(size: 10.5, weight: .bold))
        }
        .foregroundStyle(accent)
      }
      .padding(20)
      .frame(maxWidth: .infinity, minHeight: 178, alignment: .topLeading)
      .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 20, style: .continuous)
          .strokeBorder(
            Color.white.opacity(isHovered ? 0.34 : 0.14),
            lineWidth: isHovered ? 1.1 : 0.8
          )
      )
      .shadow(color: .black.opacity(isHovered ? 0.34 : 0.16), radius: isHovered ? 20 : 8, y: isHovered ? 12 : 4)
      .scaleEffect(isHovered ? 1.025 : 1.0)
      .offset(y: isHovered ? -5 : 0)
    }
    .buttonStyle(.plain)
    .onHover { hovering in
      withAnimation(.spring(response: 0.26, dampingFraction: 0.78)) {
        isHovered = hovering
      }
    }
  }
}

// MARK: - Borderless Spatial Glass Catalog View (片库)

@MainActor
struct MarcoCategoriesView: View {
  @ObservedObject var store: MarcoAppStore
  @Namespace private var categoryPillNamespace

  private let areaOptions = ["", "中国大陆", "中国香港", "中国台湾", "美国", "日本", "韩国", "英国", "法国", "其他"]
  private let yearOptions = ["", "2026", "2025", "2024", "2023", "2022", "2021", "2020", "2019", "更早"]

  private var hasActiveFilters: Bool {
    !store.categoryAreaFilter.isEmpty || !store.categoryYearFilter.isEmpty
  }

  var body: some View {
    VStack(spacing: 0) {
      floatingFilterDeck
        .padding(.top, MarcoCinemaMetrics.topBarClearance)
        .padding(.bottom, 8)

      categoryGridBody
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .task(id: store.selectedSiteKey) {
      await ensureInitialCategoryLoaded()
    }
  }

  private var floatingFilterDeck: some View {
    VStack(alignment: .leading, spacing: 12) {
      if !store.homeCategories.isEmpty {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 6) {
            ForEach(store.homeCategories) { cat in
              let isSelected = store.selectedCategoryId == cat.id
              Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                  store.selectedCategoryId = cat.id
                }
                Task { await store.loadCategory(categoryId: cat.id, reset: true) }
              } label: {
                Text(cat.name)
                  .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                  .foregroundStyle(isSelected ? Color.black : Color.primary.opacity(0.86))
                  .padding(.horizontal, 15)
                  .padding(.vertical, 7)
                  .background {
                    if isSelected {
                      Capsule()
                        .fill(Color.white)
                        .shadow(color: .black.opacity(0.20), radius: 6, y: 2)
                        .matchedGeometryEffect(id: "marcoActiveCategoryPill", in: categoryPillNamespace)
                    } else {
                      Capsule()
                        .fill(Color.primary.opacity(0.075))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.11), lineWidth: 0.8))
                    }
                  }
              }
              .buttonStyle(.plain)
            }
          }
          .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
          .padding(.vertical, 4)
        }
        .scrollClipDisabled()
      }

      HStack(spacing: 10) {
        Menu {
          ForEach(areaOptions, id: \.self) { area in
            Button {
              store.categoryAreaFilter = area
              reloadCurrentCategory()
            } label: {
              let label = area.isEmpty ? "全部地区" : area
              if store.categoryAreaFilter == area {
                Label(label, systemImage: "checkmark")
              } else {
                Text(label)
              }
            }
          }
        } label: {
          HStack(spacing: 6) {
            Image(systemName: "globe.asia.australia")
              .font(.system(size: 11, weight: .semibold))
              .foregroundStyle(.secondary)
            Text(store.categoryAreaFilter.isEmpty ? "全部地区" : store.categoryAreaFilter)
              .font(.system(size: 12, weight: .medium))
            Image(systemName: "chevron.down")
              .font(.system(size: 8.5, weight: .bold))
              .foregroundStyle(.secondary)
          }
          .padding(.horizontal, 12)
          .frame(height: 30)
          .background(.ultraThinMaterial, in: Capsule())
          .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()

        Menu {
          ForEach(yearOptions, id: \.self) { year in
            Button {
              store.categoryYearFilter = year
              reloadCurrentCategory()
            } label: {
              let label = year.isEmpty ? "全部年份" : year
              if store.categoryYearFilter == year {
                Label(label, systemImage: "checkmark")
              } else {
                Text(label)
              }
            }
          }
        } label: {
          HStack(spacing: 6) {
            Image(systemName: "calendar")
              .font(.system(size: 11, weight: .semibold))
              .foregroundStyle(.secondary)
            Text(store.categoryYearFilter.isEmpty ? "全部年份" : store.categoryYearFilter)
              .font(.system(size: 12, weight: .medium))
            Image(systemName: "chevron.down")
              .font(.system(size: 8.5, weight: .bold))
              .foregroundStyle(.secondary)
          }
          .padding(.horizontal, 12)
          .frame(height: 30)
          .background(.ultraThinMaterial, in: Capsule())
          .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()

        if hasActiveFilters {
          Button {
            store.categoryAreaFilter = ""
            store.categoryYearFilter = ""
            reloadCurrentCategory()
          } label: {
            HStack(spacing: 4) {
              Image(systemName: "xmark.circle.fill")
                .font(.system(size: 11))
              Text("重置筛选")
                .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundStyle(Color.cyan)
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(Color.cyan.opacity(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.cyan.opacity(0.32), lineWidth: 0.8))
          }
          .buttonStyle(.plain)
        }

        Spacer()

        if !store.categoryVideos.isEmpty {
          Text("已载入 \(store.categoryVideos.count) 部 · 第 \(store.categoryPage)/\(max(1, store.categoryPageCount)) 页")
            .font(.system(size: 11.5, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(.ultraThinMaterial, in: Capsule())
        }
      }
      .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
    }
  }

  @ViewBuilder
  private var categoryGridBody: some View {
    if store.sites.isEmpty {
      VStack {
        Spacer()
        MarcoEmptyStateCard(
          symbol: "square.grid.2x2",
          title: "尚未配置片源",
          message: "请先导入配置源或连接 Emby 媒体库，即可按分类、地区和年份浏览片库。",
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
          message: "可刷新首页获取分类，或在右上角切换其他子仓与片源浏览。",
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
        ProgressView("正在加载片库目录…")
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
      ScrollView(.vertical, showsIndicators: false) {
        LazyVStack(spacing: 28) {
          LazyVGrid(
            columns: MarcoGridLayoutHelper.columns(for: store.settings.gridDensity),
            spacing: 24
          ) {
            ForEach(Array(store.categoryVideos.enumerated()), id: \.offset) { _, video in
              MarcoVideoCardView(store: store, video: video)
            }
          }
          .padding(.top, 14)

          paginationFooter
        }
        .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
        .padding(.bottom, 42)
      }
    }
  }

  @ViewBuilder
  private var paginationFooter: some View {
    if store.isLoadingCategory {
      HStack(spacing: 8) {
        ProgressView()
          .controlSize(.small)
        Text("正在加载更多影片…")
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
      .padding(.vertical, 16)
    } else if store.categoryPage < store.categoryPageCount && !store.selectedCategoryId.isEmpty {
      Button {
        Task { await store.loadCategory(categoryId: store.selectedCategoryId, reset: false) }
      } label: {
        HStack(spacing: 6) {
          Image(systemName: "arrow.down.circle")
          Text("加载更多（第 \(store.categoryPage + 1) 页）")
            .fontWeight(.semibold)
        }
        .font(.system(size: 13))
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))
      }
      .buttonStyle(.plain)
      .padding(.vertical, 12)
      .onAppear {
        if !store.isLoadingCategory && store.categoryPage < store.categoryPageCount {
          Task { await store.loadCategory(categoryId: store.selectedCategoryId, reset: false) }
        }
      }
    } else {
      Text("已加载全部目录内容")
        .font(.caption)
        .foregroundStyle(.tertiary)
        .padding(.vertical, 12)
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

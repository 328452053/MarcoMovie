// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Foundation
import SwiftUI

// MARK: - Video Detail View

@MainActor
struct MarcoDetailView: View {
  @ObservedObject var store: MarcoAppStore
  let target: MarcoAppStore.DetailNavigationTarget

  @Environment(\.colorScheme) private var colorScheme
  @Namespace private var detailLineNamespace
  @State private var selectedLineIndex: Int = 0
  @State private var isDescending: Bool = false
  @State private var episodeFilter: String = ""
  @State private var isSynopsisExpanded: Bool = false
  @State private var showBatchDownloadSheet: Bool = false
  @State private var showScrapeSheet: Bool = false
  @State private var detailAmbientColor: Color = Color(red: 0.16, green: 0.22, blue: 0.38)
  @State private var primaryHovered = false

  private var payload: MarcoDetailPayload? {
    store.detailPayload
  }

  private var effectiveVideo: MarcoVideo {
    payload?.video ?? MarcoVideo(
      id: target.videoId,
      siteKey: target.siteKey,
      title: target.title,
      poster: target.poster,
      remarks: target.remarks
    )
  }

  private var effectiveSiteKey: String {
    if let key = payload?.siteKey, !key.isEmpty { return key }
    if !target.siteKey.isEmpty { return target.siteKey }
    return store.activeSite?.key ?? ""
  }

  private var effectiveSiteName: String {
    if let name = payload?.siteName, !name.isEmpty { return name }
    if !effectiveVideo.siteName.isEmpty { return effectiveVideo.siteName }
    return store.sites.first(where: { $0.key == effectiveSiteKey })?.name ?? effectiveSiteKey
  }

  private var isFavorited: Bool {
    if let p = payload {
      return p.isFavorite
    }
    return store.favorites.contains { $0.videoId == target.videoId && $0.site == effectiveSiteKey }
  }

  private var activeLine: MarcoLine? {
    let lines = effectiveVideo.lines
    guard !lines.isEmpty else { return nil }
    let idx = max(0, min(selectedLineIndex, lines.count - 1))
    return lines[idx]
  }

  private var displayedEpisodes: [(originalIndex: Int, episode: MarcoEpisode)] {
    guard let line = activeLine else { return [] }
    let indexed = line.episodes.enumerated().map { (originalIndex: $0.offset, episode: $0.element) }
    let ordered = isDescending ? Array(indexed.reversed()) : indexed
    let query = episodeFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !query.isEmpty else { return ordered }
    return ordered.filter { pair in
      pair.episode.name.lowercased().contains(query)
        || String(pair.originalIndex + 1).contains(query)
    }
  }

  var body: some View {
    Group {
      if store.isLoadingDetail && payload == nil {
        VStack(spacing: 16) {
          Spacer()
          ProgressView()
            .controlSize(.large)
          Text("正在解析影片详情与播放线路…")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.secondary)
          if !target.title.isEmpty {
            Text(target.title)
              .font(.system(size: 18, weight: .bold))
              .foregroundStyle(.primary)
          }
          Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if let err = store.detailError, payload == nil {
        VStack {
          Spacer()
          MarcoEmptyStateCard(
            symbol: "exclamationmark.triangle",
            title: "加载影片详情失败",
            message: err,
            actionTitle: "重新加载"
          ) {
            Task { await store.loadDetail(for: target) }
          }
          Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView(.vertical, showsIndicators: false) {
          ZStack(alignment: .top) {
            RadialGradient(
              colors: [
                detailAmbientColor.opacity(0.36),
                detailAmbientColor.opacity(0.10),
                Color.clear,
              ],
              center: .top,
              startRadius: 30,
              endRadius: 780
            )
            .frame(height: 820)
            .allowsHitTesting(false)
            .animation(.easeInOut(duration: 0.55), value: detailAmbientColor)

            VStack(alignment: .leading, spacing: 30) {
              fullBleedDetailHeroStage

              if !store.detailCast.isEmpty {
                castStripSection
              }

              episodesSection
                .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
            }
            .padding(.bottom, 52)
          }
        }
        .ignoresSafeArea(.container, edges: .top)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .onAppear {
      isDescending = store.settings.episodesDescending
      syncLineSelectionWithHistory()
    }
    .onChange(of: store.detailPayload?.video.id) { _, _ in
      if store.detailPayload == nil {
        selectedLineIndex = 0
      } else {
        syncLineSelectionWithHistory()
      }
    }
    .sheet(isPresented: $showBatchDownloadSheet) {
      MarcoBatchDownloadSheet(
        store: store,
        siteKey: effectiveSiteKey,
        video: effectiveVideo,
        initialLineIndex: selectedLineIndex
      )
    }
    .sheet(isPresented: $showScrapeSheet) {
      MarcoSeriesScrapeSheet(
        store: store,
        siteKey: effectiveSiteKey,
        video: effectiveVideo,
        existingOverride: payload?.scrapeOverride
      )
    }
  }

  // MARK: - Full-Bleed Atmospheric Detail Hero Stage

  private var fullBleedDetailHeroStage: some View {
    let video = effectiveVideo
    let history = payload?.history

    return ZStack(alignment: .bottomLeading) {
      MarcoPosterImageView(
        urlString: video.poster,
        headers: video.posterHeaders,
        title: video.title,
        year: video.year,
        videoId: video.id,
        siteKey: effectiveSiteKey,
        preferHd: true,
        isLandscape: true,
        cornerRadius: 0,
        onDominantColor: { col in
          detailAmbientColor = col
        }
      )
      .frame(maxWidth: .infinity, maxHeight: .infinity)

      LinearGradient(
        colors: [
          Color.black.opacity(0.86),
          Color.black.opacity(0.64),
          Color.black.opacity(0.36),
        ],
        startPoint: .leading,
        endPoint: .trailing
      )
      .allowsHitTesting(false)

      LinearGradient(
        colors: [
          Color.black.opacity(0.48),
          Color.black.opacity(0.24),
          Color.black.opacity(0.76),
          canvasBottomColor,
        ],
        startPoint: .top,
        endPoint: .bottom
      )
      .allowsHitTesting(false)

      HStack(alignment: .bottom, spacing: 30) {
        MarcoPosterImageView(
          urlString: video.poster,
          headers: video.posterHeaders,
          title: video.title,
          year: video.year,
          videoId: video.id,
          siteKey: effectiveSiteKey,
          preferHd: true,
          cornerRadius: 16
        )
        .frame(width: 196, height: 286)
        .overlay(
          RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(
              LinearGradient(
                colors: [Color.white.opacity(0.42), Color.white.opacity(0.10)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
              ),
              lineWidth: 1.1
            )
        )
        .shadow(color: .black.opacity(0.55), radius: 24, y: 14)

        VStack(alignment: .leading, spacing: 14) {
          if !effectiveSiteName.isEmpty {
            HStack(spacing: 6) {
              Circle()
                .fill(Color.green)
                .frame(width: 6, height: 6)
              Text(effectiveSiteName)
                .font(.system(size: 11.5, weight: .semibold))
            }
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.16), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8))
          }

          Text(video.title.isEmpty ? "未命名影片" : video.title)
            .font(.system(size: 36, weight: .heavy))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.45), radius: 12, y: 5)
            .textSelection(.enabled)

          metadataPillsRow(video: video)

          if !video.sourceWarnings.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
              ForEach(Array(video.sourceWarnings.enumerated()), id: \.offset) { _, warn in
                Label(warn, systemImage: "exclamationmark.triangle.fill")
                  .font(.caption)
                  .foregroundStyle(Color.yellow)
              }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.yellow.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
          }

          if !video.actor.isEmpty {
            Text("主演：\(video.actor)")
              .font(.system(size: 12.5, weight: .medium))
              .foregroundStyle(Color.white.opacity(0.80))
              .lineLimit(2)
          }

          if !video.description.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
              Text(video.description)
                .font(.system(size: 13.5))
                .lineSpacing(3)
                .foregroundStyle(Color.white.opacity(0.84))
                .lineLimit(isSynopsisExpanded ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 740, alignment: .leading)

              if video.description.count > 90 {
                Button(isSynopsisExpanded ? "收起简介" : "展开全部简介") {
                  withAnimation(.easeInOut(duration: 0.20)) {
                    isSynopsisExpanded.toggle()
                  }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.cyan)
              }
            }
          }

          // Primary CTA + Spatial Glass Action Pills
          HStack(spacing: 10) {
            Button {
              triggerPrimaryPlay()
            } label: {
              HStack(spacing: 8) {
                Image(systemName: "play.fill")
                  .font(.system(size: 13, weight: .bold))
                Text(primaryPlayButtonTitle(history: history))
                  .font(.system(size: 14, weight: .bold))
              }
              .foregroundStyle(.black)
              .padding(.horizontal, 24)
              .frame(height: 42)
              .background(
                (video.lines.isEmpty || (activeLine?.episodes.isEmpty ?? true))
                  ? Color.white.opacity(0.45)
                  : Color.white,
                in: Capsule()
              )
              .shadow(color: .white.opacity(primaryHovered ? 0.28 : 0.10), radius: 14, y: 4)
              .scaleEffect(primaryHovered ? 1.03 : 1.0)
            }
            .buttonStyle(.plain)
            .disabled(video.lines.isEmpty || (activeLine?.episodes.isEmpty ?? true))
            .onHover { primaryHovered = $0 }
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: primaryHovered)

            MarcoDetailGlassActionPill(
              symbol: isFavorited ? "star.fill" : "star",
              symbolTint: isFavorited ? .yellow : .white,
              title: isFavorited ? "已收藏" : "收藏",
              disabled: effectiveSiteKey.isEmpty || effectiveVideo.id.isEmpty
            ) {
              Task { await store.toggleFavorite(siteKey: effectiveSiteKey, video: effectiveVideo) }
            }

            MarcoDetailGlassActionPill(
              symbol: "arrow.down.circle",
              symbolTint: .white,
              title: "批量下载",
              disabled: effectiveVideo.lines.isEmpty
            ) {
              showBatchDownloadSheet = true
            }

            MarcoDetailGlassActionPill(
              symbol: "wand.and.stars",
              symbolTint: .cyan,
              title: "剧集校准",
              disabled: payload == nil
            ) {
              showScrapeSheet = true
            }

            MarcoDetailGlassActionPill(
              symbol: "magnifyingglass",
              symbolTint: .white,
              title: "跨源搜索",
              disabled: effectiveVideo.title.isEmpty
            ) {
              let title = effectiveVideo.title.trimmingCharacters(in: .whitespacesAndNewlines)
              guard !title.isEmpty else { return }
              store.presentedDetailTarget = nil
              store.selectedSection = .search
              Task { await store.startGlobalSearch(title) }
            }

            if let hist = history, hist.durationMs > 0 {
              VStack(alignment: .leading, spacing: 4) {
                GeometryReader { pGeo in
                  ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.18))
                    Capsule()
                      .fill(Color.cyan)
                      .frame(width: max(6, pGeo.size.width * CGFloat(hist.progressFraction)))
                  }
                }
                .frame(width: 148, height: 4)

                Text(
                  "已看 \(MarcoFormatters.duration(Double(hist.positionMs) / 1000.0)) / \(MarcoFormatters.duration(Double(hist.durationMs) / 1000.0))"
                )
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.76))
              }
              .padding(.leading, 6)
            }
          }
          .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
      .padding(.top, 98)
      .padding(.bottom, 28)
    }
    .frame(minHeight: 470)
  }

  private var canvasBottomColor: Color {
    colorScheme == .dark
      ? Color(red: 0.038, green: 0.043, blue: 0.064)
      : Color(red: 0.955, green: 0.962, blue: 0.980)
  }

  private func metadataPillsRow(video: MarcoVideo) -> some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        if let score = video.doubanScore, score > 0 {
          heroBadge("★ 豆瓣 \(String(format: "%.1f", score))", fill: Color(red: 0.88, green: 0.56, blue: 0.08).opacity(0.88))
        }
        if let rt = video.rtScore, rt > 0 {
          heroBadge("烂番茄 \(rt)%", fill: Color.red.opacity(0.82))
        }
        if !video.year.isEmpty {
          heroBadge(video.year)
        }
        if !video.area.isEmpty {
          heroBadge(video.area)
        }
        if !video.tag.isEmpty {
          heroBadge(video.tag)
        }
        if !video.remarks.isEmpty {
          heroBadge(video.remarks, fill: Color.cyan.opacity(0.32))
        }
        ForEach(Array(video.badges.enumerated()), id: \.offset) { _, badge in
          if !badge.isEmpty {
            heroBadge(badge, fill: Color.indigo.opacity(0.68))
          }
        }
      }
    }
    .scrollClipDisabled()
  }

  private func heroBadge(_ text: String, fill: Color = Color.white.opacity(0.16)) -> some View {
    Text(text)
      .font(.system(size: 11.5, weight: .semibold))
      .foregroundStyle(Color.white)
      .padding(.horizontal, 10)
      .padding(.vertical, 4)
      .background(fill, in: Capsule())
      .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6))
  }

  private func primaryPlayButtonTitle(history: MarcoHistoryItem?) -> String {
    if let hist = history, !hist.episode.isEmpty {
      return "续播 · \(hist.episode)"
    }
    if let firstEp = activeLine?.episodes.first, !firstEp.name.isEmpty {
      return "立即播放 · \(firstEp.name)"
    }
    return "立即播放"
  }

  // MARK: - Unclipped Cast Strip

  private var castStripSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("演职阵容")
        .font(.system(size: 19, weight: .bold))
        .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 18) {
          ForEach(Array(store.detailCast.enumerated()), id: \.offset) { _, member in
            VStack(spacing: 7) {
              MarcoPosterImageView(
                urlString: member.avatarUrl,
                cornerRadius: 32,
                contentMode: .fill,
                placeholderSymbol: "person.fill"
              )
              .frame(width: 64, height: 64)
              .clipShape(Circle())
              .overlay(
                Circle()
                  .strokeBorder(Color.white.opacity(0.22), lineWidth: 1.0)
              )
              .shadow(color: .black.opacity(0.24), radius: 8, y: 4)

              Text(member.name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)

              if !member.role.isEmpty {
                Text(member.role)
                  .font(.system(size: 10.5))
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
              }
            }
            .frame(width: 82)
          }
        }
        .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
        .padding(.vertical, 6)
      }
      .scrollClipDisabled()
    }
  }

  // MARK: - Play Lines & Episodes Grid

  private var episodesSection: some View {
    let lines = effectiveVideo.lines

    return VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .center, spacing: 12) {
        Text("播放线路与选集")
          .font(.system(size: 20, weight: .bold))

        if let line = activeLine {
          Text("共 \(line.episodes.count) 集")
            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial, in: Capsule())
        }

        Spacer()

        HStack(spacing: 6) {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
          TextField("筛选集数…", text: $episodeFilter)
            .textFieldStyle(.plain)
            .font(.system(size: 12.5))
          if !episodeFilter.isEmpty {
            Button {
              episodeFilter = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, 12)
        .frame(width: 168, height: 32)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))

        Button {
          isDescending.toggle()
        } label: {
          HStack(spacing: 5) {
            Image(systemName: "arrow.up.arrow.down")
              .font(.system(size: 11, weight: .semibold))
            Text(isDescending ? "倒序" : "正序")
              .font(.system(size: 12, weight: .medium))
          }
          .padding(.horizontal, 12)
          .frame(height: 32)
          .background(.ultraThinMaterial, in: Capsule())
          .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
      }

      if lines.isEmpty {
        HStack {
          Spacer()
          MarcoEmptyStateCard(
            symbol: "play.slash",
            title: "暂无可用播放线路",
            message: "该影片在当前片源中未解析出可播放剧集，可点击上方「跨源搜索」查找其他可用片源。"
          )
          Spacer()
        }
        .padding(.vertical, 16)
      } else {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 8) {
            ForEach(Array(lines.enumerated()), id: \.offset) { idx, line in
              let isSelected = idx == selectedLineIndex
              let hasCloud = line.episodes.contains { !$0.cloudProvider.isEmpty }
              Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                  selectedLineIndex = idx
                }
              } label: {
                HStack(spacing: 6) {
                  if hasCloud {
                    Image(systemName: "icloud.fill")
                      .font(.system(size: 10.5))
                      .foregroundStyle(isSelected ? Color.blue : Color.cyan)
                  }
                  Text(line.name.isEmpty ? "线路 \(idx + 1)" : line.name)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                  Text("\(line.episodes.count)")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .opacity(isSelected ? 0.85 : 0.60)
                }
                .foregroundStyle(isSelected ? Color.black : Color.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7.5)
                .background {
                  if isSelected {
                    Capsule()
                      .fill(Color.white)
                      .shadow(color: .black.opacity(0.22), radius: 6, y: 2)
                      .matchedGeometryEffect(id: "marcoDetailActiveLine", in: detailLineNamespace)
                  } else {
                    Capsule()
                      .fill(.ultraThinMaterial)
                      .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))
                  }
                }
              }
              .buttonStyle(.plain)
            }
          }
          .padding(.vertical, 4)
        }
        .scrollClipDisabled()

        if let line = activeLine {
          if displayedEpisodes.isEmpty {
            Text("未找到匹配「\(episodeFilter)」的剧集")
              .font(.subheadline)
              .foregroundStyle(.secondary)
              .padding(.vertical, 20)
          } else {
            LazyVGrid(
              columns: [GridItem(.adaptive(minimum: 124, maximum: 196), spacing: 12)],
              spacing: 12
            ) {
              ForEach(displayedEpisodes, id: \.originalIndex) { pair in
                let isResumed = isResumedEpisode(line: line, originalIndex: pair.originalIndex, episode: pair.episode)
                MarcoEpisodeButton(
                  title: pair.episode.name.isEmpty ? "第 \(pair.originalIndex + 1) 集" : pair.episode.name,
                  isResumed: isResumed
                ) {
                  let resumeMs = isResumed ? effectiveResumeMs(for: payload?.history) : 0
                  launchPlayback(line: line, episodeIndex: pair.originalIndex, resumeMs: resumeMs)
                }
              }
            }
            .padding(.top, 4)
          }
        }
      }
    }
  }

  private func isResumedEpisode(line: MarcoLine, originalIndex: Int, episode: MarcoEpisode) -> Bool {
    guard let hist = payload?.history else { return false }
    if !hist.line.isEmpty && hist.line != line.name {
      return false
    }
    if hist.index == originalIndex {
      return true
    }
    return !hist.episode.isEmpty && hist.episode == episode.name
  }

  private func syncLineSelectionWithHistory() {
    guard let detail = payload else { return }
    let lines = detail.video.lines
    guard !lines.isEmpty else {
      selectedLineIndex = 0
      return
    }
    if let hist = detail.history,
       !hist.line.isEmpty,
       let matchedIdx = lines.firstIndex(where: { $0.name == hist.line }) {
      selectedLineIndex = matchedIdx
      return
    }
    selectedLineIndex = min(max(0, detail.recommendedLineIndex), max(0, lines.count - 1))
  }

  private func effectiveResumeMs(for history: MarcoHistoryItem?) -> Int {
    guard let hist = history, hist.positionMs > 0 else { return 0 }
    if hist.progressFraction < 0.95 && (hist.durationMs <= 0 || hist.durationMs - hist.positionMs > 15_000) {
      return hist.positionMs
    }
    return 0
  }

  private func triggerPrimaryPlay() {
    let lines = effectiveVideo.lines
    guard !lines.isEmpty else { return }
    if let hist = payload?.history {
      let lineIdx = lines.firstIndex(where: { $0.name == hist.line }) ?? max(0, min(selectedLineIndex, lines.count - 1))
      let line = lines[lineIdx]
      guard !line.episodes.isEmpty else { return }
      let epIdx = max(0, min(hist.index, line.episodes.count - 1))
      launchPlayback(line: line, episodeIndex: epIdx, resumeMs: effectiveResumeMs(for: hist))
      return
    }
    guard let line = activeLine, !line.episodes.isEmpty else { return }
    launchPlayback(line: line, episodeIndex: 0, resumeMs: 0)
  }

  private func launchPlayback(line: MarcoLine, episodeIndex: Int, resumeMs: Int) {
    let req = MarcoPlaybackRequest(
      siteKey: effectiveSiteKey,
      siteName: effectiveSiteName,
      videoId: effectiveVideo.id,
      title: effectiveVideo.title,
      poster: effectiveVideo.poster,
      lineName: line.name,
      episodes: line.episodes,
      initialEpisodeIndex: episodeIndex,
      isLive: false,
      initialResumeMs: resumeMs,
      scrapeOverride: payload?.scrapeOverride
    )
    store.startPlayback(request: req)
  }
}

@MainActor
private struct MarcoDetailGlassActionPill: View {
  let symbol: String
  let symbolTint: Color
  let title: String
  var disabled: Bool = false
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: symbol)
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(symbolTint)
        Text(title)
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(.white)
      }
      .padding(.horizontal, 15)
      .frame(height: 42)
      .background(.ultraThinMaterial, in: Capsule())
      .overlay(
        Capsule()
          .strokeBorder(Color.white.opacity(isHovered ? 0.40 : 0.20), lineWidth: 0.9)
      )
      .opacity(disabled ? 0.45 : 1.0)
      .scaleEffect(isHovered && !disabled ? 1.03 : 1.0)
    }
    .buttonStyle(.plain)
    .disabled(disabled)
    .onHover { isHovered = $0 }
    .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isHovered)
  }
}

@MainActor
private struct MarcoEpisodeButton: View {
  let title: String
  let isResumed: Bool
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        if isResumed {
          Image(systemName: "play.fill")
            .font(.system(size: 9.5, weight: .bold))
            .foregroundStyle(Color.cyan)
        }
        Text(title)
          .font(.system(size: 12.5, weight: isResumed ? .semibold : .medium))
          .lineLimit(1)
      }
      .foregroundStyle(isResumed ? Color.cyan : Color.primary)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, 12)
      .padding(.vertical, 10)
      .background(
        RoundedRectangle(cornerRadius: 11, style: .continuous)
          .fill(.ultraThinMaterial)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 11, style: .continuous)
          .strokeBorder(
            isResumed
              ? Color.cyan.opacity(0.65)
              : Color.white.opacity(isHovered ? 0.36 : 0.12),
            lineWidth: isHovered || isResumed ? 1.1 : 0.8
          )
      )
      .shadow(
        color: .black.opacity(isHovered ? 0.28 : 0.10),
        radius: isHovered ? 10 : 4,
        y: isHovered ? 5 : 2
      )
      .scaleEffect(isHovered ? 1.025 : 1.0)
      .offset(y: isHovered ? -2 : 0)
    }
    .buttonStyle(.plain)
    .zIndex(isHovered ? 10 : 0)
    .onHover { hovering in
      withAnimation(.spring(response: 0.22, dampingFraction: 0.78)) {
        isHovered = hovering
      }
    }
  }
}

// MARK: - Inline Batch Download Sheet

@MainActor
struct MarcoBatchDownloadSheet: View {
  @ObservedObject var store: MarcoAppStore
  let siteKey: String
  let video: MarcoVideo
  let initialLineIndex: Int

  @Environment(\.dismiss) private var dismiss
  @State private var lineIndex: Int = 0
  @State private var selectedIndices: Set<Int> = []
  @State private var isSubmitting = false

  private var currentLine: MarcoLine? {
    guard !video.lines.isEmpty else { return nil }
    let idx = max(0, min(lineIndex, video.lines.count - 1))
    return video.lines[idx]
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Label("批量离线下载 · \(video.title)", systemImage: "arrow.down.circle")
          .font(.headline)
          .lineLimit(1)
        Spacer()
        Button {
          dismiss()
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
      }
      .padding(18)

      Divider()

      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 12) {
          Picker("下载线路", selection: $lineIndex) {
            ForEach(Array(video.lines.enumerated()), id: \.offset) { idx, line in
              Text("\(line.name.isEmpty ? "线路 \(idx + 1)" : line.name) (\(line.episodes.count) 集)")
                .tag(idx)
            }
          }
          .frame(maxWidth: 280)
          .onChange(of: lineIndex) { _, _ in
            selectedIndices.removeAll()
          }

          Spacer()

          Button("全选") {
            if let line = currentLine {
              selectedIndices = Set(0..<line.episodes.count)
            }
          }
          .buttonStyle(.bordered)
          .controlSize(.small)

          Button("清空选择") {
            selectedIndices.removeAll()
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
        }

        if let line = currentLine {
          ScrollView {
            LazyVGrid(
              columns: [GridItem(.adaptive(minimum: 120, maximum: 180), spacing: 8)],
              spacing: 8
            ) {
              ForEach(Array(line.episodes.enumerated()), id: \.offset) { idx, ep in
                let isSelected = selectedIndices.contains(idx)
                Button {
                  if isSelected {
                    selectedIndices.remove(idx)
                  } else {
                    selectedIndices.insert(idx)
                  }
                } label: {
                  HStack(spacing: 6) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                      .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    Text(ep.name.isEmpty ? "第 \(idx + 1) 集" : ep.name)
                      .font(.system(size: 12))
                      .lineLimit(1)
                    Spacer(minLength: 0)
                  }
                  .padding(.horizontal, 10)
                  .padding(.vertical, 7)
                  .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                      .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.04))
                  )
                  .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                      .stroke(isSelected ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.08), lineWidth: 0.8)
                  )
                }
                .buttonStyle(.plain)
              }
            }
            .padding(.vertical, 4)
          }
        }
      }
      .padding(18)

      Divider()

      HStack {
        Text("已选 \(selectedIndices.count) 集")
          .font(.subheadline)
          .foregroundStyle(.secondary)
        Spacer()
        Button("取消") {
          dismiss()
        }
        .keyboardShortcut(.cancelAction)

        Button {
          enqueueSelected()
        } label: {
          if isSubmitting {
            ProgressView().controlSize(.small)
          } else {
            Text("开始下载 (\(selectedIndices.count) 集)")
          }
        }
        .buttonStyle(.borderedProminent)
        .disabled(selectedIndices.isEmpty || isSubmitting)
        .keyboardShortcut(.defaultAction)
      }
      .padding(16)
    }
    .frame(width: 580, height: 470)
    .onAppear {
      lineIndex = max(0, min(initialLineIndex, max(0, video.lines.count - 1)))
    }
  }

  private func enqueueSelected() {
    guard let line = currentLine else { return }
    let sortedIndices = selectedIndices.sorted()
    let pairs: [(index: Int, episode: MarcoEpisode)] = sortedIndices.compactMap { idx in
      guard idx >= 0 && idx < line.episodes.count else { return nil }
      return (index: idx, episode: line.episodes[idx])
    }
    guard !pairs.isEmpty else { return }
    isSubmitting = true
    Task {
      await store.enqueueDownloads(siteKey: siteKey, video: video, lineName: line.name, episodes: pairs)
      isSubmitting = false
      dismiss()
    }
  }
}

// MARK: - Inline Series Scrape & Calibration Sheet

@MainActor
struct MarcoSeriesScrapeSheet: View {
  @ObservedObject var store: MarcoAppStore
  let siteKey: String
  let video: MarcoVideo
  let existingOverride: MarcoScrapeOverride?

  @Environment(\.dismiss) private var dismiss
  @State private var searchKeyword = ""
  @State private var candidates: [MarcoScrapeCandidate] = []
  @State private var isSearching = false
  @State private var overrideTitle = ""
  @State private var seasonText = ""
  @State private var episodeOffset = 0
  @State private var hideSpecials = false
  @State private var danmuAnimeTitle = ""
  @State private var danmuAnimeId = ""
  @State private var isSaving = false

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Label("剧集刮削与弹幕校准", systemImage: "wand.and.stars")
          .font(.headline)
        Spacer()
        Button {
          dismiss()
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
      }
      .padding(18)

      Divider()

      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          VStack(alignment: .leading, spacing: 8) {
            Text("搜索标准剧集条目")
              .font(.subheadline.weight(.semibold))
            HStack(spacing: 8) {
              TextField("输入标准片名检索候选…", text: $searchKeyword)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                  runCandidateSearch()
                }
              Button {
                runCandidateSearch()
              } label: {
                if isSearching {
                  ProgressView().controlSize(.small)
                } else {
                  Text("搜索候选")
                }
              }
              .buttonStyle(.bordered)
              .disabled(isSearching || searchKeyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if !candidates.isEmpty {
              VStack(spacing: 6) {
                ForEach(candidates.prefix(6)) { candidate in
                  Button {
                    overrideTitle = candidate.title
                    if danmuAnimeTitle.isEmpty {
                      danmuAnimeTitle = candidate.title
                    }
                  } label: {
                    HStack(spacing: 10) {
                      MarcoPosterImageView(
                        urlString: candidate.poster,
                        title: candidate.title,
                        year: candidate.year,
                        cornerRadius: 5
                      )
                        .frame(width: 30, height: 42)
                      VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                          Text(candidate.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                          if !candidate.year.isEmpty {
                            Text(candidate.year)
                              .font(.caption)
                              .foregroundStyle(.secondary)
                          }
                          if !candidate.mediaType.isEmpty {
                            Text(candidate.mediaType)
                              .font(.system(size: 10, weight: .medium))
                              .foregroundStyle(Color.accentColor)
                              .padding(.horizontal, 6)
                              .padding(.vertical, 1.5)
                              .background(Color.accentColor.opacity(0.12), in: Capsule())
                          }
                        }
                        if !candidate.subtitle.isEmpty {
                          Text(candidate.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        }
                      }
                      Spacer()
                      if overrideTitle == candidate.title {
                        Image(systemName: "checkmark.circle.fill")
                          .foregroundStyle(Color.accentColor)
                      }
                    }
                    .padding(8)
                    .background(
                      RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(overrideTitle == candidate.title ? 0.08 : 0.03))
                    )
                  }
                  .buttonStyle(.plain)
                }
              }
            }
          }

          Divider()

          VStack(alignment: .leading, spacing: 12) {
            Text("手动覆盖参数")
              .font(.subheadline.weight(.semibold))

            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
              GridRow {
                Text("校准片名")
                  .foregroundStyle(.secondary)
                TextField("留空沿用原始标题", text: $overrideTitle)
                  .textFieldStyle(.roundedBorder)
              }
              GridRow {
                Text("指定季号")
                  .foregroundStyle(.secondary)
                TextField("例如：1（留空自动识别）", text: $seasonText)
                  .textFieldStyle(.roundedBorder)
              }
              GridRow {
                Text("集数偏移")
                  .foregroundStyle(.secondary)
                Stepper(value: $episodeOffset, in: -50...50) {
                  Text(episodeOffset == 0 ? "0（不偏移）" : (episodeOffset > 0 ? "+\(episodeOffset) 集" : "\(episodeOffset) 集"))
                    .monospacedDigit()
                }
              }
              GridRow {
                Text("特别篇过滤")
                  .foregroundStyle(.secondary)
                Toggle("隐藏 SP / 预告 / 番外剧集", isOn: $hideSpecials)
                  .toggleStyle(.checkbox)
              }
              GridRow {
                Text("弹幕剧名")
                  .foregroundStyle(.secondary)
                TextField("自定义弹幕匹配标题（可选）", text: $danmuAnimeTitle)
                  .textFieldStyle(.roundedBorder)
              }
              GridRow {
                Text("弹幕番剧 ID")
                  .foregroundStyle(.secondary)
                TextField("番剧 ID（可选）", text: $danmuAnimeId)
                  .textFieldStyle(.roundedBorder)
              }
            }
          }
        }
        .padding(18)
      }

      Divider()

      HStack {
        Button("重置为默认") {
          resetToDefault()
        }
        .buttonStyle(.bordered)
        .disabled(isSaving)

        Spacer()

        Button("取消") {
          dismiss()
        }
        .keyboardShortcut(.cancelAction)

        Button {
          saveCalibration()
        } label: {
          if isSaving {
            ProgressView().controlSize(.small)
          } else {
            Text("保存校准")
          }
        }
        .buttonStyle(.borderedProminent)
        .disabled(isSaving)
        .keyboardShortcut(.defaultAction)
      }
      .padding(16)
    }
    .frame(width: 560, height: 540)
    .onAppear {
      searchKeyword = existingOverride?.title.isEmpty == false ? (existingOverride?.title ?? video.title) : video.title
      overrideTitle = existingOverride?.title ?? ""
      if let s = existingOverride?.seasonNumber {
        seasonText = String(s)
      }
      episodeOffset = existingOverride?.episodeOffset ?? 0
      hideSpecials = existingOverride?.hideSpecials ?? false
      danmuAnimeTitle = existingOverride?.danmuAnimeTitle ?? ""
      danmuAnimeId = existingOverride?.danmuAnimeId ?? ""
    }
  }

  private func runCandidateSearch() {
    let trimmed = searchKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    isSearching = true
    Task {
      candidates = await store.searchScrapeCandidates(keyword: trimmed)
      isSearching = false
    }
  }

  private func resetToDefault() {
    overrideTitle = ""
    seasonText = ""
    episodeOffset = 0
    hideSpecials = false
    danmuAnimeTitle = ""
    danmuAnimeId = ""
    isSaving = true
    Task {
      await store.clearScrapeOverride(siteKey: siteKey, videoId: video.id)
      isSaving = false
      dismiss()
    }
  }

  private func saveCalibration() {
    isSaving = true
    let parsedSeason = Int(seasonText.trimmingCharacters(in: .whitespacesAndNewlines))
    let trimmedDanmuId = danmuAnimeId.trimmingCharacters(in: .whitespacesAndNewlines)
    let model = MarcoScrapeOverride(
      title: overrideTitle.trimmingCharacters(in: .whitespacesAndNewlines),
      seasonNumber: parsedSeason,
      episodeOffset: episodeOffset,
      hideSpecials: hideSpecials,
      danmuAnimeId: trimmedDanmuId,
      danmuAnimeTitle: danmuAnimeTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    )
    Task {
      await store.saveScrapeOverride(siteKey: siteKey, videoId: video.id, override: model)
      isSaving = false
      dismiss()
    }
  }
}

// MARK: - Spatial Glass Favorites Library View

@MainActor
struct MarcoFavoritesView: View {
  @ObservedObject var store: MarcoAppStore
  @State private var filterText = ""

  private var filteredFavorites: [MarcoFavorite] {
    let query = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !query.isEmpty else { return store.favorites }
    return store.favorites.filter {
      $0.title.lowercased().contains(query) || $0.remarks.lowercased().contains(query)
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Text("收藏片单")
          .font(.system(size: 22, weight: .bold))
        if !store.favorites.isEmpty {
          Text("\(store.favorites.count) 部")
            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial, in: Capsule())
        }

        Spacer()

        HStack(spacing: 7) {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
          TextField("搜索收藏片名…", text: $filterText)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
          if !filterText.isEmpty {
            Button {
              filterText = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, 14)
        .frame(width: 230, height: 34)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))
      }
      .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
      .padding(.vertical, 12)

      if store.favorites.isEmpty {
        VStack {
          Spacer()
          MarcoEmptyStateCard(
            symbol: "star",
            title: "暂无收藏影片",
            message: "在任意影片海报右键菜单或详情页点击「收藏」，即可在这里建立个人精选影库。"
          )
          Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if filteredFavorites.isEmpty {
        VStack {
          Spacer()
          MarcoEmptyStateCard(
            symbol: "magnifyingglass",
            title: "未找到匹配的收藏",
            message: "没有包含「\(filterText)」的收藏条目。",
            actionTitle: "清除筛选"
          ) {
            filterText = ""
          }
          Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView(.vertical, showsIndicators: false) {
          LazyVGrid(
            columns: MarcoGridLayoutHelper.columns(for: store.settings.gridDensity),
            spacing: 24
          ) {
            ForEach(Array(filteredFavorites.enumerated()), id: \.offset) { _, fav in
              MarcoFavoriteCardView(store: store, favorite: fav)
            }
          }
          .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
          .padding(.top, 12)
          .padding(.bottom, 42)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

@MainActor
private struct MarcoFavoriteCardView: View {
  @ObservedObject var store: MarcoAppStore
  let favorite: MarcoFavorite

  @State private var isHovered = false

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ZStack {
        MarcoPosterImageView(
          urlString: favorite.poster,
          title: favorite.title,
          videoId: favorite.videoId,
          siteKey: favorite.site,
          cornerRadius: MarcoCinemaMetrics.posterCornerRadius
        )

        LinearGradient(
          colors: [.clear, Color.black.opacity(isHovered ? 0.44 : 0.20)],
          startPoint: .center,
          endPoint: .bottom
        )
        .clipShape(RoundedRectangle(cornerRadius: MarcoCinemaMetrics.posterCornerRadius, style: .continuous))
        .allowsHitTesting(false)

        VStack {
          HStack {
            Spacer()
            if !favorite.remarks.isEmpty {
              Text(favorite.remarks)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 8)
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
            .opacity(isHovered ? 1 : 0)
            .scaleEffect(isHovered ? 1 : 0.72)
          }
        }
        .padding(9)
        .allowsHitTesting(false)
      }
      .aspectRatio(0.70, contentMode: .fit)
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
        color: .black.opacity(isHovered ? 0.48 : 0.24),
        radius: isHovered ? 20 : 8,
        y: isHovered ? 13 : 5
      )
      .scaleEffect(isHovered ? 1.052 : 1.0)
      .offset(y: isHovered ? -7 : 0)

      VStack(alignment: .leading, spacing: 3) {
        Text(favorite.title.isEmpty ? "未命名影片" : favorite.title)
          .font(.system(size: 13, weight: .semibold))
          .lineLimit(1)
        let dateStr = MarcoDateFormatterHelper.formatTimestamp(favorite.updated)
        if !dateStr.isEmpty {
          Text(dateStr)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }
      .padding(.horizontal, 2)
    }
    .zIndex(isHovered ? 25 : 0)
    .contentShape(Rectangle())
    .onHover { hovering in
      withAnimation(.spring(response: 0.28, dampingFraction: 0.77)) {
        isHovered = hovering
      }
    }
    .onTapGesture {
      store.openDetailFromFavorite(favorite)
    }
    .contextMenu {
      Button {
        store.openDetailFromFavorite(favorite)
      } label: {
        Label("查看影片详情", systemImage: "info.circle")
      }
      Button(role: .destructive) {
        let placeholder = MarcoVideo(
          id: favorite.videoId,
          siteKey: favorite.site,
          title: favorite.title,
          poster: favorite.poster,
          remarks: favorite.remarks
        )
        Task { await store.toggleFavorite(siteKey: favorite.site, video: placeholder) }
      } label: {
        Label("取消收藏", systemImage: "star.slash")
      }
    }
  }
}

// MARK: - Spatial Glass Watch History View

@MainActor
struct MarcoHistoryView: View {
  @ObservedObject var store: MarcoAppStore
  @State private var filterText = ""
  @State private var showClearConfirm = false

  private var filteredHistory: [MarcoHistoryItem] {
    let query = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !query.isEmpty else { return store.history }
    return store.history.filter {
      $0.title.lowercased().contains(query) || $0.episode.lowercased().contains(query)
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Text("观看足迹")
          .font(.system(size: 22, weight: .bold))
        if !store.history.isEmpty {
          Text("\(store.history.count) 条")
            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial, in: Capsule())
        }

        Spacer()

        HStack(spacing: 7) {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
          TextField("搜索历史记录…", text: $filterText)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
          if !filterText.isEmpty {
            Button {
              filterText = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, 14)
        .frame(width: 220, height: 34)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))

        if !store.history.isEmpty {
          Button {
            showClearConfirm = true
          } label: {
            HStack(spacing: 5) {
              Image(systemName: "trash")
                .font(.system(size: 11.5, weight: .semibold))
              Text("清空")
                .font(.system(size: 12.5, weight: .medium))
            }
            .foregroundStyle(Color.red.opacity(0.92))
            .padding(.horizontal, 13)
            .frame(height: 34)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.red.opacity(0.28), lineWidth: 0.8))
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
      .padding(.vertical, 12)

      if store.privacyStatus.unlocked {
        HStack(spacing: 8) {
          Image(systemName: "lock.shield.fill")
            .foregroundStyle(Color.purple)
          Text("隐私空间已解锁：当前展示与记录的播放历史仅在隐私空间内可见，退出后自动隐藏。")
            .font(.caption)
            .foregroundStyle(Color.purple)
          Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.purple.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
        .padding(.bottom, 8)
      }

      if store.history.isEmpty {
        VStack {
          Spacer()
          MarcoEmptyStateCard(
            symbol: "clock.arrow.circlepath",
            title: "暂无观看历史",
            message: "播放任意影片后，系统会自动记录集数与秒级续播进度。"
          )
          Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if filteredHistory.isEmpty {
        VStack {
          Spacer()
          MarcoEmptyStateCard(
            symbol: "magnifyingglass",
            title: "未找到匹配的历史记录",
            message: "没有包含「\(filterText)」的记录。",
            actionTitle: "清除筛选"
          ) {
            filterText = ""
          }
          Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView(.vertical, showsIndicators: false) {
          LazyVStack(spacing: 12) {
            ForEach(Array(filteredHistory.enumerated()), id: \.offset) { _, item in
              MarcoHistoryRowView(
                item: item,
                onResume: { store.openDetailFromHistory(item) },
                onDelete: { Task { await store.removeHistoryItem(item) } }
              )
            }
          }
          .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
          .padding(.top, 8)
          .padding(.bottom, 42)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .alert("确认清空观看历史？", isPresented: $showClearConfirm) {
      Button("取消", role: .cancel) {}
      Button("清空全部", role: .destructive) {
        Task { await store.clearHistory() }
      }
    } message: {
      Text("此操作将清除当前空间内的全部本地播放进度记录，且无法撤销。")
    }
  }
}

@MainActor
private struct MarcoHistoryRowView: View {
  let item: MarcoHistoryItem
  let onResume: () -> Void
  let onDelete: () -> Void

  @State private var isHovered = false

  var body: some View {
    HStack(spacing: 16) {
      MarcoPosterImageView(
        urlString: item.poster,
        title: item.title,
        videoId: item.videoId,
        siteKey: item.site,
        cornerRadius: 10
      )
      .frame(width: 62, height: 88)
      .overlay(
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
      )

      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 8) {
          Text(item.title.isEmpty ? "未命名影片" : item.title)
            .font(.system(size: 15, weight: .semibold))
            .lineLimit(1)

          if !item.line.isEmpty {
            Text(item.line)
              .font(.system(size: 11, weight: .medium))
              .foregroundStyle(.secondary)
              .padding(.horizontal, 8)
              .padding(.vertical, 2)
              .background(Color.primary.opacity(0.08), in: Capsule())
          }
        }

        HStack(spacing: 10) {
          Text(item.episode.isEmpty ? "第 \(item.index + 1) 集" : item.episode)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Color.cyan)

          let updatedText = MarcoDateFormatterHelper.formatTimestamp(item.updated)
          if !updatedText.isEmpty {
            Text("· \(updatedText)")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }

        HStack(spacing: 10) {
          GeometryReader { pGeo in
            ZStack(alignment: .leading) {
              Capsule().fill(Color.primary.opacity(0.12))
              Capsule()
                .fill(LinearGradient(colors: [.cyan, .blue], startPoint: .leading, endPoint: .trailing))
                .frame(width: max(6, pGeo.size.width * CGFloat(item.progressFraction)))
            }
          }
          .frame(width: 240, height: 4)

          Text(
            item.durationMs > 0
              ? "\(MarcoFormatters.duration(Double(item.positionMs) / 1000.0)) / \(MarcoFormatters.duration(Double(item.durationMs) / 1000.0))"
              : MarcoFormatters.duration(Double(item.positionMs) / 1000.0)
          )
          .font(.system(size: 11, design: .monospaced))
          .foregroundStyle(.secondary)
        }
      }

      Spacer(minLength: 8)

      Button(action: onResume) {
        HStack(spacing: 5) {
          Image(systemName: "play.fill")
            .font(.system(size: 11, weight: .bold))
          Text("续播")
            .font(.system(size: 12.5, weight: .semibold))
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 16)
        .frame(height: 34)
        .background(Color.white, in: Capsule())
      }
      .buttonStyle(.plain)

      Button(action: onDelete) {
        Image(systemName: "trash")
          .font(.system(size: 12.5))
          .foregroundStyle(.secondary)
          .frame(width: 34, height: 34)
          .background(.ultraThinMaterial, in: Circle())
          .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8))
      }
      .buttonStyle(.plain)
      .help("删除此条观看记录")
    }
    .padding(14)
    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .strokeBorder(
          Color.white.opacity(isHovered ? 0.34 : 0.12),
          lineWidth: isHovered ? 1.05 : 0.8
        )
    )
    .shadow(color: .black.opacity(isHovered ? 0.26 : 0.10), radius: isHovered ? 14 : 5, y: isHovered ? 7 : 2)
    .offset(y: isHovered ? -2 : 0)
    .contentShape(Rectangle())
    .onHover { hovering in
      withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
        isHovered = hovering
      }
    }
    .onTapGesture {
      onResume()
    }
  }
}

// MARK: - Spatial Glass Offline Downloads View

@MainActor
struct MarcoDownloadsView: View {
  @ObservedObject var store: MarcoAppStore
  @State private var statusFilter: String = "all"

  private var filteredTasks: [MarcoDownloadTask] {
    switch statusFilter {
    case "active":
      return store.downloads.filter { $0.isActive || $0.status == "paused" || $0.status == "failed" }
    case "completed":
      return store.downloads.filter { $0.status == "completed" }
    default:
      return store.downloads
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Text("离线缓存")
          .font(.system(size: 22, weight: .bold))

        if !store.downloads.isEmpty {
          Text("共 \(store.downloads.count) 项")
            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial, in: Capsule())
        }

        HStack(spacing: 4) {
          ForEach([("all", "全部"), ("active", "进行中"), ("completed", "已完成")], id: \.0) { tag, label in
            let isSelected = statusFilter == tag
            Button {
              statusFilter = tag
            } label: {
              Text(label)
                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? Color.black : Color.secondary)
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background(isSelected ? Color.white : Color.clear, in: Capsule())
            }
            .buttonStyle(.plain)
          }
        }
        .padding(4)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))

        Spacer()

        Button {
          Task { await store.openDownloadsFolder() }
        } label: {
          HStack(spacing: 6) {
            Image(systemName: "folder")
              .font(.system(size: 12, weight: .semibold))
            Text("在访达中打开目录")
              .font(.system(size: 12.5, weight: .medium))
          }
          .padding(.horizontal, 14)
          .frame(height: 34)
          .background(.ultraThinMaterial, in: Capsule())
          .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
      }
      .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
      .padding(.vertical, 12)

      if store.downloads.isEmpty {
        VStack {
          Spacer()
          MarcoEmptyStateCard(
            symbol: "arrow.down.circle",
            title: "暂无离线下载任务",
            message: "在影片详情页点击「批量下载」，即可将剧集缓存至本地磁盘并随时离线无网播放。"
          )
          Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if filteredTasks.isEmpty {
        VStack {
          Spacer()
          MarcoEmptyStateCard(
            symbol: "tray",
            title: "该分组下暂无任务",
            message: "可切换上方状态标签查看其他下载记录。"
          )
          Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView(.vertical, showsIndicators: false) {
          LazyVStack(spacing: 12) {
            ForEach(filteredTasks) { task in
              MarcoDownloadTaskRow(store: store, task: task)
            }
          }
          .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
          .padding(.top, 8)
          .padding(.bottom, 42)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

@MainActor
private struct MarcoDownloadTaskRow: View {
  @ObservedObject var store: MarcoAppStore
  let task: MarcoDownloadTask

  @State private var isHovered = false

  private var statusTint: Color {
    switch task.status {
    case "completed": return .green
    case "downloading": return .cyan
    case "paused": return .orange
    case "failed": return .red
    default: return .secondary
    }
  }

  var body: some View {
    HStack(spacing: 15) {
      MarcoPosterImageView(
        urlString: task.poster,
        title: task.title,
        videoId: task.videoId,
        siteKey: task.siteKey,
        cornerRadius: 10
      )
      .frame(width: 58, height: 82)
      .overlay(
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
      )

      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 8) {
          Text(task.title.isEmpty ? "离线影片" : task.title)
            .font(.system(size: 14.5, weight: .semibold))
            .lineLimit(1)

          if !task.episodeName.isEmpty {
            Text(task.episodeName)
              .font(.subheadline)
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }

          Text(task.statusLabel)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(statusTint)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(statusTint.opacity(0.14), in: Capsule())
        }

        GeometryReader { pGeo in
          ZStack(alignment: .leading) {
            Capsule().fill(Color.primary.opacity(0.12))
            Capsule()
              .fill(statusTint)
              .frame(width: max(4, pGeo.size.width * CGFloat(min(1.0, max(0.0, task.progress)))))
          }
        }
        .frame(height: 4)

        HStack(spacing: 12) {
          if task.totalBytes > 0 {
            Text("\(MarcoFormatters.byteSize(task.receivedBytes)) / \(MarcoFormatters.byteSize(task.totalBytes))")
          } else if task.receivedBytes > 0 {
            Text(MarcoFormatters.byteSize(task.receivedBytes))
          }

          Text(String(format: "%.0f%%", min(100, max(0, task.progress * 100))))

          if task.status == "downloading" && task.speed > 0 {
            Text("\(MarcoFormatters.byteSize(Int(task.speed)))/s")
              .foregroundStyle(Color.cyan)
          }

          if !task.error.isEmpty {
            Text(task.error)
              .foregroundStyle(Color.red)
              .lineLimit(1)
          }
        }
        .font(.system(size: 11, design: .monospaced))
        .foregroundStyle(.secondary)
      }

      Spacer(minLength: 8)

      HStack(spacing: 8) {
        if task.status == "completed" && !task.filePath.isEmpty {
          Button {
            playOfflineTask()
          } label: {
            HStack(spacing: 5) {
              Image(systemName: "play.fill")
                .font(.system(size: 11, weight: .bold))
              Text("离线播放")
                .font(.system(size: 12.5, weight: .semibold))
            }
            .foregroundStyle(.black)
            .padding(.horizontal, 15)
            .frame(height: 32)
            .background(Color.white, in: Capsule())
          }
          .buttonStyle(.plain)

          Button {
            let fileURL = URL(fileURLWithPath: task.filePath)
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
          } label: {
            Image(systemName: "folder")
              .font(.system(size: 12.5))
              .frame(width: 32, height: 32)
              .background(.ultraThinMaterial, in: Circle())
          }
          .buttonStyle(.plain)
          .help("在访达中显示文件")
        } else if task.isActive {
          Button {
            Task { await store.pauseDownload(id: task.id) }
          } label: {
            Label("暂停", systemImage: "pause.fill")
              .font(.system(size: 12, weight: .medium))
              .padding(.horizontal, 12)
              .frame(height: 32)
              .background(.ultraThinMaterial, in: Capsule())
          }
          .buttonStyle(.plain)
        } else {
          Button {
            Task { await store.resumeDownload(id: task.id) }
          } label: {
            Label("继续", systemImage: "play.fill")
              .font(.system(size: 12, weight: .medium))
              .padding(.horizontal, 12)
              .frame(height: 32)
              .background(.ultraThinMaterial, in: Capsule())
          }
          .buttonStyle(.plain)
        }

        Button {
          Task { await store.removeDownload(id: task.id) }
        } label: {
          Image(systemName: "trash")
            .font(.system(size: 12.5))
            .foregroundStyle(.secondary)
            .frame(width: 32, height: 32)
            .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .help("删除下载任务")
      }
    }
    .padding(14)
    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .strokeBorder(Color.white.opacity(isHovered ? 0.30 : 0.12), lineWidth: 0.85)
    )
    .onHover { isHovered = $0 }
  }

  private func playOfflineTask() {
    let ep = MarcoEpisode(
      name: task.episodeName.isEmpty ? task.title : task.episodeName,
      url: task.filePath
    )
    let req = MarcoPlaybackRequest(
      siteKey: task.siteKey.isEmpty ? "__offline_download__" : task.siteKey,
      siteName: task.siteName.isEmpty ? "离线下载" : task.siteName,
      videoId: task.videoId.isEmpty ? task.id : task.videoId,
      title: task.title,
      poster: task.poster,
      lineName: task.lineName.isEmpty ? "本地文件" : task.lineName,
      episodes: [ep],
      initialEpisodeIndex: 0
    )
    store.startPlayback(request: req)
  }
}

// MARK: - Spatial Glass 4K Netdisk & Quark Owned Drive Browser

@MainActor
struct MarcoNetdiskLibraryView: View {
  @ObservedObject var store: MarcoAppStore

  private let defaultDrives: [(drive: String, name: String)] = [
    ("quark", "夸克网盘"),
    ("uc", "UC 网盘"),
    ("baidu", "百度网盘"),
    ("ali", "阿里云盘"),
  ]

  private var quarkLoggedIn: Bool {
    store.netdiskStatus.first(where: { $0.drive == "quark" })?.loggedIn == true
  }

  private func statusForDrive(_ drive: String, fallbackName: String) -> MarcoNetdiskDriveStatus {
    store.netdiskStatus.first(where: { $0.drive == drive })
      ?? MarcoNetdiskDriveStatus(drive: drive, name: fallbackName, loggedIn: false, hint: "")
  }

  var body: some View {
    VStack(spacing: 14) {
      driveStatusDeck
      quarkOwnedBrowserSection
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .task {
      if quarkLoggedIn && store.quarkFiles.isEmpty && !store.isLoadingQuarkFiles {
        await store.loadQuarkOwnedFolder(folderId: "0")
      }
    }
  }

  private var driveStatusDeck: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        VStack(alignment: .leading, spacing: 3) {
          Text("我的 4K 云盘")
            .font(.system(size: 22, weight: .bold))
          Text("支持扫码、内置浏览器与手动 Cookie 授权，直连夸克个人网盘原画直放")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
        Spacer()
        Button {
          store.showNetdiskSheet = true
        } label: {
          HStack(spacing: 6) {
            Image(systemName: "qrcode.viewfinder")
              .font(.system(size: 12.5, weight: .bold))
            Text("账号与扫码管理")
              .font(.system(size: 13, weight: .semibold))
          }
          .foregroundStyle(.black)
          .padding(.horizontal, 18)
          .frame(height: 36)
          .background(Color.white, in: Capsule())
        }
        .buttonStyle(.plain)
      }

      HStack(spacing: 12) {
        ForEach(defaultDrives, id: \.drive) { item in
          let st = statusForDrive(item.drive, fallbackName: item.name)
          Button {
            store.showNetdiskSheet = true
          } label: {
            HStack(spacing: 10) {
              Circle()
                .fill(st.loggedIn ? Color.green : Color.secondary.opacity(0.45))
                .frame(width: 8, height: 8)
              VStack(alignment: .leading, spacing: 2) {
                Text(st.name.isEmpty ? item.name : st.name)
                  .font(.system(size: 13, weight: .semibold))
                  .foregroundStyle(.primary)
                Text(st.loggedIn ? (st.hint.isEmpty ? "已授权连接" : st.hint) : "点击连接账号")
                  .font(.system(size: 11))
                  .foregroundStyle(st.loggedIn ? Color.green : Color.secondary)
                  .lineLimit(1)
              }
              Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
              RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                  st.loggedIn ? Color.green.opacity(0.38) : Color.white.opacity(0.12),
                  lineWidth: 0.9
                )
            )
          }
          .buttonStyle(.plain)
        }
      }
    }
    .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
    .padding(.top, 10)
  }

  @ViewBuilder
  private var quarkOwnedBrowserSection: some View {
    if !quarkLoggedIn {
      VStack {
        Spacer()
        MarcoEmptyStateCard(
          symbol: "externaldrive.badge.icloud",
          title: "登录夸克网盘以浏览个人片库",
          message: "授权夸克账号后，可直接在此按目录浏览个人网盘视频并享受 4K 原画秒播。",
          actionTitle: "立即扫码登录夸克"
        ) {
          store.showNetdiskSheet = true
        }
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      VStack(spacing: 10) {
        HStack(spacing: 8) {
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
              ForEach(Array(store.quarkFolderStack.enumerated()), id: \.offset) { idx, entry in
                if idx > 0 {
                  Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                }
                Button {
                  if idx < store.quarkFolderStack.count {
                    store.quarkFolderStack = Array(store.quarkFolderStack.prefix(idx + 1))
                  }
                  Task { await store.loadQuarkOwnedFolder(folderId: entry.id) }
                } label: {
                  Text(entry.name)
                    .font(.system(size: 12.5, weight: idx == store.quarkFolderStack.count - 1 ? .semibold : .regular))
                    .foregroundStyle(idx == store.quarkFolderStack.count - 1 ? Color.primary : Color.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                      Capsule()
                        .fill(idx == store.quarkFolderStack.count - 1 ? Color.primary.opacity(0.10) : Color.clear)
                    )
                }
                .buttonStyle(.plain)
              }
            }
          }
          .scrollClipDisabled()

          Spacer()

          Button {
            let currentId = store.quarkFolderStack.last?.id ?? "0"
            Task { await store.loadQuarkOwnedFolder(folderId: currentId) }
          } label: {
            HStack(spacing: 5) {
              Image(systemName: "arrow.clockwise")
                .font(.system(size: 11, weight: .semibold))
              Text("刷新目录")
                .font(.system(size: 12, weight: .medium))
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))
          }
          .buttonStyle(.plain)
          .disabled(store.isLoadingQuarkFiles)
        }
        .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)

        if let err = store.quarkError, !err.isEmpty {
          VStack {
            Spacer()
            MarcoEmptyStateCard(
              symbol: "exclamationmark.triangle",
              title: "读取夸克网盘目录失败",
              message: err,
              actionTitle: "重试"
            ) {
              let currentId = store.quarkFolderStack.last?.id ?? "0"
              Task { await store.loadQuarkOwnedFolder(folderId: currentId) }
            }
            Spacer()
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if store.isLoadingQuarkFiles && store.quarkFiles.isEmpty {
          VStack {
            Spacer()
            ProgressView("正在加载夸克云盘目录…")
            Spacer()
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if store.quarkFiles.isEmpty {
          VStack {
            Spacer()
            MarcoEmptyStateCard(
              symbol: "folder",
              title: "当前文件夹为空",
              message: "此目录下暂无文件或视频。"
            )
            Spacer()
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 8) {
              ForEach(store.quarkFiles) { item in
                MarcoQuarkFileRow(item: item) {
                  if item.isFolder {
                    Task { await store.loadQuarkOwnedFolder(folderId: item.id, folderName: item.name) }
                  } else if item.isVideo {
                    store.playQuarkOwnedFile(item)
                  }
                }
              }
            }
            .padding(.horizontal, MarcoCinemaMetrics.horizontalGutter)
            .padding(.bottom, 42)
          }
        }
      }
    }
  }
}

@MainActor
private struct MarcoQuarkFileRow: View {
  let item: MarcoQuarkFileItem
  let onActivate: () -> Void

  @State private var isHovered = false

  var body: some View {
    HStack(spacing: 14) {
      ZStack {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
          .fill(item.isFolder ? Color.blue.opacity(0.16) : Color.cyan.opacity(0.14))
          .frame(width: 36, height: 36)
        Image(systemName: item.isFolder ? "folder.fill" : (item.isVideo ? "film.fill" : "doc"))
          .font(.system(size: 15, weight: .semibold))
          .foregroundStyle(item.isFolder ? Color.blue : (item.isVideo ? Color.cyan : Color.secondary))
      }

      VStack(alignment: .leading, spacing: 3) {
        Text(item.name)
          .font(.system(size: 13.5, weight: .medium))
          .foregroundStyle(.primary)
          .lineLimit(1)

        HStack(spacing: 10) {
          if !item.isFolder && item.sizeBytes > 0 {
            Text(MarcoFormatters.byteSize(item.sizeBytes))
          }
          let timeStr = MarcoDateFormatterHelper.formatTimestamp(item.updatedAt)
          if !timeStr.isEmpty {
            Text(timeStr)
          }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
      }

      Spacer(minLength: 8)

      if item.isFolder {
        Image(systemName: "chevron.right")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.tertiary)
      } else if item.isVideo {
        Button(action: onActivate) {
          HStack(spacing: 5) {
            Image(systemName: "play.fill")
              .font(.system(size: 10, weight: .bold))
            Text("原画播放")
              .font(.system(size: 12, weight: .semibold))
          }
          .foregroundStyle(.black)
          .padding(.horizontal, 14)
          .frame(height: 28)
          .background(Color.white, in: Capsule())
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 11)
    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .strokeBorder(
          Color.white.opacity(isHovered ? 0.34 : 0.11),
          lineWidth: isHovered ? 1.0 : 0.8
        )
    )
    .offset(y: isHovered ? -1.5 : 0)
    .contentShape(Rectangle())
    .onHover { hovering in
      withAnimation(.spring(response: 0.22, dampingFraction: 0.80)) {
        isHovered = hovering
      }
    }
    .onTapGesture {
      onActivate()
    }
  }
}

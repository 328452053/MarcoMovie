// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Foundation
import SwiftUI

// MARK: - Video Detail View

@MainActor
struct MarcoDetailView: View {
  @ObservedObject var store: MarcoAppStore
  let target: MarcoAppStore.DetailNavigationTarget

  @State private var selectedLineIndex: Int = 0
  @State private var isDescending: Bool = false
  @State private var episodeFilter: String = ""
  @State private var isSynopsisExpanded: Bool = false
  @State private var showBatchDownloadSheet: Bool = false
  @State private var showScrapeSheet: Bool = false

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
    VStack(spacing: 0) {
      detailTopBar
      Divider()
      detailScrollContent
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

  // MARK: - Top Detail Navigation Bar

  private var detailTopBar: some View {
    HStack(spacing: 12) {
      Button {
        store.presentedDetailTarget = nil
      } label: {
        Label("返回", systemImage: "chevron.left")
          .font(.system(size: 13, weight: .medium))
      }
      .buttonStyle(.bordered)
      .controlSize(.regular)

      HStack(spacing: 8) {
        Text(effectiveVideo.title.isEmpty ? "影片详情" : effectiveVideo.title)
          .font(.headline)
          .lineLimit(1)

        if !effectiveSiteName.isEmpty {
          Text(effectiveSiteName)
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.primary.opacity(0.06), in: Capsule())
        }
      }

      Spacer(minLength: 8)

      Button {
        Task { await store.toggleFavorite(siteKey: effectiveSiteKey, video: effectiveVideo) }
      } label: {
        Label(isFavorited ? "已收藏" : "收藏", systemImage: isFavorited ? "star.fill" : "star")
      }
      .buttonStyle(.bordered)
      .tint(isFavorited ? Color.orange : Color?.none)
      .disabled(effectiveSiteKey.isEmpty || effectiveVideo.id.isEmpty)

      Button {
        showBatchDownloadSheet = true
      } label: {
        Label("批量下载", systemImage: "arrow.down.circle")
      }
      .buttonStyle(.bordered)
      .disabled(effectiveVideo.lines.isEmpty)

      Button {
        showScrapeSheet = true
      } label: {
        Label("剧集校准", systemImage: "wand.and.stars")
      }
      .buttonStyle(.bordered)
      .disabled(payload == nil)

      Button {
        let title = effectiveVideo.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        store.presentedDetailTarget = nil
        store.selectedSection = .search
        Task { await store.startGlobalSearch(title) }
      } label: {
        Label("跨源搜索", systemImage: "magnifyingglass")
      }
      .buttonStyle(.bordered)
      .disabled(effectiveVideo.title.isEmpty)
    }
    .padding(.horizontal, 22)
    .padding(.vertical, 11)
    .background(Color(nsColor: .controlBackgroundColor).opacity(0.45))
  }

  // MARK: - Detail Body

  @ViewBuilder
  private var detailScrollContent: some View {
    if store.isLoadingDetail && payload == nil {
      VStack(spacing: 14) {
        Spacer()
        ProgressView("正在解析影片详情与播放线路…")
        if !target.title.isEmpty {
          Text(target.title)
            .font(.subheadline)
            .foregroundStyle(.secondary)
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
          actionTitle: "重试"
        ) {
          Task { await store.loadDetail(for: target) }
        }
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      ScrollView {
        VStack(alignment: .leading, spacing: 26) {
          heroHeaderSection

          if !store.detailCast.isEmpty {
            castStripSection
          }

          episodesSection
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
      }
    }
  }

  // MARK: - Widescreen Hero Header

  private var heroHeaderSection: some View {
    let video = effectiveVideo
    let history = payload?.history

    return ZStack {
      MarcoPosterImageView(
        urlString: video.poster,
        headers: video.posterHeaders,
        cornerRadius: 0
      )
      .blur(radius: 30)
      .scaleEffect(1.12)
      .overlay(
        LinearGradient(
          colors: [
            Color.black.opacity(0.86),
            Color.black.opacity(0.68),
            Color.black.opacity(0.54),
          ],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )
      )

      HStack(alignment: .top, spacing: 24) {
        MarcoPosterImageView(
          urlString: video.poster,
          headers: video.posterHeaders,
          cornerRadius: 12
        )
        .frame(width: 174, height: 260)
        .overlay(
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(Color.white.opacity(0.22), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 16, y: 8)

        VStack(alignment: .leading, spacing: 12) {
          Text(video.title.isEmpty ? "未命名影片" : video.title)
            .font(.system(size: 28, weight: .bold))
            .foregroundStyle(Color.white)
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
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.yellow.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
          }

          HStack(spacing: 14) {
            Button {
              triggerPrimaryPlay()
            } label: {
              HStack(spacing: 7) {
                Image(systemName: "play.fill")
                Text(primaryPlayButtonTitle(history: history))
              }
              .font(.system(size: 14, weight: .semibold))
              .padding(.horizontal, 10)
              .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(video.lines.isEmpty || (activeLine?.episodes.isEmpty ?? true))

            if let hist = history, hist.durationMs > 0 {
              VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: hist.progressFraction)
                  .progressViewStyle(.linear)
                  .tint(Color.accentColor)
                  .frame(width: 170)
                Text(
                  "已看 \(MarcoFormatters.duration(Double(hist.positionMs) / 1000.0)) / \(MarcoFormatters.duration(Double(hist.durationMs) / 1000.0))"
                )
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.8))
              }
            }
          }
          .padding(.top, 2)

          if !video.actor.isEmpty {
            Text("主演：\(video.actor)")
              .font(.caption)
              .foregroundStyle(Color.white.opacity(0.78))
              .lineLimit(2)
          }

          if !video.description.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
              Text(video.description)
                .font(.callout)
                .foregroundStyle(Color.white.opacity(0.86))
                .lineLimit(isSynopsisExpanded ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)

              if video.description.count > 90 {
                Button(isSynopsisExpanded ? "收起简介" : "展开全部简介") {
                  withAnimation(.easeInOut(duration: 0.18)) {
                    isSynopsisExpanded.toggle()
                  }
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
              }
            }
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(26)
    }
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .stroke(Color.primary.opacity(0.1), lineWidth: 0.8)
    )
    .shadow(color: Color.black.opacity(0.16), radius: 14, y: 6)
  }

  private func metadataPillsRow(video: MarcoVideo) -> some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        if let score = video.doubanScore, score > 0 {
          heroBadge("豆瓣 \(String(format: "%.1f", score))", fill: Color.orange.opacity(0.9))
        }
        if let rt = video.rtScore, rt > 0 {
          heroBadge("烂番茄 \(rt)%", fill: Color.red.opacity(0.85))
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
          heroBadge(video.remarks, fill: Color.accentColor.opacity(0.85))
        }
        ForEach(Array(video.badges.enumerated()), id: \.offset) { _, badge in
          if !badge.isEmpty {
            heroBadge(badge, fill: Color.purple.opacity(0.75))
          }
        }
      }
    }
  }

  private func heroBadge(_ text: String, fill: Color = Color.white.opacity(0.16)) -> some View {
    Text(text)
      .font(.system(size: 11.5, weight: .semibold))
      .foregroundStyle(Color.white)
      .padding(.horizontal, 9)
      .padding(.vertical, 3.5)
      .background(fill, in: Capsule())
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

  // MARK: - Cast Strip

  private var castStripSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      Label("演职员", systemImage: "person.2")
        .font(.title3.weight(.bold))

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 16) {
          ForEach(Array(store.detailCast.enumerated()), id: \.offset) { _, member in
            VStack(spacing: 6) {
              MarcoPosterImageView(
                urlString: member.avatarUrl,
                cornerRadius: 28,
                contentMode: .fill,
                placeholderSymbol: "person.fill"
              )
              .frame(width: 56, height: 56)
              .clipShape(Circle())
              .overlay(
                Circle()
                  .stroke(Color.primary.opacity(0.1), lineWidth: 0.8)
              )

              Text(member.name)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)

              if !member.role.isEmpty {
                Text(member.role)
                  .font(.system(size: 10.5))
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
              }
            }
            .frame(width: 78)
          }
        }
        .padding(.vertical, 2)
      }
    }
  }

  // MARK: - Play Lines & Episodes Grid

  private var episodesSection: some View {
    let lines = effectiveVideo.lines

    return VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .center, spacing: 12) {
        Label("选集与线路", systemImage: "list.number")
          .font(.title3.weight(.bold))

        if let line = activeLine {
          Text("共 \(line.episodes.count) 集")
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 2.5)
            .background(Color.primary.opacity(0.06), in: Capsule())
        }

        Spacer()

        HStack(spacing: 6) {
          Image(systemName: "magnifyingglass")
            .font(.caption)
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
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .frame(width: 158)
        .background(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color(nsColor: .textBackgroundColor))
        )
        .overlay(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .stroke(Color.primary.opacity(0.1), lineWidth: 0.8)
        )

        Button {
          isDescending.toggle()
        } label: {
          Label(isDescending ? "倒序" : "正序", systemImage: "arrow.up.arrow.down")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
      }

      if lines.isEmpty {
        MarcoEmptyStateCard(
          symbol: "play.slash",
          title: "暂无可用播放线路",
          message: "该影片在当前片源中未解析出可播放剧集，可点击右上角「跨源搜索」查找其他可用片源。"
        )
      } else {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 8) {
            ForEach(Array(lines.enumerated()), id: \.offset) { idx, line in
              let isSelected = idx == selectedLineIndex
              Button {
                selectedLineIndex = idx
              } label: {
                HStack(spacing: 5) {
                  Text(line.name.isEmpty ? "线路 \(idx + 1)" : line.name)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                  Text("\(line.episodes.count)")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .opacity(isSelected ? 0.9 : 0.65)
                }
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                  Capsule()
                    .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.07))
                )
              }
              .buttonStyle(.plain)
            }
          }
        }

        if let line = activeLine {
          if displayedEpisodes.isEmpty {
            Text("未找到匹配「\(episodeFilter)」的剧集")
              .font(.subheadline)
              .foregroundStyle(.secondary)
              .padding(.vertical, 20)
          } else {
            LazyVGrid(
              columns: [GridItem(.adaptive(minimum: 112, maximum: 185), spacing: 10)],
              spacing: 10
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
private struct MarcoEpisodeButton: View {
  let title: String
  let isResumed: Bool
  let action: () -> Void

  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 5) {
        if isResumed {
          Image(systemName: "play.fill")
            .font(.system(size: 9.5))
        }
        Text(title)
          .font(.system(size: 12.5, weight: isResumed ? .semibold : .regular))
          .lineLimit(1)
      }
      .foregroundStyle(isResumed ? Color.white : Color.primary)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, 10)
      .padding(.vertical, 8.5)
      .background(
        RoundedRectangle(cornerRadius: 8, style: .continuous)
          .fill(
            isResumed
              ? Color.accentColor
              : Color(nsColor: .controlBackgroundColor).opacity(isHovered ? 0.98 : 0.72)
          )
      )
      .overlay(
        RoundedRectangle(cornerRadius: 8, style: .continuous)
          .stroke(
            isResumed
              ? Color.accentColor
              : (isHovered ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.09)),
            lineWidth: isHovered || isResumed ? 1.1 : 0.8
          )
      )
    }
    .buttonStyle(.plain)
    .onHover { hovering in
      isHovered = hovering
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
                      MarcoPosterImageView(urlString: candidate.poster, cornerRadius: 5)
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

// MARK: - Favorites Library View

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
        Text("我的收藏")
          .font(.title2.weight(.bold))
        Text("\(store.favorites.count) 部")
          .font(.caption.weight(.medium))
          .foregroundStyle(.secondary)
          .padding(.horizontal, 8)
          .padding(.vertical, 3)
          .background(Color.primary.opacity(0.06), in: Capsule())

        Spacer()

        HStack(spacing: 6) {
          Image(systemName: "magnifyingglass")
            .font(.caption)
            .foregroundStyle(.secondary)
          TextField("筛选收藏…", text: $filterText)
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
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(width: 210)
        .background(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color(nsColor: .textBackgroundColor))
        )
        .overlay(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .stroke(Color.primary.opacity(0.1), lineWidth: 0.8)
        )
      }
      .padding(.horizontal, 24)
      .padding(.vertical, 14)
      .background(Color(nsColor: .controlBackgroundColor).opacity(0.4))

      Divider()

      if store.favorites.isEmpty {
        VStack {
          Spacer()
          MarcoEmptyStateCard(
            symbol: "star",
            title: "暂无收藏影片",
            message: "在任意影片卡片右键菜单或详情页点击「收藏」，即可在这里快速访问。"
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
        ScrollView {
          LazyVGrid(
            columns: MarcoGridLayoutHelper.columns(for: store.settings.gridDensity),
            spacing: 18
          ) {
            ForEach(Array(filteredFavorites.enumerated()), id: \.offset) { _, fav in
              MarcoFavoriteCardView(store: store, favorite: fav)
            }
          }
          .padding(.horizontal, 24)
          .padding(.vertical, 20)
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
    VStack(alignment: .leading, spacing: 7) {
      Color.clear
        .aspectRatio(2.0 / 3.0, contentMode: .fit)
        .overlay(
          MarcoPosterImageView(urlString: favorite.poster, cornerRadius: 0)
        )
        .overlay(alignment: .bottomTrailing) {
          if !favorite.remarks.isEmpty {
            Text(favorite.remarks)
              .font(.system(size: 10.5, weight: .medium))
              .foregroundStyle(Color.white)
              .lineLimit(1)
              .padding(.horizontal, 7)
              .padding(.vertical, 3)
              .background(Color.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
              .padding(7)
          }
        }
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: 11, style: .continuous)
            .stroke(
              isHovered ? Color.accentColor.opacity(0.75) : Color.primary.opacity(0.08),
              lineWidth: isHovered ? 1.4 : 0.8
            )
        )
        .shadow(color: Color.black.opacity(isHovered ? 0.2 : 0.08), radius: isHovered ? 10 : 5, y: 3)

      VStack(alignment: .leading, spacing: 2) {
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
    .scaleEffect(isHovered ? 1.02 : 1.0)
    .animation(.easeOut(duration: 0.14), value: isHovered)
    .contentShape(Rectangle())
    .onHover { hovering in
      isHovered = hovering
    }
    .onTapGesture {
      store.openDetailFromFavorite(favorite)
    }
    .contextMenu {
      Button {
        store.openDetailFromFavorite(favorite)
      } label: {
        Label("查看详情", systemImage: "info.circle")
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

// MARK: - Watch History View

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
        Text("观看历史")
          .font(.title2.weight(.bold))
        Text("\(store.history.count) 条")
          .font(.caption.weight(.medium))
          .foregroundStyle(.secondary)
          .padding(.horizontal, 8)
          .padding(.vertical, 3)
          .background(Color.primary.opacity(0.06), in: Capsule())

        Spacer()

        HStack(spacing: 6) {
          Image(systemName: "magnifyingglass")
            .font(.caption)
            .foregroundStyle(.secondary)
          TextField("筛选历史记录…", text: $filterText)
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
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(width: 210)
        .background(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color(nsColor: .textBackgroundColor))
        )
        .overlay(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .stroke(Color.primary.opacity(0.1), lineWidth: 0.8)
        )

        Button(role: .destructive) {
          showClearConfirm = true
        } label: {
          Label("清空历史", systemImage: "trash")
        }
        .buttonStyle(.bordered)
        .disabled(store.history.isEmpty)
      }
      .padding(.horizontal, 24)
      .padding(.vertical, 14)
      .background(Color(nsColor: .controlBackgroundColor).opacity(0.4))

      Divider()

      if store.privacyStatus.unlocked {
        HStack(spacing: 8) {
          Image(systemName: "lock.shield.fill")
            .foregroundStyle(Color.purple)
          Text("隐私空间已解锁：当前展示与记录的播放历史仅在隐私空间内可见，退出后自动隐藏。")
            .font(.caption)
            .foregroundStyle(Color.purple)
          Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 9)
        .background(Color.purple.opacity(0.1))
        Divider()
      }

      if store.history.isEmpty {
        VStack {
          Spacer()
          MarcoEmptyStateCard(
            symbol: "clock.arrow.circlepath",
            title: "暂无观看历史",
            message: "播放任意影片后，系统会自动记录您的集数与秒级续播进度。"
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
        ScrollView {
          LazyVStack(spacing: 10) {
            ForEach(Array(filteredHistory.enumerated()), id: \.offset) { _, item in
              MarcoHistoryRowView(
                item: item,
                onResume: { store.openDetailFromHistory(item) },
                onDelete: { Task { await store.removeHistoryItem(item) } }
              )
            }
          }
          .padding(.horizontal, 24)
          .padding(.vertical, 18)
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
    HStack(spacing: 14) {
      MarcoPosterImageView(urlString: item.poster, cornerRadius: 8)
        .frame(width: 56, height: 80)

      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 8) {
          Text(item.title.isEmpty ? "未命名影片" : item.title)
            .font(.system(size: 14.5, weight: .semibold))
            .lineLimit(1)

          if !item.line.isEmpty {
            Text(item.line)
              .font(.system(size: 11))
              .foregroundStyle(.secondary)
              .padding(.horizontal, 7)
              .padding(.vertical, 2)
              .background(Color.primary.opacity(0.06), in: Capsule())
          }
        }

        HStack(spacing: 10) {
          Text(item.episode.isEmpty ? "第 \(item.index + 1) 集" : item.episode)
            .font(.subheadline)
            .foregroundStyle(Color.accentColor)

          let updatedText = MarcoDateFormatterHelper.formatTimestamp(item.updated)
          if !updatedText.isEmpty {
            Text("· \(updatedText)")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }

        HStack(spacing: 10) {
          ProgressView(value: item.progressFraction)
            .progressViewStyle(.linear)
            .tint(Color.accentColor)
            .frame(maxWidth: 260)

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

      Button {
        onResume()
      } label: {
        Label("继续观看", systemImage: "play.fill")
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.regular)

      Button(role: .destructive) {
        onDelete()
      } label: {
        Image(systemName: "trash")
      }
      .buttonStyle(.bordered)
      .controlSize(.regular)
      .help("删除此条观看记录")
    }
    .padding(12)
    .background(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(Color(nsColor: .controlBackgroundColor).opacity(isHovered ? 0.95 : 0.68))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .stroke(isHovered ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 0.9)
    )
    .contentShape(Rectangle())
    .onHover { hovering in
      isHovered = hovering
    }
    .onTapGesture {
      onResume()
    }
  }
}

// MARK: - Offline Downloads View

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
        Text("离线下载")
          .font(.title2.weight(.bold))

        Text("共 \(store.downloads.count) 项")
          .font(.caption.weight(.medium))
          .foregroundStyle(.secondary)
          .padding(.horizontal, 8)
          .padding(.vertical, 3)
          .background(Color.primary.opacity(0.06), in: Capsule())

        Picker("状态筛选", selection: $statusFilter) {
          Text("全部").tag("all")
          Text("进行中").tag("active")
          Text("已完成").tag("completed")
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 220)

        Spacer()

        Button {
          Task { await store.openDownloadsFolder() }
        } label: {
          Label("在访达中打开下载目录", systemImage: "folder")
        }
        .buttonStyle(.bordered)
      }
      .padding(.horizontal, 24)
      .padding(.vertical, 14)
      .background(Color(nsColor: .controlBackgroundColor).opacity(0.4))

      Divider()

      if store.downloads.isEmpty {
        VStack {
          Spacer()
          MarcoEmptyStateCard(
            symbol: "arrow.down.circle",
            title: "暂无离线下载任务",
            message: "在影片详情页点击「批量下载」，即可将剧集缓存至本地磁盘并随时离线播放。"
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
        ScrollView {
          LazyVStack(spacing: 10) {
            ForEach(filteredTasks) { task in
              MarcoDownloadTaskRow(store: store, task: task)
            }
          }
          .padding(.horizontal, 24)
          .padding(.vertical, 18)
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

  private var statusTint: Color {
    switch task.status {
    case "completed": return .green
    case "downloading": return .accentColor
    case "paused": return .orange
    case "failed": return .red
    default: return .secondary
    }
  }

  var body: some View {
    HStack(spacing: 14) {
      MarcoPosterImageView(urlString: task.poster, cornerRadius: 8)
        .frame(width: 52, height: 74)

      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 8) {
          Text(task.title.isEmpty ? "离线影片" : task.title)
            .font(.system(size: 14, weight: .semibold))
            .lineLimit(1)

          if !task.episodeName.isEmpty {
            Text(task.episodeName)
              .font(.subheadline)
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }

          Text(task.statusLabel)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(statusTint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(statusTint.opacity(0.14), in: Capsule())
        }

        ProgressView(value: min(1.0, max(0.0, task.progress)))
          .progressViewStyle(.linear)
          .tint(statusTint)

        HStack(spacing: 12) {
          if task.totalBytes > 0 {
            Text("\(MarcoFormatters.byteSize(task.receivedBytes)) / \(MarcoFormatters.byteSize(task.totalBytes))")
          } else if task.receivedBytes > 0 {
            Text(MarcoFormatters.byteSize(task.receivedBytes))
          }

          Text(String(format: "%.0f%%", min(100, max(0, task.progress * 100))))

          if task.status == "downloading" && task.speed > 0 {
            Text("\(MarcoFormatters.byteSize(Int(task.speed)))/s")
              .foregroundStyle(Color.accentColor)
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
            Label("离线播放", systemImage: "play.fill")
          }
          .buttonStyle(.borderedProminent)

          Button {
            let fileURL = URL(fileURLWithPath: task.filePath)
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
          } label: {
            Image(systemName: "folder")
          }
          .buttonStyle(.bordered)
          .help("在访达中显示文件")
        } else if task.isActive {
          Button {
            Task { await store.pauseDownload(id: task.id) }
          } label: {
            Label("暂停", systemImage: "pause.fill")
          }
          .buttonStyle(.bordered)
        } else {
          Button {
            Task { await store.resumeDownload(id: task.id) }
          } label: {
            Label("继续", systemImage: "play.fill")
          }
          .buttonStyle(.bordered)
        }

        Button(role: .destructive) {
          Task { await store.removeDownload(id: task.id) }
        } label: {
          Image(systemName: "trash")
        }
        .buttonStyle(.bordered)
        .help("删除下载任务")
      }
    }
    .padding(12)
    .background(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(Color(nsColor: .controlBackgroundColor).opacity(0.72))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .stroke(Color.primary.opacity(0.08), lineWidth: 0.8)
    )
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

// MARK: - Netdisk Library & Quark Owned Drive Browser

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
    VStack(spacing: 0) {
      driveStatusHeader
      Divider()
      quarkOwnedBrowserSection
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .task {
      if quarkLoggedIn && store.quarkFiles.isEmpty && !store.isLoadingQuarkFiles {
        await store.loadQuarkOwnedFolder(folderId: "0")
      }
    }
  }

  private var driveStatusHeader: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text("我的 4K 云盘")
            .font(.title2.weight(.bold))
          Text("支持扫码、内置浏览器与手动 Cookie 登录，直连个人夸克云盘原画直放。")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Spacer()
        Button {
          store.showNetdiskSheet = true
        } label: {
          Label("账号与扫码管理", systemImage: "qrcode.viewfinder")
        }
        .buttonStyle(.borderedProminent)
      }

      HStack(spacing: 12) {
        ForEach(defaultDrives, id: \.drive) { item in
          let st = statusForDrive(item.drive, fallbackName: item.name)
          Button {
            store.showNetdiskSheet = true
          } label: {
            HStack(spacing: 10) {
              Circle()
                .fill(st.loggedIn ? Color.green : Color.secondary.opacity(0.4))
                .frame(width: 8, height: 8)
              VStack(alignment: .leading, spacing: 2) {
                Text(st.name.isEmpty ? item.name : st.name)
                  .font(.system(size: 13, weight: .semibold))
                  .foregroundStyle(.primary)
                Text(st.loggedIn ? (st.hint.isEmpty ? "已登录" : st.hint) : "未登录")
                  .font(.caption)
                  .foregroundStyle(st.loggedIn ? Color.green : Color.secondary)
                  .lineLimit(1)
              }
              Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(
              RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.76))
            )
            .overlay(
              RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(
                  st.loggedIn ? Color.green.opacity(0.35) : Color.primary.opacity(0.08),
                  lineWidth: 0.9
                )
            )
          }
          .buttonStyle(.plain)
        }
      }
    }
    .padding(.horizontal, 24)
    .padding(.vertical, 16)
    .background(Color(nsColor: .controlBackgroundColor).opacity(0.35))
  }

  @ViewBuilder
  private var quarkOwnedBrowserSection: some View {
    if !quarkLoggedIn {
      VStack {
        Spacer()
        MarcoEmptyStateCard(
          symbol: "externaldrive.badge.icloud",
          title: "登录夸克网盘以浏览个人片库",
          message: "登录夸克网盘账号后，可直接在此按文件夹浏览个人网盘视频并享受 4K 原画流畅直放。",
          actionTitle: "立即登录夸克网盘"
        ) {
          store.showNetdiskSheet = true
        }
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      VStack(spacing: 0) {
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
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(
                      RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(idx == store.quarkFolderStack.count - 1 ? Color.primary.opacity(0.07) : Color.clear)
                    )
                }
                .buttonStyle(.plain)
              }
            }
          }

          Spacer()

          Button {
            let currentId = store.quarkFolderStack.last?.id ?? "0"
            Task { await store.loadQuarkOwnedFolder(folderId: currentId) }
          } label: {
            Label("刷新目录", systemImage: "arrow.clockwise")
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
          .disabled(store.isLoadingQuarkFiles)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)

        Divider()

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
          ScrollView {
            LazyVStack(spacing: 6) {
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
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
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
    HStack(spacing: 12) {
      Image(systemName: item.isFolder ? "folder.fill" : (item.isVideo ? "film.fill" : "doc"))
        .font(.system(size: 18))
        .foregroundStyle(item.isFolder ? Color.blue : (item.isVideo ? Color.accentColor : Color.secondary))
        .frame(width: 28)

      VStack(alignment: .leading, spacing: 2) {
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
        Button {
          onActivate()
        } label: {
          Label("原画播放", systemImage: "play.fill")
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.small)
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .background(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .fill(Color(nsColor: .controlBackgroundColor).opacity(isHovered ? 0.94 : 0.62))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .stroke(isHovered ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.06), lineWidth: 0.8)
    )
    .contentShape(Rectangle())
    .onHover { hovering in
      isHovered = hovering
    }
    .onTapGesture {
      onActivate()
    }
  }
}

// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Combine
import CoreFoundation
import Foundation
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Live TV View

@MainActor
struct MarcoLiveView: View {
  @ObservedObject var store: MarcoAppStore

  @State private var selectedGroupName: String = ""
  @State private var channelFilter: String = ""
  @State private var showImportLiveSheet = false

  private var currentLiveSource: MarcoLiveSource? {
    store.lives.first(where: { $0.id == store.selectedLiveSourceId }) ?? store.lives.first
  }

  private var allChannelsFlat: [MarcoLiveChannel] {
    store.liveGroups.flatMap { $0.channels }
  }

  private var visibleChannels: [MarcoLiveChannel] {
    let base: [MarcoLiveChannel]
    if selectedGroupName.isEmpty {
      base = allChannelsFlat
    } else {
      base = store.liveGroups.first(where: { $0.name == selectedGroupName })?.channels ?? []
    }
    let query = channelFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return base.filter { ch in
      if store.settings.liveHideUnreachable && ch.health.lowercased() == "unreachable" {
        return false
      }
      if query.isEmpty { return true }
      return ch.name.lowercased().contains(query) || ch.group.lowercased().contains(query)
    }
  }

  private var hideUnreachableBinding: Binding<Bool> {
    Binding<Bool>(
      get: { store.settings.liveHideUnreachable },
      set: { newValue in
        Task { await store.updateSettings(["liveHideUnreachable": newValue]) }
      }
    )
  }

  private var liveSourcePickerBinding: Binding<String> {
    Binding<String>(
      get: {
        if store.lives.contains(where: { $0.id == store.selectedLiveSourceId }) {
          return store.selectedLiveSourceId
        }
        return store.lives.first?.id ?? ""
      },
      set: { newId in
        guard newId != store.selectedLiveSourceId else { return }
        store.selectedLiveSourceId = newId
        selectedGroupName = ""
        Task { await store.loadLiveGroups(sourceId: newId, forceRefresh: false) }
      }
    )
  }

  var body: some View {
    VStack(spacing: 0) {
      topControlStrip
      Divider()

      if !store.liveGroups.isEmpty {
        groupPillBar
        Divider()
      }

      channelContentArea
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .task {
      if !store.lives.isEmpty && store.liveGroups.isEmpty && !store.isLoadingLive {
        await store.loadLiveGroups(forceRefresh: false)
      }
    }
    .sheet(isPresented: $showImportLiveSheet) {
      MarcoImportStandaloneLiveSheet(store: store)
    }
  }

  // MARK: - Top Control Strip

  private var topControlStrip: some View {
    HStack(spacing: 12) {
      if !store.lives.isEmpty {
        Picker("直播源", selection: liveSourcePickerBinding) {
          ForEach(store.lives) { source in
            Text(source.name.isEmpty ? source.id : source.name).tag(source.id)
          }
        }
        .labelsHidden()
        .frame(minWidth: 160, maxWidth: 230)

        if let currentSource = currentLiveSource, currentSource.isStandalone {
          Button(role: .destructive) {
            Task { await store.deleteStandaloneLive(id: currentSource.id) }
          } label: {
            Image(systemName: "trash")
          }
          .buttonStyle(.bordered)
          .controlSize(.regular)
          .help("删除独立直播源")
        }
      } else {
        Text("暂无直播源")
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }

      HStack(spacing: 6) {
        Image(systemName: "magnifyingglass")
          .font(.system(size: 12))
          .foregroundStyle(.secondary)
        TextField("筛选频道名称…", text: $channelFilter)
          .textFieldStyle(.plain)
          .font(.system(size: 13))
        if !channelFilter.isEmpty {
          Button {
            channelFilter = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
              .foregroundStyle(.secondary)
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .frame(minWidth: 160, maxWidth: 240)
      .background(
        RoundedRectangle(cornerRadius: 8, style: .continuous)
          .fill(Color(nsColor: .textBackgroundColor))
      )
      .overlay(
        RoundedRectangle(cornerRadius: 8, style: .continuous)
          .stroke(Color.primary.opacity(0.1), lineWidth: 0.8)
      )

      Spacer(minLength: 8)

      if store.isProbingLive && !store.liveProbeProgressText.isEmpty {
        HStack(spacing: 6) {
          ProgressView()
            .controlSize(.small)
          Text(store.liveProbeProgressText)
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
      }

      Button {
        Task { await store.probeCurrentLiveSource() }
      } label: {
        Label(
          store.isProbingLive ? "停止测速" : "测速",
          systemImage: store.isProbingLive ? "stop.circle" : "speedometer"
        )
      }
      .buttonStyle(.bordered)
      .controlSize(.regular)
      .disabled(store.lives.isEmpty || store.liveGroups.isEmpty)

      Toggle("隐藏失效", isOn: hideUnreachableBinding)
        .toggleStyle(.checkbox)
        .font(.system(size: 12.5))

      Button {
        showImportLiveSheet = true
      } label: {
        Label("导入独立直播源", systemImage: "plus.circle")
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.regular)
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 12)
    .background(Color(nsColor: .controlBackgroundColor).opacity(0.42))
  }

  // MARK: - Group Pills

  private var groupPillBar: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        groupPillButton(title: "全部", count: allChannelsFlat.count, groupKey: "")
        ForEach(store.liveGroups) { group in
          groupPillButton(
            title: group.name.isEmpty ? "未分组" : group.name,
            count: group.channels.count,
            groupKey: group.name
          )
        }
      }
      .padding(.horizontal, 20)
      .padding(.vertical, 10)
    }
  }

  private func groupPillButton(title: String, count: Int, groupKey: String) -> some View {
    let isSelected = selectedGroupName == groupKey
    return Button {
      selectedGroupName = groupKey
    } label: {
      HStack(spacing: 5) {
        Text(title)
          .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
        Text("\(count)")
          .font(.system(size: 10.5, weight: .medium, design: .rounded))
          .opacity(isSelected ? 0.9 : 0.65)
      }
      .foregroundStyle(isSelected ? Color.white : Color.primary)
      .padding(.horizontal, 12)
      .padding(.vertical, 5.5)
      .background(
        Capsule()
          .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06))
      )
    }
    .buttonStyle(.plain)
  }

  // MARK: - Channel Grid

  @ViewBuilder
  private var channelContentArea: some View {
    if store.lives.isEmpty {
      VStack {
        Spacer()
        MarcoEmptyStateCard(
          symbol: "dot.radiowaves.left.and.right",
          title: "尚未配置电视直播源",
          message: "您可以通过导入配置源自动带入直播列表，或直接导入独立的 M3U / TXT 直播源文件。",
          actionTitle: "导入独立直播源"
        ) {
          showImportLiveSheet = true
        }
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if let err = store.liveError, !err.isEmpty, store.liveGroups.isEmpty {
      VStack {
        Spacer()
        MarcoEmptyStateCard(
          symbol: "exclamationmark.triangle",
          title: "直播频道加载失败",
          message: err,
          actionTitle: "重新加载"
        ) {
          Task { await store.loadLiveGroups(forceRefresh: true) }
        }
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if store.isLoadingLive && store.liveGroups.isEmpty {
      VStack(spacing: 12) {
        Spacer()
        ProgressView("正在解析直播频道列表…")
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if visibleChannels.isEmpty {
      VStack {
        Spacer()
        MarcoEmptyStateCard(
          symbol: "tv.slash",
          title: "没有符合条件的频道",
          message: channelFilter.isEmpty
            ? "当前分组暂无可用频道，可尝试取消勾选「隐藏失效」或切换其他直播源。"
            : "未找到包含「\(channelFilter)」的频道。",
          actionTitle: channelFilter.isEmpty ? nil : "清除筛选"
        ) {
          channelFilter = ""
        }
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      ScrollView {
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: 220, maximum: 290), spacing: 14)],
          spacing: 14
        ) {
          ForEach(Array(visibleChannels.enumerated()), id: \.offset) { idx, channel in
            MarcoLiveChannelCard(
              channel: channel,
              onPlayStream: { streamIdx in
                playLiveChannel(channel, channelIndex: idx, streamIndex: streamIdx)
              }
            )
          }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
      }
    }
  }

  private func episodesForChannel(_ channel: MarcoLiveChannel) -> [MarcoEpisode] {
    if !channel.streams.isEmpty {
      return channel.streams
    }
    return channel.urls.enumerated().map { idx, url in
      MarcoEpisode(name: "线路 \(idx + 1)", url: url)
    }
  }

  private func playLiveChannel(_ channel: MarcoLiveChannel, channelIndex: Int, streamIndex: Int) {
    let episodes = episodesForChannel(channel)
    guard !episodes.isEmpty else {
      store.showToast("该频道暂无可播放的直播流地址", isError: true)
      return
    }
    let clampedIndex = max(0, min(streamIndex, episodes.count - 1))
    let request = MarcoPlaybackRequest(
      siteKey: store.selectedLiveSourceId,
      siteName: currentLiveSource?.name ?? "电视直播",
      videoId: channel.id,
      title: channel.name,
      poster: channel.logo,
      lineName: channel.group.isEmpty ? "直播" : channel.group,
      episodes: episodes,
      initialEpisodeIndex: clampedIndex,
      isLive: true,
      liveChannels: visibleChannels,
      initialLiveChannelIndex: channelIndex
    )
    store.startPlayback(request: request)
  }
}

// MARK: - Live Channel Card

@MainActor
private struct MarcoLiveChannelCard: View {
  let channel: MarcoLiveChannel
  let onPlayStream: (Int) -> Void

  @State private var isHovered = false

  private var streamList: [MarcoEpisode] {
    if !channel.streams.isEmpty {
      return channel.streams
    }
    return channel.urls.enumerated().map { idx, url in
      MarcoEpisode(name: "线路 \(idx + 1)", url: url)
    }
  }

  private var healthColor: Color {
    switch channel.health.lowercased() {
    case "fast": return .green
    case "smooth": return .blue
    case "slow": return .orange
    case "unreachable": return .red
    default: return .secondary.opacity(0.45)
    }
  }

  private var healthLabel: String {
    switch channel.health.lowercased() {
    case "fast":
      if let ms = channel.latencyMs { return "\(ms)ms" }
      return "极速"
    case "smooth":
      if let ms = channel.latencyMs { return "\(ms)ms" }
      return "流畅"
    case "slow":
      if let ms = channel.latencyMs { return "\(ms)ms" }
      return "偏慢"
    case "unreachable":
      return "失效"
    default:
      if let ms = channel.latencyMs { return "\(ms)ms" }
      return ""
    }
  }

  private var stationInitial: String {
    let trimmed = channel.name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let first = trimmed.first else { return "TV" }
    return String(first).uppercased()
  }

  var body: some View {
    HStack(spacing: 12) {
      ZStack {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .fill(Color.accentColor.opacity(0.12))
          .frame(width: 44, height: 44)

        if !channel.logo.isEmpty {
          MarcoPosterImageView(
            urlString: channel.logo,
            cornerRadius: 10,
            contentMode: .fit,
            placeholderSymbol: "tv"
          )
          .frame(width: 44, height: 44)
        } else {
          Text(stationInitial)
            .font(.system(size: 16, weight: .bold, design: .rounded))
            .foregroundStyle(Color.accentColor)
        }
      }

      VStack(alignment: .leading, spacing: 4) {
        Text(channel.name.isEmpty ? "未命名频道" : channel.name)
          .font(.system(size: 13.5, weight: .semibold))
          .foregroundStyle(.primary)
          .lineLimit(1)

        HStack(spacing: 6) {
          if !channel.group.isEmpty {
            Text(channel.group)
              .font(.caption)
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }

          let totalStreams = max(channel.streams.count, channel.urls.count)
          if totalStreams > 0 {
            Text("\(totalStreams) 路")
              .font(.system(size: 10.5, weight: .medium))
              .foregroundStyle(.secondary)
              .padding(.horizontal, 6)
              .padding(.vertical, 1.5)
              .background(Color.primary.opacity(0.06), in: Capsule())
          }
        }
      }

      Spacer(minLength: 4)

      VStack(alignment: .trailing, spacing: 4) {
        HStack(spacing: 4) {
          Circle()
            .fill(healthColor)
            .frame(width: 7, height: 7)
          if !healthLabel.isEmpty {
            Text(healthLabel)
              .font(.system(size: 10.5, weight: .medium, design: .monospaced))
              .foregroundStyle(healthColor)
          }
        }
        Image(systemName: "play.fill")
          .font(.system(size: 10))
          .foregroundStyle(isHovered ? Color.accentColor : Color.secondary.opacity(0.4))
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .background(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(Color(nsColor: .controlBackgroundColor).opacity(isHovered ? 0.96 : 0.7))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .stroke(
          isHovered ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.08),
          lineWidth: isHovered ? 1.2 : 0.8
        )
    )
    .contentShape(Rectangle())
    .onHover { hovering in
      isHovered = hovering
    }
    .onTapGesture {
      onPlayStream(0)
    }
    .contextMenu {
      Button {
        onPlayStream(0)
      } label: {
        Label("立即播放默认线路", systemImage: "play.fill")
      }

      if streamList.count > 1 {
        Divider()
        Menu("选择直播线路（共 \(streamList.count) 路）") {
          ForEach(Array(streamList.enumerated()), id: \.offset) { idx, ep in
            Button {
              onPlayStream(idx)
            } label: {
              Text(ep.name.isEmpty ? "线路 \(idx + 1)" : ep.name)
            }
          }
        }
      }
    }
    .animation(.easeOut(duration: 0.14), value: isHovered)
  }
}

// MARK: - Inline Standalone Live Source Import Sheet

@MainActor
private struct MarcoImportStandaloneLiveSheet: View {
  @ObservedObject var store: MarcoAppStore
  @Environment(\.dismiss) private var dismiss

  @State private var name = ""
  @State private var url = ""
  @State private var inlineContent = ""
  @State private var userAgent = ""
  @State private var isSubmitting = false

  private var canSubmit: Bool {
    !isSubmitting
      && (!url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        || !inlineContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Label("导入独立直播源", systemImage: "dot.radiowaves.left.and.right")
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

      Form {
        TextField("直播源名称（可选）", text: $name, prompt: Text("例如：我的 M3U 直播列表"))
        TextField("订阅链接（M3U / TXT）", text: $url, prompt: Text("支持 HTTP / HTTPS 直播源地址"))
        TextField("自定义 User-Agent（可选）", text: $userAgent, prompt: Text("留空则使用默认桌面端 UA"))

        VStack(alignment: .leading, spacing: 6) {
          HStack {
            Text("或粘贴直播源文本内容 / 从本地导入")
              .font(.caption)
              .foregroundStyle(.secondary)
            Spacer()
            Button("选择本地文件…") {
              pickLocalLiveFile()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
          }

          TextEditor(text: $inlineContent)
            .font(.system(size: 12, design: .monospaced))
            .frame(height: 118)
            .overlay(
              RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 0.8)
            )
        }
      }
      .formStyle(.grouped)

      Divider()

      HStack {
        Spacer()
        Button("取消") {
          dismiss()
        }
        .keyboardShortcut(.cancelAction)

        Button {
          submitImport()
        } label: {
          if isSubmitting {
            ProgressView().controlSize(.small)
          } else {
            Text("导入直播源")
          }
        }
        .buttonStyle(.borderedProminent)
        .disabled(!canSubmit)
        .keyboardShortcut(.defaultAction)
      }
      .padding(16)
    }
    .frame(width: 520, height: 430)
  }

  private func pickLocalLiveFile() {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    panel.allowedContentTypes = [.plainText, .data]
    panel.message = "选择本地 M3U / M3U8 / TXT 直播源文件"
    if panel.runModal() == .OK, let fileUrl = panel.url {
      let accessed = fileUrl.startAccessingSecurityScopedResource()
      defer {
        if accessed {
          fileUrl.stopAccessingSecurityScopedResource()
        }
      }
      do {
        let data = try Data(contentsOf: fileUrl)
        let gb18030 = String.Encoding(
          rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
          )
        )
        if let content = String(data: data, encoding: .utf8) ?? String(data: data, encoding: gb18030) {
          inlineContent = content
          if name.isEmpty {
            name = fileUrl.deletingPathExtension().lastPathComponent
          }
        } else {
          store.showToast("无法解码所选直播源文件（支持 UTF-8 / GB18030）", isError: true)
        }
      } catch {
        store.showToast("读取直播源文件失败：\(error.localizedDescription)", isError: true)
      }
    }
  }

  private func submitImport() {
    isSubmitting = true
    Task {
      let ok = await store.importStandaloneLive(
        name: name.trimmingCharacters(in: .whitespacesAndNewlines),
        url: url.trimmingCharacters(in: .whitespacesAndNewlines),
        inlineContent: inlineContent,
        userAgent: userAgent.trimmingCharacters(in: .whitespacesAndNewlines)
      )
      isSubmitting = false
      if ok {
        dismiss()
      }
    }
  }
}

// MARK: - Global Search View

@MainActor
struct MarcoSearchView: View {
  @ObservedObject var store: MarcoAppStore

  @State private var inputText: String = ""
  @State private var groupBySite: Bool = false
  @FocusState private var isSearchFieldFocused: Bool

  private var totalResultCount: Int {
    store.searchBatches.reduce(0) { $0 + $1.videos.count }
  }

  private var filteredBatches: [MarcoSearchResultBatch] {
    if store.searchSelectedSiteKey.isEmpty {
      return store.searchBatches
    }
    return store.searchBatches.filter { $0.siteKey == store.searchSelectedSiteKey }
  }

  private var flattenedVideos: [MarcoVideo] {
    filteredBatches.flatMap { $0.videos }
  }

  var body: some View {
    VStack(spacing: 0) {
      searchHeaderBar
      Divider()
      searchResultsArea
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .onAppear {
      if inputText.isEmpty && !store.searchQuery.isEmpty {
        inputText = store.searchQuery
      }
      isSearchFieldFocused = true
    }
    .onChange(of: store.searchQuery) { _, newValue in
      if inputText != newValue {
        inputText = newValue
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: Notification.Name("MarcoFocusSearchField"))) { _ in
      isSearchFieldFocused = true
    }
  }

  // MARK: - Search Header

  private var searchHeaderBar: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 10) {
        HStack(spacing: 8) {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(.secondary)

          TextField("跨全站片源搜索影片、剧集、演员…", text: $inputText)
            .textFieldStyle(.plain)
            .font(.system(size: 14.5))
            .focused($isSearchFieldFocused)
            .onSubmit {
              submitSearch()
            }

          if !inputText.isEmpty {
            Button {
              inputText = ""
              Task { await store.cancelGlobalSearch() }
              store.searchQuery = ""
              store.searchBatches = []
            } label: {
              Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("清空搜索词")
          }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
          RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color(nsColor: .textBackgroundColor))
        )
        .overlay(
          RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(
              isSearchFieldFocused ? Color.accentColor.opacity(0.7) : Color.primary.opacity(0.12),
              lineWidth: isSearchFieldFocused ? 1.4 : 0.9
            )
        )

        Button {
          submitSearch()
        } label: {
          Text("搜索")
            .frame(minWidth: 52)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        if store.isSearching {
          HStack(spacing: 8) {
            ProgressView()
              .controlSize(.small)
            Button("停止") {
              Task { await store.cancelGlobalSearch() }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
          }
        }
      }

      if !store.searchHistory.isEmpty {
        HStack(spacing: 8) {
          Text("搜索历史")
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)

          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
              ForEach(Array(store.searchHistory.prefix(16).enumerated()), id: \.offset) { _, term in
                Button {
                  inputText = term
                  Task { await store.startGlobalSearch(term) }
                } label: {
                  Text(term)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.06), in: Capsule())
                }
                .buttonStyle(.plain)
              }
            }
          }

          Button("清空历史") {
            Task { await store.clearSearchHistory() }
          }
          .buttonStyle(.borderless)
          .font(.caption)
          .foregroundStyle(.secondary)
        }
      }

      if !store.searchBatches.isEmpty {
        HStack(spacing: 10) {
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
              siteFilterPill(
                title: "全部来源",
                count: totalResultCount,
                siteKey: ""
              )
              ForEach(store.searchBatches) { batch in
                siteFilterPill(
                  title: batch.siteName.isEmpty ? batch.siteKey : batch.siteName,
                  count: batch.videos.count,
                  siteKey: batch.siteKey
                )
              }
            }
          }

          Picker("展示方式", selection: $groupBySite) {
            Text("统一网格").tag(false)
            Text("按源分组").tag(true)
          }
          .pickerStyle(.segmented)
          .labelsHidden()
          .frame(width: 152)
        }
      }
    }
    .padding(.horizontal, 24)
    .padding(.vertical, 14)
    .background(Color(nsColor: .controlBackgroundColor).opacity(0.4))
  }

  private func siteFilterPill(title: String, count: Int, siteKey: String) -> some View {
    let isSelected = store.searchSelectedSiteKey == siteKey
    return Button {
      store.searchSelectedSiteKey = siteKey
    } label: {
      HStack(spacing: 5) {
        Text(title)
          .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
        Text("\(count)")
          .font(.system(size: 10.5, weight: .semibold, design: .rounded))
          .opacity(isSelected ? 0.9 : 0.65)
      }
      .foregroundStyle(isSelected ? Color.white : Color.primary)
      .padding(.horizontal, 11)
      .padding(.vertical, 5)
      .background(
        Capsule()
          .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.07))
      )
    }
    .buttonStyle(.plain)
  }

  // MARK: - Search Results Body

  @ViewBuilder
  private var searchResultsArea: some View {
    if store.sites.isEmpty {
      VStack {
        Spacer()
        MarcoEmptyStateCard(
          symbol: "magnifyingglass",
          title: "尚未配置片源",
          message: "导入配置源或连接 Emby 媒体库后，即可跨所有可搜索片源并行检索影片。",
          actionTitle: "导入配置源"
        ) {
          store.showImportConfigSheet = true
        }
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if store.searchQuery.isEmpty && store.searchBatches.isEmpty {
      VStack {
        Spacer()
        MarcoEmptyStateCard(
          symbol: "sparkle.magnifyingglass",
          title: "输入关键词开始全局聚合搜索",
          message: "Marco Movie 会并行向已启用的 \(store.sites.filter { $0.searchable && $0.supported }.count) 个可搜索片源实时拉取匹配结果。"
        )
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if store.isSearching && store.searchBatches.isEmpty {
      VStack(spacing: 12) {
        Spacer()
        ProgressView("正在跨片源并行搜索「\(store.searchQuery)」…")
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if !store.isSearching && store.searchBatches.isEmpty {
      VStack {
        Spacer()
        MarcoEmptyStateCard(
          symbol: "doc.text.magnifyingglass",
          title: "未找到「\(store.searchQuery)」的相关影片",
          message: "请尝试使用更简洁的关键词、原名或别名，或在订阅管理中启用更多片源。"
        )
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      ScrollView {
        if groupBySite && store.searchSelectedSiteKey.isEmpty {
          LazyVStack(alignment: .leading, spacing: 26) {
            ForEach(filteredBatches) { batch in
              VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                  Text(batch.siteName.isEmpty ? batch.siteKey : batch.siteName)
                    .font(.title3.weight(.bold))
                  Text("\(batch.videos.count) 条结果")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2.5)
                    .background(Color.primary.opacity(0.06), in: Capsule())
                  Spacer()
                }

                LazyVGrid(
                  columns: MarcoGridLayoutHelper.columns(for: store.settings.gridDensity),
                  spacing: 16
                ) {
                  ForEach(Array(batch.videos.enumerated()), id: \.offset) { _, video in
                    MarcoVideoCardView(store: store, video: video, showSiteBadge: false)
                  }
                }
              }
            }
          }
          .padding(.horizontal, 24)
          .padding(.vertical, 20)
        } else {
          LazyVGrid(
            columns: MarcoGridLayoutHelper.columns(for: store.settings.gridDensity),
            spacing: 18
          ) {
            ForEach(Array(flattenedVideos.enumerated()), id: \.offset) { _, video in
              MarcoVideoCardView(
                store: store,
                video: video,
                showSiteBadge: store.searchSelectedSiteKey.isEmpty
              )
            }
          }
          .padding(.horizontal, 24)
          .padding(.vertical, 20)
        }
      }
    }
  }

  private func submitSearch() {
    let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    Task { await store.startGlobalSearch(trimmed) }
  }
}

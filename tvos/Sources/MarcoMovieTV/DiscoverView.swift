// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import MarcoTVCore
import SwiftUI

public struct DiscoverView: View {
    @EnvironmentObject private var appModel: AppViewModel

    private enum DiscoverFocusTarget: Hashable {
        case featuredPlay, featuredDetail
        case continueWatching(String)
        case poster(String)
    }

    @State private var highlightedID: String?
    @State private var lastOpenedFocus: DiscoverFocusTarget?
    @FocusState private var focusedCard: DiscoverFocusTarget?

    private let posterColumns: [GridItem] = Array(
        repeating: GridItem(.flexible(), spacing: 26),
        count: 6
    )

    public init() {}

    public var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    if let video = featuredVideo, let site = appModel.activeSite {
                        featuredStage(site: site, video: video)
                    } else {
                        sourceButton
                    }
                    if !appModel.watchHistory.isEmpty {
                        continueWatchingRail
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        Text("分类片库")
                            .font(TvFont.sectionTitle)
                            .foregroundColor(.white)
                        categorySelector
                        if appModel.isLoadingDiscover && appModel.discoverVideos.isEmpty {
                            ProgressView("正在加载片单…")
                                .padding(.vertical, 48)
                        } else if let error = appModel.discoverError {
                            Text(error)
                                .font(TvFont.body)
                                .foregroundColor(.orange)
                            Button("重试") {
                                Task { await appModel.selectCategory(appModel.selectedCategoryId) }
                            }
                            .buttonStyle(TvPillButtonStyle(prominent: true))
                        } else if appModel.discoverVideos.isEmpty {
                            Text("这个分类暂无影片")
                                .font(TvFont.body)
                                .foregroundColor(TvTheme.secondaryText)
                        } else {
                            posterGridWall
                        }
                    }
                }
                .padding(.horizontal, 56)
                .padding(.top, 12)
                .padding(.bottom, 48)
            }
            .onChange(of: appModel.detailDismissalCount) { _ in
                restoreLastOpenedCardFocus(proxy)
            }
            .onChange(of: focusedCard) { focus in
                if case let .poster(id) = focus { highlightedID = id }
            }
            .onChange(of: appModel.activeSite?.key) { _ in
                highlightedID = nil
                lastOpenedFocus = nil
            }
            .task {
                if appModel.discoverVideos.isEmpty && appModel.activeSite != nil {
                    await appModel.loadHomeForActiveSite()
                }
            }
        }
    }

    private var featuredVideo: CmsVideo? {
        appModel.discoverVideos.first { $0.id == highlightedID } ?? appModel.discoverVideos.first
    }

    private func restoreLastOpenedCardFocus(_ proxy: ScrollViewProxy) {
        var available: [DiscoverFocusTarget] = appModel.watchHistory.prefix(12).map { .continueWatching($0.key) }
        available.append(contentsOf: appModel.discoverVideos.map { .poster($0.id) })
        if featuredVideo != nil { available.append(contentsOf: [.featuredPlay, .featuredDetail]) }
        guard let target = FocusRestorationPlanner.resolvePosterCardReturn(
            lastOpenedKey: lastOpenedFocus, availableKeys: available
        ) else { return }
        lastOpenedFocus = nil
        proxy.scrollTo(target, anchor: .center)
        DispatchQueue.main.async { self.focusedCard = target }
    }

    private func featuredStage(site: CmsSite, video: CmsVideo) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Text("推荐影片")
                    .font(TvFont.button)
                    .foregroundColor(TvTheme.gold)
                Text([video.year, video.area, video.remarks].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(TvFont.buttonSmall)
                    .foregroundColor(TvTheme.secondaryText)
            }
            MovieTitleArt(title: video.title)
            if !video.description.isEmpty {
                Text(video.description)
                    .font(TvFont.body)
                    .lineLimit(2)
                    .frame(maxWidth: 660, alignment: .leading)
                    .foregroundColor(.white.opacity(0.85))
            }
            HStack(spacing: 16) {
                Button {
                    lastOpenedFocus = .featuredPlay
                    appModel.openDetail(site: site, video: video, autoPlay: true)
                } label: { Label("播放", systemImage: "play.fill") }
                .buttonStyle(TvPillButtonStyle(prominent: true))
                .focused($focusedCard, equals: .featuredPlay)
                .id(DiscoverFocusTarget.featuredPlay)
                .accessibilityIdentifier("discover.featured.play")

                Button {
                    lastOpenedFocus = .featuredDetail
                    appModel.openDetail(site: site, video: video)
                } label: { Label("详情与选集", systemImage: "list.bullet") }
                .buttonStyle(TvPillButtonStyle())
                .focused($focusedCard, equals: .featuredDetail)
                .id(DiscoverFocusTarget.featuredDetail)
                .accessibilityIdentifier("discover.featured.detail")
                sourceButton
            }
            .padding(.top, 8)
        }
        .padding(.horizontal, 48)
        .padding(.vertical, 34)
        .frame(maxWidth: .infinity, minHeight: 390, alignment: .leading)
        .background(MovieStillBackdrop())
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            if appModel.discoverVideos.count > 1 {
                Button {
                    let videos = appModel.discoverVideos
                    if let index = videos.firstIndex(where: { $0.id == video.id }) {
                        highlightedID = videos[(index + 1) % videos.count].id
                    }
                } label: { Label("下一部", systemImage: "chevron.right") }
                .buttonStyle(TvPillButtonStyle(compact: true))
                .padding(26)
            }
        }
        .movieArtwork(site: site, summary: video)
    }

    private var sourceButton: some View {
        Button { appModel.showSiteSwitcherSheet = true } label: {
            Label("切换片源", systemImage: "arrow.triangle.2.circlepath")
        }
        .buttonStyle(TvPillButtonStyle())
        .accessibilityIdentifier("discover.switchSource")
    }

    private var categorySelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                categoryCapsule(id: "", label: "全部")
                ForEach(appModel.categories) { category in
                    categoryCapsule(id: category.id, label: category.name)
                }
                Button { appModel.openLanQrModal() } label: { Label("扫码快传", systemImage: "qrcode") }
                    .buttonStyle(TvPillButtonStyle())
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 8)
        }
    }

    private func categoryCapsule(id: String, label: String) -> some View {
        let isSelected = appModel.selectedCategoryId == id
        return Button {
            Task { await appModel.selectCategory(id) }
        } label: {
            Text(label)
        }
        .buttonStyle(TvPillButtonStyle(active: isSelected))
    }

    private var continueWatchingRail: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("继续观看")
                .font(TvFont.sectionTitle)
                .foregroundColor(.white)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 24) {
                    ForEach(appModel.watchHistory.prefix(12), id: \.key) { item in
                        Button {
                            lastOpenedFocus = .continueWatching(item.key)
                            appModel.openWatchHistoryItem(item)
                        } label: {
                            ContinueWatchingCard(
                                item: item,
                                sourceLabel: appModel.originSourceDisplayName(for: item.site)
                            )
                        }
                        .tvCardButtonStyle()
                        .focused($focusedCard, equals: .continueWatching(item.key))
                        .id(DiscoverFocusTarget.continueWatching(item.key))
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
            }
        }
    }

    private var posterGridWall: some View {
        VStack(alignment: .leading, spacing: 18) {
            LazyVGrid(columns: posterColumns, spacing: 32) {
                ForEach(appModel.discoverVideos) { video in
                    Button {
                        if let site = appModel.activeSite {
                            lastOpenedFocus = .poster(video.id)
                            appModel.openDetail(site: site, video: video)
                        }
                    } label: {
                        PosterCardCell(
                            video: video,
                            headers: appModel.activeSite?.headers ?? [:]
                        )
                    }
                    .tvCardButtonStyle()
                    .focused($focusedCard, equals: .poster(video.id))
                    .id(DiscoverFocusTarget.poster(video.id))
                    .accessibilityIdentifier("discover.card.\(video.id)")
                    .task {
                        await appModel.loadMoreDiscoverIfNeeded(currentVideo: video)
                    }
                }
            }

            if appModel.isLoadingMore {
                HStack {
                    Spacer()
                    ProgressView()
                        .padding(.vertical, 24)
                    Spacer()
                }
            }
        }
    }
}

private struct ContinueWatchingCard: View {
    @Environment(\.tvCardFocused) private var isFocused
    let item: WatchHistoryItem
    let sourceLabel: String

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .bottomLeading) {
                RemotePosterView(url: item.poster, title: item.title, cornerRadius: 16)
                    .frame(width: 268, height: 150)

                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.black.opacity(0.60))
                        .frame(width: 268, height: 5)
                    Rectangle()
                        .fill(TvTheme.accent)
                        .frame(width: 268 * item.progressFraction, height: 5)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isFocused ? Color.white : TvTheme.glassStroke,
                        lineWidth: isFocused ? 5 : 1.1
                    )
            )
            .shadow(
                color: isFocused ? Color.black.opacity(0.55) : Color.black.opacity(0.25),
                radius: isFocused ? 18 : 8,
                y: isFocused ? 8 : 4
            )

            Text(item.title)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .frame(width: 268, alignment: .leading)

            Text(
                item.episode.isEmpty
                    ? "\(sourceLabel) · 继续播放"
                    : "\(sourceLabel) · \(item.episode) · \(Int(item.progressFraction * 100))%"
            )
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(TvTheme.secondaryText)
                .lineLimit(1)
                .frame(width: 268, alignment: .leading)
        }
    }
}

public struct PosterCardCell: View {
    @Environment(\.tvCardFocused) private var isFocused
    public let video: CmsVideo
    public let headers: [String: String]
    public let sourceBadge: String?

    public init(video: CmsVideo, headers: [String: String] = [:], sourceBadge: String? = nil) {
        self.video = video
        self.headers = headers
        self.sourceBadge = sourceBadge
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topTrailing) {
                RemotePosterView(
                    url: video.poster,
                    title: video.title,
                    headers: headers,
                    cornerRadius: 16
                )
                .aspectRatio(2.0 / 3.0, contentMode: .fit)

                if let score = video.doubanScore {
                    Text(String(format: "%.1f", score))
                        .font(TvFont.badge)
                        .foregroundColor(.black)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(TvTheme.gold)
                        .clipShape(Capsule())
                        .padding(10)
                } else if !video.remarks.isEmpty {
                    Text(video.remarks)
                        .font(TvFont.badge)
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.72))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                        .clipShape(Capsule())
                        .padding(10)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isFocused ? Color.white : TvTheme.glassStroke,
                        lineWidth: isFocused ? 5 : 1.1
                    )
            )
            .shadow(
                color: isFocused ? Color.black.opacity(0.58) : Color.black.opacity(0.26),
                radius: isFocused ? 20 : 10,
                y: isFocused ? 10 : 5
            )

            VStack(alignment: .leading, spacing: 3) {
                Text(video.title)
                    .font(TvFont.cardTitle)
                    .foregroundColor(isFocused ? .white : Color(white: 0.94))
                    .lineLimit(1)

                if let src = sourceBadge, !src.isEmpty {
                    Text(src)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(TvTheme.secondaryText)
                        .lineLimit(1)
                } else {
                    let metaParts = [video.year, video.area].filter { !$0.isEmpty }
                    if !metaParts.isEmpty {
                        Text(metaParts.joined(separator: " · "))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(TvTheme.mutedText)
                            .lineLimit(1)
                    }
                }
            }
        }
    }
}

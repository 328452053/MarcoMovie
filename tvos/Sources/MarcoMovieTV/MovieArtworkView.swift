// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import MarcoTVCore
import SwiftUI

struct MovieArtworkQuery: Hashable {
    let site: String
    let videoID: String
    let title: String
    let year: String
    let reference: TmdbReference?
}

@MainActor
final class MovieArtworkCache {
    private var entries: [MovieArtworkQuery: MovieArtwork] = [:]

    subscript(key: MovieArtworkQuery) -> MovieArtwork? {
        get { entries[key] }
        set {
            if entries.count >= 150, let first = entries.keys.first { entries.removeValue(forKey: first) }
            entries[key] = newValue
        }
    }
}

private struct FilmArt: EnvironmentKey {
    static let defaultValue = FilmArt()
    var backdrop = ArtworkRequest(url: nil, role: .backdrop)
    var logo = ArtworkRequest(url: nil, role: .clearLogo)
}

private extension EnvironmentValues {
    var filmArt: FilmArt {
        get { self[FilmArt.self] }
        set { self[FilmArt.self] = newValue }
    }
}

private struct MovieArtworkScope: ViewModifier {
    @EnvironmentObject var appModel: AppViewModel
    let site: CmsSite
    let summary: CmsVideo
    var detail: CmsVideo?
    @State private var resolved: (MovieArtworkQuery, MovieArtwork)?

    init(site: CmsSite, summary: CmsVideo, detail: CmsVideo?) {
        self.site = site
        self.summary = summary
        self.detail = detail
    }

    struct Lookup: Hashable {
        let query: MovieArtworkQuery
        let credential: String
        let needed: Bool
    }

    func body(content: Content) -> some View {
        let query = MovieArtworkQuery(site: site.key, videoID: summary.id, title: summary.title,
                                     year: summary.year.isEmpty ? detail?.year ?? "" : summary.year,
                                     reference: summary.tmdb ?? detail?.tmdb)
        let sourceBackdrop = MovieArtwork.sourceURL(summary.backdrop ?? detail?.backdrop, base: site.api)
        let sourceLogo = MovieArtwork.sourceURL(summary.clearLogo ?? detail?.clearLogo, base: site.api)
        let canLookUp = !appModel.artworkCredential.isEmpty && !site.isEffectivelyPrivate
        let lookup = Lookup(query: query, credential: appModel.artworkCredential,
                            needed: canLookUp && (sourceBackdrop == nil || sourceLogo == nil))
        // Peek synchronously so opening the detail cover reuses both decoded images on its first frame.
        let previous = resolved?.0 == query ? resolved?.1 : appModel.artworkCache[query]
        let cached = lookup.needed ? previous : nil
        // The detail response may add a year or a provider ID. The images already displayed for
        // the same catalog item keep their identity through that metadata enrichment.
        let film = ArtworkFilmID(site: site.key, videoID: summary.id, title: summary.title)
        let art = FilmArt(
            backdrop: request(sourceBackdrop, fallback: cached?.backdrop, role: .backdrop, film: film),
            logo: request(sourceLogo, fallback: cached?.clearLogo, role: .clearLogo, film: film)
        )
        return content.environment(\.filmArt, art)
            .task(id: lookup) {
                guard lookup.needed, cached == nil else { return }
                do {
                    // Suppress requests for cards crossed on the way to a distant poster.
                    try await Task.sleep(nanoseconds: 160_000_000)
                    let result = try await TmdbMovieArtwork.resolve(
                        title: query.title, year: query.year, reference: query.reference, credential: lookup.credential
                    )
                    try Task.checkCancellation()
                    appModel.artworkCache[query] = result
                    resolved = (query, result)
                } catch {}
            }
    }

    private func request(_ source: URL?, fallback: URL?, role: ArtworkRole, film: ArtworkFilmID) -> ArtworkRequest {
        guard let source, source.scheme != "mmemby-image" else {
            return ArtworkRequest(url: source ?? fallback, role: role, film: film)
        }
        let local = URL(string: site.api).map { MovieArtwork.sameOrigin(source, $0) } ?? false
        var headers = local ? site.headers : site.headers.filter { $0.key.lowercased() == "user-agent" }
        if !local, let referer = site.headers.first(where: { $0.key.lowercased() == "referer" })?.value,
           var origin = URLComponents(string: referer), origin.host != nil {
            origin.user = nil
            origin.password = nil
            origin.path = "/"
            origin.query = nil
            origin.fragment = nil
            headers["Referer"] = origin.string
        }
        return ArtworkRequest(url: source, headers: headers, role: role, film: film)
    }
}

extension View {
    func movieArtwork(site: CmsSite, summary: CmsVideo, detail: CmsVideo? = nil) -> some View {
        modifier(MovieArtworkScope(site: site, summary: summary, detail: detail))
    }
}

struct MovieTitleArt: View {
    @Environment(\.filmArt) private var art
    let title: String
    var body: some View {
        ArtworkImage(request: art.logo) { image in
            if let image {
                Image(image, scale: 1, orientation: .up, label: Text(title))
                    .resizable().scaledToFit()
                    .frame(maxWidth: 540, maxHeight: 122, alignment: .leading)
                    .accessibilityIdentifier("movie.titleArt")
            } else {
                Text(title)
                    .font(TvFont.cinemaTitle)
                    .lineLimit(2)
                    .foregroundColor(.white)
            }
        }
        .shadow(color: .black.opacity(0.60), radius: 12, y: 4)
    }
}

struct MovieStillBackdrop: View {
    @Environment(\.filmArt) private var art
    @EnvironmentObject private var appModel: AppViewModel
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .trailing) {
                TvAmbientSoftGlowBackground(themeId: appModel.preferences.ambientTheme,
                                            intensity: appModel.preferences.ambientIntensity,
                                            posterUrl: "", posterSync: false)
                ArtworkImage(request: art.backdrop) { image in
                    if let image {
                        Image(decorative: image, scale: 1, orientation: .up)
                            .resizable().aspectRatio(16.0 / 9.0, contentMode: .fit)
                            .mask {
                                LinearGradient(stops: [
                                    .init(color: .clear, location: 0),
                                    .init(color: .white.opacity(0.32), location: 0.12),
                                    .init(color: .white, location: 0.36),
                                ], startPoint: .leading, endPoint: .trailing)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    }
                }
                LinearGradient(stops: [
                    .init(color: .black.opacity(0.9), location: 0),
                    .init(color: .black.opacity(0.75), location: 0.32),
                    .init(color: .black.opacity(0.34), location: 0.53),
                    .init(color: .clear, location: 0.77),
                ], startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.clear, .black.opacity(0.45)], startPoint: .center, endPoint: .bottom)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .accessibilityHidden(true)
    }
}

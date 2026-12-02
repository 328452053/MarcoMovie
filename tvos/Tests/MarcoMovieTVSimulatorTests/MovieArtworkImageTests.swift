// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
#if os(tvOS)
import XCTest
@testable import MarcoMovieTV

@MainActor
final class MovieArtworkImageTests: XCTestCase {
    func testReturningToSameFilmReusesImagesAndChangingFilmDropsOldLogoImmediately() async throws {
        let server = SimLoopbackMediaServer()
        try await server.start()
        defer { server.stop() }
        server.installMovieArtwork()
        let still = ArtworkRequest(url: URL(string: server.baseUrl + "/poster/scene.png"), role: .backdrop)
        let logo = ArtworkRequest(url: URL(string: server.baseUrl + "/poster/title.png"), role: .clearLogo)
        let missing = ArtworkRequest(url: nil, role: .clearLogo)
        let home = PosterImageLoader()
        await home.load(still)
        await home.load(logo)
        let detail = PosterImageLoader()
        XCTAssertNotNil(detail.image(for: still))
        XCTAssertNotNil(detail.image(for: logo))
        XCTAssertNil(home.image(for: missing))
        await detail.load(still)
        await detail.load(logo)
        XCTAssertEqual(server.posterHitCount(forPath: "/poster/scene.png"), 1)
        XCTAssertEqual(server.posterHitCount(forPath: "/poster/title.png"), 1)

        let opaqueSceneAsLogo = ArtworkRequest(url: still.url, role: .clearLogo)
        let titleAsBackdrop = ArtworkRequest(url: logo.url, role: .backdrop)
        await home.load(opaqueSceneAsLogo)
        await home.load(titleAsBackdrop)
        XCTAssertNil(home.image(for: opaqueSceneAsLogo))
        XCTAssertNil(home.image(for: titleAsBackdrop))
        XCTAssertNil(home.image(for: missing))
    }
}
#endif

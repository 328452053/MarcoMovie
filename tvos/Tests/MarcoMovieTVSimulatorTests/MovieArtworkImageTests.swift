// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
#if os(tvOS)
import UIKit
import SwiftUI
import MarcoTVCore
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
    func testFourKViewportDecodeUpperFramingAndNativeSizeFallback() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let png = UIGraphicsImageRenderer(size: CGSize(width: 3840, height: 2160), format: format).pngData { _ in
            UIColor.blue.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: 3840, height: 2160))
        }
        let full = await PosterImageLoader.decode(png, role: .backdrop, maxPixelSize: 3840)
        let hd = await PosterImageLoader.decode(png, role: .backdrop, maxPixelSize: 1920)
        XCTAssertEqual(full?.width, 3840)
        XCTAssertEqual(hd?.width, 1920)
        let viewport = CGSize(width: 1920, height: 886)
        let hero = MovieStillBackdrop.stillFrame(pixels: CGSize(width: 3840, height: 2160), viewport: viewport, displayScale: 2)
        XCTAssertEqual(hero.size, CGSize(width: 1920, height: 1080))
        XCTAssertGreaterThan(hero.minY, -50, "Keep upper-frame faces when filling the wide stage")
        let small = MovieStillBackdrop.stillFrame(pixels: CGSize(width: 1280, height: 720), viewport: viewport, displayScale: 2)
        XCTAssertEqual(small.width * 2, 1280)
        XCTAssertEqual(small.maxX, viewport.width)
    }

    func testUnusableCatalogLayersUseTheSameFilmsCachedTMDBImages() async throws {
        let server = SimLoopbackMediaServer()
        try await server.start()
        defer { server.stop() }
        server.installMovieArtwork()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppViewModel(storage: TvStorageManager(cachesDirectory: dir, keychain: InMemoryKeychainStore()))
        model.saveArtworkCredential("fixture")
        let site = CmsSite(key: "art", name: "Fixture", type: 1, api: server.baseUrl)
        let video = CmsVideo(id: "42", title: "Feature", backdrop: server.baseUrl + "/poster/missing.png",
                             clearLogo: server.baseUrl + "/poster/public_1.png")
        let query = MovieArtworkQuery(site: site.key, videoID: video.id, title: video.title, year: "", reference: nil)
        model.artworkCache[query] = MovieArtwork(backdrop: URL(string: server.baseUrl + "/poster/scene.png"),
                                                 clearLogo: URL(string: server.baseUrl + "/poster/title.png"))
        let root = ZStack {
            MovieStillBackdrop(mode: .hero)
            MovieTitleArt(title: video.title)
        }.movieArtwork(site: site, summary: video).environmentObject(model)
        let host = UIHostingController(rootView: root)
        let previousWindow = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first(where: \.isKeyWindow)
        let scene = try XCTUnwrap(previousWindow?.windowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; previousWindow?.makeKeyAndVisible() }
        let until = Date().addingTimeInterval(8)
        while Date() < until && (server.posterHitCount(forPath: "/poster/scene.png") == 0
                                 || server.posterHitCount(forPath: "/poster/title.png") == 0) {
            try await Task.sleep(nanoseconds: 30_000_000)
        }
        for path in ["/poster/missing.png", "/poster/public_1.png", "/poster/scene.png", "/poster/title.png"] {
            XCTAssertEqual(server.posterHitCount(forPath: path), 1, "One request per source/alternate layer: \(path)")
        }
    }

    func testSlowLogoCannotReplaceNewFocusEvenIfPreviousRequestCompletes() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let data = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 20), format: format).pngData { _ in
            UIColor.red.setFill()
            UIRectFill(CGRect(x: 4, y: 3, width: 40, height: 10))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [HeldLogoProtocol.self]
        let loader = PosterImageLoader(session: URLSession(configuration: config))
        let old = ArtworkRequest(url: URL(string: "https://fixture.invalid/title.png"), role: .clearLogo,
                                 film: ArtworkFilmID(site: "site", videoID: "old", title: "Old"))
        let next = ArtworkRequest(url: nil, role: .clearLogo, film: ArtworkFilmID(site: "site", videoID: "new", title: "New"))
        let first = Task { await loader.load(old) }
        let timeout = Date().addingTimeInterval(3)
        while !(await HeldLogoProtocol.response.started) && Date() < timeout {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let started = await HeldLogoProtocol.response.started
        XCTAssertTrue(started)
        await loader.load(next)
        XCTAssertNil(loader.image(for: next))
        await HeldLogoProtocol.response.finish(data)
        await first.value
        XCTAssertNil(loader.image(for: old), "The superseded request must not publish or cache the late result")
        XCTAssertNil(loader.image(for: next))
    }
}

private final class HeldLogoProtocol: URLProtocol, @unchecked Sendable {
    actor Response {
        private var continuation: CheckedContinuation<Data, Never>?
        private var early: Data?
        var started: Bool { continuation != nil }

        func read() async -> Data {
            if let early { self.early = nil; return early }
            return await withCheckedContinuation { continuation = $0 }
        }
        func finish(_ data: Data) {
            if let continuation { self.continuation = nil; continuation.resume(returning: data) }
            else { early = data }
        }
    }
    static let response = Response()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Task {
            let data = await Self.response.read()
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() {}
}
#endif

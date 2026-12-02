// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
#if os(tvOS)
import MarcoTVCore
import UIKit
import XCTest
@testable import MarcoMovieTV

@MainActor
final class ArtworkCredentialTests: XCTestCase {
    private let login = [
        "Authorization": "Bearer fixture-session",
        "Cookie": "session=fixture-cookie",
        "X-Api-Key": "fixture-api-key",
        "X-Catalog-Token": "fixture-catalog-token",
        "Referer": "https://catalog.invalid/private/view?token=fixture-referer",
    ]

    private func site(at server: SimLoopbackMediaServer) -> CmsSite {
        CmsSite(key: "catalog", name: "Catalog", type: 1, api: server.baseUrl + "/api/catalog", headers: login)
    }

    private func assertPublicHeaders(_ server: SimLoopbackMediaServer, at path: String,
                                     file: StaticString = #filePath, line: UInt = #line) throws {
        let headers = try XCTUnwrap(server.receivedPosterHeaders(at: path), "Destination never received the image request", file: file, line: line)
        for name in login.keys where name != "Referer" {
            XCTAssertNil(headers[name.lowercased()], name, file: file, line: line)
        }
        let referer = try XCTUnwrap(headers["referer"], file: file, line: line)
        XCTAssertEqual(referer, server.baseUrl + "/", file: file, line: line)
        XCTAssertFalse(headers.values.contains { $0.contains("fixture-") }, file: file, line: line)
    }

    func testSameOriginLoginPosterRedirectPreservesHeadersAndDecodes() async throws {
        let catalog = SimLoopbackMediaServer()
        defer { catalog.stop() }
        try await catalog.start()
        catalog.installMovieArtwork()
        let initial = "/poster/login"
        let final = "/poster/public_1.png"
        catalog.configurePoster(initial, requiredHeaders: login, redirect: final)
        catalog.configurePoster(final, requiredHeaders: login)

        let request = ArtworkRequest(poster: initial, site: site(at: catalog))
        let loader = PosterImageLoader()
        await loader.load(request)
        let image = try XCTUnwrap(loader.image(for: request))
        XCTAssertEqual(image.width, 320)
        XCTAssertEqual(image.height, 480)
        for path in [initial, final] {
            let received = try XCTUnwrap(catalog.receivedPosterHeaders(at: path))
            for (name, value) in login { XCTAssertEqual(received[name.lowercased()], value, name) }
        }
    }

    func testThirdPartyImageURLsStartWithoutCatalogCredentialsForEveryArtworkRole() async throws {
        let catalog = SimLoopbackMediaServer(), cdn = SimLoopbackMediaServer()
        defer { catalog.stop(); cdn.stop() }
        try await catalog.start()
        try await cdn.start()
        cdn.installMovieArtwork()
        let site = site(at: catalog)
        let fixtures: [(ArtworkRole, String)] = [(.poster, "/poster/public_1.png"), (.backdrop, "/poster/scene.png"), (.clearLogo, "/poster/title.png")]
        for (role, path) in fixtures {
            cdn.configurePoster(path)
            let url = try XCTUnwrap(URL(string: cdn.baseUrl + path))
            let request = role == .poster ? ArtworkRequest(poster: url.absoluteString, site: site)
                                          : ArtworkRequest(url: url, site: site, role: role)
            let loader = PosterImageLoader()
            await loader.load(request)
            XCTAssertNotNil(loader.image(for: request), "Expected decodable \(role) from the CDN")
            try assertPublicHeaders(cdn, at: path)
        }
    }

    func testCrossOriginRedirectStripsCredentialsForRemainingHopsEvenOnReturningToCatalog() async throws {
        let catalog = SimLoopbackMediaServer(), cdn = SimLoopbackMediaServer()
        defer { catalog.stop(); cdn.stop() }
        try await catalog.start()
        try await cdn.start()
        catalog.installMovieArtwork()
        let initial = "/poster/start", cdnEntry = "/poster/cdn-entry", cdnExit = "/poster/cdn-exit"
        let returned = "/poster/returned", final = "/poster/title.png"
        catalog.configurePoster(initial, requiredHeaders: login, redirect: cdn.baseUrl + cdnEntry)
        cdn.configurePoster(cdnEntry, redirect: cdnExit)
        cdn.configurePoster(cdnExit, redirect: catalog.baseUrl + returned)
        catalog.configurePoster(returned, redirect: final)
        catalog.configurePoster(final)

        let request = ArtworkRequest(url: URL(string: catalog.baseUrl + initial), site: site(at: catalog), role: .clearLogo)
        let loader = PosterImageLoader()
        await loader.load(request)
        XCTAssertNotNil(loader.image(for: request))
        let sent = try XCTUnwrap(catalog.receivedPosterHeaders(at: initial))
        XCTAssertEqual(sent["authorization"], login["Authorization"])
        for path in [cdnEntry, cdnExit] { try assertPublicHeaders(cdn, at: path) }
        for path in [returned, final] { try assertPublicHeaders(catalog, at: path) }
    }
}
#endif

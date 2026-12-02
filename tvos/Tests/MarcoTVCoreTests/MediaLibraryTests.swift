// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation
import XCTest
@testable import MarcoTVCore

private final class LibraryFixture: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        let auth = request.value(forHTTPHeaderField: "X-Emby-Token")
        let path = url.path
        let status: Int
        let json: [String: Any]
        if path == "/library/Users/AuthenticateByName" && request.httpMethod == "POST" {
            status = 200
            json = ["AccessToken": "local-fixture-only", "User": ["Id": "u", "Name": "Viewer"]]
        } else if auth != "local-fixture-only" {
            status = 401
            json = [:]
        } else {
            let card: [String: Any] = ["Id": "series", "Name": "Fixture", "Type": "Series",
                "BackdropImageTags": ["landscape"], "ImageTags": ["Primary": "poster", "Logo": "logo"]]
            switch path {
            case "/library/Users/u/Views":
                json = ["Items": [["Id": "v", "Name": "Shows"]]]
            case "/library/Users/u/Items":
                json = ["Items": [card], "TotalRecordCount": 43]
            case "/library/Users/u/Items/series":
                json = card
            case "/library/Shows/series/Episodes":
                json = ["Items": (1...6).map { ["Id": "ep\($0)", "Name": "Episode", "IndexNumber": $0, "ParentIndexNumber": 1] },
                        "TotalRecordCount": 6]
            case "/library/Items/ep5/PlaybackInfo":
                json = ["PlaySessionId": "s", "MediaSources": [["Id": "version5", "SupportsDirectPlay": true]]]
            case "/library/Items/series/Images/Logo":
                if URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.contains(
                    URLQueryItem(name: "tag", value: "oversize")) == true {
                    let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: [
                        "Content-Length": String(ArtworkDownloader.maximumBytes + 1)
                    ])!
                    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                    return
                }
                json = ["fixture": true]
            default:
                client?.urlProtocol(self, didFailWithError: URLError(.badURL))
                return
            }
            status = 200
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: (try? JSONSerialization.data(withJSONObject: json)) ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }
}

final class MediaLibraryTests: XCTestCase {
    func testAuthenticatedImageUsesTheStreamingSizeLimit() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [LibraryFixture.self]
        config.timeoutIntervalForResource = 5
        let client = MediaLibraryClient(keychain: InMemoryKeychainStore(), session: URLSession(configuration: config))
        try await client.connect(server: "http://library.invalid:8096/library", username: "Viewer", password: "")
        let account = try XCTUnwrap(try client.savedAccount())
        let url = try XCTUnwrap(URL(string: "mmemby-image://\(account.id)/series/Logo?tag=oversize"))
        do {
            _ = try await client.readImage(url)
            XCTFail("Expected to reject the authenticated image before reading its body")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .dataLengthExceedsMaximum)
        }
    }

    func testAuthenticatedCatalogArtworkAndFifthEpisodeOnSelectedServer() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [LibraryFixture.self]
        let client = MediaLibraryClient(keychain: InMemoryKeychainStore(), session: URLSession(configuration: config))
        try await client.connect(server: "http://library.invalid:8096/library", username: "Viewer", password: "")
        let site = try XCTUnwrap(client.site)
        XCTAssertTrue(site.supported)
        let cms = CmsClient(mediaLibrary: client)
        let home = try await cms.fetchHome(site: site)
        XCTAssertEqual(home.categories.first?.id, "v")
        XCTAssertEqual(home.listing.pageCount, 2)
        let results = try await cms.searchSite(site: site, keyword: "Fixture")
        let detail = try await cms.fetchDetail(site: site, video: XCTUnwrap(results.first))
        let logo = try XCTUnwrap(detail.clearLogo.flatMap(URL.init(string:)))
        let image = try await client.readImage(logo)
        XCTAssertFalse(image.isEmpty)
        let episode = detail.lines[0].episodes[4]
        XCTAssertEqual(episode.name, "S1E5 Episode")
        let (play, policy) = try await client.stream(site, episode: episode)
        XCTAssertEqual(play.path, "/library/Videos/ep5/stream")
        XCTAssertFalse(play.absoluteString.contains("local-fixture-only"))
        XCTAssertEqual(policy.headers(for: play)["X-Emby-Token"], "local-fixture-only")
        XCTAssertNil(policy.headers(for: URL(string: "http://other.invalid:8096/file")!)["X-Emby-Token"])
        XCTAssertNil(policy.headers(for: URL(string: "http://library.invalid:8111/file")!)["X-Emby-Token"])
        try client.disconnect()
        XCTAssertNil(client.site)
    }
}

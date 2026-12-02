// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import MarcoTVCore

final class MovieArtworkTests: XCTestCase {
    func testSameTitleRemakesAreDisambiguatedByYear() {
        let results = ["results": [
            ["media_type": "movie", "id": 864, "title": "Film", "release_date": "2022-02-04"],
            ["media_type": "tv", "id": 865, "name": "FILM", "first_air_date": "2024-06-08"],
            ["media_type": "movie", "id": 866, "title": "Film Part Two", "release_date": "2024-01-01"],
        ]]
        XCTAssertEqual(TmdbMovieArtwork.match(results, title: "Film", year: "2024"), TmdbReference(kind: "tv", id: 865))
        XCTAssertNil(TmdbMovieArtwork.match(results, title: "Film", year: ""))
        XCTAssertNil(TmdbMovieArtwork.match(results, title: "Film", year: "1986"))
    }

    func testTextlessHDBackdropAndLanguagePreferredPNGFromOneRecord() {
        let result = TmdbMovieArtwork.images([
            "backdrops": [
                ["iso_639_1": "zh", "width": 1920, "height": 1080, "file_path": "/text.jpg"],
                ["iso_639_1": NSNull(), "width": 720, "height": 1080, "file_path": "/poster.jpg"],
                ["iso_639_1": NSNull(), "width": 640, "height": 360, "file_path": "/small.jpg"],
                ["iso_639_1": NSNull(), "width": 1920, "height": 1080, "file_path": "/scene.jpg"],
            ],
            "logos": [
                ["iso_639_1": "zh", "file_path": "/banner.jpg"],
                ["iso_639_1": "en", "file_path": "/en.png"],
                ["iso_639_1": "zh", "file_path": "/title.png"],
            ],
        ])
        XCTAssertEqual(result.backdrop?.path, "/t/p/w1280/scene.jpg")
        XCTAssertEqual(result.clearLogo?.path, "/t/p/w500/title.png")
    }
}

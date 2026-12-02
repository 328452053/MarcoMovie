// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
#if os(tvOS)
import AVFoundation
import CoreImage
import CryptoKit
import UIKit
import XCTest
@testable import MarcoTVCore

@MainActor
final class JNIReplayTests: XCTestCase {
    func testRecordedNativeFifthEpisodeDecodesOnBothLines() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let origin = env["MARCO_JNI_ORIGIN"] else {
            throw XCTSkip("This test requires the Android gateway recording from the JNI verification workflow.")
        }
        let token = try XCTUnwrap(env["MARCO_JNI_TOKEN"])
        let abi = try XCTUnwrap(env["MARCO_JNI_ABI"])
        let expectedDigest = try XCTUnwrap(env["MARCO_JNI_DIGEST"])
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("jni-replay").appendingPathComponent(expectedDigest)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let keychain = InMemoryKeychainStore()
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        let storage = TvStorageManager(cachesDirectory: temp, keychain: keychain)
        let gateway = SpiderGatewayClient(keychain: keychain)
        let client = CmsClient(spiderGateway: gateway)
        _ = try await gateway.pair(address: origin, token: token)
        let configURL = origin + "/config.json"
        let (raw, _) = try await client.fetchConfig(from: configURL)
        _ = try storage.upsertSubscription(name: "JNI", url: configURL, rawContent: raw)
        let site = try XCTUnwrap(storage.mergedConfig().publicAvailableSites.first)
        XCTAssertTrue(site.usesAndroidGateway)
        let matches = try await client.searchSite(site: site, keyword: "Marco JNI")
        let summary = try XCTUnwrap(matches.first)
        XCTAssertEqual(summary.id, "jni-series")
        let detail = try await client.fetchDetail(site: site, video: summary)
        XCTAssertEqual(detail.lines.map(\.name), ["A", "B"])
        var lines: [String: [String: Any]] = [:]
        for line in detail.lines {
            let episode = try XCTUnwrap(line.episodes.dropFirst(4).first)
            XCTAssertEqual(episode.name, "第5集")
            XCTAssertEqual(episode.url, "clip-5")
            let resolved = try await client.resolvePlayback(site: site, lineName: line.name, episode: episode)
            XCTAssertEqual(resolved.playableUrl.absoluteString, origin + "/episode-5.mp4?abi=" + abi + "&line=" + line.name)
            let (bytes, response) = try await URLSession.shared.data(from: resolved.playableUrl)
            XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
            XCTAssertEqual(SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined(), expectedDigest)
            lines[line.name] = try await decode(resolved.playableUrl, frame: folder.appendingPathComponent("episode-5-" + line.name + ".png"))
        }
        let evidence: [String: Any] = [
            "kind": "Android gateway recording replayed on tvOS Simulator", "session": String(token.prefix(12)),
            "decoder": "AVPlayerItemVideoOutput", "abi": abi, "episode": 5,
            "mediaSHA256": expectedDigest, "lines": lines,
        ]
        try JSONSerialization.data(withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
            .write(to: folder.appendingPathComponent("decoded.json"), options: .atomic)
    }

    private func decode(_ url: URL, frame: URL) async throws -> [String: Any] {
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        let item = AVPlayerItem(url: url)
        item.add(output)
        let player = AVPlayer(playerItem: item)
        let layer = AVPlayerLayer(player: player)
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first(where: \.isKeyWindow))
        layer.frame = window.bounds
        window.layer.addSublayer(layer)
        defer {
            player.pause()
            layer.removeFromSuperlayer()
            item.remove(output)
            player.replaceCurrentItem(with: nil)
        }
        player.play()
        var seen = Set<String>()
        var times: [Double] = []
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline && seen.count < 3 {
            if let error = item.error { throw error }
            let time = output.itemTime(forHostTime: CACurrentMediaTime())
            var displayed = CMTime.invalid
            if output.hasNewPixelBuffer(forItemTime: time),
               let buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: &displayed) {
                XCTAssertEqual(CVPixelBufferGetWidth(buffer), 320)
                XCTAssertEqual(CVPixelBufferGetHeight(buffer), 180)
                let image = CIImage(cvPixelBuffer: buffer)
                let cg = try XCTUnwrap(CIContext().createCGImage(image, from: image.extent))
                let png = try XCTUnwrap(UIImage(cgImage: cg).pngData())
                // Require nonuniform real decoded pixels; a black render surface
                // with an advancing playback clock cannot satisfy this check.
                CVPixelBufferLockBaseAddress(buffer, .readOnly)
                let stride = CVPixelBufferGetBytesPerRow(buffer)
                let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
                var minimum = UInt8.max, maximum = UInt8.min
                for y in 0..<12 {
                    for x in 0..<16 {
                        let green = base[y * 14 * stride + x * 19 * 4 + 1]
                        minimum = min(minimum, green)
                        maximum = max(maximum, green)
                    }
                }
                CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
                XCTAssertGreaterThan(Int(maximum) - Int(minimum), 40)
                let digest = SHA256.hash(data: png).map { String(format: "%02x", $0) }.joined()
                if seen.insert(digest).inserted {
                    times.append(displayed.seconds)
                    if seen.count == 1 { try png.write(to: frame, options: .atomic) }
                }
            }
            try await Task.sleep(nanoseconds: 40_000_000)
        }
        XCTAssertGreaterThanOrEqual(seen.count, 2, "Need distinct decoded frames")
        XCTAssertGreaterThan(try XCTUnwrap(times.last), try XCTUnwrap(times.first))
        return ["distinctDecodedFrames": seen.count, "timestamps": times, "pixelFramePNGSHA256": seen.sorted()]
    }
}
#endif

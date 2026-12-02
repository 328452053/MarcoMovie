// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation
import ImageIO
import MarcoTVCore
import SwiftUI

enum ArtworkRole: Hashable { case poster, backdrop, clearLogo }

struct ArtworkFilmID: Hashable {
    let site: String
    let videoID: String
    let title: String
}

struct ArtworkRequest: Hashable {
    let url: URL?
    var headers: [String: String] = [:]
    var role: ArtworkRole = .poster
    var film: ArtworkFilmID?
}

private final class ImageCacheKey: NSObject {
    let request: ArtworkRequest
    init(_ request: ArtworkRequest) { self.request = request }
    override var hash: Int { request.hashValue }
    override func isEqual(_ object: Any?) -> Bool { request == (object as? ImageCacheKey)?.request }
}

private final class ImageRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let before = response.url, let after = request.url,
              ["https", "http"].contains(after.scheme?.lowercased() ?? "")
        else { completionHandler(nil); return }
        // A CDN redirect may cross origins. Construct a fresh request to avoid carrying site credentials.
        completionHandler(MovieArtwork.sameOrigin(before, after) ? request : URLRequest(url: after))
    }
}

@MainActor
final class PosterImageLoader: ObservableObject {
    private static let decoded: NSCache<ImageCacheKey, CGImage> = {
        let cache = NSCache<ImageCacheKey, CGImage>()
        cache.totalCostLimit = 80 * 1024 * 1024
        return cache
    }()
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 12
        return URLSession(configuration: config, delegate: ImageRedirectDelegate(), delegateQueue: nil)
    }()

    @Published private var current: (ArtworkRequest, CGImage)?

    func image(for request: ArtworkRequest) -> CGImage? {
        if let (key, image) = current, key == request { return image }
        return Self.decoded.object(forKey: ImageCacheKey(request))
    }

    func load(_ key: ArtworkRequest) async {
        guard let url = key.url, image(for: key) == nil else { return }
        do {
            let data: Data
            if url.scheme == "mmemby-image" {
                data = try await MediaLibraryClient.imageData(for: url)
            } else {
                guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
                var request = URLRequest(url: url)
                request.allHTTPHeaderFields = key.headers
                if request.value(forHTTPHeaderField: "User-Agent") == nil {
                    request.setValue(CmsClient.defaultSafariUserAgent, forHTTPHeaderField: "User-Agent")
                }
                if request.value(forHTTPHeaderField: "Referer") == nil,
                   let scheme = url.scheme, let host = url.host {
                    request.setValue("\(scheme)://\(host)/", forHTTPHeaderField: "Referer")
                }
                let (bytes, response) = try await Self.session.data(for: request)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return }
                data = bytes
            }
            try Task.checkCancellation()
            guard let image = await Self.decode(data, role: key.role), !Task.isCancelled else { return }
            Self.decoded.setObject(image, forKey: ImageCacheKey(key), cost: image.bytesPerRow * image.height)
            current = (key, image)
        } catch {
            // Each view renders its current title or ambient background while artwork is unavailable.
        }
    }

    nonisolated static func decode(_ data: Data, role: ArtworkRole) async -> CGImage? {
        guard data.count <= 16 * 1024 * 1024,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0 else { return nil }
        if role == .backdrop && (width < 1280 || height < 720 || abs(Double(width) / Double(height) - 16.0 / 9.0) > 0.035) {
            return nil
        }
        let maxSize: Int
        switch role {
        case .poster: maxSize = 1280
        case .backdrop: maxSize = 1920
        case .clearLogo: maxSize = 900
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxSize,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        if role == .clearLogo {
            // Alpha metadata alone also describes fully opaque PNGs. Sample actual pixel coverage.
            let sampleWidth = 96
            let sampleHeight = 48
            let bounds = CGRect(x: 0, y: 0, width: sampleWidth, height: sampleHeight)
            let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            guard let ctx = CGContext(data: nil, width: sampleWidth, height: sampleHeight, bitsPerComponent: 8,
                                      bytesPerRow: sampleWidth * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: bitmapInfo),
                  let bytes = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            ctx.clear(bounds)
            ctx.draw(image, in: bounds)
            var clear = 0
            var ink = 0
            let pixelCount = sampleWidth * sampleHeight
            for offset in stride(from: 3, to: pixelCount * 4, by: 4) {
                if bytes[offset] < 24 { clear += 1 }
                if bytes[offset] > 96 { ink += 1 }
            }
            guard clear > pixelCount / 50, ink > pixelCount / 100 else { return nil }
        }
        return image
    }
}

struct ArtworkImage<Content: View>: View {
    let request: ArtworkRequest
    @ViewBuilder let content: (CGImage?) -> Content
    @StateObject private var loader = PosterImageLoader()

    init(request: ArtworkRequest, @ViewBuilder content: @escaping (CGImage?) -> Content) {
        self.request = request
        self.content = content
    }

    var body: some View {
        ZStack {
            // A missing image can produce an EmptyView. Keep a concrete view mounted so
            // the initial fetch and later changes of request always have a task owner.
            Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
            content(loader.image(for: request))
        }
        .task(id: request) { await loader.load(request) }
    }
}

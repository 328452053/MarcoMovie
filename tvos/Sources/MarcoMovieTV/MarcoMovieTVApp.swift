// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import MarcoTVCore
import SwiftUI

@main
public struct MarcoMovieTVApp: App {
    @StateObject private var appModel: AppViewModel

    @MainActor public init() {
        #if DEBUG && os(tvOS) && targetEnvironment(simulator)
        if let raw = ProcessInfo.processInfo.environment["MARCO_TEST_SUBSCRIPTION"],
           let url = URL(string: raw), url.scheme == "http", url.host == "127.0.0.1" {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let storage = TvStorageManager(cachesDirectory: directory, keychain: InMemoryKeychainStore())
            let model = AppViewModel(storage: storage)
            _appModel = StateObject(wrappedValue: model)
            Task { try await model.importSubscriptionFromUrl(raw, name: "模拟影院") }
            return
        }
        #endif
        _appModel = StateObject(wrappedValue: AppViewModel())
    }

    public var body: some Scene {
        WindowGroup {
            LivingRoomShellView()
                .environmentObject(appModel)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    TvAmbientSoftGlowBackground(
                        themeId: appModel.preferences.ambientTheme,
                        intensity: appModel.preferences.ambientIntensity,
                        posterUrl: appModel.backdropPosterUrl,
                        posterSync: appModel.preferences.ambientPosterSync
                    )
                )
                .preferredColorScheme(.dark)
        }
    }
}

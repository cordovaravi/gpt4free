import SwiftUI

/// Entry point for the VideoBrowser iOS/iPadOS app.
///
/// The app is organised into three tabs:
///  - **Browse**: a `WKWebView`-backed browser with ad blocking and media detection.
///  - **Downloads**: a library of downloaded videos with playback / share / delete.
///  - **Settings**: toggles for ad blocking and cosmetic filtering plus data cleanup.
///
/// A single ``DownloadManager`` and ``BrowserViewModel`` are shared across tabs as
/// environment objects so that media detected while browsing can be downloaded and
/// then surfaced in the Downloads tab.
@main
struct VideoBrowserApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var downloadManager = DownloadManager()
    @StateObject private var browserModel = BrowserViewModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(downloadManager)
                .environmentObject(browserModel)
        }
    }
}

/// Hosts the main tab bar.
struct RootView: View {
    @EnvironmentObject private var downloadManager: DownloadManager

    var body: some View {
        TabView {
            BrowserView()
                .tabItem { Label("Browse", systemImage: "globe") }

            DownloadsView()
                .tabItem { Label("Downloads", systemImage: "square.and.arrow.down") }
                .badge(downloadManager.activeCount)

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}

import Foundation
import Combine

/// Owns and tracks all downloads. Routes direct files through `URLSession` and HLS
/// streams through ``HLSDownloader``, publishing live progress to SwiftUI.
@MainActor
final class DownloadManager: ObservableObject {
    /// All downloads, in-progress and completed (this session).
    @Published private(set) var items: [DownloadItem] = []

    /// Number of downloads currently in flight (used for the tab badge).
    var activeCount: Int { items.filter { !$0.state.isTerminal }.count }

    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        return URLSession(configuration: config)
    }()

    /// Begins downloading the given media. Safe to call repeatedly; duplicate URLs that
    /// are already downloading/completed are ignored.
    func start(_ media: DetectedMedia) {
        // Skip active/completed duplicates; allow retrying a previously failed item.
        if let existing = items.first(where: { $0.media == media }) {
            guard isRetryable(existing.state) else { return }
            items.removeAll { $0.id == existing.id }
        }

        let item = DownloadItem(media: media)
        item.state = .downloading
        items.insert(item, at: 0)

        Task { await run(item) }
    }

    func remove(_ item: DownloadItem) {
        if let url = item.localURL { FileStore.delete(url) }
        items.removeAll { $0.id == item.id }
    }

    // MARK: - Execution

    private func run(_ item: DownloadItem) async {
        let destination = FileStore.uniqueDestination(for: item.fileName)
        do {
            switch item.media.kind {
            case .direct:
                let downloader = DirectDownloader(destination: destination) { [weak item] p in
                    Task { @MainActor in item?.progress = p }
                }
                try await downloader.download(item.media.url)
            case .hls:
                let downloader = HLSDownloader(session: session)
                try await downloader.download(from: item.media.url, to: destination) { [weak item] p in
                    Task { @MainActor in item?.progress = p }
                }
            }
            item.localURL = destination
            item.progress = 1
            item.state = .completed
        } catch {
            FileStore.delete(destination)
            item.state = .failed(error.localizedDescription)
        }
    }

    private func isRetryable(_ state: DownloadItem.State) -> Bool {
        if case .failed = state { return true }
        return false
    }
}

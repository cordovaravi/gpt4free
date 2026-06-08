import Foundation

/// Observable model representing a single download (in-progress or completed).
///
/// ``DownloadManager`` owns these and publishes mutations so SwiftUI views update live.
final class DownloadItem: ObservableObject, Identifiable {
    enum State: Equatable {
        case waiting
        case downloading
        case completed
        case failed(String)

        var isTerminal: Bool {
            switch self {
            case .completed, .failed: return true
            case .waiting, .downloading: return false
            }
        }
    }

    let id = UUID()
    let media: DetectedMedia
    let fileName: String

    @Published var progress: Double = 0      // 0...1; -1 when total size is unknown
    @Published var state: State = .waiting
    @Published var localURL: URL?

    init(media: DetectedMedia) {
        self.media = media
        self.fileName = media.suggestedFileName
    }
}

import Foundation

/// A piece of playable media discovered on the current web page.
///
/// Instances are produced by the injected `media-detector.js` script and decoded by
/// ``MediaDetector``. Equality / hashing is based on the resolved URL so the same
/// stream reported multiple times (e.g. by both the network hook and the DOM scan)
/// collapses into a single entry.
struct DetectedMedia: Identifiable, Hashable {
    enum Kind: String {
        /// A directly downloadable file (`.mp4`, `.webm`, `.mov`, ...).
        case direct
        /// An HLS playlist (`.m3u8`) that must be assembled from segments.
        case hls
    }

    let id: String          // the URL string, used as a stable identity
    let url: URL
    let kind: Kind
    let title: String?
    let pageURL: URL?

    init(url: URL, kind: Kind, title: String?, pageURL: URL?) {
        self.id = url.absoluteString
        self.url = url
        self.kind = kind
        self.title = title
        self.pageURL = pageURL
    }

    /// A best-effort, file-system-friendly name for the downloaded file.
    var suggestedFileName: String {
        let base: String
        if let title, !title.trimmingCharacters(in: .whitespaces).isEmpty {
            base = title
        } else {
            base = url.deletingPathExtension().lastPathComponent
        }
        let sanitized = base
            .components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>"))
            .joined(separator: "_")
            .prefix(80)
        let cleaned = sanitized.isEmpty ? "video" : String(sanitized)
        let ext = kind == .hls ? "mp4" : (url.pathExtension.isEmpty ? "mp4" : url.pathExtension)
        return "\(cleaned).\(ext)"
    }

    static func == (lhs: DetectedMedia, rhs: DetectedMedia) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

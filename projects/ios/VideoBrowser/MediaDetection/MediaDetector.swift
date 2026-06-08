import Foundation
import WebKit

/// Receives media-found events posted by the injected `media-detector.js` script and
/// forwards decoded ``DetectedMedia`` values to a callback (wired to the browser model).
///
/// The handler is deliberately tolerant: malformed messages are ignored rather than
/// trusted, since the payload originates from arbitrary, untrusted web content.
final class MediaDetector: NSObject, WKScriptMessageHandler {
    /// Message handler name; must match the name used in `media-detector.js`.
    static let messageName = "mediaFound"

    private let onMedia: (DetectedMedia) -> Void

    init(onMedia: @escaping (DetectedMedia) -> Void) {
        self.onMedia = onMedia
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard message.name == Self.messageName,
              let body = message.body as? [String: Any],
              let urlString = body["url"] as? String,
              let url = normalize(urlString) else {
            return
        }

        let kindRaw = (body["kind"] as? String) ?? "direct"
        let kind = DetectedMedia.Kind(rawValue: kindRaw) ?? .direct
        let title = body["title"] as? String
        let pageURL = (body["pageURL"] as? String).flatMap(URL.init(string:))

        let media = DetectedMedia(url: url, kind: kind, title: title, pageURL: pageURL)
        DispatchQueue.main.async { [onMedia] in onMedia(media) }
    }

    /// Accept only http(s) media URLs; reject blob:/data: and anything unparseable.
    private func normalize(_ string: String) -> URL? {
        guard let url = URL(string: string),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return nil }
        return url
    }
}

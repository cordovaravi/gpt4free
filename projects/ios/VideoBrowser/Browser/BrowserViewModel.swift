import Foundation
import Combine

/// Holds the observable browser state that drives the SwiftUI chrome (address bar,
/// navigation buttons, progress) and accumulates media detected on the current page.
///
/// Navigation *intents* (load / back / forward / reload / stop) are expressed by setting
/// ``pendingCommand``; the ``WebView`` coordinator observes it and drives the underlying
/// `WKWebView`, then clears it.
final class BrowserViewModel: ObservableObject {
    enum Command: Equatable {
        case load(URL)
        case goBack
        case goForward
        case reload
        case stop
    }

    // State reflected from the web view.
    @Published var currentURL: URL?
    @Published var pageTitle: String = ""
    @Published var estimatedProgress: Double = 0
    @Published var isLoading: Bool = false
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false

    /// Media discovered on the current page (deduped by URL, newest last).
    @Published private(set) var detectedMedia: [DetectedMedia] = []

    /// The text currently shown in the address bar.
    @Published var addressText: String = ""

    /// A one-shot command for the coordinator to perform.
    @Published var pendingCommand: Command?

    private let homeURL = URL(string: "https://duckduckgo.com")!

    func goHome() { submit(text: homeURL.absoluteString) }

    /// Interprets the address-bar text as either a URL or a search query and navigates.
    func submit(text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        pendingCommand = .load(Self.resolve(input: trimmed))
    }

    func goBack() { pendingCommand = .goBack }
    func goForward() { pendingCommand = .goForward }
    func reloadOrStop() { pendingCommand = isLoading ? .stop : .reload }

    /// Called by the media detector. Dedupes by URL.
    func addDetectedMedia(_ media: DetectedMedia) {
        guard !detectedMedia.contains(media) else { return }
        detectedMedia.append(media)
    }

    /// Clears detected media when navigating to a new page.
    func resetMediaForNewPage() { detectedMedia.removeAll() }

    /// Turn user input into a URL: treat it as a query unless it looks like a host/URL.
    static func resolve(input: String) -> URL {
        if let url = URL(string: input), let scheme = url.scheme,
           scheme == "http" || scheme == "https" {
            return url
        }
        // "example.com" or "example.com/path" → prepend https.
        let looksLikeHost = input.contains(".") && !input.contains(" ")
        if looksLikeHost, let url = URL(string: "https://\(input)") {
            return url
        }
        // Otherwise search.
        let q = input.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? input
        return URL(string: "https://duckduckgo.com/?q=\(q)")!
    }
}

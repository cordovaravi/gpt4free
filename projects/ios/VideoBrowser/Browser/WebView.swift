import SwiftUI
import WebKit

/// SwiftUI wrapper around `WKWebView` that wires up ad blocking, cosmetic filtering,
/// and media detection, and bridges navigation state back into ``BrowserViewModel``.
///
/// The web view is rebuilt whenever ``AppSettings/configurationToken`` changes (e.g. the
/// user toggles ad blocking), because content rule lists and user scripts are applied at
/// configuration time.
struct WebView: UIViewRepresentable {
    @ObservedObject var model: BrowserViewModel
    let settings: AppSettings

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> WKWebView {
        let webView = buildWebView(coordinator: context.coordinator)
        context.coordinator.attach(to: webView, token: settings.configurationToken)
        // Kick off the home page on first appearance (deferred to avoid mutating
        // published state during view construction).
        if model.currentURL == nil {
            DispatchQueue.main.async { [model] in
                if model.currentURL == nil { model.goHome() }
            }
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let coordinator = context.coordinator

        // If ad-block / cosmetic settings changed, rebuild the web view's content.
        if coordinator.appliedToken != settings.configurationToken {
            coordinator.reconfigure(webView,
                                    adBlock: settings.adBlockEnabled,
                                    cosmetic: settings.cosmeticFilteringEnabled,
                                    token: settings.configurationToken)
        }

        // Perform any pending navigation command.
        if let command = model.pendingCommand {
            coordinator.perform(command, on: webView)
            DispatchQueue.main.async { model.pendingCommand = nil }
        }
    }

    // MARK: - Web view construction

    private func buildWebView(coordinator: Coordinator) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let controller = WKUserContentController()
        configuration.userContentController = controller

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.navigationDelegate = coordinator
        coordinator.observe(webView)
        return webView
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let model: BrowserViewModel
        private var detector: MediaDetector?
        private var observations: [NSKeyValueObservation] = []
        private(set) var appliedToken: UUID?

        init(model: BrowserViewModel) {
            self.model = model
        }

        /// Initial content setup (rules + scripts) for a freshly created web view.
        func attach(to webView: WKWebView, token: UUID) {
            reconfigure(webView,
                        adBlock: true, cosmetic: true, token: token,
                        readDefaults: true)
        }

        /// Rebuilds user scripts, message handlers, and the content rule list.
        func reconfigure(_ webView: WKWebView,
                         adBlock: Bool,
                         cosmetic: Bool,
                         token: UUID,
                         readDefaults: Bool = false) {
            let controller = webView.configuration.userContentController
            controller.removeAllUserScripts()
            controller.removeAllContentRuleLists()
            controller.removeScriptMessageHandler(forName: MediaDetector.messageName)

            // Resolve effective toggles. When called from `attach`, read live defaults so
            // the very first configuration honours saved preferences.
            let adBlockOn: Bool
            let cosmeticOn: Bool
            if readDefaults {
                let d = UserDefaults.standard
                adBlockOn = d.bool(forKey: "adBlockEnabled")
                cosmeticOn = d.bool(forKey: "cosmeticEnabled")
            } else {
                adBlockOn = adBlock
                cosmeticOn = cosmetic
            }

            // Media detection (always on).
            let detector = MediaDetector { [weak self] media in
                self?.model.addDetectedMedia(media)
            }
            self.detector = detector
            controller.add(detector, name: MediaDetector.messageName)

            if let detectorScript = Self.userScript(named: "media-detector",
                                                     injectionTime: .atDocumentStart) {
                controller.addUserScript(detectorScript)
            }

            // Cosmetic element hiding.
            if cosmeticOn,
               let cosmeticScript = Self.userScript(named: "cosmetic-filters",
                                                    injectionTime: .atDocumentEnd) {
                controller.addUserScript(cosmeticScript)
            }

            // Network-level ad blocking (compiled rule list).
            if adBlockOn {
                Task {
                    if let list = await ContentBlockerManager.shared.loadRuleList() {
                        await MainActor.run { controller.add(list) }
                    }
                }
            }

            appliedToken = token
        }

        /// KVO on the properties that drive the SwiftUI chrome.
        func observe(_ webView: WKWebView) {
            func bind<Value>(_ keyPath: KeyPath<WKWebView, Value>,
                             _ apply: @escaping (Value) -> Void) {
                let obs = webView.observe(keyPath, options: [.initial, .new]) { wv, _ in
                    DispatchQueue.main.async { apply(wv[keyPath: keyPath]) }
                }
                observations.append(obs)
            }
            bind(\.estimatedProgress) { [model] in model.estimatedProgress = $0 }
            bind(\.isLoading) { [model] in model.isLoading = $0 }
            bind(\.canGoBack) { [model] in model.canGoBack = $0 }
            bind(\.canGoForward) { [model] in model.canGoForward = $0 }
            bind(\.title) { [model] in model.pageTitle = $0 ?? "" }
            bind(\.url) { [model] in
                model.currentURL = $0
                if let url = $0 { model.addressText = url.absoluteString }
            }
        }

        func perform(_ command: BrowserViewModel.Command, on webView: WKWebView) {
            switch command {
            case .load(let url):
                webView.load(URLRequest(url: url))
            case .goBack:
                webView.goBack()
            case .goForward:
                webView.goForward()
            case .reload:
                webView.reload()
            case .stop:
                webView.stopLoading()
            }
        }

        // Clear per-page media when a new main-frame navigation commits.
        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            model.resetMediaForNewPage()
        }

        private static func userScript(named name: String,
                                       injectionTime: WKUserScriptInjectionTime) -> WKUserScript? {
            guard let url = Bundle.main.url(forResource: name, withExtension: "js"),
                  let source = try? String(contentsOf: url, encoding: .utf8) else {
                assertionFailure("\(name).js missing from bundle")
                return nil
            }
            return WKUserScript(source: source,
                                injectionTime: injectionTime,
                                forMainFrameOnly: false)
        }
    }
}

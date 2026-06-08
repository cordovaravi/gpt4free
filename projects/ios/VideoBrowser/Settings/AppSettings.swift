import Foundation
import Combine

/// User-facing preferences, persisted in `UserDefaults`.
///
/// Changing ad-block related toggles bumps ``configurationToken`` so the browser can
/// rebuild its `WKWebView` configuration (content rule lists are applied at config time).
final class AppSettings: ObservableObject {
    private enum Keys {
        static let adBlockEnabled = "adBlockEnabled"
        static let cosmeticEnabled = "cosmeticEnabled"
    }

    @Published var adBlockEnabled: Bool {
        didSet {
            UserDefaults.standard.set(adBlockEnabled, forKey: Keys.adBlockEnabled)
            configurationToken = UUID()
        }
    }

    @Published var cosmeticFilteringEnabled: Bool {
        didSet {
            UserDefaults.standard.set(cosmeticFilteringEnabled, forKey: Keys.cosmeticEnabled)
            configurationToken = UUID()
        }
    }

    /// Changes whenever a setting affecting the web view configuration is toggled.
    @Published private(set) var configurationToken = UUID()

    init() {
        let defaults = UserDefaults.standard
        // Default both features ON the first time the app launches.
        defaults.register(defaults: [
            Keys.adBlockEnabled: true,
            Keys.cosmeticEnabled: true,
        ])
        self.adBlockEnabled = defaults.bool(forKey: Keys.adBlockEnabled)
        self.cosmeticFilteringEnabled = defaults.bool(forKey: Keys.cosmeticEnabled)
    }
}

import SwiftUI
import WebKit

/// The Settings tab: ad-blocking toggles and data-cleanup actions.
struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var showClearDownloadsAlert = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Block ads & trackers", isOn: $settings.adBlockEnabled)
                    Toggle("Hide ad placeholders", isOn: $settings.cosmeticFilteringEnabled)
                        .disabled(!settings.adBlockEnabled)
                } header: {
                    Text("Ad blocking")
                } footer: {
                    Text("Network-level blocking uses a bundled filter list. Cosmetic hiding removes leftover ad containers from the page. Changes apply on the next page load.")
                }

                Section("Browsing data") {
                    Button("Clear cache & cookies") { clearWebData() }
                    Button("Clear all downloads", role: .destructive) {
                        showClearDownloadsAlert = true
                    }
                }

                Section {
                    Text("VideoBrowser detects videos playing on a page and lets you save them for personal use. Please respect each site's Terms of Service and copyright; do not download content you are not permitted to.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("About")
                }
            }
            .navigationTitle("Settings")
            .alert("Delete all downloads?", isPresented: $showClearDownloadsAlert) {
                Button("Delete", role: .destructive) { FileStore.clearAll() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently removes every downloaded video.")
            }
        }
    }

    private func clearWebData() {
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        store.removeData(ofTypes: types, modifiedSince: .distantPast) {}
    }
}

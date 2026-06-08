import SwiftUI

/// The Browse tab: an address bar, navigation controls, a progress indicator, the web
/// view, and a "download media" button that appears when videos are detected on the page.
struct BrowserView: View {
    @EnvironmentObject private var model: BrowserViewModel
    @EnvironmentObject private var settings: AppSettings

    @FocusState private var addressFocused: Bool
    @State private var showingMediaSheet = false

    var body: some View {
        VStack(spacing: 0) {
            addressBar
            progressBar
            WebView(model: model, settings: settings)
                .ignoresSafeArea(edges: .bottom)
            toolbar
        }
        .sheet(isPresented: $showingMediaSheet) {
            MediaListSheet()
        }
    }

    // MARK: - Address bar

    private var addressBar: some View {
        HStack(spacing: 8) {
            Image(systemName: model.currentURL?.scheme == "https" ? "lock.fill" : "globe")
                .foregroundStyle(.secondary)
                .font(.footnote)

            TextField("Search or enter address", text: $model.addressText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.webSearch)
                .submitLabel(.go)
                .focused($addressFocused)
                .onSubmit {
                    model.submit(text: model.addressText)
                    addressFocused = false
                }

            Button {
                model.reloadOrStop()
            } label: {
                Image(systemName: model.isLoading ? "xmark" : "arrow.clockwise")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.thinMaterial)
    }

    private var progressBar: some View {
        Group {
            if model.isLoading {
                ProgressView(value: model.estimatedProgress)
                    .progressViewStyle(.linear)
                    .frame(height: 2)
            } else {
                Color.clear.frame(height: 2)
            }
        }
    }

    // MARK: - Bottom toolbar

    private var toolbar: some View {
        HStack {
            Button { model.goBack() } label: { Image(systemName: "chevron.left") }
                .disabled(!model.canGoBack)

            Spacer()
            Button { model.goForward() } label: { Image(systemName: "chevron.right") }
                .disabled(!model.canGoForward)

            Spacer()
            Button { model.goHome() } label: { Image(systemName: "house") }

            Spacer()
            // Media download button — highlighted when videos are available.
            Button {
                showingMediaSheet = true
            } label: {
                Image(systemName: "arrow.down.circle\(model.detectedMedia.isEmpty ? "" : ".fill")")
            }
            .disabled(model.detectedMedia.isEmpty)
            .overlay(alignment: .topTrailing) {
                if !model.detectedMedia.isEmpty {
                    Text("\(model.detectedMedia.count)")
                        .font(.caption2).bold()
                        .padding(4)
                        .background(Circle().fill(.red))
                        .foregroundStyle(.white)
                        .offset(x: 8, y: -8)
                }
            }
        }
        .font(.title3)
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(.thinMaterial)
    }
}

/// A sheet listing media detected on the current page, each with a download button.
private struct MediaListSheet: View {
    @EnvironmentObject private var model: BrowserViewModel
    @EnvironmentObject private var downloads: DownloadManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if model.detectedMedia.isEmpty {
                    ContentUnavailableViewCompat(
                        title: "No media detected",
                        systemImage: "film",
                        description: "Start playing a video on the page and it will appear here."
                    )
                } else {
                    ForEach(model.detectedMedia) { media in
                        mediaRow(media)
                    }
                }
            }
            .navigationTitle("Detected media")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func mediaRow(_ media: DetectedMedia) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(media.title ?? media.suggestedFileName)
                    .lineLimit(1)
                Text(media.kind == .hls ? "HLS stream" : "Direct file")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(media.url.absoluteString)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Spacer()
            Button {
                downloads.start(media)
            } label: {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.title2)
            }
            .buttonStyle(.plain)
        }
    }
}

/// Lightweight stand-in for `ContentUnavailableView` to keep an iOS 16 deployment target.
struct ContentUnavailableViewCompat: View {
    let title: String
    let systemImage: String
    let description: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(description)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .listRowSeparator(.hidden)
    }
}

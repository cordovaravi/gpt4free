import SwiftUI
import AVKit

/// The Downloads tab: shows active downloads with live progress and completed files on
/// disk, with play / share / delete actions.
struct DownloadsView: View {
    @EnvironmentObject private var downloads: DownloadManager
    @State private var files: [URL] = []
    @State private var playerURL: URL?
    @State private var shareURL: URL?

    var body: some View {
        NavigationStack {
            List {
                if !downloads.items.isEmpty {
                    Section("Active") {
                        ForEach(downloads.items) { item in
                            ActiveDownloadRow(item: item)
                        }
                    }
                }

                Section("Saved videos") {
                    if files.isEmpty {
                        ContentUnavailableViewCompat(
                            title: "No downloads yet",
                            systemImage: "square.and.arrow.down",
                            description: "Videos you download from the Browse tab appear here."
                        )
                    } else {
                        ForEach(files, id: \.self) { url in
                            savedRow(url)
                        }
                    }
                }
            }
            .navigationTitle("Downloads")
            .onAppear(perform: refresh)
            .onReceive(downloads.$items) { _ in refresh() }
            .sheet(item: $playerURL) { url in
                VideoPlayer(player: AVPlayer(url: url))
                    .ignoresSafeArea()
            }
            .sheet(item: $shareURL) { url in
                ShareSheet(items: [url])
            }
        }
    }

    private func savedRow(_ url: URL) -> some View {
        Button {
            playerURL = url
        } label: {
            HStack {
                Image(systemName: "play.rectangle.fill")
                    .foregroundStyle(.blue)
                VStack(alignment: .leading) {
                    Text(url.lastPathComponent).lineLimit(1)
                    if let size = FileStore.fileSizeString(url) {
                        Text(size).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                FileStore.delete(url)
                refresh()
            } label: { Label("Delete", systemImage: "trash") }

            Button {
                shareURL = url
            } label: { Label("Share", systemImage: "square.and.arrow.up") }
            .tint(.blue)
        }
    }

    private func refresh() {
        files = FileStore.listDownloads()
    }
}

/// A row for an in-progress (or just-failed) download.
private struct ActiveDownloadRow: View {
    @ObservedObject var item: DownloadItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.fileName).lineLimit(1)
            switch item.state {
            case .waiting:
                Text("Waiting…").font(.caption).foregroundStyle(.secondary)
            case .downloading:
                if item.progress < 0 {
                    ProgressView().progressViewStyle(.linear)
                } else {
                    ProgressView(value: item.progress)
                    Text("\(Int(item.progress * 100))%")
                        .font(.caption).foregroundStyle(.secondary)
                }
            case .completed:
                Label("Completed", systemImage: "checkmark.circle.fill")
                    .font(.caption).foregroundStyle(.green)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.red)
            }
        }
    }
}

/// Wraps `UIActivityViewController` for sharing/exporting a downloaded file.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

// Allow using a bare URL with `.sheet(item:)`.
extension URL: Identifiable {
    public var id: String { absoluteString }
}

import Foundation

/// Thin helper around the app's Documents directory, where downloaded videos live.
///
/// Documents is used (rather than Caches/tmp) so files persist and — with
/// `UIFileSharingEnabled` / `LSSupportsOpeningDocumentsInPlace` set in Info.plist —
/// are visible to the system Files app.
enum FileStore {
    static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    /// Returns a unique destination URL inside Documents for the given file name,
    /// appending " (n)" if a file already exists.
    static func uniqueDestination(for fileName: String) -> URL {
        let fm = FileManager.default
        let base = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        var candidate = documentsDirectory.appendingPathComponent(fileName)
        var index = 1
        while fm.fileExists(atPath: candidate.path) {
            let name = ext.isEmpty ? "\(base) (\(index))" : "\(base) (\(index)).\(ext)"
            candidate = documentsDirectory.appendingPathComponent(name)
            index += 1
        }
        return candidate
    }

    /// All downloaded files, newest first.
    static func listDownloads() -> [URL] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey]
        let contents = (try? fm.contentsOfDirectory(at: documentsDirectory,
                                                    includingPropertiesForKeys: keys,
                                                    options: [.skipsHiddenFiles])) ?? []
        return contents
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .sorted { lhs, rhs in
                let l = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let r = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return l > r
            }
    }

    static func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    static func clearAll() {
        for url in listDownloads() { delete(url) }
    }

    /// Human-readable file size, or `nil` if unavailable.
    static func fileSizeString(_ url: URL) -> String? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return nil }
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }
}

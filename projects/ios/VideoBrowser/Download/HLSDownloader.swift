import Foundation

/// Downloads an HLS (`.m3u8`) stream by parsing the playlist, fetching every media
/// segment, and concatenating them (preceded by the fMP4 init segment, if any) into a
/// single file.
///
/// This handles the common cases — master playlists with variants, relative segment
/// URLs, and CMAF/fMP4 streams using `#EXT-X-MAP`. It does **not** decrypt `#EXT-X-KEY`
/// (DRM/AES) streams, and for some MPEG-TS streams the naive concatenation may need a
/// remux (e.g. via `ffmpeg-kit-ios`) to be universally playable; see the README.
struct HLSDownloader {
    enum HLSError: LocalizedError {
        case notAPlaylist
        case noSegments
        case encrypted

        var errorDescription: String? {
            switch self {
            case .notAPlaylist: return "The URL did not return a valid HLS playlist."
            case .noSegments: return "No downloadable segments were found in the playlist."
            case .encrypted: return "This stream is encrypted (DRM) and cannot be downloaded."
            }
        }
    }

    let session: URLSession

    /// Downloads the stream to `destination`, reporting fractional progress (0...1).
    func download(from playlistURL: URL,
                  to destination: URL,
                  progress: @escaping (Double) -> Void) async throws {
        // 1. Resolve a media playlist (follow one level of master → variant).
        let mediaPlaylistURL = try await resolveMediaPlaylist(playlistURL)
        let (text, base) = try await fetchPlaylist(mediaPlaylistURL)

        if text.contains("#EXT-X-KEY") {
            throw HLSError.encrypted
        }

        // 2. Collect the init segment (if fMP4) and media segment URLs.
        let parsed = parse(text, base: base)
        guard !parsed.segments.isEmpty else { throw HLSError.noSegments }

        // 3. Stream-write each segment to the destination file in order.
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destination)
        defer { try? handle.close() }

        var allParts: [URL] = []
        if let initSeg = parsed.initSegment { allParts.append(initSeg) }
        allParts.append(contentsOf: parsed.segments)

        let total = allParts.count
        for (index, segmentURL) in allParts.enumerated() {
            let (data, response) = try await session.data(from: segmentURL)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            try handle.write(contentsOf: data)
            progress(Double(index + 1) / Double(total))
        }
    }

    // MARK: - Playlist handling

    /// If `url` points at a master playlist, pick the highest-bandwidth variant; otherwise
    /// return the URL unchanged.
    private func resolveMediaPlaylist(_ url: URL) async throws -> URL {
        let (text, base) = try await fetchPlaylist(url)
        guard text.contains("#EXT-X-STREAM-INF") else { return url }

        // Master playlist: choose the variant with the largest BANDWIDTH.
        var best: (bandwidth: Int, url: URL)?
        let lines = text.components(separatedBy: .newlines)
        var pendingBandwidth: Int?
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXT-X-STREAM-INF") {
                pendingBandwidth = parseBandwidth(line)
            } else if !line.isEmpty, !line.hasPrefix("#") {
                let variantURL = absoluteURL(line, base: base)
                let bw = pendingBandwidth ?? 0
                if best == nil || bw > best!.bandwidth {
                    best = (bw, variantURL)
                }
                pendingBandwidth = nil
            }
        }
        guard let chosen = best?.url else { throw HLSError.notAPlaylist }
        return chosen
    }

    private func fetchPlaylist(_ url: URL) async throws -> (text: String, base: URL) {
        let (data, response) = try await session.data(from: url)
        guard let text = String(data: data, encoding: .utf8),
              text.contains("#EXTM3U") else {
            throw HLSError.notAPlaylist
        }
        // The base for resolving relative URLs is the *final* URL after redirects.
        let base = response.url ?? url
        return (text, base)
    }

    private struct ParsedPlaylist {
        var initSegment: URL?
        var segments: [URL]
    }

    private func parse(_ text: String, base: URL) -> ParsedPlaylist {
        var result = ParsedPlaylist(initSegment: nil, segments: [])
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXT-X-MAP") {
                if let uri = quotedAttribute("URI", in: line) {
                    result.initSegment = absoluteURL(uri, base: base)
                }
            } else if !line.isEmpty, !line.hasPrefix("#") {
                result.segments.append(absoluteURL(line, base: base))
            }
        }
        return result
    }

    // MARK: - Small parsing helpers

    private func parseBandwidth(_ line: String) -> Int? {
        guard let range = line.range(of: "BANDWIDTH=") else { return nil }
        let tail = line[range.upperBound...]
        let digits = tail.prefix { $0.isNumber }
        return Int(digits)
    }

    private func quotedAttribute(_ name: String, in line: String) -> String? {
        guard let range = line.range(of: "\(name)=\"") else { return nil }
        let tail = line[range.upperBound...]
        guard let end = tail.firstIndex(of: "\"") else { return nil }
        return String(tail[..<end])
    }

    private func absoluteURL(_ string: String, base: URL) -> URL {
        if let url = URL(string: string), url.scheme != nil { return url }
        return URL(string: string, relativeTo: base)?.absoluteURL
            ?? base.deletingLastPathComponent().appendingPathComponent(string)
    }
}

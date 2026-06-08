import Foundation
import WebKit

/// Compiles the bundled `adblock-rules.json` into a cached ``WKContentRuleList``.
///
/// Content rule lists are WebKit's native, high-performance, network-level blocking
/// mechanism (the same engine Safari Content Blockers use). Compilation is relatively
/// expensive, so the result is cached in the shared ``WKContentRuleListStore`` keyed by
/// an identifier and only recompiled when the bundled rules change.
final class ContentBlockerManager {
    static let shared = ContentBlockerManager()

    private let identifier = "videobrowser-adblock"
    private var cached: WKContentRuleList?

    private init() {}

    /// Loads (compiling if necessary) the bundled ad-block rule list.
    /// - Returns: the compiled rule list, or `nil` if the rules are missing or invalid.
    func loadRuleList() async -> WKContentRuleList? {
        if let cached { return cached }

        let store = WKContentRuleListStore.default()

        // Try the cache first.
        if let existing = try? await lookUp(identifier: identifier, in: store) {
            cached = existing
            return existing
        }

        // Compile from the bundled JSON.
        guard let url = Bundle.main.url(forResource: "adblock-rules", withExtension: "json"),
              let json = try? String(contentsOf: url, encoding: .utf8) else {
            assertionFailure("adblock-rules.json missing from bundle")
            return nil
        }

        do {
            let list = try await compile(identifier: identifier, json: json, in: store)
            cached = list
            return list
        } catch {
            // A malformed rule set should never crash the app; just disable blocking.
            print("ContentBlockerManager: failed to compile rules — \(error)")
            return nil
        }
    }

    // MARK: - async wrappers around the callback-based store API

    private func lookUp(identifier: String,
                        in store: WKContentRuleListStore) async throws -> WKContentRuleList? {
        try await withCheckedThrowingContinuation { continuation in
            store.lookUpContentRuleList(forIdentifier: identifier) { list, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: list) }
            }
        }
    }

    private func compile(identifier: String,
                         json: String,
                         in store: WKContentRuleListStore) async throws -> WKContentRuleList {
        try await withCheckedThrowingContinuation { continuation in
            store.compileContentRuleList(forIdentifier: identifier,
                                         encodedContentRuleList: json) { list, error in
                if let list { continuation.resume(returning: list) }
                else { continuation.resume(throwing: error ?? AdBlockError.compileFailed) }
            }
        }
    }

    enum AdBlockError: Error { case compileFailed }
}

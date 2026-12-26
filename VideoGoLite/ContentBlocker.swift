import Foundation
import Combine
import CryptoKit
import WebKit

@MainActor
final class ContentBlocker: ObservableObject {
    @Published private(set) var status: String = "filters.loading"
    @Published private(set) var lastUpdated: Date?
    private(set) var rules: WKContentRuleList?
    private let store: WKContentRuleListStore? = WKContentRuleListStore.default()
    private var isUpdating = false
    private let defaults = UserDefaults.standard
    private var cacheURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VideoGoLite", isDirectory: true)
            .appendingPathComponent("filters.json")
    }
    private var bundled: Data {
        guard let url = Bundle.main.url(forResource: "ContentRules", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return Data("[]".utf8) }
        return data
    }

    func load(source: String) async {
        let fromCache = !source.isEmpty && defaults.string(forKey: "filterCacheSource") == source
        let cached = fromCache ? try? Data(contentsOf: cacheURL) : nil
        if let cached, let compiled = try? await compile(cached) {
            rules = compiled
            status = "filters.custom"
            lastUpdated = defaults.object(forKey: "filterCacheDate") as? Date
        } else {
            await resetLocal()
        }
    }

    func refreshIfDue(source: String, automatic: Bool) async {
        guard automatic, !source.isEmpty else { return }
        let previousSource = defaults.string(forKey: "filterCacheSource")
        let previousDate = defaults.object(forKey: "filterCacheDate") as? Date
        guard previousSource != source || previousDate == nil ||
              Date().timeIntervalSince(previousDate!) > 7 * 86400 else { return }
        await refresh(source: source)
    }

    func refresh(source: String) async {
        guard !isUpdating else { return }
        guard let url = URL(string: source), url.scheme?.lowercased() == "https", url.host != nil else {
            status = "filters.invalid"
            return
        }
        isUpdating = true
        status = "filters.loading"
        defer { isUpdating = false }
        do {
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let config = URLSessionConfiguration.ephemeral
            config.httpShouldSetCookies = false
            config.urlCredentialStorage = nil
            let session = URLSession(configuration: config)
            defer { session.finishTasksAndInvalidate() }
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  http.url?.scheme?.lowercased() == "https", data.count <= 2_000_000,
                  let custom = try JSONSerialization.jsonObject(with: data) as? [[String: Any]],
                  !custom.isEmpty, custom.count <= 20_000,
                  let local = try JSONSerialization.jsonObject(with: bundled) as? [[String: Any]]
            else { throw URLError(.cannotDecodeContentData) }
            let combined = try JSONSerialization.data(withJSONObject: local + custom)
            let compiled = try await compile(combined)
            try FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try combined.write(to: cacheURL, options: .atomic)
            let date = Date()
            defaults.set(source, forKey: "filterCacheSource")
            defaults.set(date, forKey: "filterCacheDate")
            rules = compiled
            lastUpdated = date
            status = "filters.custom"
        } catch {
            status = "filters.failed"
        }
    }

    func resetLocal() async {
        if let compiled = try? await compile(bundled) {
            rules = compiled
            status = "filters.local"
            lastUpdated = nil
        } else {
            status = "filters.unavailable"
        }
    }

    func forgetCustom() async {
        try? FileManager.default.removeItem(at: cacheURL)
        defaults.removeObject(forKey: "filterCacheSource")
        defaults.removeObject(forKey: "filterCacheDate")
        await resetLocal()
    }

    private func compile(_ data: Data) async throws -> WKContentRuleList {
        guard let json = String(data: data, encoding: .utf8) else { throw URLError(.cannotDecodeContentData) }
        let identifier = "VideoGoLite-" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard let store else { throw URLError(.unknown) }
        // Cache by content hash. If compilation fails, the currently active list is preserved.
        let existing: WKContentRuleList? = await withCheckedContinuation { continuation in
            store.lookUpContentRuleList(forIdentifier: identifier) { rule, _ in
                continuation.resume(returning: rule)
            }
        }
        let compiled: WKContentRuleList
        if let existing {
            compiled = existing
        } else {
            compiled = try await withCheckedThrowingContinuation { continuation in
                store.compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: json) { rule, error in
                    if let rule { continuation.resume(returning: rule) }
                    else { continuation.resume(throwing: error ?? URLError(.cannotDecodeContentData)) }
                }
            }
        }
        if let old = rules?.identifier, old != identifier {
            store.removeContentRuleList(forIdentifier: old) { _ in }
        }
        return compiled
    }
}

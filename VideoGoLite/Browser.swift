import Foundation
import SwiftUI
import WebKit
import Combine

@MainActor
private final class MediaMessageProxy: NSObject, WKScriptMessageHandler {
    weak var tab: BrowserTab?
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "videoGoPlaying" { tab?.onPlay?() }
    }
}

@MainActor
final class BrowserTab: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate {
    let id = UUID()
    let isPrivate: Bool
    let webView: WKWebView
    @Published private(set) var title = ""
    @Published private(set) var url: URL?
    @Published private(set) var loading = false
    @Published private(set) var progress = 0.0
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published var errorMessage: String?
    var onVisit: ((URL, String) -> Void)?
    var onChange: (() -> Void)?
    var onPlay: (() -> Void)?
    var popupProtection = true
    private var desktopMode = false
    private var observations: [NSKeyValueObservation] = []
    private var lastRequestedURL: URL?
    private let proxy: MediaMessageProxy

    init(isPrivate: Bool, desktop: Bool, ruleList: WKContentRuleList?, blockPopups: Bool) {
        self.isPrivate = isPrivate
        let messageProxy = MediaMessageProxy()
        self.proxy = messageProxy
        let config = WKWebViewConfiguration()
        config.websiteDataStore = isPrivate ? .nonPersistent() : .default()
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = .all
        config.defaultWebpagePreferences.preferredContentMode = desktop ? .desktop : .mobile
        let script = """
        (() => {
          document.addEventListener('play', event => {
            const media = event.target;
            if (!(media instanceof HTMLMediaElement)) return;
            document.querySelectorAll('video, audio').forEach(other => {
              if (other !== media && !other.paused) other.pause();
            });
            try { window.webkit.messageHandlers.videoGoPlaying.postMessage('play'); } catch (_) {}
          }, true);
        })();
        """
        config.userContentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        config.userContentController.add(messageProxy, name: "videoGoPlaying")
        if let ruleList { config.userContentController.add(ruleList) }
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        popupProtection = blockPopups
        desktopMode = desktop
        proxy.tab = self
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        observations = [
            webView.observe(\.url, options: [.new]) { [weak self] _, _ in DispatchQueue.main.async { self?.sync() } },
            webView.observe(\.title, options: [.new]) { [weak self] _, _ in DispatchQueue.main.async { self?.sync() } },
            webView.observe(\.isLoading, options: [.new]) { [weak self] _, _ in DispatchQueue.main.async { self?.sync() } },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] _, _ in DispatchQueue.main.async { self?.sync() } },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] _, _ in DispatchQueue.main.async { self?.sync() } },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] _, _ in DispatchQueue.main.async { self?.sync() } }
        ]
    }

    private func sync() {
        let lastURL = url
        let currentURL = webView.url
        let currentTitle = webView.title ?? ""
        if url != currentURL { url = currentURL }
        if title != currentTitle { title = currentTitle }
        if loading != webView.isLoading { loading = webView.isLoading }
        if progress != webView.estimatedProgress { progress = webView.estimatedProgress }
        if canGoBack != webView.canGoBack { canGoBack = webView.canGoBack }
        if canGoForward != webView.canGoForward { canGoForward = webView.canGoForward }
        if lastURL != currentURL {
            onChange?()
            if !loading, let currentURL, ["https", "http"].contains(currentURL.scheme?.lowercased() ?? "") {
                onVisit?(currentURL, displayTitle)
            }
        }
    }

    var displayTitle: String { title.isEmpty ? (url?.host ?? "") : title }

    func load(_ url: URL) {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
        errorMessage = nil
        lastRequestedURL = url
        pause()
        webView.load(URLRequest(url: url))
    }

    func back() { errorMessage = nil; webView.goBack() }
    func forward() { errorMessage = nil; webView.goForward() }
    func reload() {
        errorMessage = nil
        if webView.url == nil, let lastRequestedURL { load(lastRequestedURL) }
        else { webView.reload() }
    }
    func stopLoading() { webView.stopLoading() }
    func pause() { webView.pauseAllMediaPlayback(completionHandler: nil) }

    func dispose() {
        pause()
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "videoGoPlaying")
        observations.removeAll()
    }

    func apply(rules: WKContentRuleList?, desktop: Bool, blockPopups: Bool) {
        popupProtection = blockPopups
        desktopMode = desktop
        let controller = webView.configuration.userContentController
        controller.removeAllContentRuleLists()
        if let rules { controller.add(rules) }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 preferences: WKWebpagePreferences,
                 decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        preferences.preferredContentMode = desktopMode ? .desktop : .mobile
        guard let scheme = action.request.url?.scheme?.lowercased() else {
            decisionHandler(.cancel, preferences)
            return
        }
        // Keep browsing in WebKit; do not auto-launch external applications.
        guard ["http", "https", "about", "blob", "data"].contains(scheme) else {
            decisionHandler(.cancel, preferences)
            return
        }
        if action.targetFrame == nil {
            if action.navigationType == .linkActivated || !popupProtection {
                if ["http", "https"].contains(scheme) { webView.load(action.request) }
            }
            decisionHandler(.cancel, preferences)
            return
        }
        decisionHandler(.allow, preferences)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.targetFrame == nil,
           action.navigationType == .linkActivated || !popupProtection,
           let scheme = action.request.url?.scheme?.lowercased(), ["http", "https"].contains(scheme) {
            webView.load(action.request)
        }
        return nil
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        errorMessage = nil
        sync()
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        sync()
        if let url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
            onVisit?(url, displayTitle)
        }
        onChange?()
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        errorMessage = "browser.processStopped"
    }
    private func failed(_ error: Error) {
        let error = error as NSError
        if error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled { return }
        // Network/SSL errors are not bypassed; the user can retry.
        errorMessage = "browser.failed"
        sync()
    }
}

@MainActor
final class BrowserStore: ObservableObject {
    @Published private(set) var tabs: [BrowserTab] = []
    @Published private(set) var selectedID: UUID?
    @Published private(set) var history: [Visit]
    @Published private(set) var bookmarks: [Visit]
    @Published private(set) var ready = false
    let preferences: Preferences
    let blocker = ContentBlocker()
    private var started = false
    private let defaults = UserDefaults.standard
    private var subscriptions = Set<AnyCancellable>()
    private var tabSubscriptions: [UUID: AnyCancellable] = [:]
    var onWebPlay: (() -> Void)?
    private static let maxTabs = 12

    private struct SavedTabs: Codable {
        var urls: [URL?]
        var selected: Int?
    }

    init(preferences: Preferences) {
        self.preferences = preferences
        history = Self.read([Visit].self, key: "history") ?? []
        bookmarks = Self.read([Visit].self, key: "bookmarks") ?? []
        preferences.$blockAds.dropFirst().sink { [weak self] _ in
            Task { @MainActor in self?.applyPreferences() }
        }.store(in: &subscriptions)
        preferences.$blockPopups.dropFirst().sink { [weak self] _ in
            Task { @MainActor in self?.applyPreferences() }
        }.store(in: &subscriptions)
        preferences.$desktopMode.dropFirst().sink { [weak self] _ in
            Task { @MainActor in self?.applyPreferences() }
        }.store(in: &subscriptions)
        blocker.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &subscriptions)
    }

    var current: BrowserTab? { tabs.first { $0.id == selectedID } }
    var canAddTab: Bool { tabs.count < Self.maxTabs }

    func start() async {
        guard !started else { return }
        started = true
        await blocker.load(source: preferences.filterURL)
        if let saved = Self.read(SavedTabs.self, key: "tabs") {
            for url in saved.urls.prefix(Self.maxTabs) {
                _ = makeTab(privateMode: false, url: url)
            }
            if let index = saved.selected, tabs.indices.contains(index) { selectedID = tabs[index].id }
        }
        if tabs.isEmpty { _ = makeTab(privateMode: false, url: nil) }
        if selectedID == nil { selectedID = tabs.first?.id }
        ready = true
        persistTabs()
        await automaticFilterRefresh()
    }

    func automaticFilterRefresh() async {
        guard ready else { return }
        await blocker.refreshIfDue(source: preferences.filterURL, automatic: preferences.automaticFilters)
        applyPreferences()
    }

    @discardableResult
    private func makeTab(privateMode: Bool, url: URL?) -> BrowserTab? {
        guard canAddTab else { return nil }
        let tab = BrowserTab(isPrivate: privateMode,
                             desktop: preferences.desktopMode,
                             ruleList: preferences.blockAds ? blocker.rules : nil,
                             blockPopups: preferences.blockPopups)
        tab.onVisit = { [weak self, weak tab] url, title in
            guard let self, let tab, !tab.isPrivate else { return }
            self.record(url: url, title: title)
        }
        tab.onChange = { [weak self] in self?.persistTabs() }
        tab.onPlay = { [weak self, weak tab] in
            guard let self, let tab else { return }
            guard self.selectedID == tab.id else { tab.pause(); return }
            self.pauseAll(except: tab.id)
            self.onWebPlay?()
        }
        tabSubscriptions[tab.id] = tab.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        tabs.append(tab)
        if let url { tab.load(url) }
        return tab
    }

    func newTab(privateMode: Bool) {
        guard ready, let tab = makeTab(privateMode: privateMode, url: nil) else { return }
        select(tab.id)
    }

    func select(_ id: UUID) {
        guard tabs.contains(where: { $0.id == id }) else { return }
        pauseAll(except: id)
        selectedID = id
        persistTabs()
    }

    func close(_ id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs[index].dispose()
        tabSubscriptions[id] = nil
        tabs.remove(at: index)
        if id == selectedID { selectedID = tabs.isEmpty ? nil : tabs[min(index, tabs.count - 1)].id }
        if tabs.isEmpty { selectedID = makeTab(privateMode: false, url: nil)?.id }
        persistTabs()
    }

    func open(_ url: URL) {
        guard ready, let current else { return }
        pauseAll()
        current.load(url)
    }

    func pauseAll(except id: UUID? = nil) {
        for tab in tabs where tab.id != id { tab.pause() }
    }

    func isBookmarked(_ url: URL?) -> Bool {
        guard let url else { return false }
        return bookmarks.contains { $0.url == url }
    }

    func toggleBookmark(url: URL, title: String) {
        if let i = bookmarks.firstIndex(where: { $0.url == url }) {
            bookmarks.remove(at: i)
        } else {
            bookmarks.insert(Visit(title: title.isEmpty ? (url.host ?? url.absoluteString) : title, url: url), at: 0)
        }
        write(bookmarks, key: "bookmarks")
    }

    func deleteBookmark(_ visit: Visit) {
        bookmarks.removeAll { $0.id == visit.id }
        write(bookmarks, key: "bookmarks")
    }

    func deleteHistory(_ visit: Visit) {
        history.removeAll { $0.id == visit.id }
        write(history, key: "history")
    }

    func clearHistory() {
        history.removeAll()
        write(history, key: "history")
    }

    func clearWebsiteData() async {
        pauseAll()
        // Close every WebView first so a live page cannot immediately restore its cookies.
        tabs.forEach { $0.dispose() }
        tabs.removeAll()
        tabSubscriptions.removeAll()
        selectedID = nil
        clearHistory()
        persistTabs()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                                   modifiedSince: .distantPast) {
                continuation.resume()
            }
        }
        selectedID = makeTab(privateMode: false, url: nil)?.id
        persistTabs()
    }

    func refreshFilters() async {
        await blocker.refresh(source: preferences.filterURL)
        applyPreferences()
    }

    func resetFilters() async {
        preferences.filterURL = ""
        await blocker.forgetCustom()
        applyPreferences()
    }

    private func applyPreferences() {
        for tab in tabs {
            tab.apply(rules: preferences.blockAds ? blocker.rules : nil,
                      desktop: preferences.desktopMode, blockPopups: preferences.blockPopups)
        }
    }

    private func record(url: URL, title: String) {
        if history.first?.url == url && Date().timeIntervalSince(history.first!.date) < 2 {
            if history.first?.title != title, !title.isEmpty {
                history[0] = Visit(id: history[0].id, title: title, url: url, date: history[0].date)
                write(history, key: "history")
            }
            return
        }
        history.removeAll { $0.url == url }
        history.insert(Visit(title: title.isEmpty ? (url.host ?? url.absoluteString) : title, url: url), at: 0)
        history = Array(history.prefix(250))
        write(history, key: "history")
    }

    private func persistTabs() {
        guard ready else { return }
        let normal = tabs.filter { !$0.isPrivate }
        let snapshot = SavedTabs(urls: normal.map(\.url), selected: normal.firstIndex { $0.id == selectedID })
        write(snapshot, key: "tabs")
    }

    private static func read<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
    private func write<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
}

@MainActor
struct WebSurface: UIViewRepresentable {
    let tab: BrowserTab
    func makeUIView(context: Context) -> WKWebView { tab.webView }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

import SwiftUI

enum Theme {
    static let teal = Color(red: 0.03, green: 0.48, blue: 0.47)
    static let mint = Color(red: 0.35, green: 0.91, blue: 0.79)
    static let deep = Color(red: 0.05, green: 0.15, blue: 0.19)
}

enum AppSection: String, CaseIterable {
    case home, browser, favorites, history, settings
    var symbol: String {
        switch self {
        case .home: return "house"
        case .browser: return "globe"
        case .favorites: return "bookmark"
        case .history: return "clock"
        case .settings: return "gearshape"
        }
    }
    var key: String { "section." + rawValue }
}

@MainActor
struct MainView: View {
    @EnvironmentObject private var prefs: Preferences
    @EnvironmentObject private var browser: BrowserStore
    @EnvironmentObject private var player: DirectPlayer
    @Environment(\.scenePhase) private var phase
    @State private var section: AppSection = .home
    @State private var showPlayer = false

    var body: some View {
        TabView(selection: $section) {
            NavigationStack {
                HomeView(open: open, showPlayer: { showPlayer = true })
            }
            .tabItem { Label(prefs.t(AppSection.home.key), systemImage: AppSection.home.symbol) }
            .tag(AppSection.home)

            NavigationStack {
                BrowserScreen(open: open)
            }
            .tabItem { Label(prefs.t(AppSection.browser.key), systemImage: AppSection.browser.symbol) }
            .tag(AppSection.browser)

            NavigationStack {
                VisitList(favorites: true, open: open)
            }
            .tabItem { Label(prefs.t(AppSection.favorites.key), systemImage: AppSection.favorites.symbol) }
            .tag(AppSection.favorites)

            NavigationStack {
                VisitList(favorites: false, open: open)
            }
            .tabItem { Label(prefs.t(AppSection.history.key), systemImage: AppSection.history.symbol) }
            .tag(AppSection.history)

            NavigationStack {
                SettingsScreen()
            }
            .tabItem { Label(prefs.t(AppSection.settings.key), systemImage: AppSection.settings.symbol) }
            .tag(AppSection.settings)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if player.source != nil && !showPlayer {
                HStack(spacing: 13) {
                    Button { showPlayer = true } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 11).fill(Theme.deep)
                                Image(systemName: "waveform").foregroundStyle(Theme.mint)
                            }
                            .frame(width: 40, height: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(player.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Text(prefs.t("player.open")).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    Button { player.toggle() } label: {
                        Image(systemName: player.playing ? "pause.fill" : "play.fill").frame(width: 36, height: 40)
                    }
                    .accessibilityLabel(prefs.t(player.playing ? "action.pause" : "action.play"))
                    Button { player.stop() } label: {
                        Image(systemName: "xmark").frame(width: 32, height: 40)
                    }
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(prefs.t("action.stop"))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(.regularMaterial)
            }
        }
        .sheet(isPresented: $showPlayer) { NavigationStack { PlayerScreen() } }
        .task { await browser.start() }
        .onChange(of: phase) { value in
            if value == .active { Task { await browser.automaticFilterRefresh() } }
        }
    }

    private func open(_ url: URL) {
        guard browser.ready else { return }
        browser.open(url)
        section = .browser
    }
}

@MainActor
struct SearchAddressField: View {
    @EnvironmentObject private var prefs: Preferences
    @Binding var text: String
    @FocusState.Binding var focused: Bool
    var submit: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(prefs.t("search.placeholder"), text: $text)
                .focused($focused)
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit(submit)
                .accessibilityLabel(prefs.t("search.placeholder"))
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(prefs.t("action.clear"))
            }
            Button(action: submit) {
                Image(systemName: "arrow.right")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Theme.teal, in: RoundedRectangle(cornerRadius: 12))
            }
            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .buttonStyle(.plain)
            .accessibilityLabel(prefs.t("action.go"))
        }
        .padding(9)
        .padding(.leading, 6)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 19))
        .overlay {
            RoundedRectangle(cornerRadius: 19)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
    }
}

@MainActor
struct Suggestions: View {
    @EnvironmentObject private var prefs: Preferences
    @EnvironmentObject private var browser: BrowserStore
    let input: String
    let select: (URL) -> Void
    private var suggestions: [Visit] {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, browser.current?.isPrivate != true else { return [] }
        let shortcuts = Destination.featured.map { Visit(title: $0.title, url: $0.url) }
        var seen = Set<URL>()
        return Array((browser.bookmarks + browser.history + shortcuts).filter {
            ($0.title.localizedCaseInsensitiveContains(trimmed) || $0.url.absoluteString.localizedCaseInsensitiveContains(trimmed))
            && seen.insert($0.url).inserted
        }.prefix(5))
    }
    var body: some View {
        if !suggestions.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(suggestions, id: \.url) { item in
                    Button { select(item.url) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "arrow.up.left").foregroundStyle(.secondary)
                            VStack(alignment: .leading) {
                                Text(item.title).foregroundStyle(.primary).lineLimit(1)
                                Text(item.url.host ?? item.url.absoluteString).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

@MainActor
struct HomeView: View {
    @EnvironmentObject private var prefs: Preferences
    @EnvironmentObject private var browser: BrowserStore
    @State private var address = ""
    @FocusState private var focused: Bool
    let open: (URL) -> Void
    let showPlayer: () -> Void
    private let columns = [GridItem(.adaptive(minimum: 145), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        HStack(spacing: 9) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12).fill(Theme.deep).frame(width: 38, height: 38)
                                Image(systemName: "play.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.mint)
                            }
                            Text("VideoGo Lite").font(.title3.weight(.heavy))
                        }
                        Spacer()
                        if prefs.blockAds, browser.blocker.rules != nil {
                            Image(systemName: "shield.lefthalf.filled")
                                .foregroundStyle(Theme.teal)
                                .accessibilityLabel(prefs.t("blocker.on"))
                        }
                    }
                    SearchAddressField(text: $address, focused: $focused, submit: submit)
                    if focused { Suggestions(input: address, select: select) }
                }

                Button(action: showPlayer) {
                    HStack(alignment: .center, spacing: 15) {
                        VStack(alignment: .leading, spacing: 9) {
                            Text(prefs.t("home.player")).font(.title2.bold()).foregroundStyle(.white)
                            Text(prefs.t("home.playerSubtitle"))
                                .font(.subheadline).foregroundStyle(.white.opacity(0.75))
                                .fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 7) {
                                Text(prefs.t("player.open")).font(.subheadline.weight(.semibold))
                                Image(systemName: "arrow.right").font(.caption.weight(.bold))
                            }
                            .foregroundStyle(Theme.mint)
                            .padding(.top, 4)
                        }
                        Spacer(minLength: 0)
                        ZStack {
                            Circle().strokeBorder(Theme.mint.opacity(0.16), lineWidth: 1).frame(width: 98, height: 98)
                            Circle().strokeBorder(Theme.mint.opacity(0.25), lineWidth: 1).frame(width: 78, height: 78)
                            Circle().fill(Theme.mint).frame(width: 57, height: 57)
                            Image(systemName: "play.fill").foregroundStyle(Theme.deep)
                                .font(.system(size: 23, weight: .bold)).offset(x: 2)
                        }
                        .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(23)
                    .background(
                        LinearGradient(colors: [Theme.deep, Color(red: 0.07, green: 0.29, blue: 0.31)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 26)
                    )
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 13) {
                    Text(prefs.t("home.shortcuts")).font(.headline)
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(Destination.featured) { destination in
                            Button { select(destination.url) } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 13).fill(Color(hue: destination.hue, saturation: 0.62, brightness: 0.73))
                                        Image(systemName: destination.symbol).foregroundStyle(.white).font(.system(size: 19, weight: .medium))
                                    }
                                    .frame(width: 44, height: 44)
                                    Text(destination.title).font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                    Spacer(minLength: 0)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
                            }
                            .buttonStyle(.plain)
                            .disabled(!browser.ready)
                        }
                    }
                }

                if !browser.history.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(prefs.t("home.recent")).font(.headline)
                        ForEach(Array(browser.history.prefix(4))) { visit in
                            Button { select(visit.url) } label: { VisitRow(visit: visit) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                if !browser.ready {
                    HStack { ProgressView(); Text(prefs.t("browser.preparing")) }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(18)
            .frame(maxWidth: 780)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .toolbar(.hidden, for: .navigationBar)
        .scrollDismissesKeyboard(.interactively)
    }

    private func submit() {
        if let url = AddressParser.webURL(address) { select(url) }
    }
    private func select(_ url: URL) {
        guard browser.ready else { return }
        focused = false
        address = ""
        open(url)
    }
}

@MainActor
struct VisitRow: View {
    let visit: Visit
    var body: some View {
        HStack(spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 13).fill(Theme.teal.opacity(0.12))
                Image(systemName: "globe").foregroundStyle(Theme.teal)
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(visit.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text(visit.url.host ?? visit.url.absoluteString)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.forward").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 17))
        .contentShape(Rectangle())
    }
}

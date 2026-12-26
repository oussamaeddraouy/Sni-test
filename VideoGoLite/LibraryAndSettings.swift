import SwiftUI

@MainActor
struct VisitList: View {
    @EnvironmentObject private var prefs: Preferences
    @EnvironmentObject private var browser: BrowserStore
    @State private var search = ""
    @State private var confirmClear = false
    let favorites: Bool
    let open: (URL) -> Void

    var entries: [Visit] {
        let all = favorites ? browser.bookmarks : browser.history
        guard !search.isEmpty else { return all }
        return all.filter { $0.title.localizedCaseInsensitiveContains(search) || $0.url.absoluteString.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        List {
            if entries.isEmpty {
                VStack(spacing: 13) {
                    Image(systemName: favorites ? "bookmark" : "clock")
                        .font(.system(size: 40, weight: .light))
                        .foregroundStyle(Theme.teal)
                    Text(prefs.t(search.isEmpty ? (favorites ? "favorites.empty" : "history.empty") : "search.noResults"))
                        .font(.headline).multilineTextAlignment(.center)
                    if search.isEmpty {
                        Text(prefs.t(favorites ? "favorites.note" : "history.note"))
                            .font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(25)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            } else {
                ForEach(entries) { item in
                    Button { open(item.url) } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 11).fill(Theme.teal.opacity(0.12))
                                Image(systemName: favorites ? "bookmark.fill" : "globe")
                                    .foregroundStyle(Theme.teal)
                            }
                            .frame(width: 42, height: 42)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                                Text(item.url.host ?? item.url.absoluteString)
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                if !favorites {
                                    Text(item.date, style: .relative)
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button(role: .destructive) {
                            if favorites { browser.deleteBookmark(item) }
                            else { browser.deleteHistory(item) }
                        } label: { Label(prefs.t("action.delete"), systemImage: "trash") }
                    }
                    .contextMenu {
                        ShareLink(item: item.url) { Label(prefs.t("action.share"), systemImage: "square.and.arrow.up") }
                        Button(role: .destructive) {
                            if favorites { browser.deleteBookmark(item) }
                            else { browser.deleteHistory(item) }
                        } label: { Label(prefs.t("action.delete"), systemImage: "trash") }
                    }
                }
            }
        }
        .navigationTitle(prefs.t(favorites ? "section.favorites" : "section.history"))
        .searchable(text: $search, prompt: Text(prefs.t("search.placeholder")))
        .toolbar {
            if !favorites && !browser.history.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button(prefs.t("action.clear")) { confirmClear = true }
                }
            }
        }
        .confirmationDialog(prefs.t("history.clearQuestion"), isPresented: $confirmClear, titleVisibility: .visible) {
            Button(prefs.t("action.clear"), role: .destructive) { browser.clearHistory() }
            Button(prefs.t("action.cancel"), role: .cancel) {}
        }
    }
}

@MainActor
struct SettingsScreen: View {
    @EnvironmentObject private var prefs: Preferences
    @EnvironmentObject private var browser: BrowserStore
    @State private var confirmClear = false
    @State private var busy = false
    @State private var filterBusy = false

    var body: some View {
        Form {
            Section {
                Toggle(prefs.t("settings.blockAds"), isOn: $prefs.blockAds)
                Toggle(prefs.t("settings.blockPopups"), isOn: $prefs.blockPopups)
                HStack {
                    Image(systemName: prefs.blockAds && browser.blocker.rules != nil ? "checkmark.shield" : "shield.slash")
                        .foregroundStyle(prefs.blockAds && browser.blocker.rules != nil ? Theme.teal : .secondary)
                    Text(prefs.t(browser.blocker.status))
                        .font(.subheadline)
                    Spacer()
                }
            } header: {
                Text(prefs.t("settings.privacy"))
            } footer: {
                Text(prefs.t("settings.blockNote"))
            }
            Section {
                TextField(prefs.t("settings.filterPlaceholder"), text: $prefs.filterURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Toggle(prefs.t("settings.autoFilters"), isOn: $prefs.automaticFilters)
                Button {
                    filterBusy = true
                    Task { await browser.refreshFilters(); filterBusy = false }
                } label: {
                    HStack {
                        Label(prefs.t("settings.updateFilters"), systemImage: "arrow.clockwise")
                        Spacer()
                        if filterBusy { ProgressView() }
                    }
                }
                .disabled(filterBusy || prefs.filterURL.isEmpty)
                Button {
                    filterBusy = true
                    Task { await browser.resetFilters(); filterBusy = false }
                } label: { Label(prefs.t("settings.defaultFilters"), systemImage: "arrow.uturn.backward") }
                    .disabled(filterBusy)
                if let date = browser.blocker.lastUpdated {
                    HStack {
                        Text(prefs.t("settings.lastUpdated"))
                        Spacer()
                        Text(date, style: .date).foregroundStyle(.secondary)
                    }
                    .font(.footnote)
                }
            } header: {
                Text(prefs.t("settings.filters"))
            } footer: {
                Text(prefs.t("settings.filterNote"))
            }
            Section(prefs.t("settings.browsing")) {
                Toggle(prefs.t("settings.desktop"), isOn: $prefs.desktopMode)
                Button(role: .destructive) { confirmClear = true } label: {
                    HStack {
                        Text(prefs.t("settings.clearData"))
                        Spacer()
                        if busy { ProgressView() }
                    }
                }
                .disabled(busy || !browser.ready)
            }
            Section(prefs.t("settings.appearance")) {
                Picker(prefs.t("settings.theme"), selection: $prefs.theme) {
                    ForEach(AppTheme.allCases) { theme in
                        Text(prefs.t("theme." + theme.rawValue)).tag(theme)
                    }
                }
                Picker(prefs.t("settings.language"), selection: $prefs.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language == .system ? prefs.t("theme.system") : language.label).tag(language)
                    }
                }
            }
            Section {
                HStack {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14).fill(Theme.deep)
                        Image(systemName: "play.fill").font(.title3.weight(.semibold)).foregroundStyle(Theme.mint)
                    }
                    .frame(width: 45, height: 45)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("VideoGo Lite").font(.headline)
                        Text("1.0.0").foregroundStyle(.secondary).font(.caption)
                    }
                    Spacer()
                }
                Text(prefs.t("settings.aboutNote")).font(.footnote).foregroundStyle(.secondary)
                Text(prefs.t("settings.mediaNote")).font(.footnote).foregroundStyle(.secondary)
            } header: {
                Text(prefs.t("settings.about"))
            }
        }
        .navigationTitle(prefs.t("section.settings"))
        .confirmationDialog(prefs.t("settings.clearQuestion"), isPresented: $confirmClear, titleVisibility: .visible) {
            Button(prefs.t("settings.clearData"), role: .destructive) {
                busy = true
                Task { await browser.clearWebsiteData(); busy = false }
            }
            Button(prefs.t("action.cancel"), role: .cancel) {}
        }
    }
}

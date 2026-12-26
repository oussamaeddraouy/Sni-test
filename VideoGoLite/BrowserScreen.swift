import SwiftUI

@MainActor
struct BrowserScreen: View {
    @EnvironmentObject private var prefs: Preferences
    @EnvironmentObject private var browser: BrowserStore
    @State private var showTabs = false
    let open: (URL) -> Void

    var body: some View {
        Group {
            if let tab = browser.current, browser.ready {
                BrowserTabScreen(tab: tab, open: open, showTabs: { showTabs = true })
                    .id(tab.id)
            } else {
                ProgressView(prefs.t("browser.preparing"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showTabs) {
            NavigationStack { TabsScreen(onClose: { showTabs = false }) }
        }
    }
}

@MainActor
private struct BrowserTabScreen: View {
    @EnvironmentObject private var prefs: Preferences
    @EnvironmentObject private var browser: BrowserStore
    @ObservedObject var tab: BrowserTab
    @State private var address = ""
    @FocusState private var focused: Bool
    let open: (URL) -> Void
    let showTabs: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    if tab.isPrivate {
                        Label(prefs.t("browser.private"), systemImage: "eye.slash")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    } else if let url = tab.url {
                        Label(url.host ?? prefs.t("section.browser"), systemImage: url.scheme == "https" ? "lock.fill" : "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text(prefs.t("section.browser")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if prefs.blockAds && browser.blocker.rules != nil {
                        Image(systemName: "shield.lefthalf.filled").foregroundStyle(Theme.teal)
                            .accessibilityLabel(prefs.t("blocker.on"))
                    }
                }
                SearchAddressField(text: $address, focused: $focused, submit: submit)
                if focused { Suggestions(input: address, select: navigate) }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(Color(uiColor: .systemGroupedBackground))

            ZStack(alignment: .top) {
                WebSurface(tab: tab)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(uiColor: .systemBackground))

                if tab.url == nil && !tab.loading && tab.errorMessage == nil {
                    VStack(spacing: 18) {
                        Image(systemName: tab.isPrivate ? "eye.slash" : "globe")
                            .font(.system(size: 44, weight: .light))
                            .foregroundStyle(Theme.teal)
                        Text(prefs.t(tab.isPrivate ? "browser.private" : "browser.start"))
                            .font(.title2.bold())
                        Text(prefs.t(tab.isPrivate ? "browser.privateNote" : "browser.startNote"))
                            .font(.subheadline)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                        ForEach(Destination.featured) { destination in
                            Button { navigate(destination.url) } label: {
                                HStack {
                                    Image(systemName: destination.symbol).frame(width: 25)
                                    Text(destination.title)
                                    Spacer()
                                    Image(systemName: "chevron.forward").font(.caption)
                                }
                                .padding(12)
                                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 13))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(25)
                    .frame(maxWidth: 420)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(uiColor: .systemBackground))
                    .transition(.opacity)
                }
                if let error = tab.errorMessage {
                    VStack(spacing: 13) {
                        Image(systemName: "wifi.exclamationmark").font(.system(size: 36))
                        Text(prefs.t(error)).font(.headline).multilineTextAlignment(.center)
                        Button(prefs.t("action.retry")) { tab.reload() }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(30)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(uiColor: .systemBackground))
                }
                if tab.loading {
                    ProgressView(value: tab.progress)
                        .tint(Theme.teal)
                        .animation(.easeOut(duration: 0.2), value: tab.progress)
                }
            }
            Divider()
            HStack(spacing: 2) {
                tool("chevron.backward", "action.back", disabled: !tab.canGoBack) { tab.back() }
                tool("chevron.forward", "action.forward", disabled: !tab.canGoForward) { tab.forward() }
                tool(tab.loading ? "xmark" : "arrow.clockwise", tab.loading ? "action.stop" : "action.refresh", disabled: tab.url == nil && !tab.loading) {
                    if tab.loading { tab.stopLoading() } else { tab.reload() }
                }
                if let url = tab.url, ["http", "https"].contains(url.scheme ?? "") {
                    tool(browser.isBookmarked(url) ? "bookmark.fill" : "bookmark", "action.bookmark") {
                        browser.toggleBookmark(url: url, title: tab.displayTitle)
                    }
                    ShareLink(item: url) {
                        Image(systemName: "square.and.arrow.up")
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .accessibilityLabel(prefs.t("action.share"))
                } else {
                    tool("bookmark", "action.bookmark", disabled: true) {}
                    tool("square.and.arrow.up", "action.share", disabled: true) {}
                }
                Button(action: showTabs) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6).strokeBorder(lineWidth: 1.7).frame(width: 23, height: 23)
                        Text("\(browser.tabs.count)").font(.caption.weight(.bold)).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(prefs.t("browser.tabs"))
            }
            .font(.system(size: 19, weight: .medium))
            .padding(.horizontal, 8)
            .background(Color(uiColor: .systemGroupedBackground))
        }
        .onAppear { address = tab.url?.absoluteString ?? "" }
        .onChange(of: tab.url) { value in
            if !focused { address = value?.absoluteString ?? "" }
        }
        .onChange(of: focused) { value in
            if !value { address = tab.url?.absoluteString ?? address }
        }
    }

    private func tool(_ symbol: String, _ label: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(.plain)
        .foregroundStyle(disabled ? Color.secondary.opacity(0.4) : Color.primary)
        .disabled(disabled)
        .accessibilityLabel(prefs.t(label))
    }

    private func submit() {
        if let url = AddressParser.webURL(address) { navigate(url) }
    }
    private func navigate(_ url: URL) {
        focused = false
        address = url.absoluteString
        open(url)
    }
}

@MainActor
struct TabsScreen: View {
    @EnvironmentObject private var prefs: Preferences
    @EnvironmentObject private var browser: BrowserStore
    let onClose: () -> Void

    var body: some View {
        List {
            Section {
                ForEach(browser.tabs) { tab in
                    HStack(spacing: 12) {
                        Button {
                            browser.select(tab.id)
                            onClose()
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12).fill(Theme.teal.opacity(0.13))
                                    Image(systemName: tab.isPrivate ? "eye.slash" : "globe").foregroundStyle(Theme.teal)
                                }
                                .frame(width: 45, height: 45)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(tab.displayTitle.isEmpty ? prefs.t(tab.isPrivate ? "browser.private" : "browser.newTab") : tab.displayTitle)
                                        .font(.subheadline.weight(.semibold)).lineLimit(1)
                                    if let url = tab.url {
                                        Text(url.host ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                                Spacer()
                                if browser.selectedID == tab.id {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.teal)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Button { browser.close(tab.id) } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).frame(width: 35, height: 44)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(prefs.t("action.close"))
                    }
                }
            }
            Section {
                Button {
                    browser.newTab(privateMode: false); onClose()
                } label: { Label(prefs.t("browser.newTab"), systemImage: "plus") }
                    .disabled(!browser.canAddTab)
                Button {
                    browser.newTab(privateMode: true); onClose()
                } label: { Label(prefs.t("browser.privateTab"), systemImage: "eye.slash") }
                    .disabled(!browser.canAddTab)
                if !browser.canAddTab { Text(prefs.t("browser.tabLimit")).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle(prefs.t("browser.tabs"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button(prefs.t("action.done"), action: onClose) }
        }
    }
}

import SwiftUI

@main
@MainActor
struct VideoGoLiteApp: App {
    @StateObject private var preferences: Preferences
    @StateObject private var browser: BrowserStore
    @StateObject private var player: DirectPlayer

    init() {
        let preferences = Preferences()
        let browser = BrowserStore(preferences: preferences)
        let player = DirectPlayer()
        browser.onWebPlay = { [weak player] in
            // Pause rather than close the direct player, so it can be resumed.
            player?.yieldToWeb()
        }
        player.beforePlay = { [weak browser] in browser?.pauseAll() }
        _preferences = StateObject(wrappedValue: preferences)
        _browser = StateObject(wrappedValue: browser)
        _player = StateObject(wrappedValue: player)
    }

    var body: some Scene {
        WindowGroup {
            MainView()
                .environmentObject(preferences)
                .environmentObject(browser)
                .environmentObject(player)
                .preferredColorScheme(preferences.theme.scheme)
                .environment(\.locale, Locale(identifier: preferences.language.code))
                .environment(\.layoutDirection, preferences.language.code == "ar" ? .rightToLeft : .leftToRight)
                .tint(Theme.teal)
        }
    }
}

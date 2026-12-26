import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case system, en, fr, ar
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "System"
        case .en: return "English"
        case .fr: return "Français"
        case .ar: return "العربية"
        }
    }
    var code: String {
        if self != .system { return rawValue }
        let code = Locale.preferredLanguages.first?.prefix(2).lowercased() ?? "en"
        return ["en", "fr", "ar"].contains(code) ? code : "en"
    }
}

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@MainActor
final class Preferences: ObservableObject {
    private let defaults: UserDefaults
    @Published var language: AppLanguage { didSet { defaults.set(language.rawValue, forKey: "language") } }
    @Published var theme: AppTheme { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    @Published var blockAds: Bool { didSet { defaults.set(blockAds, forKey: "blockAds") } }
    @Published var blockPopups: Bool { didSet { defaults.set(blockPopups, forKey: "blockPopups") } }
    @Published var desktopMode: Bool { didSet { defaults.set(desktopMode, forKey: "desktopMode") } }
    @Published var filterURL: String { didSet { defaults.set(filterURL, forKey: "filterURL") } }
    @Published var automaticFilters: Bool { didSet { defaults.set(automaticFilters, forKey: "automaticFilters") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: ["blockAds": true, "blockPopups": true, "automaticFilters": true])
        language = AppLanguage(rawValue: defaults.string(forKey: "language") ?? "") ?? .system
        theme = AppTheme(rawValue: defaults.string(forKey: "theme") ?? "") ?? .system
        blockAds = defaults.bool(forKey: "blockAds")
        blockPopups = defaults.bool(forKey: "blockPopups")
        desktopMode = defaults.bool(forKey: "desktopMode")
        filterURL = defaults.string(forKey: "filterURL") ?? ""
        automaticFilters = defaults.bool(forKey: "automaticFilters")
    }

    func t(_ key: String) -> String {
        guard let path = Bundle.main.path(forResource: language.code, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return key }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }
}

struct Visit: Codable, Hashable, Identifiable {
    var id = UUID()
    let title: String
    let url: URL
    var date = Date()
}

struct Destination: Identifiable {
    let title: String
    let address: String
    let symbol: String
    let hue: Double
    var id: String { address }
    var url: URL { URL(string: address)! }
    static let featured = [
        Destination(title: "YouTube", address: "https://www.youtube.com/", symbol: "play.rectangle.fill", hue: 0.01),
        Destination(title: "Vimeo", address: "https://vimeo.com/", symbol: "film.fill", hue: 0.52),
        Destination(title: "Dailymotion", address: "https://www.dailymotion.com/", symbol: "waveform", hue: 0.65),
        Destination(title: "Internet Archive", address: "https://archive.org/details/movies", symbol: "books.vertical.fill", hue: 0.12)
    ]
}

enum AddressParser {
    static func webURL(_ input: String) -> URL? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           ["http", "https"].contains(scheme), url.host != nil {
            return url
        }
        if !trimmed.contains(where: { $0.isWhitespace }),
           !trimmed.contains("://"), trimmed.contains("."),
           let url = URL(string: "https://" + trimmed), url.host != nil {
            return url
        }
        var c = URLComponents(string: "https://duckduckgo.com/")!
        c.queryItems = [URLQueryItem(name: "q", value: trimmed)]
        return c.url
    }

    static func mediaURL(_ input: String) -> URL? {
        guard let url = URL(string: input.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https", url.host != nil else { return nil }
        return url
    }
}

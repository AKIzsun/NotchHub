import Foundation

enum Language: String, CaseIterable {
    case thai = "th", english = "en"

    /// Changed only through `NotchState.language`, which redraws the window.
    static var current: Language = UserDefaults.standard.string(forKey: "language").flatMap(Language.init(rawValue:))
        ?? (Locale.preferredLanguages.contains { $0.hasPrefix("th") } ? .thai : .english)

    var name: String { self == .thai ? "ไทย" : "English" }
    /// British English, because it writes times with 24 hours like Thai does.
    var locale: Locale { Locale(identifier: self == .thai ? "th_TH" : "en_GB") }
}

/// The text in the chosen language.
func L(_ thai: String, _ english: String) -> String { Language.current == .thai ? thai : english }

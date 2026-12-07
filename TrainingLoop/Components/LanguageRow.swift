import SwiftUI

/// The interface language chosen in Settings (SPEC D28). It lives under "AppleLanguages" in the app's own defaults,
/// the key iOS reads at launch and writes for a per-app language from iOS Settings, so both ways agree.
/// The running app keeps its language: the choice applies after the app is reopened.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, en, ru

    var id: Self { self }

    private static let key = "AppleLanguages"

    static var stored: AppLanguage {
        let domain = Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0) }
        guard let first = (domain?[key] as? [String])?.first else { return .system }
        if first.hasPrefix("ru") { return .ru }
        if first.hasPrefix("en") { return .en }
        return .system
    }

    static func store(_ language: AppLanguage) {
        switch language {
        case .system: UserDefaults.standard.removeObject(forKey: key)
        case .en, .ru: UserDefaults.standard.set([language.rawValue], forKey: key)
        }
    }

    /// The language the app is running in: "en" or "ru".
    static var running: String { Bundle.main.preferredLocalizations.first ?? "en" }

    /// "English" and "Русский" are named in themselves, whatever the interface language.
    var title: String {
        switch self {
        case .system: String(localized: "language.system", defaultValue: "System")
        case .en: "English"
        case .ru: "Русский"
        }
    }
}

/// Settings row: System / English / Русский, then a note that the app needs reopening.
struct LanguageRow: View {
    @State private var choice = AppLanguage.stored
    @State private var showsRestartNote = false

    var body: some View {
        Picker("Language", selection: $choice) {
            ForEach(AppLanguage.allCases) { language in
                Text(verbatim: language.title).tag(language)
            }
        }
        .onChange(of: choice) { _, language in
            AppLanguage.store(language)
            // A pick of the language already on screen needs nothing; for System the result is unknown until relaunch.
            if language == .system || language.rawValue != AppLanguage.running {
                showsRestartNote = true
            }
        }
        .alert("The language changes after a restart", isPresented: $showsRestartNote) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Close the app in the App Switcher and open it again.")
        }
    }
}

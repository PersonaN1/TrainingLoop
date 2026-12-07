import Foundation

/// The extension runs in the system language, the app in the one picked in its Settings (SPEC D28).
/// The activity carries the app's language; these give the card the same one.
extension Bundle {
    /// The extension's strings in `code` ("en", "ru"); the extension's own choice when there is none.
    static func activity(_ code: String?) -> Bundle {
        guard let code, let path = Bundle.main.path(forResource: code, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return .main }
        return bundle
    }
}

extension Locale {
    /// For `Text("…")` in the card: SwiftUI looks literals up in the environment's locale.
    static func activity(_ code: String?) -> Locale {
        code.map(Locale.init(identifier:)) ?? .current
    }
}

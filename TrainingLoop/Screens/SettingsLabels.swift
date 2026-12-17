import Foundation
import TrainingLoopCore

// Settings labels shared with Coach, which compiles this file too (Coach PLAN, decision 30).

extension WeightUnit {
    var title: String {
        switch self {
        case .kg: String(localized: "Kilograms")
        case .lb: String(localized: "Pounds")
        }
    }
}

extension AppSettings.Theme {
    var title: String {
        switch self {
        case .system: String(localized: "System")
        case .light: String(localized: "Light")
        case .dark: String(localized: "Dark")
        }
    }
}

extension Bundle {
    var versionString: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

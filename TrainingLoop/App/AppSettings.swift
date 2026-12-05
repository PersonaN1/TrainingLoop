import Foundation
import Observation
import SwiftUI
import TrainingLoopCore

/// User preferences from the Settings tab (SPEC D20, DESIGN V12), kept in UserDefaults and mirrored to
/// the iCloud key-value store so that every device of the user has the same settings (TECH T13).
@MainActor
@Observable
final class AppSettings {
    enum Theme: String, CaseIterable {
        case system, light, dark

        var colorScheme: ColorScheme? {
            switch self {
            case .system: nil
            case .light: .light
            case .dark: .dark
            }
        }
    }

    // Workout
    var weightUnit: WeightUnit { didSet { store(weightUnit.rawValue, forKey: Key.weightUnit) } }
    var defaultRestSeconds: Int { didSet { store(defaultRestSeconds, forKey: Key.defaultRestSeconds) } }
    var autoStartRest: Bool { didSet { store(autoStartRest, forKey: Key.autoStartRest) } }

    // Sound and haptics
    /// `nil` is "Off".
    var soundSet: SoundSet? { didSet { store(soundSet?.rawValue ?? Self.off, forKey: Key.soundSet) } }
    var vibration: Bool { didSet { store(vibration, forKey: Key.vibration) } }
    var voicePrompts: Bool { didSet { store(voicePrompts, forKey: Key.voicePrompts) } }
    var ignoreSilentMode: Bool { didSet { store(ignoreSilentMode, forKey: Key.ignoreSilentMode) } }

    // Display
    var showOnLockScreen: Bool { didSet { store(showOnLockScreen, forKey: Key.showOnLockScreen) } }
    var keepScreenOn: Bool { didSet { store(keepScreenOn, forKey: Key.keepScreenOn) } }
    var theme: Theme { didSet { store(theme.rawValue, forKey: Key.theme) } }
    /// The week strip at the top of the Workouts tab (SPEC D26); the Calendar tab stays either way.
    var showWeekOnWorkouts: Bool { didSet { store(showWeekOnWorkouts, forKey: Key.showWeekOnWorkouts) } }

    private let defaults: UserDefaults
    /// `nil` in tests and previews. Without iCloud the store simply keeps nothing.
    private let cloud: NSUbiquitousKeyValueStore?
    private var applyingCloud = false

    init(defaults: UserDefaults = .standard, cloud: NSUbiquitousKeyValueStore? = nil) {
        self.defaults = defaults
        self.cloud = cloud
        // Defaults from SPEC D20.
        defaults.register(defaults: [
            Key.defaultRestSeconds: 90,
            Key.autoStartRest: true,
            Key.soundSet: SoundSet.glass.rawValue,
            Key.vibration: true,
            Key.voicePrompts: false,
            Key.ignoreSilentMode: true,
            Key.showOnLockScreen: true,
            Key.keepScreenOn: true,
            Key.showWeekOnWorkouts: true,
        ])
        weightUnit = defaults.string(forKey: Key.weightUnit).flatMap(WeightUnit.init) ?? .kg
        defaultRestSeconds = defaults.integer(forKey: Key.defaultRestSeconds)
        autoStartRest = defaults.bool(forKey: Key.autoStartRest)
        // A set that no longer exists falls back to the default rather than to Off.
        let storedSet = defaults.string(forKey: Key.soundSet)
        soundSet = storedSet == Self.off ? nil : storedSet.flatMap(SoundSet.init) ?? .glass
        vibration = defaults.bool(forKey: Key.vibration)
        voicePrompts = defaults.bool(forKey: Key.voicePrompts)
        ignoreSilentMode = defaults.bool(forKey: Key.ignoreSilentMode)
        showOnLockScreen = defaults.bool(forKey: Key.showOnLockScreen)
        keepScreenOn = defaults.bool(forKey: Key.keepScreenOn)
        theme = defaults.string(forKey: Key.theme).flatMap(Theme.init) ?? .system
        showWeekOnWorkouts = defaults.bool(forKey: Key.showWeekOnWorkouts)
        if let cloud { startCloudSync(cloud) }
    }

    private func store(_ value: Any?, forKey key: String) {
        defaults.set(value, forKey: key)
        // A value that just came from iCloud is not sent back.
        if !applyingCloud { cloud?.set(value, forKey: key) }
    }

    private func startCloudSync(_ cloud: NSUbiquitousKeyValueStore) {
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main
        ) { [weak self] note in
            let keys = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? Key.all
            MainActor.assumeIsolated { self?.applyCloud(keys) }
        }
        cloud.synchronize()
        // First launch with sync: settings already in iCloud win; otherwise this device's go up.
        if Key.all.contains(where: { cloud.object(forKey: $0) != nil }) {
            applyCloud(Key.all)
        } else {
            for key in Key.all { cloud.set(defaults.object(forKey: key), forKey: key) }
        }
    }

    private func applyCloud(_ keys: [String]) {
        guard let cloud else { return }
        applyingCloud = true
        defer { applyingCloud = false }
        for key in keys {
            let value = cloud.object(forKey: key)
            switch key {
            case Key.weightUnit: if let v = (value as? String).flatMap(WeightUnit.init) { weightUnit = v }
            case Key.defaultRestSeconds: if let v = (value as? NSNumber)?.intValue { defaultRestSeconds = v }
            case Key.autoStartRest: if let v = value as? Bool { autoStartRest = v }
            case Key.soundSet:
                if let v = value as? String { soundSet = v == Self.off ? nil : SoundSet(rawValue: v) ?? .glass }
            case Key.vibration: if let v = value as? Bool { vibration = v }
            case Key.voicePrompts: if let v = value as? Bool { voicePrompts = v }
            case Key.ignoreSilentMode: if let v = value as? Bool { ignoreSilentMode = v }
            case Key.showOnLockScreen: if let v = value as? Bool { showOnLockScreen = v }
            case Key.keepScreenOn: if let v = value as? Bool { keepScreenOn = v }
            case Key.theme: if let v = (value as? String).flatMap(Theme.init) { theme = v }
            case Key.showWeekOnWorkouts: if let v = value as? Bool { showWeekOnWorkouts = v }
            default: break
            }
        }
    }

    private static let off = "off"

    private enum Key {
        static let weightUnit = "weightUnit"
        static let defaultRestSeconds = "defaultRestSeconds"
        static let autoStartRest = "autoStartRest"
        static let soundSet = "soundSet"
        static let vibration = "vibration"
        static let voicePrompts = "voicePrompts"
        static let ignoreSilentMode = "ignoreSilentMode"
        static let showOnLockScreen = "showOnLockScreen"
        static let keepScreenOn = "keepScreenOn"
        static let theme = "theme"
        static let showWeekOnWorkouts = "showWeekOnWorkouts"

        static let all = [weightUnit, defaultRestSeconds, autoStartRest, soundSet, vibration, voicePrompts,
                          ignoreSilentMode, showOnLockScreen, keepScreenOn, theme, showWeekOnWorkouts]
    }
}

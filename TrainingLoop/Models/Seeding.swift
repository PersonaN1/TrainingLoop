import Foundation
import SwiftData
import TrainingLoopCore

/// Target muscles and sides (SPEC D9, D23) for exercises stored before they existed, once: a built-in
/// exercise takes the catalog's, a custom one its old muscle-sized groups (quads, biceps…), primary
/// and secondary. Later the user's choice stays, even an empty one.
enum MuscleMigration {
    private static let key = "musclesMigrated.1"

    @MainActor
    static func runOnce(_ context: ModelContext, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: key) else { return }
        let exercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        for exercise in exercises where exercise.musclesRaw.isEmpty {
            if let builtin = exercise.builtin {
                exercise.muscles = builtin.muscles
                exercise.bySide = builtin.bySide
            } else {
                exercise.muscles = ([exercise.primaryGroupRaw] + exercise.secondaryGroupsRaw).compactMap(Muscle.init(rawValue:))
            }
        }
        if context.hasChanges { context.saveOrReport() }
        defaults.set(true, forKey: key)
    }
}

/// Both sides (SPEC D23), once: built-in exercises take the catalog's flag, and the sets already in History
/// of every exercise done with both sides count for both, so volume and its records don't jump.
enum BothSidesMigration {
    private static let key = "bothSidesMigrated.1"

    @MainActor
    static func runOnce(_ context: ModelContext, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: key) else { return }
        let exercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        for exercise in exercises {
            if let builtin = exercise.builtin, exercise.bySide != builtin.bySide { exercise.bySide = builtin.bySide }
        }
        var changed: Set<UUID> = []
        var workouts: [PersistentIdentifier: Workout] = [:]
        for exercise in exercises where exercise.bySide {
            let id = exercise.id
            let sets = (try? context.fetch(FetchDescriptor<WorkoutSet>(predicate: #Predicate {
                $0.exerciseID == id && !$0.bySide
            }))) ?? []
            for set in sets {
                set.bySide = true
                changed.insert(id)
                if let workout = set.entry?.workout { workouts[workout.persistentModelID] = workout }
            }
        }
        workouts.values.forEach { $0.updateTotals() }
        if context.hasChanges { context.saveOrReport() }
        defaults.set(true, forKey: key)
        RecordRecount.start(changed, context: context)
    }
}

/// Creates the example templates once, on first launch (SPEC D18).
enum ExampleSeeder {
    /// Also tells an update from 1.0 apart from a new install (`TipsSetup.classifyInstall`).
    static let key = "didSeedExamples"

    @MainActor
    static func seedIfNeeded(_ context: ModelContext, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: key) else { return }
        for (index, example) in ExampleTemplates.all(DefaultNames.examples).enumerated() {
            let template = Template(name: example.name, definition: example.definition, sortIndex: index)
            template.exampleKey = example.key
            context.insert(template)
        }
        context.saveOrReport()
        defaults.set(true, forKey: key)
    }
}

/// Example templates created before they had a key get it, once (TECH T13): those still as they were
/// created, under a default name in any language. An edited one stays the user's own.
enum ExampleKeyMigration {
    private static let key = "exampleKeysAdded.1"

    @MainActor
    static func runOnce(_ context: ModelContext, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: key) else { return }
        let templates = (try? context.fetch(FetchDescriptor<Template>(predicate: #Predicate { $0.exampleKey == nil }))) ?? []
        for template in templates {
            template.exampleKey = ExampleTemplates.all(DefaultNames.examples).first { example in
                DefaultNames.isDefault(template.name, of: example.key)
                    && example.definition.hasSameContent(as: template.definition)
            }?.key
        }
        if context.hasChanges { context.saveOrReport() }
        defaults.set(true, forKey: key)
    }
}

/// Example template names follow the interface language: after switching to Russian, "Full Body"
/// reads "Фулбади". A name the user typed is left alone unless it equals a default name.
/// Runs only when this device's language changes: two devices in different languages would otherwise
/// rename the synced examples back and forth (TECH T13).
enum DefaultNames {
    private static let languageKey = "defaultNamesLanguage"

    @MainActor
    static func relocalizeIfLanguageChanged(_ context: ModelContext) {
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        guard UserDefaults.standard.string(forKey: languageKey) != language else { return }
        relocalize(context)
        UserDefaults.standard.set(language, forKey: languageKey)
    }

    static var examples: ExampleTemplates.Names {
        ExampleTemplates.Names(
            fullBody: String(localized: "Full Body"),
            legsAndPullUps: String(localized: "Legs + Pull-ups"),
            homeNoEquipment: String(localized: "Home, No Equipment")
        )
    }

    /// `ExampleTemplates` key → the English default name.
    private static let names = ["fullBody": "Full Body", "legsAndPullUps": "Legs + Pull-ups",
                                "homeNoEquipment": "Home, No Equipment"]

    /// Whether `name` is the default name of the example with this key, in any bundled language.
    static func isDefault(_ name: String, of exampleKey: String) -> Bool {
        guard let english = names[exampleKey] else { return false }
        let current = Bundle.main.localizedString(forKey: english, value: english, table: nil)
        return translations().contains { $0.key == name && $0.value == current }
    }

    @MainActor
    static func relocalize(_ context: ModelContext) {
        let names = translations()
        guard let templates = try? context.fetch(FetchDescriptor<Template>()) else { return }
        for template in templates {
            if let name = names[template.name], name != template.name { template.name = name }
        }
        if context.hasChanges { context.saveOrReport() }
    }

    /// The default name in every bundled language → the same name in the current language.
    private static func translations() -> [String: String] {
        let bundles = Bundle.main.localizations.compactMap { language in
            Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:))
        }
        var result: [String: String] = [:]
        for key in names.values {
            let current = Bundle.main.localizedString(forKey: key, value: key, table: nil)
            result[key] = current
            for bundle in bundles {
                result[bundle.localizedString(forKey: key, value: key, table: nil)] = current
            }
        }
        return result
    }
}

import CoreData
import Foundation
import SwiftData
import TrainingLoopCore

/// Cleanup after iCloud brings in rows from other devices (TECH T13). Runs at launch, when the app
/// becomes active and after every import: merges copies (`Deduplication`), removes examples the user
/// deleted on any device; after an import also counts records again, since a workout from another
/// device can change the records of the workouts after it.
@MainActor
enum SyncMaintenance {
    static func run(_ context: ModelContext, afterImport: Bool = false) {
        ExampleDeletions.scanOnce(context)
        Deduplication.run(context)
        removeDeletedExamples(context)
        if context.hasChanges { context.saveOrReport() }
        if afterImport { recountRecords(context) }
    }

    /// Untouched copies of a deleted example go; a copy someone edited stays: it is the user's own now.
    private static func removeDeletedExamples(_ context: ModelContext) {
        let deleted = ExampleDeletions.keys
        guard !deleted.isEmpty else { return }
        let templates = (try? context.fetch(FetchDescriptor<Template>(predicate: #Predicate { $0.exampleKey != nil }))) ?? []
        let examples = ExampleTemplates.all(DefaultNames.examples)
        for template in templates {
            guard let key = template.exampleKey, deleted.contains(key),
                  DefaultNames.isDefault(template.name, of: key),
                  examples.first(where: { $0.key == key })?.definition.hasSameContent(as: template.definition) == true
            else { continue }
            context.delete(template)
        }
    }

    /// In the background; only the counts that changed are written.
    private static func recountRecords(_ context: ModelContext) {
        let exercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        RecordRecount.start(exercises.map(\.id), context: context)
    }
}

/// Listens for iCloud imports and runs `SyncMaintenance` once they settle.
@MainActor
final class SyncObserver {
    private let container: ModelContainer
    private var pending: Task<Void, Never>?
    private var imported = false
    private var tokens: [any NSObjectProtocol] = []

    init(container: ModelContainer) {
        self.container = container
        let center = NotificationCenter.default
        tokens.append(center.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification,
                                         object: nil, queue: .main) { [weak self] note in
            let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                as? NSPersistentCloudKitContainer.Event
            let finishedImport = event?.type == .import && event?.endDate != nil && event?.succeeded == true
            MainActor.assumeIsolated { self?.schedule(afterImport: finishedImport) }
        })
        // The key-value store brings deleted examples (`ExampleDeletions`).
        for name in [Notification.Name.NSPersistentStoreRemoteChange,
                     NSUbiquitousKeyValueStore.didChangeExternallyNotification] {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.schedule() }
            })
        }
    }

    /// Imports come in bursts; wait for a quiet moment.
    func schedule(afterImport: Bool = false) {
        imported = imported || afterImport
        pending?.cancel()
        pending = Task { [weak self, container] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, let self else { return }
            let afterImport = imported
            imported = false
            SyncMaintenance.run(container.mainContext, afterImport: afterImport)
        }
    }
}

/// Example templates the user deleted, by `exampleKey`, kept in the iCloud key-value store so that
/// every device of the account knows them (SPEC D14). Only grows: deleting is a one-way choice.
@MainActor
enum ExampleDeletions {
    private static let cloudKey = "deletedExamples"
    private static let scannedKey = "deletedExamplesScanned.1"
    /// Set at launch before seeding: this device already had examples from an earlier version.
    static var hadExamplesBefore = false

    static var keys: Set<String> {
        Set(NSUbiquitousKeyValueStore.default.array(forKey: cloudKey) as? [String] ?? [])
    }

    /// Call before deleting a model; only example templates are noted.
    static func noteDeleted(_ model: any PersistentModel) {
        guard let key = (model as? Template)?.exampleKey else { return }
        add([key])
    }

    /// Once per device: examples a 1.0–1.1 user already deleted (or edited) are missing from the store.
    static func scanOnce(_ context: ModelContext) {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: scannedKey) else { return }
        defaults.set(true, forKey: scannedKey)
        guard hadExamplesBefore,
              let templates = try? context.fetch(FetchDescriptor<Template>()) else { return }
        let present = Set(templates.compactMap(\.exampleKey))
        let missing = Set(ExampleTemplates.all(DefaultNames.examples).map(\.key)).subtracting(present)
        if !missing.isEmpty { add(missing) }
    }

    private static func add(_ new: Set<String>) {
        NSUbiquitousKeyValueStore.default.set(keys.union(new).sorted(), forKey: cloudKey)
    }
}

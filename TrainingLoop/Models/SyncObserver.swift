import CoreData
import Foundation
import SwiftData

/// Listens for iCloud imports and runs the app's cleanup once they settle: `SyncMaintenance` in TrainingLoop,
/// `CoachMaintenance` in Coach.
@MainActor
final class SyncObserver {
    private let container: ModelContainer
    private var pending: Task<Void, Never>?
    private var imported = false
    private var tokens: [any NSObjectProtocol] = []
    private let maintain: @MainActor (ModelContext, _ afterImport: Bool) -> Void

    init(container: ModelContainer, maintain: @escaping @MainActor (ModelContext, _ afterImport: Bool) -> Void) {
        self.container = container
        self.maintain = maintain
        let center = NotificationCenter.default
        tokens.append(center.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification,
                                         object: nil, queue: .main) { [weak self] note in
            let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                as? NSPersistentCloudKitContainer.Event
            let finishedImport = event?.type == .import && event?.endDate != nil && event?.succeeded == true
            MainActor.assumeIsolated { self?.schedule(afterImport: finishedImport) }
        })
        // TrainingLoop: the key-value store brings deleted examples (`ExampleDeletions`).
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
            maintain(container.mainContext, afterImport)
        }
    }
}

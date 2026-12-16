import SwiftData
import SwiftUI

@main
struct CoachApp: App {
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            CoachRootView()
                .environment(CoachModel.settings)
                .environment(CoachModel.signature)
                .preferredColorScheme(CoachModel.settings.theme.colorScheme)
        }
        .modelContainer(CoachModel.container)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { CoachModel.syncObserver?.schedule() }
        }
    }
}

/// App-wide objects, created once: SwiftUI may build the App more than once.
@MainActor
enum CoachModel {
    /// Coach's own iCloud container, apart from TrainingLoop's (PLAN, decision 30).
    static let cloudContainerID = "iCloud.io.github.personan1.trainingloop.coach"

    static let container: ModelContainer = {
        let container = openStore()
        // The catalog's built-in exercises, as in TrainingLoop: missing ones are added on every launch.
        BuiltinSeeder.addMissing(container.mainContext)
        CoachMaintenance.run(container.mainContext)
        #if DEBUG
        SampleCoach.insertIfRequested(container.mainContext, signature: signature)
        #endif
        return container
    }()

    /// Merges what iCloud brings from the coach's other devices; none under tests.
    static let syncObserver: SyncObserver? = isTesting
        ? nil : SyncObserver(container: container) { context, _ in CoachMaintenance.run(context) }

    /// TrainingLoop's settings type: Coach uses its units and theme (DESIGN V6), and the template editor reads it
    /// later. Synced through Coach's own iCloud key-value store; not in tests.
    static let settings = AppSettings(cloud: isTesting ? nil : .default)
    static let signature = CoachSignature(cloud: isTesting ? nil : .default)

    private static var isTesting: Bool {
        #if DEBUG
        CoachTestLaunch.isTesting
        #else
        false
        #endif
    }

    /// Synced with the coach's private iCloud database. Without iCloud (signed out, unsigned build)
    /// SwiftData keeps working locally; if the CloudKit store can't open at all, open it locally.
    private static func openStore() -> ModelContainer {
        let schema = Schema(versionedSchema: CoachSchemaV1.self)
        func open(_ configuration: ModelConfiguration) throws -> ModelContainer {
            try ModelContainer(for: schema, migrationPlan: CoachMigrationPlan.self, configurations: configuration)
        }
        #if DEBUG
        if CoachTestLaunch.isTesting {
            do { return try open(ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)) } catch {
                fatalError("Can't open the test store: \(error)")
            }
        }
        #endif
        do {
            return try open(ModelConfiguration(schema: schema, cloudKitDatabase: .private(cloudContainerID)))
        } catch {
            Persistence.logger.error("iCloud store unavailable, opening locally: \(String(describing: error), privacy: .public)")
        }
        do {
            return try open(ModelConfiguration(schema: schema, cloudKitDatabase: .none))
        } catch {
            fatalError("Can't open the store: \(error)")
        }
    }
}

#if DEBUG
/// Debug builds only: hosted unit tests keep off the simulator's real store.
enum CoachTestLaunch {
    static let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
}
#endif

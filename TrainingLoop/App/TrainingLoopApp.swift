import SwiftData
import SwiftUI
import TipKit

@main
struct TrainingLoopApp: App {
    @State private var settings = AppModel.settings
    @State private var workouts = AppModel.workouts
    @Environment(\.scenePhase) private var scenePhase

    init() {
        TipsSetup.configure()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .environment(workouts)
                .preferredColorScheme(settings.theme.colorScheme)
        }
        .modelContainer(AppModel.container)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { AppModel.syncObserver?.schedule() }
        }
    }
}

/// App-wide objects, created once: SwiftUI may build the App more than once, and an App Intent
/// may run before the App is built at all.
@MainActor
enum AppModel {
    static let settings = AppSettings(cloud: storeConfigurations.isEmpty ? .default : nil)
    static let workouts = WorkoutController(settings: settings, context: container.mainContext, fileURL: workoutFileURL)

    private static var workoutFileURL: URL {
        #if DEBUG
        if TestLaunch.isTesting { return TestLaunch.workoutFileURL }
        #endif
        return WorkoutController.defaultFileURL
    }

    /// iCloud container of the private database (TECH T13).
    static let cloudContainerID = "iCloud.io.github.personan1.trainingloop"

    static let container: ModelContainer = {
        let container = openStore()
        // Built-in exercises first: the example templates refer to them.
        BuiltinSeeder.addMissing(container.mainContext)
        MuscleMigration.runOnce(container.mainContext)
        BothSidesMigration.runOnce(container.mainContext)
        TipsSetup.classifyInstall()
        ExampleDeletions.hadExamplesBefore = UserDefaults.standard.bool(forKey: ExampleSeeder.key)
        ExampleSeeder.seedIfNeeded(container.mainContext)
        ExampleKeyMigration.runOnce(container.mainContext)
        SyncMaintenance.run(container.mainContext)
        DefaultNames.relocalizeIfLanguageChanged(container.mainContext)
        RecordCounts.countOnce(container.mainContext)
        #if DEBUG
        SampleHistory.insertIfRequested(container.mainContext)
        SampleSchedule.insertIfRequested(container.mainContext)
        #endif
        return container
    }()

    /// Runs maintenance after iCloud imports; none under tests.
    static let syncObserver: SyncObserver? = storeConfigurations.isEmpty ? SyncObserver(container: container) { SyncMaintenance.run($0, afterImport: $1) } : nil

    /// Synced with the user's private iCloud database. Without iCloud (signed out, unsigned build)
    /// SwiftData keeps working locally; if the CloudKit store can't open at all, open it locally.
    private static func openStore() -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        func open(_ configurations: [ModelConfiguration]) throws -> ModelContainer {
            try ModelContainer(for: schema, migrationPlan: TrainingLoopMigrationPlan.self, configurations: configurations)
        }
        if !storeConfigurations.isEmpty {
            do { return try open(storeConfigurations) } catch { fatalError("Can't open the test store: \(error)") }
        }
        do {
            return try open([ModelConfiguration(schema: schema, cloudKitDatabase: .private(cloudContainerID))])
        } catch {
            Persistence.logger.error("iCloud store unavailable, opening locally: \(String(describing: error), privacy: .public)")
        }
        do {
            return try open([ModelConfiguration(schema: schema, cloudKitDatabase: .none)])
        } catch {
            fatalError("Can't open the store: \(error)")
        }
    }

    /// Empty is the default store.
    private static var storeConfigurations: [ModelConfiguration] {
        #if DEBUG
        if TestLaunch.isTesting { return [ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)] }
        #endif
        return []
    }
}

#if DEBUG
/// Debug builds only: under tests the app keeps off the simulator's real store and workout in progress.
/// UI tests launch it with `-UITesting YES` (and settings as launch arguments); unit tests are hosted
/// by it and make stores of their own.
enum TestLaunch {
    static let isTesting = UserDefaults.standard.bool(forKey: "UITesting")
        || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    /// Removed at launch, so every run starts without a workout.
    static let workoutFileURL: URL = {
        let url = URL.temporaryDirectory.appending(path: "test-active-workout.json")
        try? FileManager.default.removeItem(at: url)
        return url
    }()
}
#endif

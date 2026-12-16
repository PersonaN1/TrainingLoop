import Foundation
import Observation

/// How clients see the coach's shipments (PLAN, decision 38; DESIGN V6): the Coach name and the Coach ID `ci`
/// (SHIPMENT-FORMAT, `ci`). Kept in UserDefaults and mirrored to the iCloud key-value store, like `AppSettings`,
/// so every device of the coach signs shipments the same way.
@MainActor
@Observable
final class CoachSignature {
    /// Trimmed; empty until the coach gives it — on the first shipment's screen (DESIGN V4) or in Settings.
    private(set) var name: String
    /// Created once, on the first shipment (`ensureCoachID()`), not at launch: on a new device iCloud may not have
    /// delivered the existing ID yet, and a second ID would make clients receive the same templates as new ones.
    private(set) var coachID: UUID?

    private let defaults: UserDefaults
    /// `nil` in tests and previews. Without iCloud the store simply keeps nothing.
    private let cloud: NSUbiquitousKeyValueStore?

    init(defaults: UserDefaults = .standard, cloud: NSUbiquitousKeyValueStore? = nil) {
        self.defaults = defaults
        self.cloud = cloud
        name = defaults.string(forKey: Key.name) ?? ""
        coachID = defaults.string(forKey: Key.coachID).flatMap(UUID.init(uuidString:))
        if let cloud { startCloudSync(cloud) }
    }

    var hasName: Bool { !name.isEmpty }

    /// The name goes into every shipment link, whose budget is 1000 characters (PLAN, decision 28).
    static let maxNameLength = 50

    /// Spaces around the name are dropped, and it is cut to `maxNameLength`; an empty name means "not set".
    func rename(_ newName: String) {
        let trimmed = String(newName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxNameLength))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != name else { return }
        name = trimmed
        store(trimmed, forKey: Key.name)
    }

    /// The Coach ID for a shipment: the one this coach already has (here or in iCloud), or a new one.
    func ensureCoachID() -> UUID {
        if let coachID { return coachID }
        if let fromCloud = cloud?.string(forKey: Key.coachID).flatMap(UUID.init(uuidString:)) {
            coachID = fromCloud
            defaults.set(fromCloud.uuidString, forKey: Key.coachID)
            return fromCloud
        }
        let created = UUID()
        coachID = created
        store(created.uuidString, forKey: Key.coachID)
        return created
    }

    private func store(_ value: String, forKey key: String) {
        defaults.set(value, forKey: key)
        cloud?.set(value, forKey: key)
    }

    private func startCloudSync(_ cloud: NSUbiquitousKeyValueStore) {
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main
        ) { [weak self] note in
            let keys = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? Key.all
            MainActor.assumeIsolated { self?.applyCloud(keys) }
        }
        cloud.synchronize()
        // What iCloud already has wins; what only this device has goes up.
        for key in Key.all {
            if cloud.object(forKey: key) != nil {
                applyCloud([key])
            } else if let local = defaults.string(forKey: key) {
                cloud.set(local, forKey: key)
            }
        }
    }

    private func applyCloud(_ keys: [String]) {
        guard let cloud else { return }
        for key in keys {
            guard let value = cloud.string(forKey: key) else { continue }
            switch key {
            case Key.name:
                name = value
                defaults.set(value, forKey: key)
            case Key.coachID:
                // Two devices that both created an ID before syncing end up with the one iCloud kept.
                guard let id = UUID(uuidString: value) else { continue }
                coachID = id
                defaults.set(value, forKey: key)
            default: break
            }
        }
    }

    private enum Key {
        static let name = "coachName"
        static let coachID = "coachID"
        static let all = [name, coachID]
    }
}

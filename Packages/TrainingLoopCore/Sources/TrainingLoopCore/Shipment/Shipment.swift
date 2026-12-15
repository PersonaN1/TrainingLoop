import CryptoKit
import Foundation

/// What a coach sends a trainee in one link (coach app, TECH T14): templates and, optionally, sessions with
/// them, signed with the coach's name. Plain values, no SwiftData: the coach app and the web page read the same.
/// Coded as JSON with short keys; empty and optional fields are left out. Values of shipped versions never
/// change meaning: a new field is optional, so an older reader skips it.
public struct Shipment: Hashable, Sendable {
    public var coachName: String
    /// The coach's own ID, made once by the coach app and kept in their iCloud: two coaches with one name stay
    /// apart, and a renamed coach stays the same. Optional: links made before it have only the name.
    public var coachID: UUID?
    /// The coach's note to this shipment; doesn't go into the templates.
    public var comment: String?
    /// The coach's own exercises the templates use; a template refers to one by its index here.
    public var customExercises: [CustomExercise]
    public var templates: [Template]
    public var sessions: [Session]

    public init(coachName: String, coachID: UUID? = nil, comment: String? = nil, customExercises: [CustomExercise] = [],
                templates: [Template] = [], sessions: [Session] = []) {
        self.coachName = coachName
        self.coachID = coachID
        self.comment = comment
        self.customExercises = customExercises
        self.templates = templates
        self.sessions = sessions
    }

    public struct Template: Hashable, Sendable, Identifiable {
        /// The coach's `Template.id`: a second shipment of the same template updates it.
        public var id: UUID
        public var name: String
        public var items: [Item]
        /// Note to the whole template; reserved, TrainingLoop has no such field yet.
        public var note: String?

        public init(id: UUID, name: String, items: [Item], note: String? = nil) {
            self.id = id
            self.name = name
            self.items = items
            self.note = note
        }

        /// Every exercise in order, superset members included.
        public var exercises: [Exercise] {
            items.flatMap { item -> [Exercise] in
                switch item {
                case .exercise(let exercise): [exercise]
                case .superset(let superset): superset.exercises
                }
            }
        }
    }

    /// A top-level element: one exercise or a superset, like `TemplateItem`.
    public enum Item: Hashable, Sendable {
        case exercise(Exercise)
        case superset(Superset)
    }

    /// An exercise of a template with its planned sets; element IDs aren't sent, the receiver makes new ones.
    public struct Exercise: Hashable, Sendable {
        public var ref: ExerciseRef
        public var sets: [PlannedSet]
        public var restSeconds: Int
        /// Template exercise note (coach-research PLAN, decision 10); reserved until TrainingLoop has it.
        public var note: String?

        public init(ref: ExerciseRef, sets: [PlannedSet], restSeconds: Int, note: String? = nil) {
            self.ref = ref
            self.sets = sets
            self.restSeconds = restSeconds
            self.note = note
        }
    }

    public struct Superset: Hashable, Sendable {
        public var exercises: [Exercise]
        public var restWithinSeconds: Int
        public var restAfterSeconds: Int

        public init(exercises: [Exercise], restWithinSeconds: Int, restAfterSeconds: Int) {
            self.exercises = exercises
            self.restWithinSeconds = restWithinSeconds
            self.restAfterSeconds = restAfterSeconds
        }
    }

    public enum ExerciseRef: Hashable, Sendable {
        /// `BuiltinExercise.number`.
        case builtin(Int)
        /// Index in `customExercises`.
        case custom(Int)
    }

    /// The coach's own exercise, described in full: the receiver finds or creates it by name (coach-research
    /// PLAN, decision 5). Its ID isn't sent.
    public struct CustomExercise: Hashable, Sendable {
        public var name: String
        public var measure: Measure
        public var weighted: Bool
        public var primaryGroup: MuscleGroup
        public var muscles: [Muscle]
        public var equipment: Equipment
        public var bySide: Bool

        public init(name: String, measure: Measure, weighted: Bool, primaryGroup: MuscleGroup, muscles: [Muscle] = [],
                    equipment: Equipment, bySide: Bool = false) {
            self.name = name
            self.measure = measure
            self.weighted = weighted
            self.primaryGroup = primaryGroup
            self.muscles = muscles
            self.equipment = equipment
            self.bySide = bySide
        }
    }

    /// A session the trainee does on their own (SPEC D26).
    public struct Session: Hashable, Sendable, Identifiable {
        /// The coach's session ID: a second shipment updates the session.
        public var id: UUID
        public var day: CalendarDay
        public var minuteOfDay: Int?
        /// One of this shipment's templates; nil for a session without a template.
        public var templateID: UUID?
        /// Name of a session without a template.
        public var name: String?

        public init(id: UUID, day: CalendarDay, minuteOfDay: Int? = nil, templateID: UUID? = nil, name: String? = nil) {
            self.id = id
            self.day = day
            self.minuteOfDay = minuteOfDay
            self.templateID = templateID
            self.name = name
        }
    }
}

// MARK: - JSON with short keys (coach-research docs/SHIPMENT-FORMAT.md)

extension Shipment: Codable {
    private enum Keys: String, CodingKey {
        case coachName = "c", coachID = "ci", comment = "k", customExercises = "x", templates = "t", sessions = "s"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        coachName = try c.decode(String.self, forKey: .coachName)
        // Optional: one that doesn't read is left out rather than failing the shipment.
        coachID = (try? c.decodeIfPresent(String.self, forKey: .coachID)).flatMap { $0 }.flatMap(UUID.init(compact:))
        comment = try c.decodeIfPresent(String.self, forKey: .comment)
        customExercises = try c.decodeIfPresent([CustomExercise].self, forKey: .customExercises) ?? []
        templates = try c.decodeIfPresent([Template].self, forKey: .templates) ?? []
        sessions = try c.decodeIfPresent([Session].self, forKey: .sessions) ?? []
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(coachName, forKey: .coachName)
        try c.encodeIfPresent(coachID.map(CompactUUID.init), forKey: .coachID)
        try c.encodeIfPresent(comment.nonEmpty, forKey: .comment)
        if !customExercises.isEmpty { try c.encode(customExercises, forKey: .customExercises) }
        if !templates.isEmpty { try c.encode(templates, forKey: .templates) }
        if !sessions.isEmpty { try c.encode(sessions, forKey: .sessions) }
    }
}

extension Shipment.Template: Codable {
    private enum Keys: String, CodingKey {
        case id, name = "n", items = "i", note = "nt"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        id = try c.decode(WireID.self, forKey: .id).uuid
        name = try c.decode(String.self, forKey: .name)
        items = try c.decode([Shipment.Item].self, forKey: .items)
        note = try c.decodeIfPresent(String.self, forKey: .note)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(WireID(id), forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(items, forKey: .items)
        try c.encodeIfPresent(note.nonEmpty, forKey: .note)
    }
}

extension Shipment.Item: Codable {
    private enum Keys: String, CodingKey {
        case superset = "ss"
    }

    /// A superset has `ss`; anything else is an exercise.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        if c.contains(.superset) {
            self = .superset(try Shipment.Superset(from: decoder))
        } else {
            self = .exercise(try Shipment.Exercise(from: decoder))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .exercise(let exercise): try exercise.encode(to: encoder)
        case .superset(let superset): try superset.encode(to: encoder)
        }
    }
}

extension Shipment.Exercise: Codable {
    private enum Keys: String, CodingKey {
        case builtin = "b", custom = "x", sets = "st", restSeconds = "rs", note = "nt"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        switch (try c.decodeIfPresent(Int.self, forKey: .builtin), try c.decodeIfPresent(Int.self, forKey: .custom)) {
        case (let number?, nil): ref = .builtin(number)
        case (nil, let index?): ref = .custom(index)
        default:
            throw DecodingError.dataCorruptedError(forKey: .builtin, in: c, debugDescription: "Exactly one of b and x")
        }
        sets = try c.decode([WireSet].self, forKey: .sets).map(\.set)
        restSeconds = try c.decodeIfPresent(Int.self, forKey: .restSeconds) ?? 0
        note = try c.decodeIfPresent(String.self, forKey: .note)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        switch ref {
        case .builtin(let number): try c.encode(number, forKey: .builtin)
        case .custom(let index): try c.encode(index, forKey: .custom)
        }
        try c.encode(sets.map(WireSet.init), forKey: .sets)
        try c.encode(restSeconds, forKey: .restSeconds)
        try c.encodeIfPresent(note.nonEmpty, forKey: .note)
    }
}

extension Shipment.Superset: Codable {
    private enum Keys: String, CodingKey {
        case exercises = "ss", restWithinSeconds = "ri", restAfterSeconds = "ra"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        exercises = try c.decode([Shipment.Exercise].self, forKey: .exercises)
        restWithinSeconds = try c.decodeIfPresent(Int.self, forKey: .restWithinSeconds) ?? 0
        restAfterSeconds = try c.decodeIfPresent(Int.self, forKey: .restAfterSeconds) ?? 0
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(exercises, forKey: .exercises)
        try c.encode(restWithinSeconds, forKey: .restWithinSeconds)
        try c.encode(restAfterSeconds, forKey: .restAfterSeconds)
    }
}

extension Shipment.CustomExercise: Codable {
    private enum Keys: String, CodingKey {
        case name = "n", measure = "m", weighted = "w", primaryGroup = "g", muscles = "mu", equipment = "e"
        case bySide = "sd"
    }

    /// A group, muscle or equipment of a newer version reads as the nearest one this version knows; an unknown
    /// measure can't be recorded, so it fails the whole shipment (`ShipmentError.newerVersion`).
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        name = try c.decode(String.self, forKey: .name)
        let measureRaw = try c.decode(String.self, forKey: .measure)
        guard let measure = Measure(rawValue: measureRaw) else { throw ShipmentError.newerVersion }
        self.measure = measure
        weighted = try c.decodeIfPresent(Bool.self, forKey: .weighted) ?? false
        primaryGroup = MuscleGroup(storedRawValue: try c.decodeIfPresent(String.self, forKey: .primaryGroup) ?? "")
            ?? .other
        muscles = (try c.decodeIfPresent([String].self, forKey: .muscles) ?? []).compactMap(Muscle.init(rawValue:))
        equipment = Equipment(storedRawValue: try c.decodeIfPresent(String.self, forKey: .equipment) ?? "") ?? .other
        bySide = try c.decodeIfPresent(Bool.self, forKey: .bySide) ?? false
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(name, forKey: .name)
        try c.encode(measure.rawValue, forKey: .measure)
        if weighted { try c.encode(true, forKey: .weighted) }
        try c.encode(primaryGroup.rawValue, forKey: .primaryGroup)
        if !muscles.isEmpty { try c.encode(muscles.map(\.rawValue), forKey: .muscles) }
        try c.encode(equipment.rawValue, forKey: .equipment)
        if bySide { try c.encode(true, forKey: .bySide) }
    }
}

extension Shipment.Session: Codable {
    private enum Keys: String, CodingKey {
        case id, day = "d", minuteOfDay = "m", templateID = "t", name = "n"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        id = try c.decode(WireID.self, forKey: .id).uuid
        day = CalendarDay(key: try c.decode(Int.self, forKey: .day))
        minuteOfDay = try c.decodeIfPresent(Int.self, forKey: .minuteOfDay)
        templateID = try c.decodeIfPresent(WireID.self, forKey: .templateID)?.uuid
        name = try c.decodeIfPresent(String.self, forKey: .name)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(WireID(id), forKey: .id)
        try c.encode(day.key, forKey: .day)
        try c.encodeIfPresent(minuteOfDay, forKey: .minuteOfDay)
        try c.encodeIfPresent(templateID.map(WireID.init), forKey: .templateID)
        try c.encodeIfPresent(name.nonEmpty, forKey: .name)
    }
}

/// A planned set with short keys: `r` reps, `s` seconds, `w` kilograms, `2` both sides, `R` the right side
/// when the sides differ (both sides implied).
private struct WireSet: Codable {
    var set: PlannedSet

    init(_ set: PlannedSet) { self.set = set }

    private enum Keys: String, CodingKey {
        case reps = "r", seconds = "s", weight = "w", bothSides = "2", right = "R"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let right = try c.decodeIfPresent(WireSide.self, forKey: .right)?.side
        set = PlannedSet(reps: try c.decodeIfPresent(Int.self, forKey: .reps),
                         seconds: try c.decodeIfPresent(Int.self, forKey: .seconds),
                         weightKg: try c.decodeIfPresent(Double.self, forKey: .weight),
                         bothSides: (try c.decodeIfPresent(Int.self, forKey: .bothSides) ?? 0) != 0,
                         right: right)
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encodeIfPresent(set.reps, forKey: .reps)
        try c.encodeIfPresent(set.seconds, forKey: .seconds)
        try c.encodeIfPresent(set.weightKg.map(WireSide.rounded), forKey: .weight)
        if let right = set.right {
            try c.encode(WireSide(side: right), forKey: .right)
        } else if set.bothSides {
            try c.encode(1, forKey: .bothSides)
        }
    }
}

private struct WireSide: Codable {
    var side: PlannedSet.Side

    init(side: PlannedSet.Side) { self.side = side }

    private enum Keys: String, CodingKey {
        case reps = "r", seconds = "s", weight = "w"
    }

    /// Weight is stored in kilograms; a weight typed in pounds has a long tail that a link doesn't need.
    static func rounded(_ kg: Double) -> Double { (kg * 1000).rounded() / 1000 }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        side = PlannedSet.Side(reps: try c.decodeIfPresent(Int.self, forKey: .reps),
                               seconds: try c.decodeIfPresent(Int.self, forKey: .seconds),
                               weightKg: try c.decodeIfPresent(Double.self, forKey: .weight))
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encodeIfPresent(side.reps, forKey: .reps)
        try c.encodeIfPresent(side.seconds, forKey: .seconds)
        try c.encodeIfPresent(side.weightKg.map(Self.rounded), forKey: .weight)
    }
}

/// A UUID as 22 characters of base64url: 16 bytes, no padding (coach-research PLAN, decision 21).
struct CompactUUID: Codable {
    var uuid: UUID

    init(_ uuid: UUID) { self.uuid = uuid }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let uuid = UUID(compact: try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a compact UUID")
        }
        self.uuid = uuid
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(uuid.compact)
    }
}

/// A template or session ID as the link's format writes it (`ShipmentCodec.formatKey` in the coder's `userInfo`):
/// format 1 — the whole UUID, 22 characters; format 2 — its first 6 bytes, 8 characters, which the reader turns
/// back into a UUID under the coach's ID (`UUID.underCoach`). Read in format 2, `uuid` holds those 6 bytes and zeros
/// until `ShipmentCodec` puts it under the coach.
struct WireID: Codable {
    var uuid: UUID

    init(_ uuid: UUID) { self.uuid = uuid }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        let uuid = ShipmentCodec.format(of: decoder.userInfo) >= 2 ? UUID(short: text) : UUID(compact: text)
        guard let uuid else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not an ID of this format")
        }
        self.uuid = uuid
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(ShipmentCodec.format(of: encoder.userInfo) >= 2 ? uuid.short : uuid.compact)
    }
}

extension UUID {
    /// 22 characters of base64url.
    public var compact: String {
        Base64URL.encode(withUnsafeBytes(of: uuid) { Data($0) })
    }

    /// The first 6 bytes as 8 characters of base64url: a template or session ID in a format 2 link.
    var short: String {
        Base64URL.encode(withUnsafeBytes(of: uuid) { Data($0.prefix(6)) })
    }

    /// 6 bytes of a short ID, the rest zeros.
    init?(short: String) {
        guard short.count == 8, let data = Base64URL.decode(short), data.count == 6 else { return nil }
        let b = Array(data)
        self.init(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
    }

    /// The ID a trainee keeps for this coach's template or session sent in a format 2 link: a name-based UUID
    /// (RFC 9562, version 5) of the first 6 bytes under the coach's ID. The same short ID from the same coach always
    /// gives the same UUID, so a second shipment updates what the first one made; two coaches never share one.
    func underCoach(_ coachID: UUID) -> UUID {
        var input = withUnsafeBytes(of: coachID.uuid) { Data($0) }
        input.append(withUnsafeBytes(of: uuid) { Data($0.prefix(6)) })
        var b = Array(Insecure.SHA1.hash(data: input).prefix(16))
        b[6] = (b[6] & 0x0F) | 0x50
        b[8] = (b[8] & 0x3F) | 0x80
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                           b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    public init?(compact: String) {
        guard compact.count == 22, let data = Base64URL.decode(compact), data.count == 16 else { return nil }
        let b = Array(data)
        self.init(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                         b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }
}

enum Base64URL {
    static func encode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func isAlphabet(_ text: String) -> Bool {
        text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    static func decode(_ text: String) -> Data? {
        guard isAlphabet(text) else { return nil }
        var base64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        return Data(base64Encoded: base64)
    }
}

private extension Optional where Wrapped == String {
    /// Nil for an empty string, so it isn't written.
    var nonEmpty: String? {
        guard let self, !self.isEmpty else { return nil }
        return self
    }
}

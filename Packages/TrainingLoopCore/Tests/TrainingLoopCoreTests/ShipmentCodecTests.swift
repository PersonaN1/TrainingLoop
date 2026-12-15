import Foundation
import Testing
@testable import TrainingLoopCore

struct ShipmentCodecTests {
    // MARK: Shared links (tools/shipment_fixtures.py; the web page's decoder reads the same file)

    struct Fixture: Decodable, CustomTestStringConvertible {
        let name: String
        let payload: String
        let json: JSONValue?
        let error: String?
        /// The link's format, 1 when not given: how to read `json`.
        let version: UInt8?

        var testDescription: String { name }
    }

    /// Any JSON, kept to decode it as a `Shipment` on its own.
    struct JSONValue: Decodable {
        let data: Data

        init(from decoder: any Decoder) throws {
            data = try JSONEncoder().encode(try AnyJSON(from: decoder))
        }
    }

    static let fixtures: [Fixture] = {
        guard let url = Bundle.module.url(forResource: "shipments-v1", withExtension: "json", subdirectory: "Fixtures"),
              let data = try? Data(contentsOf: url),
              let fixtures = try? JSONDecoder().decode([Fixture].self, from: data) else { return [] }
        return fixtures
    }()

    @Test func fixturesLoad() {
        #expect(Self.fixtures.count >= 11)
    }

    @Test(arguments: fixtures)
    func readsSharedLink(_ fixture: Fixture) throws {
        if let error = fixture.error {
            #expect(throws: Self.error(named: error)) { try ShipmentCodec.shipment(fromPayload: fixture.payload) }
        } else {
            let json = try #require(fixture.json)
            let expected = try ShipmentCodec.shipment(fromJSON: json.data, format: fixture.version ?? 1)
            #expect(try ShipmentCodec.shipment(fromPayload: fixture.payload) == expected)
        }
    }

    static func error(named name: String) -> ShipmentError {
        switch name {
        case "newerVersion": .newerVersion
        case "damaged": .damaged
        case "tooLarge": .tooLarge
        default: .notAShipment
        }
    }

    @Test func fullFixtureMeansWhatItSays() throws {
        let fixture = try #require(Self.fixtures.first { $0.name == "full" })
        let shipment = try ShipmentCodec.shipment(fromPayload: fixture.payload)
        #expect(shipment.coachName == "Алексей Тренер")
        #expect(shipment.customExercises[0].measure == .repsAndTime)
        #expect(shipment.customExercises[1].bySide)
        #expect(shipment.customExercises[1].weighted)
        let legs = shipment.templates[0]
        #expect(legs.id == UUID(uuidString: "00010203-0405-0607-0809-0A0B0C0D0E0F"))
        #expect(legs.note == "Разминка 10 минут")
        #expect(legs.exercises.count == 4)
        #expect(legs.exercises[0].ref == .builtin(1))
        #expect(legs.exercises[0].note == "пауза внизу 1 с")
        #expect(legs.exercises[1].sets[0].bothSides && !legs.exercises[1].sets[0].isSplit)
        #expect(legs.exercises[1].sets[1].right == PlannedSet.Side(reps: 8, weightKg: 16))
        #expect(legs.exercises[2].sets[0].isRepsInTime)
        guard case .superset(let superset) = legs.items[2] else {
            Issue.record("The third item is a superset")
            return
        }
        #expect(superset.restWithinSeconds == 15 && superset.restAfterSeconds == 90)
        #expect(shipment.sessions[0].day == CalendarDay(year: 2026, month: 12, day: 8))
        #expect(shipment.sessions[0].minuteOfDay == 19 * 60)
        #expect(shipment.sessions[0].templateID == legs.id)
        #expect(shipment.sessions[1].templateID == nil && shipment.sessions[1].name == "Бег 5 км")
    }

    // MARK: Round trip

    static func sample() -> Shipment {
        let template = Shipment.Template(id: UUID(), name: "Ноги", items: [
            .exercise(.init(ref: .builtin(1), sets: [PlannedSet(reps: 5, weightKg: 100)], restSeconds: 180,
                            note: "пауза внизу")),
            .exercise(.init(ref: .custom(0), sets: [
                PlannedSet(reps: 10, weightKg: 16, bothSides: true),
                PlannedSet(reps: 10, weightKg: 16, right: .init(reps: 8, weightKg: 14)),
            ], restSeconds: 90)),
            .superset(.init(exercises: [
                .init(ref: .builtin(2), sets: [PlannedSet(reps: 20, seconds: 60)], restSeconds: 0),
                .init(ref: .builtin(3), sets: [PlannedSet(seconds: 45)], restSeconds: 0),
            ], restWithinSeconds: 15, restAfterSeconds: 90)),
        ])
        return Shipment(coachName: "Тренер", comment: "Неделя 3",
                        customExercises: [.init(name: "Выпады с гирей", measure: .reps, weighted: true,
                                                primaryGroup: .legs, muscles: [.quads, .glutes],
                                                equipment: .kettlebell, bySide: true)],
                        templates: [template],
                        sessions: [
                            .init(id: UUID(), day: CalendarDay(year: 2026, month: 12, day: 8), minuteOfDay: 600,
                                  templateID: template.id),
                            .init(id: UUID(), day: CalendarDay(year: 2026, month: 12, day: 9), name: "Бег"),
                        ])
    }

    @Test func roundTrip() throws {
        let shipment = Self.sample()
        let link = try ShipmentCodec.link(for: shipment)
        #expect(link.hasPrefix("https://personan1.github.io/TrainingLoop/s#"))
        #expect(try ShipmentCodec.shipment(from: try #require(URL(string: link))) == shipment)
    }

    /// Old links stay valid after a move to another domain.
    @Test func readsAnyHost() throws {
        let shipment = Self.sample()
        let url = try #require(URL(string: "https://trainingloop.example/s#" + ShipmentCodec.payload(for: shipment)))
        #expect(try ShipmentCodec.shipment(from: url) == shipment)
    }

    @Test func emptyOptionalsAreLeftOut() throws {
        let shipment = Shipment(coachName: "Т", comment: "", templates: [
            .init(id: UUID(), name: "А", items: [.exercise(.init(ref: .builtin(1), sets: [PlannedSet(reps: 5)],
                                                                 restSeconds: 60, note: ""))], note: ""),
        ])
        let json = String(decoding: try JSONEncoder().encode(shipment), as: UTF8.self)
        #expect(!json.contains("\"k\"") && !json.contains("\"nt\"") && !json.contains("\"x\"") && !json.contains("\"s\""))
        var expected = shipment
        expected.comment = nil
        expected.templates[0].note = nil
        expected.templates[0].items = [.exercise(.init(ref: .builtin(1), sets: [PlannedSet(reps: 5)], restSeconds: 60))]
        #expect(try ShipmentCodec.shipment(fromPayload: ShipmentCodec.payload(for: shipment)) == expected)
    }

    /// Pounds become kilograms with a long tail; the link keeps grams.
    @Test func weightIsRoundedToGrams() throws {
        let pounds135 = WeightUnit.lb.toKilograms(135)
        var shipment = Self.sample()
        shipment.templates[0].items = [.exercise(.init(ref: .builtin(1), sets: [PlannedSet(reps: 5, weightKg: pounds135)],
                                                        restSeconds: 60))]
        let read = try ShipmentCodec.shipment(fromPayload: ShipmentCodec.payload(for: shipment))
        let weight = try #require(read.templates[0].exercises[0].sets[0].weightKg)
        #expect(abs(weight - pounds135) < 0.0005)
        #expect(abs(WeightUnit.lb.fromKilograms(weight) - 135) < 0.01)
    }

    // MARK: Checks

    @Test func emptyShipmentIsDamaged() throws {
        let payload = try ShipmentCodec.payload(for: Shipment(coachName: "Т"))
        #expect(throws: ShipmentError.damaged) { try ShipmentCodec.shipment(fromPayload: payload) }
    }

    @Test func badDayOrTimeIsDamaged() throws {
        for session in [Shipment.Session(id: UUID(), day: CalendarDay(year: 2026, month: 2, day: 30), name: "Бег"),
                        Shipment.Session(id: UUID(), day: CalendarDay(year: 2026, month: 2, day: 3), minuteOfDay: 1440,
                                         name: "Бег"),
                        Shipment.Session(id: UUID(), day: CalendarDay(year: 2026, month: 2, day: 3))] {
            let payload = try ShipmentCodec.payload(for: Shipment(coachName: "Т", sessions: [session]))
            #expect(throws: ShipmentError.damaged) { try ShipmentCodec.shipment(fromPayload: payload) }
        }
    }

    @Test func longTextsAreCut() throws {
        var shipment = Self.sample()
        shipment.coachName = String(repeating: "я", count: 200)
        shipment.comment = String(repeating: "к", count: 3000)
        shipment.templates[0].name = String(repeating: "н", count: 100)
        let read = try ShipmentCodec.shipment(fromPayload: ShipmentCodec.payload(for: shipment))
        #expect(read.coachName.count == 60)
        #expect(read.comment?.count == 1000)
        #expect(read.templates[0].name.count == 60)
    }

    @Test func hugeJSONIsRefused() throws {
        let zeros = Data(count: ShipmentCodec.maxJSONBytes + 10)
        let payload = Base64URL.encode(Data([ShipmentCodec.version]) + (try ShipmentCodec.deflate(zeros)))
        #expect(throws: ShipmentError.tooLarge) { try ShipmentCodec.shipment(fromPayload: payload) }
    }

    @Test func linkWithoutFragmentIsNotAShipment() throws {
        let url = try #require(URL(string: "https://personan1.github.io/TrainingLoop/s/"))
        #expect(throws: ShipmentError.notAShipment) { try ShipmentCodec.shipment(from: url) }
    }

    // MARK: Size (coach-research PLAN: the link is 1000 characters at most, a week is green)

    static func week(templates count: Int = 3, exercises: Int = 5, weeks: Int = 1) -> Shipment {
        let notes = ["темп 3-1-1", "локти не разводить", nil, nil, "последний подход до отказа"]
        let templates = (0..<count).map { t in
            Shipment.Template(id: UUID(), name: "Тренировка \(t + 1)", items: (0..<exercises).map { e in
                .exercise(.init(ref: .builtin((t * exercises + e) % 126 + 1),
                                sets: (0..<4).map { s in PlannedSet(reps: 12 - s * 2, weightKg: Double(40 + s * 5)) },
                                restSeconds: 90, note: notes[(t + e) % notes.count]))
            })
        }
        let sessions = (0..<weeks).flatMap { w in
            templates.enumerated().map { i, template in
                Shipment.Session(id: UUID(), day: CalendarDay(year: 2027, month: 1, day: 4 + w * 7 + i * 2),
                                 minuteOfDay: 1140, templateID: template.id)
            }
        }
        return Shipment(coachName: "Алексей Тренер", coachID: UUID(), comment: "Неделя 3: добавляем вес в приседе",
                        templates: templates, sessions: sessions)
    }

    /// Three templates of five exercises and three sessions, with the coach's note: the green zone.
    @Test func usualWeekIsGreen() throws {
        let link = try ShipmentCodec.link(for: Self.week())
        #expect(ShipmentCodec.zone(of: link) == .green, "\(link.count) characters")
    }

    /// The same templates for a month: the sessions add little.
    @Test func monthOfUsualWeekFits() throws {
        let link = try ShipmentCodec.link(for: Self.week(weeks: 4))
        #expect(ShipmentCodec.zone(of: link) != .over, "\(link.count) characters")
    }

    @Test func zones() {
        let link = { (count: Int) in String(repeating: "a", count: count) }
        #expect(ShipmentCodec.zone(of: link(700)) == .green)
        #expect(ShipmentCodec.zone(of: link(701)) == .yellow)
        #expect(ShipmentCodec.zone(of: link(850)) == .yellow)
        #expect(ShipmentCodec.zone(of: link(851)) == .red)
        #expect(ShipmentCodec.zone(of: link(1000)) == .red)
        #expect(ShipmentCodec.zone(of: link(1001)) == .over)
        #expect(ShipmentCodec.fill(of: link(500)) == 0.5)
    }

    // MARK: Format 2: short IDs under the coach's ID

    @Test func linkWithCoachIsFormat2AndShorter() throws {
        let shipment = Self.week()
        var withoutCoach = shipment
        withoutCoach.coachID = nil
        let short = try ShipmentCodec.payload(for: shipment)
        let long = try ShipmentCodec.payload(for: withoutCoach)
        #expect(Base64URL.decode(short)?.first == 2)
        #expect(Base64URL.decode(long)?.first == 1)
        // Six IDs, each 14 characters shorter before compression.
        #expect(short.count <= long.count - 60, "\(short.count) vs \(long.count)")
    }

    /// The trainee keeps each ID under the coach's: the same template sent again comes with the same ID.
    @Test func format2RoundTrip() throws {
        var shipment = Self.sample()
        let coachID = UUID()
        shipment.coachID = coachID
        let read = try ShipmentCodec.shipment(fromPayload: ShipmentCodec.payload(for: shipment))
        var expected = shipment
        expected.templates[0].id = shipment.templates[0].id.underCoach(coachID)
        for i in expected.sessions.indices {
            expected.sessions[i].id = shipment.sessions[i].id.underCoach(coachID)
            expected.sessions[i].templateID = shipment.sessions[i].templateID?.underCoach(coachID)
        }
        #expect(read == expected)
        #expect(try ShipmentCodec.shipment(fromPayload: ShipmentCodec.payload(for: shipment)) == read)
        #expect(read.sessions[0].templateID == read.templates[0].id)
    }

    @Test func twoCoachesNeverShareAnID() throws {
        let template = UUID()
        #expect(template.underCoach(UUID()) != template.underCoach(UUID()))
    }

    /// Fixed value: the trainee's IDs must not change between versions (RFC 9562 version 5, checked in Python).
    @Test func underCoachIsStable() throws {
        let coach = try #require(UUID(uuidString: "40414243-4445-4647-4849-4A4B4C4D4E4F"))
        let template = try #require(UUID(uuidString: "00010203-0405-0607-0809-0A0B0C0D0E0F"))
        #expect(template.short == "AAECAwQF")
        #expect(template.underCoach(coach) == UUID(uuidString: "5723C12D-2168-5694-9BEC-FDDEB4226483"))
        #expect(UUID(short: "AAECAwQF")?.underCoach(coach) == template.underCoach(coach))
    }

    /// Two templates whose IDs start alike would read as one: such a link stays in format 1.
    @Test func clashingShortIDsKeepFormat1() throws {
        var shipment = Self.week(templates: 2)
        shipment.templates[1].id = try #require(UUID(uuidString: shipment.templates[0].id.uuidString.prefix(14) + "4FFF-BFFF-FFFFFFFFFFFF"))
        shipment.sessions[1].templateID = shipment.templates[1].id
        #expect(shipment.templates[0].id.short == shipment.templates[1].id.short)
        let payload = try ShipmentCodec.payload(for: shipment)
        #expect(Base64URL.decode(payload)?.first == 1)
        #expect(try ShipmentCodec.shipment(fromPayload: payload) == shipment)
    }

    /// The link behind the shared case "v2 packed by Swift": the web page reads what Apple's DEFLATE writes.
    @Test func swiftPacksFormat2() throws {
        var shipment = Self.sample()
        shipment.coachID = UUID(uuidString: "40414243-4445-4647-4849-4A4B4C4D4E4F")
        shipment.templates[0].id = try #require(UUID(uuidString: "00010203-0405-0607-0809-0A0B0C0D0E0F"))
        shipment.sessions[0].id = try #require(UUID(uuidString: "20212223-2425-2627-2829-2A2B2C2D2E2F"))
        shipment.sessions[0].templateID = shipment.templates[0].id
        shipment.sessions[1].id = try #require(UUID(uuidString: "30313233-3435-3637-3839-3A3B3C3D3E3F"))
        let payload = try ShipmentCodec.payload(for: shipment)
        print("SWIFT_MADE_V2 = \"\(payload)\"")
        #expect(Base64URL.decode(payload)?.first == 2)
        let fixture = try #require(Self.fixtures.first { $0.name == "v2 packed by Swift" })
        #expect(try ShipmentCodec.shipment(fromPayload: fixture.payload) == ShipmentCodec.shipment(fromPayload: payload))
    }

    // MARK: UUID

    @Test func compactUUID() throws {
        let uuid = try #require(UUID(uuidString: "00010203-0405-0607-0809-0A0B0C0D0E0F"))
        #expect(uuid.compact == "AAECAwQFBgcICQoLDA0ODw")
        #expect(UUID(compact: "AAECAwQFBgcICQoLDA0ODw") == uuid)
        for _ in 0..<100 {
            let id = UUID()
            #expect(id.compact.count == 22)
            #expect(UUID(compact: id.compact) == id)
        }
        #expect(UUID(compact: "short") == nil)
        #expect(UUID(compact: "AAECAwQFBgcICQoLDA0OD$") == nil)
    }
}

/// Decodes any JSON and encodes it back unchanged.
private enum AnyJSON: Codable {
    case null, bool(Bool), number(Double), string(String), array([AnyJSON]), object([String: AnyJSON])

    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([AnyJSON].self) { self = .array(v) }
        else { self = .object(try c.decode([String: AnyJSON].self)) }
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }
}

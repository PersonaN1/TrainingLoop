import Compression
import Foundation

/// Why a shipment link can't be read; each has its own message for the trainee (TECH T14).
public enum ShipmentError: Error, Hashable, Sendable {
    /// No shipment after `#`, or not base64url.
    case notAShipment
    /// Cut short or changed on the way (a messenger trimmed a long message), or written wrong.
    case damaged
    /// Made by a newer app: a higher format version, a built-in exercise or measure this version doesn't know.
    case newerVersion
    /// Unpacks to more than any real shipment does.
    case tooLarge
}

/// A shipment as a link: `https://personan1.github.io/TrainingLoop/s#` + base64url of [format version] + raw DEFLATE of the
/// JSON (TECH T14, docs/coach/SHIPMENT-FORMAT.md). The part after `#` never reaches a server.
///
/// Formats: 1 — template and session IDs are whole UUIDs (22 characters); 2 — the coach's ID `ci` is required and the
/// IDs are short (8 characters), turned back into UUIDs under it (`UUID.underCoach`). A link with the coach's ID is
/// written in format 2, one without it in format 1.
public enum ShipmentCodec {
    /// The newest format this version reads.
    public static let version: UInt8 = 2
    public static let linkPrefix = "https://personan1.github.io/TrainingLoop/s#"
    /// Characters a link may take (Coach PLAN): a longer one can't be sent; the coach splits the shipment.
    public static let linkBudget = 1000
    /// Up to here the link is green: a week of three templates of five exercises with the coach's note fits.
    public static let greenUpTo = 700
    /// Up to here yellow, then red until `linkBudget`.
    public static let yellowUpTo = 850
    /// Unpacked JSON larger than this is refused; a full week of templates is under 10 KB.
    static let maxJSONBytes = 256 * 1024
    /// The years a session's day may fall in; the receiver rejects a link with any other.
    public static let years = 2000...2100

    static let nameLimit = 60
    static let textLimit = 1000
    static let templateLimit = 100

    /// The format in a coder's `userInfo`: how `WireID` writes and reads IDs.
    static let formatKey = CodingUserInfoKey(rawValue: "shipmentFormat")!

    static func format(of userInfo: [CodingUserInfoKey: Any]) -> UInt8 {
        userInfo[formatKey] as? UInt8 ?? 1
    }

    // MARK: Encoding

    public static func link(for shipment: Shipment) throws -> String {
        linkPrefix + (try payload(for: shipment))
    }

    /// The part after `#`.
    public static func payload(for shipment: Shipment) throws -> String {
        let linkFormat = format(for: shipment)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.userInfo[formatKey] = linkFormat
        let json = try encoder.encode(shipment)
        return Base64URL.encode(Data([linkFormat]) + (try deflate(json)))
    }

    /// Format 2 needs the coach's ID and short IDs that stay apart; two random UUIDs sharing their first 6 bytes
    /// practically never happens, and then the link is simply longer.
    static func format(for shipment: Shipment) -> UInt8 {
        guard shipment.coachID != nil else { return 1 }
        let templates = Set(shipment.templates.map(\.id.short))
        let sessions = Set(shipment.sessions.map(\.id.short))
        return templates.count == shipment.templates.count && sessions.count == shipment.sessions.count ? 2 : 1
    }

    /// How full the link is, 0…1 and over: the bar on the coach's Send screen; over 1 can't be sent.
    public static func fill(of link: String) -> Double {
        Double(link.count) / Double(linkBudget)
    }

    /// The colour of the bar: green for a shipment of about a week, redder the larger it gets.
    public enum Zone: Sendable {
        case green, yellow, red
        /// Over `linkBudget`: can't be sent.
        case over
    }

    public static func zone(of link: String) -> Zone {
        switch link.count {
        case ...greenUpTo: .green
        case ...yellowUpTo: .yellow
        case ...linkBudget: .red
        default: .over
        }
    }

    // MARK: Decoding

    /// Reads the part after `#` of a link (any host: the domain may change, old links stay valid).
    public static func shipment(from url: URL) throws -> Shipment {
        guard let fragment = url.fragment(percentEncoded: false), !fragment.isEmpty else {
            throw ShipmentError.notAShipment
        }
        return try shipment(fromPayload: fragment)
    }

    public static func shipment(fromPayload payload: String) throws -> Shipment {
        guard !payload.isEmpty, Base64URL.isAlphabet(payload) else { throw ShipmentError.notAShipment }
        // Right letters that don't decode: the link was cut mid-character.
        guard let data = Base64URL.decode(payload), let first = data.first else { throw ShipmentError.damaged }
        guard first <= version else { throw ShipmentError.newerVersion }
        guard first >= 1 else { throw ShipmentError.damaged }
        return try checked(try shipment(fromJSON: try inflate(data.dropFirst()), format: first))
    }

    /// Unpacked JSON of a link of this format, its IDs as the trainee keeps them; not checked yet.
    static func shipment(fromJSON json: Data, format: UInt8) throws -> Shipment {
        let decoder = JSONDecoder()
        decoder.userInfo[formatKey] = format
        var shipment: Shipment
        do {
            shipment = try decoder.decode(Shipment.self, from: json)
        } catch let error as ShipmentError {
            throw error
        } catch {
            throw ShipmentError.damaged
        }
        guard format >= 2 else { return shipment }
        guard let coachID = shipment.coachID else { throw ShipmentError.damaged }
        for i in shipment.templates.indices {
            shipment.templates[i].id = shipment.templates[i].id.underCoach(coachID)
        }
        for i in shipment.sessions.indices {
            shipment.sessions[i].id = shipment.sessions[i].id.underCoach(coachID)
            shipment.sessions[i].templateID = shipment.sessions[i].templateID?.underCoach(coachID)
        }
        return shipment
    }

    /// The references hold together and texts fit TrainingLoop's limits (SPEC D15): over-long texts are cut,
    /// broken references fail the whole shipment.
    static func checked(_ shipment: Shipment) throws -> Shipment {
        var shipment = shipment
        guard !shipment.templates.isEmpty || !shipment.sessions.isEmpty,
              shipment.templates.count <= templateLimit else { throw ShipmentError.damaged }
        let templateIDs = Set(shipment.templates.map(\.id))
        guard templateIDs.count == shipment.templates.count else { throw ShipmentError.damaged }
        for exercise in shipment.templates.flatMap(\.exercises) {
            switch exercise.ref {
            case .builtin(let number):
                guard BuiltinExercises.exercise(number: number) != nil else {
                    // A number past the end is a newer catalog; one inside it that's missing is a removed exercise.
                    throw number > BuiltinExercises.numbered.count ? ShipmentError.newerVersion : ShipmentError.damaged
                }
            case .custom(let index):
                guard shipment.customExercises.indices.contains(index) else { throw ShipmentError.damaged }
            }
            guard exercise.restSeconds >= 0 else { throw ShipmentError.damaged }
        }
        for session in shipment.sessions {
            guard session.day.isValid, (session.minuteOfDay ?? 0).isInMinutesOfDay else { throw ShipmentError.damaged }
            if let templateID = session.templateID {
                guard templateIDs.contains(templateID) else { throw ShipmentError.damaged }
            } else {
                guard !(session.name ?? "").isEmpty else { throw ShipmentError.damaged }
            }
        }

        shipment.coachName = shipment.coachName.cut(to: nameLimit)
        shipment.comment = shipment.comment?.cut(to: textLimit)
        for i in shipment.customExercises.indices {
            shipment.customExercises[i].name = shipment.customExercises[i].name.cut(to: nameLimit)
        }
        for i in shipment.templates.indices {
            shipment.templates[i].name = shipment.templates[i].name.cut(to: nameLimit)
            shipment.templates[i].note = shipment.templates[i].note?.cut(to: textLimit)
            shipment.templates[i].items = shipment.templates[i].items.map { item in
                switch item {
                case .exercise(var exercise):
                    exercise.note = exercise.note?.cut(to: textLimit)
                    return .exercise(exercise)
                case .superset(var superset):
                    superset.exercises = superset.exercises.map { exercise in
                        var exercise = exercise
                        exercise.note = exercise.note?.cut(to: textLimit)
                        return exercise
                    }
                    return .superset(superset)
                }
            }
        }
        for i in shipment.sessions.indices {
            shipment.sessions[i].name = shipment.sessions[i].name?.cut(to: nameLimit)
        }
        return shipment
    }

    // MARK: Raw DEFLATE (RFC 1951): what `DecompressionStream("deflate-raw")` reads on the web page

    static func deflate(_ data: Data) throws -> Data {
        // Stored blocks bound the output for data that doesn't compress.
        let capacity = data.count + data.count / 16 + 64
        var output = Data(count: capacity)
        let written = output.withUnsafeMutableBytes { out in
            data.withUnsafeBytes { input in
                compression_encode_buffer(out.bindMemory(to: UInt8.self).baseAddress!, capacity,
                                          input.bindMemory(to: UInt8.self).baseAddress!, data.count,
                                          nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0 else { throw ShipmentError.tooLarge }
        return output.prefix(written)
    }

    static func inflate(_ data: Data) throws -> Data {
        guard !data.isEmpty else { throw ShipmentError.damaged }
        // One byte over the limit tells a shipment that is too large from one that fits exactly.
        let capacity = maxJSONBytes + 1
        var output = Data(count: capacity)
        let written = output.withUnsafeMutableBytes { out in
            data.withUnsafeBytes { input in
                compression_decode_buffer(out.bindMemory(to: UInt8.self).baseAddress!, capacity,
                                          input.bindMemory(to: UInt8.self).baseAddress!, data.count,
                                          nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0 else { throw ShipmentError.damaged }
        guard written <= maxJSONBytes else { throw ShipmentError.tooLarge }
        return output.prefix(written)
    }
}

private extension CalendarDay {
    var isValid: Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return ShipmentCodec.years.contains(year) && CalendarDay(date(in: calendar), calendar: calendar) == self
    }
}

private extension Int {
    var isInMinutesOfDay: Bool { (0..<24 * 60).contains(self) }
}

private extension String {
    func cut(to limit: Int) -> String { count > limit ? String(prefix(limit)) : self }
}

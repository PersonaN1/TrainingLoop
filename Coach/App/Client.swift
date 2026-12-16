import Foundation
import SwiftData

/// A client (PLAN, decision 33): name, Telegram, phone and a note. An archived client keeps everything and
/// comes back with "Restore". Defaults on every field, as CloudKit needs.
@Model
final class Client {
    var id: UUID = UUID()
    var name: String = ""
    /// Telegram username without "@" (DESIGN V2); empty when not set.
    var telegram: String = ""
    /// As typed; only for the "Call" button.
    var phone: String = ""
    var note: String = ""
    var createdAt: Date = Date.now
    /// When the client went to the archive; nil while active.
    var archivedAt: Date?

    init(name: String) {
        self.name = name
    }

    var isArchived: Bool { archivedAt != nil }
}

/// Telegram, phone and initials of a client, apart from the views so tests reach them.
enum ClientContact {
    /// The username in `input` (DESIGN V2): "@name", "name", "t.me/name" or a full link. Empty input gives "";
    /// anything that isn't a Telegram username (5–32 Latin letters, digits and _) gives nil.
    static func telegramUsername(from input: String) -> String? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return "" }
        for scheme in ["https://", "http://"] where text.lowercased().hasPrefix(scheme) {
            text.removeFirst(scheme.count)
        }
        if text.lowercased().hasPrefix("www.") { text.removeFirst(4) }
        for host in ["t.me/", "telegram.me/"] where text.lowercased().hasPrefix(host) {
            text.removeFirst(host.count)
        }
        if text.hasPrefix("@") { text.removeFirst() }
        if let end = text.firstIndex(where: { $0 == "/" || $0 == "?" }) { text = String(text[..<end]) }
        let valid = (5...32).contains(text.count)
            && text.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == "_") }
        return valid ? text : nil
    }

    static func telegramURL(_ username: String) -> URL? {
        username.isEmpty ? nil : URL(string: "https://t.me/\(username)")
    }

    /// `tel:` with the digits and a leading "+"; nil when there are no digits.
    static func phoneURL(_ phone: String) -> URL? {
        let digits = phone.filter(\.isWholeNumber)
        guard !digits.isEmpty else { return nil }
        let plus = phone.trimmingCharacters(in: .whitespaces).hasPrefix("+") ? "+" : ""
        return URL(string: "tel:\(plus)\(digits)")
    }

    /// Up to two letters: the first of the first two words (DESIGN V1).
    static func initials(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    /// The first word of the name, for short notes ("Assigned: Anna, Boris").
    static func firstName(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? name
    }

    /// Search by name, Telegram or phone digits.
    static func matches(_ client: Client, _ search: String) -> Bool {
        let query = search.trimmingCharacters(in: .whitespaces)
        if query.isEmpty { return true }
        if client.name.localizedStandardContains(query) { return true }
        let username = query.hasPrefix("@") ? String(query.dropFirst()) : query
        if !username.isEmpty, client.telegram.localizedStandardContains(username) { return true }
        // A number: three digits or more and no letters.
        let digits = query.filter(\.isWholeNumber)
        guard digits.count >= 3, !query.contains(where: \.isLetter) else { return false }
        return client.phone.filter(\.isWholeNumber).contains(digits)
    }

    /// Alphabetical, as people sort them (DESIGN V1, "By Name").
    static func sorted(_ clients: [Client]) -> [Client] {
        clients.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

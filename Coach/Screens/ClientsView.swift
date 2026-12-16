import SwiftData
import SwiftUI
import TrainingLoopCore

/// How the Clients tab sorts (DESIGN V1); remembered.
enum ClientsSort: String {
    case name
    case nextSession
}

/// The Clients tab (DESIGN V1): search, clients by name or by their next session, the archive as the last row.
struct ClientsView: View {
    @Environment(\.modelContext) private var context
    @Query private var clients: [Client]
    @Query private var sessions: [ClientSession]
    @Query private var templates: [Template]
    @AppStorage("clientsSort") private var sort = ClientsSort.name
    @State private var path = NavigationPath()
    @State private var searchText = ""
    @State private var newClient: ClientDraft?
    @State private var pickingContact = false
    /// The client saved in the "New Client" sheet: its card opens once the sheet is gone.
    @State private var openAfterSave: Client?

    var body: some View {
        let active = ClientContact.sorted(clients.filter { !$0.isArchived })
        let archived = ClientContact.sorted(clients.filter(\.isArchived))
        let searching = !searchText.trimmingCharacters(in: .whitespaces).isEmpty
        let foundActive = active.filter { ClientContact.matches($0, searchText) }
        let foundArchived = searching ? archived.filter { ClientContact.matches($0, searchText) } : []
        let next = nextSessions

        NavigationStack(path: $path) {
            List {
                switch sort {
                case .name:
                    ForEach(foundActive) { client in
                        activeRow(client, next: next[client.id], showsDay: true)
                    }
                case .nextSession:
                    ForEach(ClientsByDay.sections(foundActive, next: next), id: \.day) { section in
                        Section {
                            ForEach(section.clients) { client in
                                activeRow(client, next: next[client.id], showsDay: false)
                            }
                        } header: {
                            if let day = section.day {
                                Text(SessionFormat.sectionTitle(day, today: today))
                            } else {
                                Text("No Sessions")
                            }
                        }
                    }
                }
                if searching {
                    if !foundArchived.isEmpty {
                        Section("In Archive") {
                            ForEach(foundArchived) { client in
                                NavigationLink(value: client) { ClientRow(client: client) }
                                    .opacity(0.6)
                            }
                        }
                    }
                } else if !archived.isEmpty {
                    Section {
                        NavigationLink(value: ClientsArchive()) {
                            LabeledContent("Archive", value: archived.count, format: .number)
                        }
                    }
                }
            }
            .overlay {
                if clients.isEmpty {
                    ContentUnavailableView {
                        Label("Add Your First Client", systemImage: "person.2")
                    } description: {
                        Text("Give them a template from the Library, schedule sessions and send them as a link in Telegram.")
                    } actions: {
                        Button("New Client") { newClient = ClientDraft() }
                            .buttonStyle(.borderedProminent)
                        Button("From Contacts") { pickingContact = true }
                    }
                } else if searching, foundActive.isEmpty, foundArchived.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle("Clients")
            .navigationDestination(for: Client.self) { ClientView(client: $0) }
            .navigationDestination(for: ClientsArchive.self) { _ in ArchivedClientsView() }
            .navigationDestination(for: Template.self) { TemplateScreen(template: $0) }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu("Sort", systemImage: "arrow.up.arrow.down") {
                        Picker("Sort", selection: $sort) {
                            Text("By Name").tag(ClientsSort.name)
                            Text("By Next Session").tag(ClientsSort.nextSession)
                        }
                    }
                    Button("New Client", systemImage: "plus") { newClient = ClientDraft() }
                }
            }
            .sheet(item: $newClient, onDismiss: openSavedClient) { draft in
                ClientEditorView(draft: draft) { openAfterSave = $0 }
            }
            .background(ContactPicker(isPresented: $pickingContact) { newClient = ClientDraft(contact: $0) })
        }
    }

    private var today: CalendarDay { CalendarDay(.now, calendar: .current) }

    /// Each client's next session with its title.
    private var nextSessions: [UUID: NextSession] {
        let names = Dictionary(templates.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let today = today
        return Dictionary(grouping: sessions, by: \.clientID).compactMapValues { own in
            ClientSchedule.next(own, today: today).map { session in
                NextSession(day: session.day, minuteOfDay: session.minuteOfDay,
                            title: session.templateID.flatMap { names[$0] } ?? session.name)
            }
        }
    }

    private func activeRow(_ client: Client, next: NextSession?, showsDay: Bool) -> some View {
        NavigationLink(value: client) {
            ClientRow(client: client, detail: next.map { $0.text(showsDay: showsDay, today: today) })
        }
        .swipeActions {
            Button("Move to Archive", systemImage: "archivebox") { setArchived(client, true) }
                .tint(.gray)
        }
        .contextMenu { ClientActions(client: client) { setArchived(client, true) } }
    }

    private func setArchived(_ client: Client, _ archived: Bool) {
        client.archivedAt = archived ? .now : nil
        context.saveOrReport()
    }

    private func openSavedClient() {
        guard let client = openAfterSave else { return }
        openAfterSave = nil
        path.append(client)
    }
}

/// The archive row's destination.
private struct ClientsArchive: Hashable {}

/// Archived clients (DESIGN V1): the same rows, swipe "Restore".
private struct ArchivedClientsView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Client> { $0.archivedAt != nil }) private var clients: [Client]

    var body: some View {
        List {
            ForEach(ClientContact.sorted(clients)) { client in
                NavigationLink(value: client) { ClientRow(client: client) }
                    .swipeActions {
                        Button("Restore", systemImage: "arrow.uturn.backward") {
                            client.archivedAt = nil
                            context.saveOrReport()
                        }
                        .tint(.accentColor)
                    }
            }
        }
        .overlay {
            if clients.isEmpty { ContentUnavailableView("No Archived Clients", systemImage: "archivebox") }
        }
        .navigationTitle("Archive")
    }
}

/// A client's next session, for the row.
struct NextSession: Equatable {
    let day: CalendarDay
    let minuteOfDay: Int?
    let title: String

    /// "today, 19:00 · Upper", "Thu, 18 Dec · Legs"; without the day under a day's header: "19:00 · Upper".
    func text(showsDay: Bool, today: CalendarDay) -> String {
        var when: [String] = []
        if showsDay { when.append(SessionFormat.relativeDay(day, today: today)) }
        if let minuteOfDay { when.append(SessionFormat.time(minuteOfDay)) }
        return when.isEmpty ? title : when.joined(separator: ", ") + " · " + title
    }
}

/// "By Next Session" (DESIGN V1): a section per day of a next session, then "No Sessions" by name.
enum ClientsByDay {
    struct Section {
        /// Nil for "No Sessions".
        let day: CalendarDay?
        let clients: [Client]
    }

    /// `clients` come sorted by name; within a day, clients go by the time of their session, then by name.
    static func sections(_ clients: [Client], next: [UUID: NextSession]) -> [Section] {
        let planned = clients.filter { next[$0.id] != nil }
        let byDay = Dictionary(grouping: planned) { next[$0.id]!.day }
        var result = byDay.keys.sorted().map { day in
            Section(day: day, clients: byDay[day]!.enumerated().sorted { a, b in
                let x = next[a.element.id]?.minuteOfDay ?? -1, y = next[b.element.id]?.minuteOfDay ?? -1
                return x != y ? x < y : a.offset < b.offset
            }.map(\.element))
        }
        let unplanned = clients.filter { next[$0.id] == nil }
        if !unplanned.isEmpty { result.append(Section(day: nil, clients: unplanned)) }
        return result
    }
}

/// Initials, the name, and under it the next session, "No Sessions", or since when archived.
struct ClientRow: View {
    let client: Client
    var detail: String?

    var body: some View {
        HStack(spacing: 12) {
            ClientInitials(name: client.name)
            VStack(alignment: .leading, spacing: 2) {
                Text(client.name)
                Group {
                    if let archivedAt = client.archivedAt {
                        Text("archived \(archivedAt.formatted(.dateTime.day().month(.abbreviated)))")
                    } else {
                        Text(detail ?? String(localized: "No Sessions"))
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
    }
}

/// A circle with the initials on the sea color (DESIGN V1: TrainingLoop has no people).
struct ClientInitials: View {
    let name: String

    var body: some View {
        Text(ClientContact.initials(name))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .background(Color.accentColor, in: .circle)
            .accessibilityHidden(true)
    }
}

/// "Telegram", "Call" when there is a phone, and "Archive" (DESIGN V1, long press).
private struct ClientActions: View {
    let client: Client
    let archive: () -> Void

    var body: some View {
        if let url = ClientContact.telegramURL(client.telegram) {
            Link(destination: url) { Label("Telegram", systemImage: "paperplane") }
        }
        if let url = ClientContact.phoneURL(client.phone) {
            Link(destination: url) { Label("Call", systemImage: "phone") }
        }
        Button("Move to Archive", systemImage: "archivebox", action: archive)
    }
}

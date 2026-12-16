import SwiftData
import SwiftUI

/// The Clients tab (DESIGN V1): search, clients by name, the archive as the last row. Sorting by the next
/// session and the session under a name come with sessions (step 5).
struct ClientsView: View {
    @Environment(\.modelContext) private var context
    @Query private var clients: [Client]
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

        NavigationStack(path: $path) {
            List {
                ForEach(foundActive) { client in
                    NavigationLink(value: client) { ClientRow(client: client) }
                        .swipeActions {
                            Button("Move to Archive", systemImage: "archivebox") { setArchived(client, true) }
                                .tint(.gray)
                        }
                        .contextMenu { ClientActions(client: client) { setArchived(client, true) } }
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
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New Client", systemImage: "plus") { newClient = ClientDraft() }
                }
            }
            .sheet(item: $newClient, onDismiss: openSavedClient) { draft in
                ClientEditorView(draft: draft) { openAfterSave = $0 }
            }
            .background(ContactPicker(isPresented: $pickingContact) { newClient = ClientDraft(contact: $0) })
        }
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

/// Initials, the name, and under it the next session; for now "No sessions", or since when archived.
struct ClientRow: View {
    let client: Client

    var body: some View {
        HStack(spacing: 12) {
            ClientInitials(name: client.name)
            VStack(alignment: .leading, spacing: 2) {
                Text(client.name)
                Group {
                    if let archivedAt = client.archivedAt {
                        Text("archived \(archivedAt.formatted(.dateTime.day().month(.abbreviated)))")
                    } else {
                        Text("No Sessions")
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

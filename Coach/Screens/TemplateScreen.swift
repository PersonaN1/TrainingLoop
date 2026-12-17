import SwiftData
import SwiftUI
import TrainingLoopCore

/// A template, read-only as TrainingLoop's preview (V6): a Library template (DESIGN V5) or a client's (V4).
/// ✎ opens the editor; ⋯ holds Duplicate, "Save to Library" for a client's, and Delete. A Library template has
/// "Assign to Client" at the bottom; a client's has "Send Template" (DESIGN V4).
struct TemplateScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Query private var allExercises: [Exercise]
    @Query private var links: [ClientTemplate]
    @Query private var clients: [Client]
    let template: Template
    @State private var editing = false
    @State private var assigning = false
    @State private var sending = false
    @State private var confirmingDelete = false
    @State private var limitReached = false
    @State private var toast: String?
    /// Deleting waits until the screen is gone, so it never renders a deleted model.
    @State private var pendingDelete = false

    private var place: TemplatePlace { TemplatePlaces(links: links).place(of: template) }
    private var isLibrary: Bool { place == .library }

    /// The client whose template this is; nil for a Library template.
    private var client: Client? {
        guard case .client(let id) = place else { return nil }
        return clients.first { $0.id == id }
    }

    var body: some View {
        List {
            TemplateContentSections(definition: template.definition, lookup: ExerciseLookup(allExercises),
                                    unit: settings.weightUnit)
        }
        .navigationTitle(template.name)
        .safeAreaInset(edge: .bottom) {
            if isLibrary {
                Button { assigning = true } label: {
                    Text("Assign to Client").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal)
                .padding(.bottom, 8)
            } else if client != nil {
                Button { sending = true } label: {
                    Text("Send Template").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit", systemImage: "pencil") { editing = true }
            }
            // Separate buttons, not one glass capsule (iOS 26), as in TrainingLoop.
            if #available(iOS 26, *) {
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        if !context.duplicateInPlace(template) { limitReached = true }
                    }
                    if !isLibrary {
                        Button("Save to Library", systemImage: "books.vertical") { saveToLibrary() }
                    }
                    Button("Delete", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
                .confirmationDialog("Delete this template?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) {
                        pendingDelete = true
                        dismiss()
                    }
                } message: {
                    if isLibrary { Text("Clients' copies stay.") }
                }
            }
        }
        .sheet(isPresented: $editing) {
            TemplateEditorView(template: template)
        }
        .sheet(isPresented: $assigning) {
            AssignToClientsView(template: template) { names in
                showToast(String(localized: "Assigned: \(names.formatted(.list(type: .and, width: .narrow)))"))
            }
        }
        .sheet(isPresented: $sending) {
            if let client { SendView(client: client, templates: [template]) }
        }
        .templateLimitAlert(isPresented: $limitReached)
        .toast($toast)
        .onDisappear {
            if pendingDelete {
                pendingDelete = false
                context.deleteTemplate(template)
            }
        }
    }

    private func saveToLibrary() {
        if context.copy(template, to: .library) == nil {
            limitReached = true
        } else {
            showToast(String(localized: "Saved to Library"))
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
    }
}

/// "Assign to Client" (DESIGN V5): clients by name with checkmarks, several at once; each gets their own copy.
/// A client who has a template of that name already gets "Name (2)".
struct AssignToClientsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Client> { $0.archivedAt == nil }) private var clients: [Client]
    @Query private var templates: [Template]
    @Query private var links: [ClientTemplate]
    let template: Template
    /// Called with the names of the clients who got a copy.
    let onAssign: ([String]) -> Void
    @State private var selected = Set<UUID>()
    @State private var searchText = ""
    @State private var fullNames: [String] = []

    var body: some View {
        let places = TemplatePlaces(links: links)
        let shown = ClientContact.sorted(clients).filter { ClientContact.matches($0, searchText) }
        NavigationStack {
            List {
                Section {
                    ForEach(shown) { client in
                        let hasName = places.templates(templates, in: .client(client.id)).contains { $0.name == template.name }
                        Button { toggle(client) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: selected.contains(client.id) ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(selected.contains(client.id) ? Color.accentColor : .secondary)
                                ClientInitials(name: client.name)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(client.name)
                                    if hasName {
                                        Text("already has \"\(template.name)\"")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .tint(.primary)
                    }
                } header: {
                    Text("\"\(template.name)\" — each gets their own copy")
                        .textCase(nil)
                }
            }
            .overlay {
                if clients.isEmpty {
                    ContentUnavailableView("No Clients Yet", systemImage: "person.2",
                                           description: Text("Add clients on the Clients tab."))
                } else if shown.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle("Assign to Client")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { assign() } label: {
                    Text("Assign (\(selected.count))").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(selected.isEmpty)
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            .alert("Some clients have too many templates", isPresented: Binding(
                get: { !fullNames.isEmpty }, set: { if !$0 { fullNames = [] } }
            )) {
                Button("OK", role: .cancel) { dismiss() }
            } message: {
                Text("A client can have up to \(Limits.maxTemplates) templates. Not assigned: \(fullNames.formatted(.list(type: .and)))")
            }
        }
    }

    private func toggle(_ client: Client) {
        if selected.contains(client.id) { selected.remove(client.id) } else { selected.insert(client.id) }
    }

    private func assign() {
        var assigned: [String] = []
        var full: [String] = []
        for client in ClientContact.sorted(clients) where selected.contains(client.id) {
            if context.copy(template, to: .client(client.id)) != nil {
                assigned.append(client.name)
            } else {
                full.append(client.name)
            }
        }
        if !assigned.isEmpty { onAssign(assigned.map(ClientContact.firstName)) }
        if full.isEmpty { dismiss() } else { fullNames = full }
    }
}

extension View {
    /// A short note with ✓ at the bottom for two seconds (DESIGN V5: "Assigned: Anna, Boris").
    func toast(_ text: Binding<String?>) -> some View {
        overlay(alignment: .bottom) {
            if let message = text.wrappedValue {
                Label(message, systemImage: "checkmark")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: .capsule)
                    .padding(.bottom, 80)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: message) {
                        try? await Task.sleep(for: .seconds(2))
                        withAnimation { text.wrappedValue = nil }
                    }
            }
        }
    }
}

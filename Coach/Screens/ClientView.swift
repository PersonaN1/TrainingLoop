import SwiftData
import SwiftUI
import TrainingLoopCore

/// A client's card (DESIGN V3): the name, "Telegram" and "Call" when filled in, the note; ✎ opens the form.
/// Then the week of sessions (`ClientSessionsSection`), then the client's templates and "Add Template".
struct ClientView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\Template.sortIndex), SortDescriptor(\Template.createdAt)])
    private var allTemplates: [Template]
    @Query private var links: [ClientTemplate]
    @Query private var allExercises: [Exercise]
    @Query private var allSessions: [ClientSession]
    let client: Client
    @State private var editing = false
    @State private var selectedDay = CalendarDay(.now, calendar: .current)
    @State private var newSessionDay: CalendarDay?
    @State private var editingSession: ClientSession?
    @State private var newTemplate = false
    @State private var pickingFromLibrary = false
    @State private var limitReached = false
    @State private var pendingTemplateDelete: Template?
    /// Deleting waits until the card is gone, so it never renders a deleted model.
    @State private var pendingDelete = false

    var body: some View {
        let today = CalendarDay(.now, calendar: .current)
        let sessions = ClientSchedule.ordered(allSessions.filter { $0.clientID == client.id })
        let templates = TemplatePlaces(links: links).templates(allTemplates, in: .client(client.id))
        ScrollViewReader { proxy in
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    let telegram = ClientContact.telegramURL(client.telegram)
                    let phone = ClientContact.phoneURL(client.phone)
                    if telegram != nil || phone != nil {
                        HStack(spacing: 10) {
                            if let telegram {
                                Link(destination: telegram) { Label("Telegram", systemImage: "paperplane") }
                            }
                            if let phone {
                                Link(destination: phone) { Label("Call", systemImage: "phone") }
                            }
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                    }
                    if !client.note.isEmpty {
                        Text(client.note)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    if let archivedAt = client.archivedAt {
                        Text("In the archive since \(archivedAt.formatted(date: .abbreviated, time: .omitted))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            }
            ClientSessionsSection(
                sessions: sessions,
                templateNames: Dictionary(templates.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first }),
                selectedDay: $selectedDay, today: today,
                add: { newSessionDay = $0 },
                open: { editingSession = $0 },
                delete: { session in
                    context.delete(session)
                    context.saveOrReport()
                })
            templatesSection(templates, sessions: sessions)
        }
        .onChange(of: selectedDay) { _, day in
            withAnimation { proxy.scrollTo(day.key) }
        }
        }
        .listRowSpacing(12)
        .navigationTitle(client.name)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("New Session", systemImage: "plus") { newSessionDay = selectedDay }
                Button("Edit", systemImage: "pencil") { editing = true }
            }
        }
        .sheet(isPresented: Binding(get: { newSessionDay != nil }, set: { if !$0 { newSessionDay = nil } })) {
            if let day = newSessionDay { ClientSessionView(client: client, day: day) }
        }
        .sheet(item: $editingSession) { session in
            ClientSessionView(client: client, session: session)
        }
        .sheet(isPresented: $newTemplate) {
            TemplateEditorView(template: nil) { context.put($0, in: .client(client.id)) }
        }
        .sheet(isPresented: $pickingFromLibrary) {
            LibraryPickerView(client: client)
        }
        .templateLimitAlert(isPresented: $limitReached)
        .confirmationDialog("Delete this template?", isPresented: Binding(
            get: { pendingTemplateDelete != nil }, set: { if !$0 { pendingTemplateDelete = nil } }
        ), titleVisibility: .visible, presenting: pendingTemplateDelete) { template in
            Button("Delete", role: .destructive) { context.deleteTemplate(template) }
        }
        .sheet(isPresented: $editing, onDismiss: { if pendingDelete { dismiss() } }) {
            ClientEditorView(draft: ClientDraft(editing: client), onDelete: { pendingDelete = true })
        }
        .onDisappear {
            guard pendingDelete else { return }
            pendingDelete = false
            context.deleteClient(client)
        }
    }

    /// Template cards as in the Library, without ▶, with "in 6 sessions" or "No Sessions" (DESIGN V3).
    private func templatesSection(_ templates: [Template], sessions: [ClientSession]) -> some View {
        let lookup = ExerciseLookup(allExercises)
        let counts = Dictionary(grouping: sessions.compactMap(\.templateID), by: { $0 }).mapValues(\.count)
        return Section {
            ForEach(templates, id: \.persistentModelID) { template in
                NavigationLink(value: template) {
                    TemplateCard(template: template, lookup: lookup, footer: Self.sessionsFooter(counts[template.id] ?? 0))
                }
                .swipeActions {
                    // No destructive role: it would remove the row before the confirmation.
                    Button("Delete", systemImage: "trash") { pendingTemplateDelete = template }
                        .tint(.red)
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        if !context.duplicateInPlace(template) { limitReached = true }
                    }
                    .tint(.gray)
                }
            }
            Menu {
                Button("From Library", systemImage: "books.vertical") { pickingFromLibrary = true }
                Button("New Template", systemImage: "square.and.pencil") {
                    if context.hasRoom(in: .client(client.id)) { newTemplate = true } else { limitReached = true }
                }
            } label: {
                Label("Add Template", systemImage: "plus")
            }
        } header: {
            Text("Templates")
        }
    }
}

extension ClientView {
    static func sessionsFooter(_ count: Int) -> String {
        count == 0 ? String(localized: "No Sessions") : String(localized: "in \(count) sessions")
    }
}

/// "Add Template" → "From Library" (DESIGN V5): Library templates with checkmarks, "Add (N)".
private struct LibraryPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\Template.sortIndex), SortDescriptor(\Template.createdAt)])
    private var allTemplates: [Template]
    @Query private var links: [ClientTemplate]
    @Query private var allExercises: [Exercise]
    let client: Client
    @State private var selected = Set<UUID>()
    @State private var limitReached = false

    var body: some View {
        let lookup = ExerciseLookup(allExercises)
        let library = TemplatePlaces(links: links).templates(allTemplates, in: .library)
        NavigationStack {
            List {
                ForEach(library, id: \.persistentModelID) { template in
                    Button { toggle(template) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: selected.contains(template.id) ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(selected.contains(template.id) ? Color.accentColor : .secondary)
                            TemplateCard(template: template, lookup: lookup,
                                         footer: LibraryFormat.footer(template.definition))
                        }
                    }
                    .tint(.primary)
                }
            }
            .listRowSpacing(12)
            .overlay {
                if library.isEmpty {
                    ContentUnavailableView("No Library Templates", systemImage: "books.vertical",
                                           description: Text("Build templates on the Library tab."))
                }
            }
            .navigationTitle("From Library")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { add(library) } label: {
                    Text("Add (\(selected.count))").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(selected.isEmpty)
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            .templateLimitAlert(isPresented: $limitReached)
        }
    }

    private func toggle(_ template: Template) {
        if selected.contains(template.id) { selected.remove(template.id) } else { selected.insert(template.id) }
    }

    /// In the Library's order; stops at the client's limit.
    private func add(_ library: [Template]) {
        for template in library where selected.contains(template.id) {
            if context.copy(template, to: .client(client.id)) == nil {
                limitReached = true
                return
            }
        }
        dismiss()
    }
}

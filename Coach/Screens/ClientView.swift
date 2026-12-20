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
    /// "Select" (DESIGN V3): circles at the sessions, a bottom bar instead of the tab bar.
    @State private var selecting = false
    @State private var chosen = Set<UUID>()
    /// Waiting for "Delete" in the confirmation.
    @State private var sessionsToDelete: [ClientSession] = []
    @State private var sessionsToSend: [ClientSession] = []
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
        // One lookup per pass, not one per session row.
        let lookup = ExerciseLookup(allExercises)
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
                        .disabled(selecting)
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
                // Default row insets: with none the list clipped the left of the capsules and of a note's first letter.
            }
            ClientSessionsSection(
                sessions: sessions,
                templateNames: Dictionary(templates.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first }),
                selectedDay: $selectedDay, today: today,
                status: { status(of: $0, templates: templates, lookup: lookup) },
                selection: selecting ? $chosen : nil,
                add: { newSessionDay = $0 },
                open: { editingSession = $0 },
                mark: { session, sent in mark([session], sent: sent, templates: templates) },
                delete: { askToDelete([$0]) })
            if !selecting {
                templatesSection(templates, sessions: sessions)
            }
        }
        .onChange(of: selectedDay) { _, day in
            withAnimation { proxy.scrollTo(day.key) }
        }
        }
        .listRowSpacing(12)
        .navigationTitle(selecting ? String(localized: "Selected: \(chosen.count)") : client.name)
        .navigationBarBackButtonHidden(selecting)
        .toolbar(selecting ? .hidden : .visible, for: .tabBar)
        .toolbar {
            if selecting {
                selectionToolbar(sessions: sessions, templates: templates)
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    if !sessions.isEmpty {
                        Button("Select") { selecting = true }
                    }
                }
                // Separate buttons, not one glass capsule (iOS 26), as elsewhere in the app.
                if #available(iOS 26, *) {
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New Session", systemImage: "plus") { newSessionDay = selectedDay }
                }
                if #available(iOS 26, *) {
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit", systemImage: "pencil") { editing = true }
                }
            }
        }
        .confirmationDialog(sessionsToDelete.count == 1 ? String(localized: "Delete this session?")
                            : String(localized: "Delete \(sessionsToDelete.count) sessions?"),
                            isPresented: Binding(get: { !sessionsToDelete.isEmpty },
                                                 set: { if !$0 { sessionsToDelete = [] } }),
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) { delete(sessionsToDelete) }
        } message: {
            if sessionsToDelete.contains(where: { $0.sentAt != nil }) {
                Text(sessionsToDelete.count == 1
                     ? "It was sent already. The client keeps it until they delete it themselves."
                     : "Some were sent already. The client keeps them until they delete them themselves.")
            }
        }
        .sheet(isPresented: Binding(get: { !sessionsToSend.isEmpty }, set: { if !$0 { sessionsToSend = [] } })) {
            SendView(client: client, sessions: sessionsToSend, clientTemplates: templates) {
                selecting = false
                chosen = []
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

    /// A session's status: its fingerprint now against the one sent.
    private func status(of session: ClientSession, templates: [Template], lookup: ExerciseLookup) -> SendStatus {
        guard session.sentAt != nil else { return .notSent }
        return SendStatus(session, fingerprint: fingerprint(of: session, templates: templates, lookup: lookup))
    }

    private func fingerprint(of session: ClientSession, templates: [Template], lookup: ExerciseLookup) -> String? {
        CoachShipment.fingerprint(of: session, template: templates.first { $0.id == session.templateID },
                                  exercise: { lookup[$0] })
    }

    /// Marks by hand, both ways (decision 36).
    private func mark(_ sessions: [ClientSession], sent: Bool, templates: [Template]) {
        let lookup = ExerciseLookup(allExercises)
        for session in sessions {
            session.markSent(sent ? fingerprint(of: session, templates: templates, lookup: lookup) : nil)
        }
        context.saveOrReport()
    }

    /// One session not sent goes at once; sent ones and several ask first (decision 37).
    private func askToDelete(_ sessions: [ClientSession]) {
        if sessions.count == 1, sessions[0].sentAt == nil {
            delete(sessions)
        } else {
            sessionsToDelete = sessions
        }
    }

    private func delete(_ sessions: [ClientSession]) {
        let ids = Set(sessions.map(\.id))
        chosen.subtract(ids)
        for session in sessions { context.delete(session) }
        context.saveOrReport()
        sessionsToDelete = []
    }

    /// "Select": "All Unsent" and "Done" on top; "More" and "Send (N)" at the bottom (DESIGN V3).
    @ToolbarContentBuilder
    private func selectionToolbar(sessions: [ClientSession], templates: [Template]) -> some ToolbarContent {
        let picked = sessions.filter { chosen.contains($0.id) }
        ToolbarItem(placement: .topBarLeading) {
            Button("All Unsent") {
                let lookup = ExerciseLookup(allExercises)
                let week = Set(ClientSchedule.week(of: selectedDay).map(\.key))
                for session in sessions where week.contains(session.dayKey)
                    && status(of: session, templates: templates, lookup: lookup).needsSending {
                    chosen.insert(session.id)
                }
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Done") {
                selecting = false
                chosen = []
            }
        }
        ToolbarItem(placement: .bottomBar) {
            HStack {
                Menu("More") {
                    Button("Mark as Sent", systemImage: "checkmark") { mark(picked, sent: true, templates: templates) }
                    Button("Clear Mark", systemImage: "arrow.uturn.backward") {
                        mark(picked, sent: false, templates: templates)
                    }
                    Button("Delete (\(picked.count))", systemImage: "trash", role: .destructive) { askToDelete(picked) }
                }
                .disabled(picked.isEmpty)
                Spacer()
                Button("Send (\(picked.count))") { sessionsToSend = picked }
                    .fontWeight(.semibold)
                    .disabled(picked.isEmpty)
            }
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

    /// In the Library's order; all or none, so the limit never leaves half the selection added.
    private func add(_ library: [Template]) {
        let chosen = library.filter { selected.contains($0.id) }
        guard context.templates(in: .client(client.id)).count + chosen.count <= Limits.maxTemplates else {
            limitReached = true
            return
        }
        for template in chosen {
            _ = context.copy(template, to: .client(client.id))
        }
        dismiss()
    }
}

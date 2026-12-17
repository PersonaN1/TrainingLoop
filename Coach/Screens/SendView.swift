import SwiftData
import SwiftUI
import TrainingLoopCore
import UIKit

/// The Send sheet (PLAN, decision 35; DESIGN V4): what goes, a comment, how full the link is, the message preview, and
/// "Telegram" / "Share…". The first shipment asks for the Coach name. Either one template from its screen (templates
/// have no statuses, nothing is marked), or chosen sessions with their templates: those are marked sent after
/// "Telegram", or after "Share…" when the share sheet reports it sent (decision 36).
struct SendView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.modelContext) private var context
    @Environment(CoachSignature.self) private var signature
    @Query private var allExercises: [Exercise]
    let client: Client
    /// Without sessions, what goes; with them, the client's templates, of which the sessions' go.
    private let templates: [Template]
    private let sessions: [ClientSession]
    private let onSent: () -> Void

    @State private var comment = ""
    @State private var coachName = ""
    /// Asked once, on the first shipment (DESIGN V4); afterwards the name lives in Settings.
    @State private var asksName = false
    @State private var sharedText: SharedText?
    /// Sessions swiped out of this shipment.
    @State private var removed = Set<UUID>()

    /// One template, from its screen.
    init(client: Client, templates: [Template]) {
        self.client = client
        self.templates = templates
        sessions = []
        onSent = {}
    }

    /// Chosen sessions; `clientTemplates` are the client's, `onSent` runs once they are marked sent.
    init(client: Client, sessions: [ClientSession], clientTemplates: [Template], onSent: @escaping () -> Void) {
        self.client = client
        templates = clientTemplates
        self.sessions = ClientSchedule.ordered(sessions)
        self.onSent = onSent
    }

    private var sendsSessions: Bool { !sessions.isEmpty }
    private var sending: [ClientSession] { sessions.filter { !removed.contains($0.id) } }
    private var shippedTemplates: [Template] {
        sendsSessions ? CoachShipment.templates(of: sending, among: templates) : templates
    }

    var body: some View {
        let preview = draft(coachID: signature.coachID ?? Self.previewCoachID)
        NavigationStack {
            List {
                if asksName {
                    Section {
                        TextField("Ivan Petrov", text: $coachName)
                            .textContentType(.name)
                            .textInputAutocapitalization(.words)
                            .onChange(of: coachName) { _, text in
                                if text.count > CoachSignature.maxNameLength {
                                    coachName = String(text.prefix(CoachSignature.maxNameLength))
                                }
                            }
                    } header: {
                        Text("Your Name for Clients")
                    } footer: {
                        Text("Clients see it in TrainingLoop: “Workouts from …”. You can change it in Settings.")
                    }
                }
                if sendsSessions {
                    sessionsSection
                } else {
                    Section("What Goes") {
                    ForEach(templates) { template in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(template.name)
                            Text(LibraryFormat.footer(template.definition))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    }
                }
                Section {
                    TextField("For example: no jumps this week", text: $comment, axis: .vertical)
                        .lineLimit(2...6)
                } header: {
                    Text("Comment")
                } footer: {
                    LinkFill(link: preview?.link, forSessions: sendsSessions)
                }
                if let preview {
                    Section("Message") {
                        MessageBubble(title: preview.title, link: preview.link)
                    }
                }
            }
            .navigationTitle("Send")
            .safeAreaInset(edge: .top, spacing: 0) {
                Text(client.name)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
            }
            .safeAreaInset(edge: .bottom) { buttons(canSend: canSend(preview)) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .sheet(item: $sharedText) { shared in
                ActivitySheet(text: shared.text) { completed in
                    guard completed, sendsSessions else { return }
                    sharedText = nil
                    markSent()
                    dismiss()
                }
                    .presentationDetents([.medium, .large])
                    .ignoresSafeArea()
            }
        }
        .onAppear {
            asksName = !signature.hasName
        }
    }

    /// The sessions as in the card, swipe to leave one out; under them the templates that come along.
    private var sessionsSection: some View {
        let names = Dictionary(templates.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let usedNames = shippedTemplates.map { CoachShipment.quoted($0.name) }
        return Section {
            ForEach(sending) { session in
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.templateID.flatMap { names[$0] } ?? session.name)
                    Text(ClientSessionRow.when(session))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .swipeActions {
                    Button("Remove", systemImage: "minus.circle") { removed.insert(session.id) }
                        .tint(.red)
                }
            }
        } header: {
            Text("What Goes")
        } footer: {
            if !usedNames.isEmpty {
                Text(usedNames.count == 1
                     ? "Template \(usedNames.formatted(.list(type: .and))) comes along."
                     : "Templates \(usedNames.formatted(.list(type: .and))) come along.")
            }
        }
    }

    private func buttons(canSend: Bool) -> some View {
        VStack(spacing: 8) {
            if !client.telegram.isEmpty {
                Button { sendToTelegram() } label: {
                    Label("Telegram", systemImage: "paperplane.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            Button { share() } label: {
                Label("Share…", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            if client.telegram.isEmpty {
                Text("Add the client's @username in their card, and their chat opens right away.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .controlSize(.large)
        .disabled(!canSend)
        .padding(.horizontal)
        .padding(.bottom, 8)
        .background(.bar)
    }

    /// The name typed on the first shipment, or the one in Settings.
    private var trimmedName: String {
        asksName ? coachName.trimmingCharacters(in: .whitespacesAndNewlines) : signature.name
    }

    private func canSend(_ preview: Draft?) -> Bool {
        guard let preview, !trimmedName.isEmpty, !sendsSessions || !sending.isEmpty else { return false }
        return ShipmentCodec.zone(of: preview.link) != .over
    }

    private func sendToTelegram() {
        guard let message = messageToSend(),
              let url = CoachShipment.telegramURL(username: client.telegram, text: message) else { return }
        markSent()
        dismiss()
        openURL(url)
    }

    /// The sent sessions get "sent" with what they are now (decision 36); then "Select" ends.
    private func markSent() {
        guard sendsSessions else { return }
        let lookup = ExerciseLookup(allExercises)
        for session in sending {
            let template = templates.first { $0.id == session.templateID }
            session.markSent(CoachShipment.fingerprint(of: session, template: template, exercise: { lookup[$0] }))
        }
        context.saveOrReport()
        onSent()
    }

    private func share() {
        guard let message = messageToSend() else { return }
        sharedText = SharedText(text: message)
    }

    /// The real message: saves the name and makes the Coach ID only now that something is sent (`ensureCoachID`).
    private func messageToSend() -> String? {
        // Only a name typed here: otherwise the field's copy could overwrite a name iCloud brought meanwhile.
        if asksName { signature.rename(trimmedName) }
        guard let draft = draft(coachID: signature.ensureCoachID()) else { return nil }
        return draft.title + "\n" + draft.link
    }

    private struct Draft {
        var title: String
        var link: String
    }

    private func draft(coachID: UUID) -> Draft? {
        let lookup = ExerciseLookup(allExercises)
        let shipment = CoachShipment.make(templates: shippedTemplates, sessions: sending, exercise: { lookup[$0] },
                                          coachName: trimmedName, coachID: coachID, comment: comment)
        guard let link = try? ShipmentCodec.link(for: shipment) else { return nil }
        if sendsSessions {
            return Draft(title: CoachShipment.sessionsTitle(days: sending.map(\.day)), link: link)
        }
        let message = CoachShipment.message(templateNames: templates.map(\.name), link: link)
        return Draft(title: String(message.prefix { $0 != "\n" }), link: link)
    }

    /// Until the first shipment there's no Coach ID; any ID makes a link of the same length (short IDs, format 2).
    private static let previewCoachID = UUID()
}

private struct SharedText: Identifiable {
    let id = UUID()
    let text: String
}

/// A thin bar in the zone's colour and its meaning in words, without the character count (DESIGN V4).
private struct LinkFill: View {
    let link: String?
    /// Sessions get advice in weeks (DESIGN V4); one template, its own words.
    let forSessions: Bool

    var body: some View {
        let zone = link.map(ShipmentCodec.zone(of:)) ?? .over
        let fill = link.map(ShipmentCodec.fill(of:)) ?? 1
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(color(zone))
                        .frame(width: geometry.size.width * min(max(fill, 0.02), 1))
                }
            }
            .frame(height: 4)
            Text(text(zone))
                .foregroundStyle(zone == .over ? Color.red : .secondary)
        }
        .padding(.top, 4)
        .animation(.default, value: fill)
    }

    private func color(_ zone: ShipmentCodec.Zone) -> Color {
        switch zone {
        case .green: .green
        case .yellow: .yellow
        case .red, .over: .red
        }
    }

    private func text(_ zone: ShipmentCodec.Zone) -> LocalizedStringKey {
        switch zone {
        case .green: "Fits"
        case .yellow: forSessions ? "Long — easier to send a week at a time" : "Long, but fits"
        case .red: "Almost at the limit"
        case .over: forSessions ? "Doesn't fit — remove some sessions" : "Doesn't fit — shorten the template"
        }
    }
}

/// The grey bubble: the message as the client gets it, the link on one line (DESIGN V4).
private struct MessageBubble: View {
    let title: String
    let link: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            Text(verbatim: link)
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(.tint)
        }
        .font(.subheadline)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 16))
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
    }
}

/// The system share sheet with the message.
private struct ActivitySheet: UIViewControllerRepresentable {
    let text: String
    /// Whether the chosen activity reported it was done.
    var completion: (Bool) -> Void = { _ in }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in
            DispatchQueue.main.async { completion(completed) }
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

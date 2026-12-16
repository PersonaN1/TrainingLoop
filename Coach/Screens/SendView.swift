import SwiftData
import SwiftUI
import TrainingLoopCore
import UIKit

/// The Send sheet for one client's template (PLAN, decision 35; DESIGN V4): what goes, a comment, how full the link
/// is, the message preview, and "Telegram" / "Share…". The first shipment asks for the Coach name. Templates have
/// no statuses, so nothing is marked after sending. Sessions join this sheet in step 5.
struct SendView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(CoachSignature.self) private var signature
    @Query private var allExercises: [Exercise]
    let client: Client
    let templates: [Template]

    @State private var comment = ""
    @State private var coachName = ""
    /// Asked once, on the first shipment (DESIGN V4); afterwards the name lives in Settings.
    @State private var asksName = false
    @State private var sharedText: SharedText?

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
                Section {
                    TextField("For example: no jumps this week", text: $comment, axis: .vertical)
                        .lineLimit(2...6)
                } header: {
                    Text("Comment")
                } footer: {
                    LinkFill(link: preview?.link)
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
                ActivitySheet(text: shared.text)
                    .presentationDetents([.medium, .large])
                    .ignoresSafeArea()
            }
        }
        .onAppear {
            asksName = !signature.hasName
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
        guard let preview, !trimmedName.isEmpty else { return false }
        return ShipmentCodec.zone(of: preview.link) != .over
    }

    private func sendToTelegram() {
        guard let message = messageToSend(),
              let url = CoachShipment.telegramURL(username: client.telegram, text: message) else { return }
        dismiss()
        openURL(url)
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
        let shipment = CoachShipment.make(templates: templates, exercise: { lookup[$0] },
                                          coachName: trimmedName, coachID: coachID, comment: comment)
        guard let link = try? ShipmentCodec.link(for: shipment) else { return nil }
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
        case .yellow: "Long, but fits"
        case .red: "Almost at the limit"
        case .over: "Doesn't fit — shorten the template"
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

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [text], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

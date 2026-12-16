import SwiftData
import SwiftUI

/// A client's card (DESIGN V3): the name, "Telegram" and "Call" when filled in, the note; ✎ opens the form.
/// The week of sessions joins in step 5.
struct ClientView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let client: Client
    @State private var editing = false
    /// Deleting waits until the card is gone, so it never renders a deleted model.
    @State private var pendingDelete = false

    var body: some View {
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
        }
        .navigationTitle(client.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit", systemImage: "pencil") { editing = true }
            }
        }
        .sheet(isPresented: $editing, onDismiss: { if pendingDelete { dismiss() } }) {
            ClientEditorView(draft: ClientDraft(editing: client), onDelete: { pendingDelete = true })
        }
        .onDisappear {
            guard pendingDelete else { return }
            pendingDelete = false
            context.delete(client)
            context.saveOrReport()
        }
    }
}

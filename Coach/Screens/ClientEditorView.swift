import Contacts
import ContactsUI
import SwiftData
import SwiftUI
import TrainingLoopCore

/// Form values for a new or edited client; saved only on "Done".
struct ClientDraft: Identifiable, Equatable {
    let id = UUID()
    /// The client being edited; nil for a new one.
    var client: Client?
    var name = ""
    /// As typed: "@name", "t.me/name"… (DESIGN V2); stored as the bare username.
    var telegram = ""
    var phone = ""
    var note = ""

    init() {}

    init(editing client: Client) {
        self.client = client
        name = client.name
        telegram = client.telegram
        phone = client.phone
        note = client.note
    }

    /// A one-time copy of a contact (DESIGN V2): name, the first mobile phone, Telegram if the contact has it.
    init(contact: CNContact) {
        if contact.areKeysAvailable([CNContactGivenNameKey, CNContactFamilyNameKey] as [CNKeyDescriptor]) {
            name = [contact.givenName, contact.familyName].filter { !$0.isEmpty }.joined(separator: " ")
        }
        if contact.isKeyAvailable(CNContactPhoneNumbersKey) {
            let mobile = contact.phoneNumbers.first {
                $0.label == CNLabelPhoneNumberMobile || $0.label == CNLabelPhoneNumberiPhone
            }
            phone = (mobile ?? contact.phoneNumbers.first)?.value.stringValue ?? ""
        }
        var candidates: [String] = []
        if contact.isKeyAvailable(CNContactSocialProfilesKey) {
            for profile in contact.socialProfiles.map(\.value)
            where profile.service.localizedCaseInsensitiveContains("telegram") {
                candidates += [profile.username, profile.urlString]
            }
        }
        if contact.isKeyAvailable(CNContactUrlAddressesKey) {
            candidates += contact.urlAddresses.map { $0.value as String }.filter { $0.contains("t.me/") }
        }
        telegram = candidates.lazy.compactMap { ClientContact.telegramUsername(from: $0) }.first { !$0.isEmpty } ?? ""
    }

    static func == (lhs: ClientDraft, rhs: ClientDraft) -> Bool {
        lhs.client == rhs.client && lhs.name == rhs.name && lhs.telegram == rhs.telegram
            && lhs.phone == rhs.phone && lhs.note == rhs.note
    }
}

/// New client or edit (DESIGN V2), as TrainingLoop's custom exercise form: "Cancel" and "Done", a large title.
/// Editing adds "Archive" (or "Restore") and "Delete Client" at the bottom.
struct ClientEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var draft: ClientDraft
    private let original: ClientDraft
    @State private var pickingContact = false
    @State private var confirmingDiscard = false
    @State private var confirmingDelete = false
    private let onSave: (Client) -> Void
    private let onDelete: () -> Void

    init(draft: ClientDraft, onSave: @escaping (Client) -> Void = { _ in }, onDelete: @escaping () -> Void = {}) {
        _draft = State(initialValue: draft)
        original = draft
        self.onSave = onSave
        self.onDelete = onDelete
    }

    private var isNew: Bool { draft.client == nil }
    private var trimmedName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var username: String? { ClientContact.telegramUsername(from: draft.telegram) }
    private var canSave: Bool { !trimmedName.isEmpty && username != nil }
    private var hasChanges: Bool { draft != original }

    var body: some View {
        NavigationStack {
            Form {
                if isNew {
                    Section {
                        Button("Fill from Contacts", systemImage: "person.crop.circle") { pickingContact = true }
                    }
                }
                Section {
                    TextField("Full Name", text: $draft.name)
                        .textContentType(.name)
                        .nameLimit($draft.name)
                }
                Section {
                    HStack(spacing: 2) {
                        Text(verbatim: "@").foregroundStyle(.secondary)
                        TextField("Telegram", text: $draft.telegram)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.asciiCapable)
                    }
                    TextField("Phone", text: $draft.phone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                } header: {
                    Text("Contact")
                } footer: {
                    if username == nil {
                        Text("A Telegram username is 5–32 Latin letters, digits and _")
                            .foregroundStyle(.red)
                    } else {
                        Text("For the \"Telegram\" button when sending: it opens the chat with the client. Without it — \"Share…\".")
                    }
                }
                Section("Note") {
                    TextField("Goals, injuries, membership", text: $draft.note, axis: .vertical)
                        .lineLimit(3...10)
                        .noteLimit($draft.note)
                }
                if let client = draft.client {
                    Section {
                        Button(client.isArchived ? "Restore from Archive" : "Move to Archive") { toggleArchive(client) }
                        Button("Delete Client", role: .destructive) { confirmingDelete = true }
                    }
                }
            }
            .keyboardDismissButton()
            .navigationTitle(isNew ? "New Client" : "Client")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasChanges { confirmingDiscard = true } else { dismiss() }
                    }
                    .confirmationDialog("Discard changes?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                        Button("Discard Changes", role: .destructive) { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { save() }
                        .disabled(!canSave)
                }
            }
            .confirmationDialog("Delete \(original.name)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    onDelete()
                    dismiss()
                }
            } message: {
                Text("The card, the client's templates and sessions will be deleted from all your devices. What you sent stays with the client. If they stopped training, archive them instead.")
            }
            .background(ContactPicker(isPresented: $pickingContact) { contact in
                let picked = ClientDraft(contact: contact)
                draft.name = picked.name
                draft.phone = picked.phone
                draft.telegram = picked.telegram
            })
        }
        .interactiveDismissDisabled(hasChanges)
    }

    private func save() {
        guard canSave, let username else { return }
        let client = draft.client ?? Client(name: trimmedName)
        client.name = trimmedName
        client.telegram = username
        client.phone = draft.phone.trimmingCharacters(in: .whitespacesAndNewlines)
        client.note = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if draft.client == nil { context.insert(client) }
        context.saveOrReport()
        onSave(client)
        dismiss()
    }

    /// Takes effect at once, with the form's other edits saved too.
    private func toggleArchive(_ client: Client) {
        client.archivedAt = client.isArchived ? nil : .now
        if canSave { save() } else {
            context.saveOrReport()
            dismiss()
        }
    }
}

/// The system contact picker (DESIGN V2): no Contacts permission, only the picked contact reaches the app.
/// Presented from a hidden controller: the picker misbehaves when wrapped as a SwiftUI sheet's content.
struct ContactPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let onPick: (CNContact) -> Void

    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        context.coordinator.parent = self
        guard isPresented, host.presentedViewController == nil else { return }
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        Task { @MainActor in host.present(picker, animated: true) }
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    @MainActor
    final class Coordinator: NSObject, @preconcurrency CNContactPickerDelegate {
        var parent: ContactPicker

        init(parent: ContactPicker) { self.parent = parent }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            parent.isPresented = false
            parent.onPick(contact)
        }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
            parent.isPresented = false
        }
    }
}

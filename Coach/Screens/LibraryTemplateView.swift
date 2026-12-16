import SwiftData
import SwiftUI
import TrainingLoopCore

/// A Library template (DESIGN V5): read-only as TrainingLoop's preview (V6); ✎ opens the editor,
/// ⋯ holds Duplicate and Delete. "Assign to Client" joins at the bottom with the clients (step 3).
struct LibraryTemplateView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Query private var allExercises: [Exercise]
    let template: Template
    @State private var editing = false
    @State private var confirmingDelete = false
    @State private var limitReached = false
    /// Deleting waits until the screen is gone, so it never renders a deleted model.
    @State private var pendingDelete = false

    var body: some View {
        List {
            TemplateContentSections(definition: template.definition, lookup: ExerciseLookup(allExercises),
                                    unit: settings.weightUnit)
        }
        .navigationTitle(template.name)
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
                        if !context.duplicate(template) { limitReached = true }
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
                    Text("Clients' copies stay.")
                }
            }
        }
        .sheet(isPresented: $editing) {
            TemplateEditorView(template: template)
        }
        .templateLimitAlert(isPresented: $limitReached)
        .onDisappear {
            if pendingDelete {
                pendingDelete = false
                context.delete(template)
                context.saveOrReport()
            }
        }
    }
}

import SwiftData
import SwiftUI
import TipKit
import TrainingLoopCore

/// A template read-only (DESIGN V6): its exercises, sets and rests; ✎ opens the editor.
struct TemplatePreviewView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(WorkoutController.self) private var workouts
    @Query private var allExercises: [Exercise]
    let template: Template
    @State private var editing = false
    @State private var confirmingDelete = false
    @State private var limitReached = false
    /// Deleting waits until the screen is gone, so it never renders a deleted model.
    @State private var pendingDelete = false
    private let startTip = StartTip()

    var body: some View {
        let definition = template.definition
        let lookup = ExerciseLookup(allExercises)
        List {
            TemplateContentSections(definition: definition, coachName: template.coachName, lookup: lookup,
                                    unit: settings.weightUnit)
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                startTip.invalidate(reason: .actionPerformed)
                workouts.start(template, context: context)
            } label: {
                Label("Start", systemImage: "play.fill")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(.borderedProminent)
            .popoverTip(startTip, arrowEdge: .bottom)
            .padding()
        }
        .navigationTitle(template.name)
        .onAppear { TemplateActionsTip.openedTemplate = true }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit", systemImage: "pencil") { editing = true }
            }
            // Separate buttons, not one glass capsule (iOS 26), as elsewhere in the app.
            if #available(iOS 26, *) {
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        if !context.duplicate(template) { limitReached = true }
                    }
                    ShareTextButton(text: TextExport(exercises: allExercises, unit: settings.weightUnit)
                        .template(name: template.name, definition: definition))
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
                    context.templateDeleteMessage(template)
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
                ExampleDeletions.noteDeleted(template)
                context.keepSessionNames(of: template)
                context.delete(template)
                context.saveOrReport()
            }
        }
    }
}

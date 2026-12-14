import SwiftData
import SwiftUI
import TrainingLoopCore

/// A coach's link that has just opened the app: its preview, or why it can't be read (SPEC D29).
enum IncomingShipment: Identifiable {
    case preview(ShipmentImport.Plan)
    case failure(ShipmentError)

    var id: String {
        switch self {
        case .preview(let plan): "plan-\(plan.hashValue)"
        case .failure(let error): "error-\(error)"
        }
    }

    /// Nil for a link that isn't a shipment (another page of the site).
    @MainActor
    static func read(_ url: URL, context: ModelContext) -> IncomingShipment? {
        guard url.path().hasPrefix("/TrainingLoop/s") else { return nil }
        do {
            return .preview(ShipmentReceiver.plan(try ShipmentCodec.shipment(from: url), context: context))
        } catch let error as ShipmentError {
            return .failure(error)
        } catch {
            return .failure(.damaged)
        }
    }
}

/// What the coach sent and what taking it in will do, with one button (coach-research PLAN, decision 6).
struct ShipmentPreviewView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router
    let plan: ShipmentImport.Plan
    @State private var choices: [UUID: ShipmentImport.Choice] = [:]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let comment = plan.comment, !comment.isEmpty {
                        Text(comment)
                    }
                } header: {
                    Text("Coach: \(plan.coachName)")
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .textCase(nil)
                }
                if plan.isAlreadyTaken {
                    Section {
                        Label("Everything from this link is already here.", systemImage: "checkmark.circle")
                    }
                }
                if !plan.templates.isEmpty {
                    Section {
                        ForEach(plan.templates) { step in
                            templateRow(step)
                        }
                    } header: {
                        Text("Workouts")
                    } footer: {
                        if plan.templates.contains(where: { $0.note != nil || !$0.exerciseNotes.isEmpty }) {
                            Text("Notes are shown here only: TrainingLoop doesn't keep them in workouts yet.")
                        }
                    }
                }
                if !plan.sessions.isEmpty {
                    Section("Calendar") {
                        ForEach(plan.sessions) { step in
                            sessionRow(step)
                        }
                    }
                }
                if !plan.notableExercises.isEmpty {
                    Section("Exercises") {
                        ForEach(plan.notableExercises) { step in
                            exerciseRow(step)
                        }
                    }
                }
                if let problem = plan.limitProblem {
                    Section {
                        Label(problem == .templates
                              ? "There are too many workouts to add these. Delete some and open the link again."
                              : "There are too many custom exercises to add these. Delete some and open the link again.",
                              systemImage: "exclamationmark.triangle")
                    }
                }
            }
            .navigationTitle("From Your Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !plan.isAlreadyTaken {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    if plan.isAlreadyTaken {
                        dismiss()
                    } else {
                        accept()
                    }
                } label: {
                    Text(plan.isAlreadyTaken ? "Done" : "Accept")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
                .disabled(plan.limitProblem != nil && !plan.isAlreadyTaken)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(.bar)
            }
        }
    }

    private func accept() {
        ShipmentReceiver.accept(plan, choices: choices, context: context)
        let today = CalendarDay(.now, calendar: .current)
        let days = plan.sessions.map(\.session.day)
        if let day = days.filter({ $0 >= today }).min() ?? days.max() {
            router.show(day)
        } else {
            router.tab = .workouts
        }
        dismiss()
    }

    // MARK: Rows

    private func templateRow(_ step: ShipmentImport.TemplateStep) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(step.name)
                    .font(.body.weight(.semibold))
                Spacer()
                Text(templateStatus(step.status))
                    .font(.subheadline)
                    .foregroundStyle(step.status == .unchanged ? .secondary : Color.accentColor)
            }
            Text("\(step.definition.exercises.count) exercises")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if step.status == .editedByTrainee {
                if let mine = step.storedName, mine != step.name {
                    Text("Yours: \(mine)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Picker("You changed it too", selection: Binding(
                    get: { choices[step.id] ?? .replace },
                    set: { choices[step.id] = $0 })) {
                    Text("Replace with the coach's").tag(ShipmentImport.Choice.replace)
                    Text("Keep mine, add the coach's as new").tag(ShipmentImport.Choice.keepMine)
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }
            ForEach(([step.note].compactMap { $0 } + step.exerciseNotes).filter { !$0.isEmpty }, id: \.self) { note in
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func templateStatus(_ status: ShipmentImport.TemplateStep.Status) -> LocalizedStringKey {
        switch status {
        case .new: "shipment.template.new"
        case .unchanged: "Already here"
        case .changedByCoach: "Updated by the coach"
        case .editedByTrainee: "You changed it too"
        }
    }

    private func sessionRow(_ step: ShipmentImport.SessionStep) -> some View {
        let session = step.session
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(session.name)
                HStack(spacing: 4) {
                    Text(session.day.date(in: .current), format: .dateTime.weekday(.abbreviated).day().month())
                    if let minute = session.minuteOfDay {
                        Text(Session.date(ofMinute: minute), format: .dateTime.hour().minute())
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Text(sessionStatus(step.action))
                .font(.subheadline)
                .foregroundStyle(step.action == .create || step.action == .update ? Color.accentColor : .secondary)
                .multilineTextAlignment(.trailing)
        }
    }

    private func sessionStatus(_ action: ShipmentImport.SessionStep.Action) -> LocalizedStringKey {
        switch action {
        case .create: "New"
        case .update: "Will be updated"
        case .unchanged: "Already here"
        case .keepDone: "Done, stays as it is"
        }
    }

    private func exerciseRow(_ step: ShipmentImport.ExerciseStep) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(exerciseName(step))
            Spacer()
            Text(exerciseStatus(step))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }

    private func exerciseName(_ step: ShipmentImport.ExerciseStep) -> String {
        if let builtin = step.builtin {
            return builtin.name(languageCode: Bundle.main.preferredLocalizations.first ?? "en")
        }
        return step.sentName ?? step.custom?.name ?? ""
    }

    private func exerciseStatus(_ step: ShipmentImport.ExerciseStep) -> LocalizedStringKey {
        switch step.action {
        case .create, .createBuiltin:
            if let name = step.custom?.name, step.sentName != nil { return "New, as “\(name)”" }
            return "New"
        case .use: return "Already yours"
        case .show: return "Will show in Exercises again"
        case .restore: return "Back from the Archive"
        }
    }
}

/// Why a coach's link can't be taken in, and what to do about it.
struct ShipmentErrorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let error: ShipmentError

    static let appStoreURL = URL(string: "https://apps.apple.com/app/id6837618686")!

    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label(title, systemImage: error == .newerVersion ? "arrow.down.app" : "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                if error == .newerVersion {
                    Button("Open App Store") { openURL(Self.appStoreURL) }
                        .buttonStyle(.borderedProminent)
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var title: LocalizedStringKey {
        switch error {
        case .damaged: "The link is damaged"
        case .newerVersion: "Update TrainingLoop"
        case .tooLarge: "The link is too large"
        case .notAShipment: "This link has no workout"
        }
    }

    private var message: LocalizedStringKey {
        switch error {
        case .damaged: "Ask your coach to send it again: long messages sometimes get cut on the way."
        case .newerVersion: "This link was made by a newer version. Update the app to open it."
        case .tooLarge: "Ask your coach to send the workouts in several links."
        case .notAShipment: "Ask your coach to send the whole link."
        }
    }
}

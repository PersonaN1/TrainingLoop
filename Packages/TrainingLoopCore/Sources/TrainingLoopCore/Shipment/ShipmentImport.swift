import Foundation

/// Taking a coach's shipment in (SPEC D29, TECH T15; coach-research PLAN, decisions 5, 7, 23, 27). Works on plain
/// values, so every rule is tested without a store: the app describes its store as a `Store`, shows the `Plan` on
/// the preview screen and applies its `operations(choices:)`.
///
/// - Exercises: a built-in one by its number; the coach's own one by name when Measure and Weighted agree, else a new
///   one named "Name (2)"; one from the Archive comes back, a hidden built-in one is shown again.
/// - Templates keep the coach's ID. A new ID is created; a known one the coach hasn't changed since is left alone;
///   one the coach changed is replaced, unless the trainee edited it too: then the trainee chooses to replace it or
///   to keep theirs (it becomes their own template) and take the coach's as a new one.
/// - Sessions keep the coach's ID: a new one is created (also one the trainee deleted), an open one takes the coach's
///   version, one with a saved workout isn't touched.
public enum ShipmentImport {
    // MARK: What the store holds

    public struct StoredExercise: Hashable, Sendable {
        public var id: UUID
        public var builtinKey: String?
        /// Every name it answers to (`Exercise.allNames`: a built-in one in every language).
        public var names: [String]
        public var measure: Measure
        public var weighted: Bool
        public var bySide: Bool
        public var isHidden: Bool
        public var isArchived: Bool

        public init(id: UUID, builtinKey: String? = nil, names: [String], measure: Measure, weighted: Bool,
                    bySide: Bool = false, isHidden: Bool = false, isArchived: Bool = false) {
            self.id = id
            self.builtinKey = builtinKey
            self.names = names
            self.measure = measure
            self.weighted = weighted
            self.bySide = bySide
            self.isHidden = isHidden
            self.isArchived = isArchived
        }
    }

    /// A template as it came from the coach, kept with it (`Template.receivedData`): tells the trainee's edits
    /// from the coach's changes.
    public struct Received: Codable, Hashable, Sendable {
        /// The coach's name for it.
        public var sentName: String
        /// The name it got here: the coach's, or "Name 2" when the trainee already had a "Name".
        public var storedName: String
        public var definition: TemplateDefinition

        public init(sentName: String, storedName: String, definition: TemplateDefinition) {
            self.sentName = sentName
            self.storedName = storedName
            self.definition = definition
        }
    }

    public struct StoredTemplate: Hashable, Sendable {
        public var id: UUID
        public var name: String
        public var definition: TemplateDefinition
        /// Nil for the trainee's own templates.
        public var received: Received?

        public init(id: UUID, name: String, definition: TemplateDefinition, received: Received? = nil) {
            self.id = id
            self.name = name
            self.definition = definition
            self.received = received
        }
    }

    public struct StoredSession: Hashable, Sendable {
        public var id: UUID
        public var day: CalendarDay
        public var minuteOfDay: Int?
        public var templateID: UUID?
        public var name: String
        public var coachName: String?
        public var coachID: UUID?
        /// A saved workout counts for it (done or moved, SPEC D26): it isn't touched.
        public var isDone: Bool

        public init(id: UUID, day: CalendarDay, minuteOfDay: Int? = nil, templateID: UUID? = nil, name: String = "",
                    coachName: String? = nil, coachID: UUID? = nil, isDone: Bool = false) {
            self.id = id
            self.day = day
            self.minuteOfDay = minuteOfDay
            self.templateID = templateID
            self.name = name
            self.coachName = coachName
            self.coachID = coachID
            self.isDone = isDone
        }
    }

    public struct Store: Sendable {
        public var exercises: [StoredExercise]
        public var templates: [StoredTemplate]
        public var sessions: [StoredSession]

        public init(exercises: [StoredExercise] = [], templates: [StoredTemplate] = [], sessions: [StoredSession] = []) {
            self.exercises = exercises
            self.templates = templates
            self.sessions = sessions
        }
    }

    // MARK: The plan the preview shows

    public struct ExerciseStep: Hashable, Sendable, Identifiable {
        public enum Action: Hashable, Sendable {
            /// Found, nothing changes.
            case use
            /// A hidden built-in exercise is shown again.
            case show
            /// A custom exercise comes back from the Archive.
            case restore
            /// The built-in row is missing from the store (not synced yet): made from the catalog.
            case createBuiltin
            /// The coach's exercise is new here; `name` may carry a suffix.
            case create
        }

        /// `Exercise.id` the templates refer to: the found one's, or the new one's.
        public var exerciseID: UUID
        public var builtin: BuiltinExercise?
        /// The coach's own exercise as sent, with the name it gets here.
        public var custom: Shipment.CustomExercise?
        /// The coach's name for a custom one, when it gets another name here ("Name (2)").
        public var sentName: String?
        public var action: Action
        /// The coach's own exercise matched one the trainee has, by name (it may be a built-in one).
        public var isMatchedByName = false

        public var id: UUID { exerciseID }
    }

    public struct TemplateStep: Hashable, Sendable, Identifiable {
        public enum Status: Hashable, Sendable {
            case new
            /// Already here as the coach sent it: nothing to do.
            case unchanged
            /// The coach changed it, the trainee didn't: replaced.
            case changedByCoach
            /// Both changed it: the trainee chooses (`Choice`).
            case editedByTrainee
        }

        /// The coach's template ID, kept here.
        public var id: UUID
        /// The name it gets: the coach's, made unique among the other templates.
        public var name: String
        public var definition: TemplateDefinition
        public var received: Received
        public var status: Status
        /// The trainee's current name, for "You changed …".
        public var storedName: String?
        /// Note to the whole template; TrainingLoop has no field for it yet, so it's only shown.
        public var note: String?
        public var exerciseNotes: [String]
    }

    /// For a template the trainee edited after it came (decision 23).
    public enum Choice: Hashable, Sendable {
        /// The coach's version takes its place (the default).
        case replace
        /// The trainee's version stays as their own template under a new ID; the coach's comes as a new template.
        case keepMine
    }

    public struct SessionStep: Hashable, Sendable, Identifiable {
        public enum Action: Hashable, Sendable {
            case create
            case update
            case unchanged
            /// A saved workout counts for it: left as it is.
            case keepDone
        }

        public var session: PlannedSession
        public var action: Action
        public var id: UUID { session.id }
    }

    /// A session as it will be stored.
    public struct PlannedSession: Hashable, Sendable {
        public var id: UUID
        public var day: CalendarDay
        public var minuteOfDay: Int?
        public var templateID: UUID?
        /// The template's name for a session with one (kept if the template is deleted), else the session's own.
        public var name: String
    }

    public enum LimitProblem: Hashable, Sendable {
        /// More templates than `Limits.maxTemplates`.
        case templates
        /// More custom exercises than `Limits.maxCustomExercises`.
        case customExercises
    }

    public struct Plan: Hashable, Sendable {
        public var coachName: String
        public var coachID: UUID?
        public var comment: String?
        /// One per exercise the shipment uses, in order of first use.
        public var exercises: [ExerciseStep]
        public var templates: [TemplateStep]
        public var sessions: [SessionStep]
        /// Taking it in would go over a limit: the preview says so and can't accept.
        public var limitProblem: LimitProblem?
        /// Names the trainee's templates have now, for the coach's copy under "keep mine".
        var otherTemplateNames: [String]

        /// The same link opened again: all of it is already here.
        public var isAlreadyTaken: Bool {
            exercises.allSatisfy { $0.action == .use }
                && templates.allSatisfy { $0.status == .unchanged }
                && sessions.allSatisfy { $0.action == .unchanged || $0.action == .keepDone }
        }

        /// The exercises the preview lists: new ones, ones matched by name, shown and restored ones.
        public var notableExercises: [ExerciseStep] {
            exercises.filter { $0.action != .use || $0.isMatchedByName }
        }
    }

    // MARK: Planning

    public static func plan(_ shipment: Shipment, store: Store) -> Plan {
        var exerciseSteps: [ExerciseStep] = []
        var fits: [Shipment.ExerciseRef: Fit] = [:]
        var takenExerciseNames = store.exercises.flatMap(\.names)

        for ref in shipment.templates.flatMap(\.exercises).map(\.ref) where fits[ref] == nil {
            let step: ExerciseStep
            switch ref {
            case .builtin(let number):
                // The codec has checked every number against the catalog.
                guard let builtin = BuiltinExercises.exercise(number: number) else { continue }
                step = builtinStep(builtin, store: store)
            case .custom(let index):
                step = customStep(shipment.customExercises[index], store: store, taken: &takenExerciseNames)
            }
            exerciseSteps.append(step)
            fits[ref] = Fit(step: step, store: store)
        }

        var templateNames = store.templates.map { ($0.id, $0.name) }
        var templateSteps: [TemplateStep] = []
        for incoming in shipment.templates {
            let definition = definition(of: incoming, fits: fits)
            let stored = store.templates.first { $0.id == incoming.id }
            let others = templateNames.filter { $0.0 != incoming.id }.map(\.1)
            let status = status(of: stored, sentName: incoming.name, definition: definition)
            let name = status == .unchanged ? stored?.name ?? incoming.name
                : TemplateNaming.unique(incoming.name, among: others)
            templateNames.removeAll { $0.0 == incoming.id }
            templateNames.append((incoming.id, name))
            templateSteps.append(TemplateStep(
                id: incoming.id, name: name, definition: definition,
                received: Received(sentName: incoming.name, storedName: name, definition: definition),
                status: status, storedName: stored?.name, note: incoming.note,
                exerciseNotes: incoming.exercises.compactMap(\.note).filter { !$0.isEmpty }))
        }

        let names = Dictionary(templateSteps.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let sessionSteps = shipment.sessions.map { incoming -> SessionStep in
            let planned = PlannedSession(
                id: incoming.id, day: incoming.day, minuteOfDay: incoming.minuteOfDay, templateID: incoming.templateID,
                name: incoming.templateID.flatMap { names[$0] } ?? incoming.name ?? "")
            return SessionStep(session: planned, action: action(for: planned, stored: store.sessions.first { $0.id == incoming.id },
                                                                coachName: shipment.coachName, coachID: shipment.coachID))
        }

        let newTemplates = templateSteps.filter { $0.status == .new || $0.status == .editedByTrainee }.count
        let newCustoms = exerciseSteps.filter { $0.action == .create }.count
        let customs = store.exercises.filter { $0.builtinKey == nil }.count
        let limitProblem: LimitProblem? = store.templates.count + newTemplates > Limits.maxTemplates ? .templates
            : customs + newCustoms > Limits.maxCustomExercises ? .customExercises : nil

        return Plan(coachName: shipment.coachName, coachID: shipment.coachID, comment: shipment.comment,
                    exercises: exerciseSteps, templates: templateSteps, sessions: sessionSteps,
                    limitProblem: limitProblem, otherTemplateNames: store.templates.map(\.name))
    }

    private static func builtinStep(_ builtin: BuiltinExercise, store: Store) -> ExerciseStep {
        let stored = store.exercises.first { $0.builtinKey == builtin.key }
            ?? store.exercises.first { $0.id == builtin.exerciseID }
        guard let stored else {
            return ExerciseStep(exerciseID: builtin.exerciseID, builtin: builtin, action: .createBuiltin)
        }
        return ExerciseStep(exerciseID: stored.id, builtin: builtin, action: stored.isHidden ? .show : .use)
    }

    /// By name, then by "Name (2)", "Name (3)"…: an earlier shipment may have made one with a suffix.
    private static func customStep(_ sent: Shipment.CustomExercise, store: Store, taken: inout [String]) -> ExerciseStep {
        let base = ExerciseName.cleaned(sent.name)
        let candidates = store.exercises.compactMap { stored -> (rank: Int, exercise: StoredExercise)? in
            stored.names.lazy.compactMap { suffixRank(of: $0, base: base) }.min().map { ($0, stored) }
        }.sorted { $0.rank < $1.rank }
        if let match = candidates.first(where: { $0.exercise.measure == sent.measure && $0.exercise.weighted == sent.weighted }) {
            let found = match.exercise
            var custom = sent
            custom.name = found.builtinKey == nil ? found.names.first ?? base : base
            let builtin = found.builtinKey.flatMap(BuiltinExercises.exercise(key:))
            let action: ExerciseStep.Action = found.isArchived ? .restore : found.isHidden ? .show : .use
            return ExerciseStep(exerciseID: found.id, builtin: builtin, custom: builtin == nil ? custom : nil,
                                sentName: builtin == nil ? (custom.name == sent.name ? nil : sent.name) : nil,
                                action: action, isMatchedByName: true)
        }
        var custom = sent
        custom.name = ExerciseName.problem(base, otherNames: taken) == .duplicate
            ? ExerciseName.copyName(of: base, otherNames: taken) : base
        taken.append(custom.name)
        return ExerciseStep(exerciseID: UUID(), custom: custom, sentName: custom.name == sent.name ? nil : sent.name,
                            action: .create)
    }

    /// 1 for the name itself, n for "Name (n)", nil for any other name.
    private static func suffixRank(of name: String, base: String) -> Int? {
        let key = ExerciseName.key(name), baseKey = ExerciseName.key(base)
        if key == baseKey { return 1 }
        guard key.hasSuffix(")"), let open = key.lastIndex(of: "(") else { return nil }
        let head = key[..<open].trimmingCharacters(in: .whitespaces)
        guard let number = Int(key[key.index(after: open)..<key.index(before: key.endIndex)]), number >= 2 else { return nil }
        // A long name was cut to fit the suffix.
        return head == baseKey || (baseKey.hasPrefix(head) && key.count >= Limits.maxNameLength) ? number : nil
    }

    /// How a referenced exercise records its sets here.
    private struct Fit {
        var exerciseID: UUID
        var measure: Measure
        var weighted: Bool
        var bySide: Bool

        init(step: ExerciseStep, store: Store) {
            exerciseID = step.exerciseID
            if let stored = store.exercises.first(where: { $0.id == step.exerciseID }) {
                measure = stored.measure
                weighted = stored.weighted
                bySide = stored.bySide
            } else if let custom = step.custom {
                measure = custom.measure
                weighted = custom.weighted
                bySide = custom.bySide
            } else {
                measure = step.builtin?.measure ?? .reps
                weighted = step.builtin?.weighted ?? false
                bySide = step.builtin?.bySide ?? false
            }
        }
    }

    /// The template with this store's exercises; sets keep only what each exercise records, as in the editor.
    private static func definition(of template: Shipment.Template, fits: [Shipment.ExerciseRef: Fit]) -> TemplateDefinition {
        func exercise(_ sent: Shipment.Exercise) -> TemplateExercise? {
            guard let fit = fits[sent.ref] else { return nil }
            return TemplateExercise(
                exerciseID: fit.exerciseID,
                sets: sent.sets.map { $0.fitted(measure: fit.measure, weighted: fit.weighted, bothSides: fit.bySide) },
                restSeconds: sent.restSeconds)
        }
        return TemplateDefinition(items: template.items.compactMap { item -> TemplateItem? in
            switch item {
            case .exercise(let sent):
                return exercise(sent).map(TemplateItem.exercise)
            case .superset(let sent):
                return .superset(TemplateSuperset(exercises: sent.exercises.compactMap(exercise),
                                                  restWithinSeconds: sent.restWithinSeconds,
                                                  restAfterSeconds: sent.restAfterSeconds))
            }
        })
    }

    private static func status(of stored: StoredTemplate?, sentName: String, definition: TemplateDefinition)
        -> TemplateStep.Status {
        guard let stored else { return .new }
        guard let received = stored.received else {
            // Has the coach's ID but nothing to compare with: the same content is the same template.
            return stored.name == sentName && stored.definition.hasSameContent(as: definition) ? .unchanged : .editedByTrainee
        }
        if received.sentName == sentName && received.definition.hasSameContent(as: definition) { return .unchanged }
        let editedHere = stored.name != received.storedName || !stored.definition.hasSameContent(as: received.definition)
        return editedHere ? .editedByTrainee : .changedByCoach
    }

    private static func action(for planned: PlannedSession, stored: StoredSession?, coachName: String, coachID: UUID?)
        -> SessionStep.Action {
        guard let stored else { return .create }
        if stored.isDone { return .keepDone }
        let same = stored.day == planned.day && stored.minuteOfDay == planned.minuteOfDay
            && stored.templateID == planned.templateID && stored.coachName == coachName && stored.coachID == coachID
            && (planned.templateID != nil || stored.name == planned.name)
        return same ? .unchanged : .update
    }

    // MARK: Applying

    public enum Operation: Hashable, Sendable {
        case createBuiltinExercise(BuiltinExercise)
        case createExercise(id: UUID, Shipment.CustomExercise)
        case showExercise(UUID)
        case restoreExercise(UUID)
        /// Keep mine: the trainee's template moves to `newID` and becomes their own (no coach, nothing received).
        case detachTemplate(id: UUID, newID: UUID)
        case createTemplate(id: UUID, name: String, definition: TemplateDefinition, received: Received)
        case replaceTemplate(id: UUID, name: String, definition: TemplateDefinition, received: Received)
        case createSession(PlannedSession)
        case updateSession(PlannedSession)
    }
}

extension ShipmentImport.Plan {
    /// What to do in the store, in order; `choices` by template ID for `editedByTrainee` (replace when missing).
    public func operations(choices: [UUID: ShipmentImport.Choice] = [:]) -> [ShipmentImport.Operation] {
        var operations: [ShipmentImport.Operation] = exercises.compactMap { step in
            switch step.action {
            case .use: nil
            case .show: .showExercise(step.exerciseID)
            case .restore: .restoreExercise(step.exerciseID)
            case .createBuiltin: step.builtin.map(ShipmentImport.Operation.createBuiltinExercise)
            case .create: step.custom.map { .createExercise(id: step.exerciseID, $0) }
            }
        }
        var names = otherTemplateNames
        var finalNames: [UUID: String] = [:]
        for step in templates {
            switch step.status {
            case .unchanged:
                continue
            case .new:
                operations.append(.createTemplate(id: step.id, name: step.name, definition: step.definition,
                                                  received: step.received))
            case .changedByCoach:
                operations.append(.replaceTemplate(id: step.id, name: step.name, definition: step.definition,
                                                   received: step.received))
            case .editedByTrainee:
                if choices[step.id] == .keepMine {
                    // The trainee's keeps its name; the coach's takes a free one next to it.
                    let name = TemplateNaming.unique(step.received.sentName, among: names)
                    var received = step.received
                    received.storedName = name
                    operations.append(.detachTemplate(id: step.id, newID: UUID()))
                    operations.append(.createTemplate(id: step.id, name: name, definition: step.definition,
                                                      received: received))
                    finalNames[step.id] = name
                } else {
                    operations.append(.replaceTemplate(id: step.id, name: step.name, definition: step.definition,
                                                       received: step.received))
                }
            }
            names.append(finalNames[step.id] ?? step.name)
        }
        for step in sessions {
            var session = step.session
            if let id = session.templateID, let name = finalNames[id] { session.name = name }
            switch step.action {
            case .create: operations.append(.createSession(session))
            case .update: operations.append(.updateSession(session))
            case .unchanged, .keepDone: break
            }
        }
        return operations
    }
}

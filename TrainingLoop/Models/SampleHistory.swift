#if DEBUG
import Foundation
import SwiftData
import TrainingLoopCore

/// Debug builds only: ten weeks of workouts from the templates, for working on History and for the
/// App Store screenshots (docs/APPSTORE.md). Launch with `-SampleHistory YES`; does nothing once History has workouts.
/// `-FullHistory YES` fills History to the limit instead, for checking speed (TECH T12).
enum SampleHistory {
    @MainActor
    static func insertIfRequested(_ context: ModelContext) {
        if UserDefaults.standard.bool(forKey: "FullHistory"), context.finishedWorkoutCount() == 0 {
            let exercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
            let weighted = exercises.filter { $0.weighted && $0.measure == .reps }.sorted { $0.name < $1.name }
            insertFull(Array(weighted.prefix(20)).map(\.id), into: context)
            RecordRecount.start(weighted.map(\.id), context: context)
            return
        }
        if UserDefaults.standard.bool(forKey: "TimedHistory"), context.finishedWorkoutCount() == 0 {
            insertTimed(into: context)
            return
        }
        guard UserDefaults.standard.bool(forKey: "SampleHistory"), context.finishedWorkoutCount() == 0,
              let templates = try? context.fetch(FetchDescriptor<Template>(sortBy: [SortDescriptor(\.sortIndex)])),
              !templates.isEmpty,
              let exercises = try? context.fetch(FetchDescriptor<Exercise>())
        else { return }
        let byID = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        var number = 0
        for daysAgo in stride(from: 70, through: 0, by: -1) where daysAgo % 7 == 1 || daysAgo % 7 == 3 || daysAgo % 7 == 5 {
            guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: today),
                  let start = calendar.date(bySettingHour: 18, minute: 5 * (number % 6), second: 0, of: day)
            else { continue }
            let template = templates[number % templates.count]
            insert(template, startedAt: start, progress: Double(70 - daysAgo) / 70, lightDay: number % 7 == 4,
                   exercises: byID, into: context)
            number += 1
        }
        context.saveOrReport()
        context.refreshRecords(of: exercises.map(\.id))
    }

    @MainActor
    private static func insert(_ template: Template, startedAt: Date, progress: Double, lightDay: Bool,
                               exercises: [UUID: Exercise], into context: ModelContext) {
        let definition = template.definition
        let workout = Workout(name: template.name, startedAt: startedAt, templateID: template.id)
        workout.isActive = false
        workout.endedAt = startedAt.addingTimeInterval(TimeInterval(definition.estimatedSeconds))
        context.insert(workout)
        var order = 0
        for (groupIndex, item) in definition.items.enumerated() {
            for planned in item.exercises {
                let entry = WorkoutEntry(exerciseID: planned.exerciseID, order: order, restSeconds: planned.restSeconds)
                entry.supersetGroup = item.isSuperset ? groupIndex : nil
                workout.entries?.append(entry)
                let key = exercises[planned.exerciseID]?.builtinKey
                let weight = key.flatMap { weightKg($0, progress: progress) }.map { lightDay ? $0 - 5 : $0 }
                for (index, set) in planned.sets.enumerated() {
                    entry.sets?.append(WorkoutSet(order: index, reps: set.reps.map { weight == nil ? grown($0, progress: progress) : $0 },
                                                  seconds: set.seconds.map { grown($0, progress: progress) },
                                                  weightKg: weight,
                                                  exerciseID: planned.exerciseID, workoutStartedAt: startedAt))
                }
                order += 1
            }
        }
        workout.updateTotals()
        template.lastPerformedAt = max(template.lastPerformedAt ?? .distantPast, startedAt)
    }

    /// `Limits.maxWorkouts` workouts (≈ 60k sets), one a day back from yesterday: five of the exercises
    /// in turn, four sets each, weights rising and falling. Record counts are left to the caller.
    static func insertFull(_ exerciseIDs: [UUID], into context: ModelContext,
                           count: Int = Limits.maxWorkouts) {
        guard !exerciseIDs.isEmpty else { return }
        let perWorkout = min(5, exerciseIDs.count)
        let today = Calendar.current.startOfDay(for: .now)
        for number in 0..<count {
            let daysAgo = count - number
            let start = today.addingTimeInterval(TimeInterval(-daysAgo * 86_400 + 18 * 3600))
            let workout = Workout(name: "Workout \(number % 3 + 1)", startedAt: start)
            workout.isActive = false
            workout.endedAt = start.addingTimeInterval(3600)
            context.insert(workout)
            for order in 0..<perWorkout {
                let exerciseID = exerciseIDs[(number + order * 4) % exerciseIDs.count]
                let entry = WorkoutEntry(exerciseID: exerciseID, order: order, restSeconds: 90)
                workout.entries?.append(entry)
                let weight = 40 + Double(number % 400) / 10
                for index in 0..<4 {
                    entry.sets?.append(WorkoutSet(order: index, reps: 8 - index, weightKg: weight,
                                                  exerciseID: exerciseID, workoutStartedAt: start))
                }
            }
            workout.updateTotals()
            if number % 250 == 249 { context.saveOrReport() }
        }
        context.saveOrReport()
    }

    /// `-TimedHistory YES`: half a year of reps in a set time (SPEC D27) — push-ups mostly in a minute,
    /// kettlebell swings over six times with the weight rising, a wall sit on time.
    @MainActor
    private static func insertTimed(into context: ModelContext) {
        let pushUps = Exercise(name: "Тест отжимания", measure: .repsAndTime, weighted: false,
                               primaryGroup: .chest, equipment: .bodyweight)
        let swings = Exercise(name: "Тест махи", measure: .repsAndTime, weighted: true,
                              primaryGroup: .fullBody, equipment: .kettlebell)
        let wallSit = Exercise(name: "Тест стульчик", measure: .time, weighted: false, primaryGroup: .legs,
                               equipment: .bodyweight)
        [pushUps, swings, wallSit].forEach(context.insert)
        let today = Calendar.current.startOfDay(for: .now)
        let pushUpTimes = [60, 60, 60, 45, 30, 60, 45]
        let swingTimes = [60, 45, 60, 30, 90, 60, 45, 120, 20]
        for number in 0..<90 {
            let start = today.addingTimeInterval(TimeInterval(-(180 - number * 2) * 86_400 + 18 * 3600))
            let workout = Workout(name: "Conditioning", startedAt: start)
            workout.isActive = false
            workout.endedAt = start.addingTimeInterval(1800)
            context.insert(workout)
            let progress = Double(number) / 90
            func add(_ exercise: Exercise, order: Int, sets: [(reps: Int?, seconds: Int, kg: Double?)]) {
                let entry = WorkoutEntry(exerciseID: exercise.id, order: order, restSeconds: 60)
                workout.entries?.append(entry)
                for (index, set) in sets.enumerated() {
                    entry.sets?.append(WorkoutSet(order: index, reps: set.reps, seconds: set.seconds, weightKg: set.kg,
                                                  exerciseID: exercise.id, workoutStartedAt: start))
                }
            }
            let pushSeconds = pushUpTimes[number % pushUpTimes.count]
            let pushReps = Int(Double(pushSeconds) * (0.35 + 0.15 * progress)) + number % 3
            add(pushUps, order: 0, sets: (0..<3).map { (pushReps - $0 * 2, pushSeconds, nil) })
            if number % 2 == 0 {
                let swingSeconds = swingTimes[(number / 2) % swingTimes.count]
                let kg: Double? = number % 10 == 4 ? nil : 12 + Double(Int(progress * 4)) * 4
                let swingReps = Int(Double(swingSeconds) * 0.4) + (kg == nil ? 6 : 0)
                add(swings, order: 1, sets: (0..<2).map { (swingReps - $0, swingSeconds, kg) })
            }
            if number % 3 == 0 {
                add(wallSit, order: 2, sets: [(nil, 45 + number, nil), (nil, 40 + number, nil)])
            }
            workout.updateTotals()
        }
        context.saveOrReport()
        context.refreshRecords(of: [pushUps.id, swings.id, wallSit.id])
    }

    /// Barbell work grows by its own range over the ten weeks, in 2.5 kg steps, 5 kg less on a light day;
    /// bodyweight work has no weight.
    private static let weightRanges: [String: (from: Double, to: Double)] = [
        "barbell_back_squat": (60, 85), "barbell_bench_press": (45, 62.5), "barbell_row": (40, 55),
        "overhead_press": (27.5, 37.5), "romanian_deadlift": (50, 72.5),
    ]

    private static func weightKg(_ key: String, progress: Double) -> Double? {
        guard let range = weightRanges[key] else { return nil }
        return ((range.from + (range.to - range.from) * progress) / 2.5).rounded(.down) * 2.5
    }

    /// Bodyweight reps of 10 and more and plank time grow by about a third over the ten weeks.
    private static func grown(_ planned: Int, progress: Double) -> Int {
        planned >= 10 ? Int((Double(planned) * (1 + progress / 3)).rounded()) : planned
    }
}
#endif

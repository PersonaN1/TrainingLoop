import SwiftUI
import TrainingLoopCore

extension MuscleGroup {
    var title: String {
        switch self {
        case .chest: String(localized: "Chest")
        case .back: String(localized: "Back")
        case .shoulders: String(localized: "Shoulders")
        case .arms: String(localized: "Arms")
        case .legs: String(localized: "Legs")
        case .abs: String(localized: "Abs")
        case .neck: String(localized: "Neck")
        case .fullBody: String(localized: "group.fullBody", defaultValue: "Full Body")
        case .other: String(localized: "Other")
        }
    }
}

extension Muscle {
    var title: String {
        switch self {
        case .upperChest: String(localized: "Upper Chest")
        case .midChest: String(localized: "Mid Chest")
        case .lowerChest: String(localized: "Lower Chest")
        case .lats: String(localized: "Lats")
        case .midBack: String(localized: "Mid Back")
        case .traps: String(localized: "Traps")
        case .lowerBack: String(localized: "Lower Back")
        case .frontDelts: String(localized: "Front Delts")
        case .sideDelts: String(localized: "Side Delts")
        case .rearDelts: String(localized: "Rear Delts")
        case .biceps: String(localized: "Biceps")
        case .triceps: String(localized: "Triceps")
        case .forearms: String(localized: "Forearms")
        case .quads: String(localized: "Quads")
        case .hamstrings: String(localized: "Hamstrings")
        case .glutes: String(localized: "Glutes")
        case .adductors: String(localized: "Adductors")
        case .calves: String(localized: "Calves")
        case .rectusAbs: String(localized: "Rectus Abs")
        case .obliques: String(localized: "Obliques")
        }
    }
}

extension [Muscle] {
    /// "Quads, Glutes".
    var titles: String { map(\.title).joined(separator: ", ") }
}

extension Equipment {
    var title: String {
        switch self {
        case .bodyweight: String(localized: "Bodyweight")
        case .barbell: String(localized: "Barbell")
        case .dumbbell: String(localized: "Dumbbells")
        case .kettlebell: String(localized: "Kettlebell")
        case .machine: String(localized: "Machine")
        case .band: String(localized: "Band")
        case .other: String(localized: "Other")
        }
    }
}

extension Measure {
    /// "Exercise type" in the form (DESIGN V10): users never see the word "measure".
    var title: String {
        switch self {
        case .reps: String(localized: "For Reps")
        case .time: String(localized: "For Time")
        case .repsAndTime: String(localized: "Reps and Time")
        }
    }
}

extension ExerciseSummary {
    /// "Barbell · 14 workouts · 80 kg × 6" or "Barbell · not done yet" (DESIGN V10).
    func line(equipment: Equipment, unit: WeightUnit) -> String {
        guard workoutCount > 0 else {
            return "\(equipment.title) · \(String(localized: "not done yet"))"
        }
        var parts = [equipment.title, String(localized: "\(workoutCount) workouts")]
        if let best { parts.append(best.text(equipment: equipment, unit: unit)) }
        return parts.joined(separator: " · ")
    }
}

extension ExerciseSummary.Best {
    func text(equipment: Equipment, unit: WeightUnit) -> String {
        switch self {
        case .weight(let kg, let reps):
            // On a bodyweight exercise the weight is added to the body: "+10 kg × 6".
            let sign = equipment == .bodyweight ? "+" : ""
            return sign + unit.weightText(kg) + " × \(reps)"
        case .reps(let reps):
            return reps.formatted()
        case .seconds(let seconds):
            return Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
        case .repsIn(let reps, let seconds, let kg):
            let value = kg.map { unit.weightText($0) + " × \(reps)" } ?? reps.formatted()
            return RepsInTimeText.text(value, seconds: seconds)
        }
    }
}

extension WeightUnit {
    /// "62.5 kg" / "137.79 lb", up to two decimals.
    func weightText(_ kilograms: Double) -> String {
        let value = fromKilograms(kilograms).formatted(.number.precision(.fractionLength(0...2)))
        return switch self {
        case .kg: String(localized: "\(value) kg")
        case .lb: String(localized: "\(value) lb")
        }
    }
}

extension View {
    /// Keeps a name within `Limits.maxNameLength` characters while typing (SPEC D15).
    func nameLimit(_ text: Binding<String>) -> some View {
        onChange(of: text.wrappedValue) { _, newValue in
            let capped = newValue.cappedName
            if capped != newValue { text.wrappedValue = capped }
        }
    }

    /// Keeps a note within `Limits.maxNoteLength` characters while typing (SPEC D15).
    func noteLimit(_ text: Binding<String>) -> some View {
        onChange(of: text.wrappedValue) { _, newValue in
            let capped = newValue.cappedNote
            if capped != newValue { text.wrappedValue = capped }
        }
    }

    /// Shown when adding a custom exercise is refused at the limit (SPEC D8).
    func exerciseLimitAlert(isPresented: Binding<Bool>) -> some View {
        alert("Exercise limit reached", isPresented: isPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("You can keep up to \(Limits.maxCustomExercises) custom exercises. Delete unused ones to add a new one.")
        }
    }
}

/// "25 in 60 s", "16 kg × 25 in 60 s" (SPEC D27).
enum RepsInTimeText {
    static func text(_ value: String, seconds: Int) -> String {
        String(localized: "\(value) in \(secondsText(seconds))")
    }

    /// "60 s", "1:30" from a minute and a half on.
    static func secondsText(_ seconds: Int) -> String {
        seconds < 90 ? String(localized: "\(seconds) s")
            : Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }
}

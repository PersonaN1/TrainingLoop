import CryptoKit
import Foundation
import Testing
@testable import TrainingLoopCore

struct BuiltinExerciseNumbersTests {
    @Test func everyExerciseHasAUniqueNumber() {
        let numbers = BuiltinExercises.all.map(\.number)
        #expect(Set(numbers).count == numbers.count)
        #expect(Set(BuiltinExercises.numbered).count == BuiltinExercises.numbered.count)
    }

    @Test func numberAndExerciseGoBothWays() {
        for exercise in BuiltinExercises.all {
            #expect(BuiltinExercises.exercise(number: exercise.number) == exercise, "\(exercise.key)")
        }
    }

    @Test func unknownNumbers() {
        #expect(BuiltinExercises.exercise(number: 0) == nil)
        #expect(BuiltinExercises.exercise(number: -1) == nil)
        #expect(BuiltinExercises.exercise(number: BuiltinExercises.numbered.count + 1) == nil)
    }

    @Test func knownNumbers() {
        #expect(BuiltinExercises.exercise(key: "barbell_back_squat")?.number == 1)
        #expect(BuiltinExercises.exercise(number: 1)?.key == "barbell_back_squat")
    }

    /// Links already sent name exercises by these numbers: the first 126 must never move or change.
    /// A new exercise goes to the end; this test stays as it is.
    @Test func firstNumbersAreFrozen() throws {
        let frozen = Array(BuiltinExercises.numbered.prefix(126))
        #expect(frozen.count == 126)
        let digest = SHA256.hash(data: Data(frozen.joined(separator: "\n").utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        #expect(hex == "3e7e7c1fb25f7f17671d8339cd04df4e216d5a7ed728ef1bc71142c33fd9678b")
    }
}

import XCTest
@testable import RockFit

final class TrainingCoverageScoreCalculatorTests: XCTestCase {
    func testWeightMagnitudeDoesNotChangeCoverageForSameWorkingSets() {
        let light = makeCoverageWorkout(exercises: [makeExercise(name: "杠铃卧推", bodyPart: .chest, weight: 20)])
        let heavy = makeCoverageWorkout(exercises: [makeExercise(name: "杠铃卧推", bodyPart: .chest, weight: 100)])
        let calculator = TrainingCoverageScoreCalculator()
        XCTAssertEqual(calculator.calculate(workouts: [light]).score, calculator.calculate(workouts: [heavy]).score)
        XCTAssertTrue(calculator.calculate(workouts: [light]).missingMuscles.contains(.hamstring))
    }

    func testNoCompletedWorkingSetsProducesNoScore() {
        var exercise = makeExercise(name: "杠铃卧推", bodyPart: .chest)
        exercise.sets = [ExerciseSet(setNumber: 1, weight: 60, reps: 10, isCompleted: false)]
        XCTAssertNil(TrainingCoverageScoreCalculator().calculate(workouts: [makeCoverageWorkout(exercises: [exercise])]).score)
    }
    func testNoRecentWorkoutDoesNotGenerateScore() {
        let oldWorkout = makeCoverageWorkout(
            daysAgo: 10,
            exercises: [makeExercise(name: "杠铃卧推", bodyPart: .chest)]
        )

        let score = TrainingCoverageScoreCalculator().calculate(workouts: [oldWorkout], now: Date())

        XCTAssertNil(score.score)
        XCTAssertFalse(score.isAvailable)
        XCTAssertEqual(score.summaryText, "完成 1 次训练后生成覆盖评分")
    }

    func testBalancedTrainingOutputsHighScore() {
        let workout = makeCoverageWorkout(
            exercises: [
                makeExercise(name: "杠铃卧推", bodyPart: .chest),
                makeExercise(name: "坐姿划船", bodyPart: .back),
                makeExercise(name: "杠铃推举", bodyPart: .shoulders),
                makeExercise(name: "杠铃弯举", bodyPart: .arms),
                makeExercise(name: "深蹲", bodyPart: .legs),
                makeExercise(name: "平板支撑", bodyPart: .core, weight: 2, reps: 0)
            ]
        )

        let score = TrainingCoverageScoreCalculator().calculate(workouts: [workout])

        XCTAssertNotNil(score.score)
        XCTAssertGreaterThanOrEqual(score.score ?? 0, 70)
        XCTAssertTrue(["覆盖均衡", "覆盖良好"].contains(score.levelTitle))
    }

    func testSingleMuscleFocusCreatesOverloadHint() {
        let workout = makeCoverageWorkout(
            exercises: [
                makeExercise(name: "杠铃卧推", bodyPart: .chest, weight: 100, reps: 10),
                makeExercise(name: "哑铃卧推", bodyPart: .chest, weight: 80, reps: 10)
            ]
        )

        let score = TrainingCoverageScoreCalculator().calculate(workouts: [workout])

        XCTAssertLessThan(score.score ?? 100, 70)
        XCTAssertTrue(score.overloadedMuscles.contains(.chest) || score.summaryText.contains("胸部"))
    }

    func testMissingPosteriorChainCreatesMissingHint() {
        let workout = makeCoverageWorkout(
            exercises: [
                makeExercise(name: "深蹲", bodyPart: .legs, weight: 100, reps: 8)
            ]
        )

        let score = TrainingCoverageScoreCalculator().calculate(workouts: [workout])

        XCTAssertTrue(score.missingMuscles.contains(.hamstring) || score.missingMuscles.contains(.lowerBack))
        XCTAssertTrue(score.nextWorkoutSuggestion.contains("Legs") || score.nextWorkoutSuggestion.contains("Pull"))
    }

    func testNextWorkoutSuggestionPrioritizesMissingLegMuscles() {
        let workout = makeCoverageWorkout(
            exercises: [
                makeExercise(name: "杠铃卧推", bodyPart: .chest),
                makeExercise(name: "腿举", bodyPart: .legs)
            ]
        )

        let score = TrainingCoverageScoreCalculator().calculate(workouts: [workout])

        XCTAssertTrue(score.nextWorkoutSuggestion.contains("Legs"))
        XCTAssertTrue(score.suggestedBodyParts.contains(.legs))
    }

    func testWorkoutImpactReportsScoreAndNewCoverage() {
        let chestWorkout = makeCoverageWorkout(
            exercises: [makeExercise(name: "杠铃卧推", bodyPart: .chest)]
        )
        let legWorkout = makeCoverageWorkout(
            exercises: [makeExercise(name: "罗马尼亚硬拉", bodyPart: .legs)]
        )

        let impact = TrainingCoverageScoreCalculator().impact(
            before: [chestWorkout],
            after: [chestWorkout, legWorkout]
        )

        XCTAssertNotNil(impact.afterScore)
        XCTAssertFalse(impact.newlyCoveredMuscles.isEmpty)
        XCTAssertTrue(impact.newlyCoveredMuscles.contains(.hamstring) || impact.newlyCoveredMuscles.contains(.gluteal))
    }
}

private func makeCoverageWorkout(daysAgo: Int = 0, exercises: [WorkoutExercise]) -> Workout {
    let now = Date()
    let start = Calendar.current.date(byAdding: .day, value: -daysAgo, to: now) ?? now
    return Workout(
        startTime: start,
        endTime: start.addingTimeInterval(3600),
        exercises: exercises,
        isCompleted: true
    )
}

private func makeExercise(
    name: String,
    bodyPart: BodyPart,
    weight: Double = 60,
    reps: Int = 10
) -> WorkoutExercise {
    WorkoutExercise(
        exerciseId: name,
        exerciseName: name,
        bodyPart: bodyPart,
        sets: [
            ExerciseSet(setNumber: 1, weight: weight, reps: reps, isCompleted: true),
            ExerciseSet(setNumber: 2, weight: weight, reps: reps, isCompleted: true)
        ]
    )
}

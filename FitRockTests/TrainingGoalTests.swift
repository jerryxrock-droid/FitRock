import XCTest
@testable import RockFit

final class TrainingGoalTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }
    private var start: Date { calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000)) }
    private func date(_ day: Int) -> Date { calendar.date(byAdding: .day, value: day, to: start)! }
    private func plan(environment: TrainingEnvironment = .gym, goal: TrainingPlanGoal = .hypertrophy) -> TrainingPlan {
        TrainingPlanRecommendationEngine().recommend(workouts: [],
            heatmapSummary: MuscleHeatmapSummary(intensities: [], overloaded: [], missing: [], rawVolumes: [:]),
            preferences: TrainingPlanPreferences(goal: goal, preferredDaysPerWeek: 3, maxSessionMinutes: 45,
                splitStyle: .fullBody, rotationLevel: .stable, enableWeakPointBoost: false,
                experience: .starting, environment: environment), startDate: start, calendar: calendar)
    }
    private func workout(_ plan: TrainingPlan, day: TrainingPlanDay, valid: Bool = true) -> Workout {
        Workout(startTime: day.availableFrom ?? day.date, endTime: day.availableFrom ?? day.date,
            exercises: [WorkoutExercise(exerciseId: "test", exerciseName: "测试", bodyPart: .legs,
                sets: [ExerciseSet(setNumber: 1, weight: 0, reps: 10, isCompleted: valid)])],
            isCompleted: true, trainingPlanId: plan.id, plannedDayId: day.id)
    }

    func testFirstWeekHasProgressButNoScoreOrPrematurePenalty() {
        let plan = plan()
        let recorded = workout(plan, day: plan.weeks[0].days[0])
        let result = StageEvaluationCalculator().evaluate(plan: plan, workouts: [recorded], efforts: [:], now: date(3), calendar: calendar)
        XCTAssertEqual(result.completedSessions, 1)
        XCTAssertEqual(result.plannedSessions, 12)
        XCTAssertNil(result.score)
        XCTAssertEqual(result.scoredExpected, 0)
    }

    func testOnlyClosedWeeksCountAndEachWorkoutCountsOnce() {
        var plan = plan()
        let recorded = workout(plan, day: plan.weeks[0].days[0])
        plan.weeks[0].days[1].matchedWorkoutId = recorded.id
        let result = StageEvaluationCalculator().evaluate(plan: plan, workouts: [recorded], efforts: [:], now: date(9), calendar: calendar)
        XCTAssertEqual(result.scoredExpected, 3)
        XCTAssertEqual(result.scoredCompleted, 1)
        XCTAssertEqual(result.score, 33)
        XCTAssertEqual(result.completedWorkoutIDs, [recorded.id])
    }

    func testDeletedUncompletedAndManualRecordsDoNotCountAsActualTraining() {
        var plan = plan()
        plan.weeks[0].days[0].status = .completed
        plan.weeks[0].days[0].matchedWorkoutId = "deleted-workout"
        let incomplete = workout(plan, day: plan.weeks[0].days[1], valid: false)
        let result = StageEvaluationCalculator().evaluate(plan: plan, workouts: [incomplete], efforts: [:], now: date(28), calendar: calendar)
        XCTAssertEqual(result.completedSessions, 0)
        XCTAssertEqual(result.manuallyMarkedSessions, 1)
        XCTAssertEqual(result.score, 0)
    }

    func testFutureAndOtherPlanWorkoutsAreExcluded() {
        let plan = plan()
        let future = workout(plan, day: plan.weeks[3].days[0])
        var other = workout(plan, day: plan.weeks[0].days[0])
        other.trainingPlanId = "other"
        let result = StageEvaluationCalculator().evaluate(plan: plan, workouts: [future, other], efforts: [:], now: date(8), calendar: calendar)
        XCTAssertEqual(result.completedSessions, 0)
    }

    func testCompletionMatcherDoesNotAttachWorkoutsToExpiredOrOtherStage() {
        let plan = plan()
        var recorded = workout(plan, day: plan.weeks[0].days[0])
        recorded.startTime = date(29)
        XCTAssertNil(TrainingPlanCompletionMatcher().matchCompletedWorkout(recorded, in: plan, calendar: calendar))
        recorded.startTime = date(1)
        recorded.trainingPlanId = "other-stage"
        XCTAssertNil(TrainingPlanCompletionMatcher().matchCompletedWorkout(recorded, in: plan, calendar: calendar))
    }

    func testBodyweightPlanHasNoEquipmentAndCorrectUnitsAndBodyParts() {
        let plan = plan(environment: .bodyweight)
        for day in plan.weeks.flatMap(\.days) {
            XCTAssertFalse(day.exercisePrescriptions.isEmpty)
            for exercise in day.exercisePrescriptions {
                XCTAssertEqual(GoalExerciseRules.unit(for: exercise.exerciseName), exercise.unit)
                XCTAssertEqual(GoalExerciseRules.bodyPart(for: exercise.exerciseName), exercise.bodyPart)
                XCTAssertFalse(exercise.exerciseName.contains("杠铃"))
                XCTAssertFalse(exercise.exerciseName.contains("哑铃"))
            }
        }
        XCTAssertEqual(plan.weeks[0].days[0].suggestedExerciseNames, plan.weeks[3].days[0].suggestedExerciseNames)
    }

    func testDumbbellPlanNeverAddsBenchBarbellOrMachine() {
        let plan = plan(environment: .dumbbells)
        let allowed = Set((GoalExerciseRules.bodyweight.values.flatMap { $0 }) + (GoalExerciseRules.dumbbells.values.flatMap { $0 }))
        XCTAssertTrue(plan.weeks.flatMap(\.days).flatMap(\.suggestedExerciseNames).allSatisfy { allowed.contains($0) })
    }

    func testGoalsAffectArrangementsRatherThanOnlyTitles() {
        let muscle = plan(goal: .hypertrophy)
        let fatLoss = plan(goal: .fatLoss)
        let strength = plan(goal: .strength)
        XCTAssertNotEqual(muscle.weeks[0].days.map(\.targetBodyParts), fatLoss.weeks[0].days.map(\.targetBodyParts))
        XCTAssertEqual(strength.weeks[0].days[0].exercisePrescriptions[0].targetRepsMax, 8)
        XCTAssertEqual(muscle.goalPreferences?.environment, .gym)
    }

    func testAdvancedStructureAndRotationRemainEffectiveForGoalPlans() {
        let heatmap = MuscleHeatmapSummary(intensities: [], overloaded: [], missing: [], rawVolumes: [:])
        let preferences = TrainingPlanPreferences(goal: .hypertrophy, preferredDaysPerWeek: 4,
            maxSessionMinutes: 60, splitStyle: .fullBody, rotationLevel: .highVariation,
            enableWeakPointBoost: false, experience: .regular, environment: .gym)
        let plan = TrainingPlanRecommendationEngine().recommend(workouts: [], heatmapSummary: heatmap,
            preferences: preferences, startDate: start, calendar: calendar)
        XCTAssertEqual(plan.weeks[0].days[0].title, "全身 A")
        XCTAssertNotEqual(plan.weeks[0].days[0].suggestedExerciseNames, plan.weeks[1].days[0].suggestedExerciseNames)
        XCTAssertEqual(plan.goalPreferences?.rotationLevel, .highVariation)
    }

    func testNextStageDraftDoesNotChangeOriginalAndPreservesRestrictions() {
        var plan = plan()
        plan.goalPreferences?.excludedExerciseNames = ["深蹲"]
        let draft = StageAdjustment.reduce.preferences(from: plan)
        XCTAssertEqual(draft.maxSessionMinutes, 30)
        XCTAssertEqual(plan.recommendedSessionMinutes, 45)
        XCTAssertEqual(draft.excludedExerciseNames, ["深蹲"])
    }

    func testArchivingDoesNotDuplicatePlanWhenUpdatingTasks() throws {
        let suite = "goals-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let repository = UserDefaultsTrainingPlanRepository(defaults: defaults)
        let first = plan()
        try repository.savePlan(first)
        try repository.updateDayStatus(planId: first.id, dayId: first.weeks[0].days[0].id, status: .completed, matchedWorkoutId: nil)
        XCTAssertTrue(try repository.getArchivedPlans().isEmpty)
        let second = plan(goal: .wellness)
        try repository.savePlan(second)
        XCTAssertEqual(try repository.getArchivedPlans().map(\.id), [first.id])
        XCTAssertEqual(try repository.getActivePlan()?.id, second.id)
        try repository.clearActivePlan()
        XCTAssertEqual(try repository.getArchivedPlans().count, 2)
    }

    func testBodyMassIsOptionalReplacesSameDayAndCanBeDeleted() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("state.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = TrainingJourneyStore(url: url)
        let past = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertTrue(store.recordBodyMass(70, date: past))
        XCTAssertTrue(store.recordBodyMass(71, date: past))
        XCTAssertEqual(store.state.bodyMass.count, 1)
        XCTAssertEqual(store.state.bodyMass[0].kilograms, 71)
        XCTAssertFalse(store.recordBodyMass(-1, date: past))
        XCTAssertFalse(store.recordBodyMass(.infinity, date: past))
        XCTAssertEqual(store.state.bodyMass.count, 1)
        XCTAssertTrue(store.deleteBodyMass([store.state.bodyMass[0].id]))
        XCTAssertTrue(store.state.bodyMass.isEmpty)
    }

    func testHomeConstraintsAndExclusionsSurviveGeneration() {
        let preferences = TrainingPlanPreferences(goal: .fatLoss, preferredDaysPerWeek: 3,
            maxSessionMinutes: 30, avoidedBodyParts: [.chest], splitStyle: .fullBody,
            excludedExerciseNames: ["徒手深蹲"], rotationLevel: .stable, enableWeakPointBoost: false,
            experience: .starting, environment: .bodyweight)
        let plan = TrainingPlanRecommendationEngine().recommend(workouts: [],
            heatmapSummary: MuscleHeatmapSummary(intensities: [], overloaded: [], missing: [], rawVolumes: [:]),
            preferences: preferences, startDate: start, calendar: calendar)
        let days = plan.weeks.flatMap(\.days)
        XCTAssertFalse(days.flatMap(\.targetBodyParts).contains(.chest))
        XCTAssertFalse(days.flatMap(\.suggestedExerciseNames).contains("徒手深蹲"))
        XCTAssertTrue(days.flatMap(\.exercisePrescriptions).contains { $0.exerciseName == "原地快走" && $0.unit == .duration })
    }

    func testSnapshotsSurviveReloadAndRemainIndependentOfDeletedWorkouts() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("state.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = TrainingJourneyStore(url: url)
        let plan = plan()
        let recorded = workout(plan, day: plan.weeks[0].days[0])
        XCTAssertTrue(store.setEffort(.hard, for: recorded.id))
        let result = StageEvaluationCalculator().evaluate(plan: plan, workouts: [recorded], efforts: store.state.efforts, now: date(28), calendar: calendar)
        XCTAssertTrue(store.record(result))
        let reloaded = TrainingJourneyStore(url: url)
        XCTAssertEqual(reloaded.state.evaluations.first?.completedSessions, 1)
        XCTAssertEqual(reloaded.state.evaluations.first?.hardFeedbackCount, 1)
        XCTAssertEqual(StageEvaluationCalculator().evaluate(plan: plan, workouts: [], efforts: [:], now: date(28), calendar: calendar).completedSessions, 0)
        XCTAssertEqual(reloaded.state.evaluations.first?.completedSessions, 1)
    }

    func testCorruptJourneyNeverOverwritesOriginal() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let original = Data("bad-data".utf8)
        try original.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = TrainingJourneyStore(url: url)
        XCTAssertFalse(store.canEdit)
        XCTAssertFalse(store.setEffort(.hard, for: "workout"))
        XCTAssertEqual(try Data(contentsOf: url), original)
    }
}

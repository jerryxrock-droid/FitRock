import XCTest
@testable import RockFit

final class TrainingPlanPreferencesTests: XCTestCase {
    func testDefaultPreferencesUseHypertrophyAndNoEquipmentPreference() {
        let preferences = TrainingPlanPreferences.default

        XCTAssertEqual(preferences.goal, .hypertrophy)
        XCTAssertNil(preferences.preferredDaysPerWeek)
        XCTAssertNil(preferences.maxSessionMinutes)
        XCTAssertEqual(preferences.equipmentPreference, .noPreference)
        XCTAssertTrue(preferences.avoidedBodyParts.isEmpty)
        XCTAssertEqual(preferences.splitStyle, .ppl)
        XCTAssertEqual(preferences.rotationLevel, .moderate)
        XCTAssertTrue(preferences.enableWeakPointBoost)
    }

    func testPreferencesCodableRoundTrip() throws {
        let preferences = TrainingPlanPreferences(
            goal: .fatLoss,
            preferredDaysPerWeek: 5,
            maxSessionMinutes: 45,
            equipmentPreference: .machine,
            avoidedBodyParts: [.arms, .cardio],
            splitStyle: .custom,
            customSessionTemplates: [
                TrainingPlanSessionTemplate(id: "push", title: "Push", bodyParts: [.chest, .shoulders])
            ],
            lockedExerciseNames: ["杠铃卧推"],
            excludedExerciseNames: ["腿举"],
            rotationLevel: .highVariation,
            enableWeakPointBoost: false
        )

        let data = try JSONEncoder().encode(preferences)
        let decoded = try JSONDecoder().decode(TrainingPlanPreferences.self, from: data)

        XCTAssertEqual(decoded, preferences)
    }

    func testTrainingPlanDecodesWithoutNewOptionalConfigurationFields() throws {
        let json = """
        {
          "id": "legacy",
          "name": "旧计划",
          "goal": "hypertrophy",
          "trainingDaysPerWeek": 4,
          "recommendationReason": "legacy",
          "startDate": 700000000,
          "endDate": 700086400,
          "weeks": [],
          "createdAt": 700000000,
          "updatedAt": 700000000
        }
        """.data(using: .utf8)!

        let plan = try JSONDecoder().decode(TrainingPlan.self, from: json)

        XCTAssertEqual(plan.id, "legacy")
        XCTAssertNil(plan.recommendedSessionMinutes)
        XCTAssertNil(plan.equipmentPreference)
    }

    func testPreferencesDecodeLegacyPayloadWithDefaults() throws {
        let json = """
        {
          "goal": "hypertrophy",
          "preferredDaysPerWeek": 3,
          "maxSessionMinutes": 60,
          "equipmentPreference": "noPreference",
          "avoidedBodyParts": []
        }
        """.data(using: .utf8)!

        let preferences = try JSONDecoder().decode(TrainingPlanPreferences.self, from: json)

        XCTAssertEqual(preferences.splitStyle, .ppl)
        XCTAssertEqual(preferences.rotationLevel, .moderate)
        XCTAssertTrue(preferences.enableWeakPointBoost)
        XCTAssertTrue(preferences.lockedExerciseNames.isEmpty)
        XCTAssertTrue(preferences.excludedExerciseNames.isEmpty)
    }

    func testPreferencesStorePersistsValues() {
        let suiteName = "TrainingPlanPreferencesTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = UserDefaultsTrainingPlanPreferencesStore(defaults: defaults)
        let preferences = TrainingPlanPreferences(
            goal: .fullBody,
            preferredDaysPerWeek: 2,
            maxSessionMinutes: 30,
            splitStyle: .upperLower,
            lockedExerciseNames: ["深蹲"]
        )

        store.save(preferences)

        XCTAssertEqual(store.load(), preferences)
    }

    func testSmartDefaultsUseBeginnerPlanWhenNoHistory() {
        let resolved = TrainingPlanPreferenceDefaultsResolver().resolve(
            savedPreferences: .default,
            workouts: [],
            heatmapSummary: emptyHeatmap()
        )

        XCTAssertEqual(resolved.goal, TrainingPlanGoal.hypertrophy)
        XCTAssertEqual(resolved.preferredDaysPerWeek, 3)
        XCTAssertEqual(resolved.maxSessionMinutes, 45)
        XCTAssertEqual(resolved.splitStyle, TrainingPlanSplitStyle.fullBody)
        XCTAssertEqual(resolved.equipmentPreference, TrainingEquipmentPreference.noPreference)
        XCTAssertEqual(resolved.rotationLevel, TrainingPlanRotationLevel.moderate)
        XCTAssertTrue(resolved.enableWeakPointBoost)
    }

    func testSmartDefaultsInferFrequencyAndSessionLengthFromHistory() {
        let calendar = Calendar(identifier: .gregorian)
        let referenceDate = Date(timeIntervalSince1970: 1_700_000_000)
        let workouts = (0..<16).map { index in
            completedWorkout(
                exerciseName: "杠铃卧推",
                start: calendar.date(byAdding: .day, value: -index, to: referenceDate)!,
                minutes: 62
            )
        }

        let resolved = TrainingPlanPreferenceDefaultsResolver().resolve(
            savedPreferences: .default,
            workouts: workouts,
            heatmapSummary: emptyHeatmap(),
            referenceDate: referenceDate,
            calendar: calendar
        )

        XCTAssertEqual(resolved.preferredDaysPerWeek, 4)
        XCTAssertEqual(resolved.maxSessionMinutes, 60)
        XCTAssertEqual(resolved.splitStyle, TrainingPlanSplitStyle.upperLower)
        XCTAssertEqual(resolved.equipmentPreference, TrainingEquipmentPreference.freeWeight)
    }

    func testSmartDefaultsKeepExplicitSavedPreferences() {
        let saved = TrainingPlanPreferences(
            goal: .fatLoss,
            preferredDaysPerWeek: 5,
            maxSessionMinutes: 30,
            equipmentPreference: .machine,
            splitStyle: .ppl,
            rotationLevel: .stable,
            enableWeakPointBoost: false
        )

        let resolved = TrainingPlanPreferenceDefaultsResolver().resolve(
            savedPreferences: saved,
            workouts: [],
            heatmapSummary: emptyHeatmap(missing: [.hamstring])
        )

        XCTAssertEqual(resolved.preferredDaysPerWeek, 5)
        XCTAssertEqual(resolved.maxSessionMinutes, 30)
        XCTAssertEqual(resolved.equipmentPreference, TrainingEquipmentPreference.machine)
        XCTAssertEqual(resolved.splitStyle, TrainingPlanSplitStyle.ppl)
        XCTAssertEqual(resolved.rotationLevel, TrainingPlanRotationLevel.stable)
        XCTAssertFalse(resolved.enableWeakPointBoost)
    }

    func testSmartDefaultsInferMachinePreferenceFromJsonHistory() {
        let resolved = TrainingPlanPreferenceDefaultsResolver().resolve(
            savedPreferences: .default,
            workouts: [
                completedWorkout(exerciseId: "json:treadmill_run", exerciseName: "跑步机跑步"),
                completedWorkout(exerciseId: "json:elliptical_ex", exerciseName: "椭圆机有氧"),
                completedWorkout(exerciseId: "json:seated_row", exerciseName: "坐姿划船")
            ],
            heatmapSummary: emptyHeatmap()
        )

        XCTAssertEqual(resolved.equipmentPreference, TrainingEquipmentPreference.machine)
    }

    private func emptyHeatmap(missing: [Muscle] = []) -> MuscleHeatmapSummary {
        MuscleHeatmapSummary(intensities: [], overloaded: [], missing: missing, rawVolumes: [:])
    }

    private func completedWorkout(
        exerciseId: String = "bench",
        exerciseName: String,
        start: Date = Date(),
        minutes: Int = 45
    ) -> Workout {
        Workout(
            startTime: start,
            endTime: start.addingTimeInterval(TimeInterval(minutes * 60)),
            exercises: [
                WorkoutExercise(
                    exerciseId: exerciseId,
                    exerciseName: exerciseName,
                    bodyPart: .chest,
                    sets: [ExerciseSet(setNumber: 1, weight: 60, reps: 8)]
                )
            ],
            isCompleted: true
        )
    }
}

import XCTest
@testable import RockFit

final class RecordViewModelCatalogTests: XCTestCase {
    func testFailedFinishKeepsWorkoutUnfinishedForRetry() {
        let repository = MockRecordCatalogRepository()
        let viewModel = RecordViewModel(workoutRepository: repository, exerciseRepository: repository, templateRepository: repository, workoutTimer: MockCatalogWorkoutTimer())
        viewModel.startWorkout()
        viewModel.addExercise(Exercise(id: "test", name: "测试动作", bodyPart: .chest))
        viewModel.addSet(to: viewModel.workoutExercises[0], prefill: false)
        let exercise = viewModel.workoutExercises[0]
        let setID = exercise.sets[0].id
        viewModel.updateSet(setID, weight: 10, reps: 10, in: exercise)
        viewModel.toggleSetCompletion(setID, in: exercise)
        repository.failSave = true
        XCTAssertFalse(viewModel.finishWorkout())
        XCTAssertEqual(viewModel.currentWorkout?.isCompleted, false)
        XCTAssertTrue(viewModel.isWorkoutActive)
        XCTAssertNotNil(viewModel.operationError)
        repository.failSave = false
        XCTAssertTrue(viewModel.finishWorkout())
        XCTAssertEqual(repository.savedWorkout?.isCompleted, true)
    }

    func testEditingTargetsDoesNotCompleteSetAndFinishOmitsPendingSets() {
        let repository = MockRecordCatalogRepository()
        let viewModel = RecordViewModel(workoutRepository: repository, exerciseRepository: repository,
            templateRepository: repository, workoutTimer: MockCatalogWorkoutTimer())
        viewModel.startWorkout()
        viewModel.addExercise(Exercise(id: "test", name: "测试动作", bodyPart: .chest))
        viewModel.addSet(to: viewModel.workoutExercises[0], prefill: false)
        viewModel.addSet(to: viewModel.workoutExercises[0], prefill: false)
        let exercise = viewModel.workoutExercises[0]
        viewModel.updateSet(exercise.sets[0].id, weight: 0, reps: 10, in: exercise)
        XCTAssertFalse(viewModel.currentWorkout!.exercises[0].sets[0].isCompleted)
        XCTAssertFalse(viewModel.finishWorkout())
        viewModel.toggleSetCompletion(exercise.sets[0].id, in: exercise)
        XCTAssertTrue(viewModel.currentWorkout!.exercises[0].sets[0].isCompleted)
        XCTAssertTrue(viewModel.finishWorkout())
        XCTAssertEqual(repository.savedWorkout?.exercises[0].sets.count, 1)
    }

    func testCoverageSuggestionRespectsExclusionsAndUsesHistoryWeight() {
        let repository = MockRecordCatalogRepository()
        repository.completedWorkouts = [Workout(startTime: Date(), endTime: Date(), exercises: [
            WorkoutExercise(exerciseId: "rdl", exerciseName: "罗马尼亚硬拉", bodyPart: .legs,
                            sets: [ExerciseSet(setNumber: 1, weight: 50, reps: 10, isCompleted: true),
                                   ExerciseSet(setNumber: 2, weight: 100, reps: 10, isCompleted: false)])
        ], isCompleted: true)]
        let preferences = MockCoveragePreferences()
        preferences.value.excludedExerciseNames = ["腿弯举"]
        let viewModel = RecordViewModel(workoutRepository: repository, exerciseRepository: repository,
                                       templateRepository: repository, workoutTimer: MockCatalogWorkoutTimer(),
                                       exerciseCatalogService: MockPlanCatalogService(items: [
                                        catalogItem(source: .db, dbId: "rdl", jsonId: nil, name: "罗马尼亚硬拉", bodyPart: .legs),
                                        catalogItem(source: .db, dbId: "curl", jsonId: nil, name: "腿弯举", bodyPart: .legs)
                                       ]), preferencesStore: preferences)
        viewModel.startWorkoutFromCoverageSuggestion()
        XCTAssertEqual(viewModel.currentWorkout?.exercises.count, 1)
        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.exerciseId, "rdl")
        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.sets.first?.weight, 45)
    }

    func testCoverageSuggestionWithNoCandidatesDoesNotStartWorkout() {
        let repository = MockRecordCatalogRepository()
        let viewModel = RecordViewModel(workoutRepository: repository, exerciseRepository: repository,
                                       templateRepository: repository, workoutTimer: MockCatalogWorkoutTimer(),
                                       exerciseCatalogService: MockPlanCatalogService(items: []))
        viewModel.startWorkoutFromCoverageSuggestion()
        XCTAssertFalse(viewModel.isWorkoutActive)
        XCTAssertNil(repository.savedWorkout)
        XCTAssertNotNil(viewModel.operationError)
    }
    func testAddingDbCatalogItemStoresOriginalDbId() {
        let repository = MockRecordCatalogRepository()
        let viewModel = RecordViewModel(
            workoutRepository: repository,
            exerciseRepository: repository,
            templateRepository: repository,
            workoutTimer: MockCatalogWorkoutTimer()
        )

        viewModel.startWorkout()
        viewModel.addExercise(catalogItem(source: .db, dbId: "bench", jsonId: nil, name: "杠铃卧推", bodyPart: .chest))

        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.exerciseId, "bench")
    }

    func testAddingJsonCatalogItemStoresJsonPrefixedId() {
        let repository = MockRecordCatalogRepository()
        let viewModel = RecordViewModel(
            workoutRepository: repository,
            exerciseRepository: repository,
            templateRepository: repository,
            workoutTimer: MockCatalogWorkoutTimer()
        )

        viewModel.startWorkout()
        viewModel.addExercise(catalogItem(source: .json, dbId: nil, jsonId: "seated-cable-row", name: "坐姿绳索划船", bodyPart: .back))

        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.exerciseId, "json:seated-cable-row")
        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.exerciseName, "坐姿绳索划船")
    }

    func testAddingJsonDurationCatalogItemUsesDurationDisplayUnit() {
        let repository = MockRecordCatalogRepository()
        let viewModel = RecordViewModel(
            workoutRepository: repository,
            exerciseRepository: repository,
            templateRepository: repository,
            workoutTimer: MockCatalogWorkoutTimer()
        )

        viewModel.startWorkout()
        viewModel.addExercise(catalogItem(
            source: .json,
            dbId: nil,
            jsonId: "treadmill_run",
            name: "跑步机跑步",
            bodyPart: .legs,
            unit: .duration
        ))

        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.exerciseId, "json:treadmill_run")
        XCTAssertEqual(viewModel.workoutExercises.first?.unit, .duration)
    }

    func testResumingJsonDurationWorkoutRestoresDurationUnit() {
        let repository = MockRecordCatalogRepository()
        let viewModel = RecordViewModel(
            workoutRepository: repository,
            exerciseRepository: repository,
            templateRepository: repository,
            workoutTimer: MockCatalogWorkoutTimer()
        )
        let workout = Workout(
            startTime: Date(),
            exercises: [
                WorkoutExercise(
                    exerciseId: "json:treadmill_run",
                    exerciseName: "跑步机跑步",
                    bodyPart: .legs,
                    sets: [ExerciseSet(setNumber: 1, weight: 20.5, reps: 0)]
                )
            ],
            isCompleted: false
        )

        viewModel.resumeWorkout(from: workout)

        XCTAssertEqual(viewModel.workoutExercises.first?.unit, .duration)
    }

    func testDuplicateCatalogItemIsIgnoredByRecordExerciseId() {
        let repository = MockRecordCatalogRepository()
        let viewModel = RecordViewModel(
            workoutRepository: repository,
            exerciseRepository: repository,
            templateRepository: repository,
            workoutTimer: MockCatalogWorkoutTimer()
        )
        let item = catalogItem(source: .json, dbId: nil, jsonId: "row", name: "坐姿绳索划船", bodyPart: .back)

        viewModel.startWorkout()
        viewModel.addExercise(item)
        viewModel.addExercise(item)

        XCTAssertEqual(viewModel.currentWorkout?.exercises.count, 1)
    }

    func testStartingWorkoutFromPlanStoresPlanSourceAndAddsSuggestedExercises() {
        let repository = MockRecordCatalogRepository()
        let catalogService = MockPlanCatalogService(items: [
            catalogItem(source: .db, dbId: "bench", jsonId: nil, name: "杠铃卧推", bodyPart: .chest)
        ])
        let viewModel = RecordViewModel(
            workoutRepository: repository,
            exerciseRepository: repository,
            templateRepository: repository,
            workoutTimer: MockCatalogWorkoutTimer(),
            exerciseCatalogService: catalogService
        )
        let day = TrainingPlanDay(
            id: "day-1",
            date: Date(),
            title: "Push",
            targetBodyParts: [.chest],
            suggestedExerciseNames: ["杠铃卧推"],
            exercisePrescriptions: [
                TrainingPlanExercisePrescription(
                    exerciseName: "杠铃卧推",
                    unit: .weight,
                    setCount: 3,
                    targetWeight: 50,
                    targetRepsMin: 8,
                    targetRepsMax: 10,
                    restSeconds: 120
                )
            ]
        )

        viewModel.startWorkoutFromPlan(day: day, planId: "plan-1")

        XCTAssertTrue(viewModel.isWorkoutActive)
        XCTAssertEqual(viewModel.currentWorkout?.trainingPlanId, "plan-1")
        XCTAssertEqual(viewModel.currentWorkout?.plannedDayId, "day-1")
        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.exerciseId, "bench")
        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.sets.count, 3)
        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.sets.first?.weight, 50)
        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.sets.first?.reps, 10)
        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.sets.first?.isCompleted, false)
        XCTAssertEqual(repository.savedWorkout?.trainingPlanId, "plan-1")
    }

    func testStartingWorkoutFromPlanCreatesFallbackSetsForLegacyPlan() {
        let repository = MockRecordCatalogRepository()
        let catalogService = MockPlanCatalogService(items: [
            catalogItem(source: .db, dbId: "bench", jsonId: nil, name: "杠铃卧推", bodyPart: .chest)
        ])
        let viewModel = RecordViewModel(
            workoutRepository: repository,
            exerciseRepository: repository,
            templateRepository: repository,
            workoutTimer: MockCatalogWorkoutTimer(),
            exerciseCatalogService: catalogService
        )
        let legacyDay = TrainingPlanDay(
            id: "day-legacy",
            date: Date(),
            title: "Push",
            targetBodyParts: [.chest],
            suggestedExerciseNames: ["杠铃卧推"]
        )

        viewModel.startWorkoutFromPlan(day: legacyDay, planId: "plan-1")

        let sets = viewModel.currentWorkout?.exercises.first?.sets
        XCTAssertEqual(sets?.count, 3)
        XCTAssertEqual(sets?.first?.weight, 0)
        XCTAssertEqual(sets?.first?.reps, 10)
    }

    func testStartingWorkoutFromPlanCreatesDurationSetsForJsonExercise() {
        let repository = MockRecordCatalogRepository()
        let catalogService = MockPlanCatalogService(items: [
            catalogItem(source: .json, dbId: nil, jsonId: "treadmill_run", name: "跑步机跑步", bodyPart: .cardio, unit: .duration)
        ])
        let viewModel = RecordViewModel(
            workoutRepository: repository,
            exerciseRepository: repository,
            templateRepository: repository,
            workoutTimer: MockCatalogWorkoutTimer(),
            exerciseCatalogService: catalogService
        )
        let day = TrainingPlanDay(
            id: "day-run",
            date: Date(),
            title: "有氧",
            targetBodyParts: [.cardio],
            suggestedExerciseNames: ["跑步机跑步"],
            exercisePrescriptions: [
                TrainingPlanExercisePrescription(
                    exerciseName: "跑步机跑步",
                    unit: .duration,
                    setCount: 1,
                    targetDurationMinutes: 20.5,
                    restSeconds: 60
                )
            ]
        )

        viewModel.startWorkoutFromPlan(day: day, planId: "plan-1")

        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.exerciseId, "json:treadmill_run")
        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.sets.count, 1)
        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.sets.first?.weight, 20.5)
        XCTAssertEqual(viewModel.currentWorkout?.exercises.first?.sets.first?.reps, 0)
        XCTAssertEqual(viewModel.workoutExercises.first?.unit, .duration)
    }

    func testStartingCoverageSuggestionCreatesThreeExercisesWithDefaultSets() {
        let repository = MockRecordCatalogRepository()
        let catalogService = MockPlanCatalogService(items: [
            catalogItem(source: .db, dbId: "rdl", jsonId: nil, name: "罗马尼亚硬拉", bodyPart: .legs),
            catalogItem(source: .db, dbId: "leg-curl", jsonId: nil, name: "腿弯举", bodyPart: .legs),
            catalogItem(source: .db, dbId: "bridge", jsonId: nil, name: "臀桥", bodyPart: .legs)
        ])
        let viewModel = RecordViewModel(
            workoutRepository: repository,
            exerciseRepository: repository,
            templateRepository: repository,
            workoutTimer: MockCatalogWorkoutTimer(),
            exerciseCatalogService: catalogService
        )
        let chestWorkout = Workout(
            startTime: Date(),
            endTime: Date(),
            exercises: [
                WorkoutExercise(
                    exerciseId: "bench",
                    exerciseName: "杠铃卧推",
                    bodyPart: .chest,
                    sets: [ExerciseSet(setNumber: 1, weight: 60, reps: 10, isCompleted: true)]
                )
            ],
            isCompleted: true
        )
        viewModel.coverageScore = TrainingCoverageScoreCalculator().calculate(workouts: [chestWorkout])

        viewModel.startWorkoutFromCoverageSuggestion()

        XCTAssertTrue(viewModel.isWorkoutActive)
        XCTAssertEqual(viewModel.currentWorkout?.exercises.count, 3)
        XCTAssertTrue(viewModel.currentWorkout?.exercises.allSatisfy { !$0.sets.isEmpty } == true)
        XCTAssertTrue(viewModel.currentWorkout?.exercises.flatMap(\.sets).allSatisfy { !$0.isCompleted } == true)
    }

    private func catalogItem(
        source: ExerciseCatalogSource,
        dbId: String?,
        jsonId: String?,
        name: String,
        bodyPart: BodyPart?,
        unit: ExerciseUnit = .weight
    ) -> ExerciseCatalogItem {
        ExerciseCatalogItem(
            catalogId: "\(source.rawValue):\(dbId ?? jsonId ?? name)",
            source: source,
            dbExerciseId: dbId,
            jsonExerciseId: jsonId,
            nameZh: name,
            nameEn: nil,
            bodyPart: bodyPart,
            unit: unit,
            equipmentId: nil,
            equipmentNameZh: nil,
            equipmentNameEn: nil,
            primaryMuscles: [.chest],
            secondaryMuscles: [],
            isUserCreated: source == .user,
            images: []
        )
    }
}

private final class MockRecordCatalogRepository: WorkoutRepository, ExerciseRepository, TemplateRepository {
    var savedWorkout: Workout?
    var failSave = false
    var completedWorkouts: [Workout] = []

    func connect() throws {}
    func saveWorkout(_ workout: Workout) throws {
        if failSave { throw NSError(domain: "test.save", code: 1) }
        savedWorkout = workout
    }
    func getWorkouts(for date: Date) throws -> [Workout] { [] }
    func getAllCompletedWorkouts() throws -> [Workout] { completedWorkouts }
    func getLastWorkoutSets(for exerciseIdValue: String) throws -> [ExerciseSet] { [] }
    func hasUnfinishedWorkout() throws -> Bool { false }
    func getUnfinishedWorkout() throws -> Workout? { nil }
    func deleteWorkout(_ workoutIdValue: String) throws {}
    func getAllExercises() throws -> [Exercise] { [] }
    func getExercise(by id: String) throws -> Exercise? { nil }
    func saveUserExercise(name: String, bodyPart: BodyPart, unit: ExerciseUnit) throws {}
    func deleteExercise(_ exerciseId: String) throws {}
    func seedExercises() throws {}
    func saveWorkoutTemplate(_ template: WorkoutTemplate, exercises: [WorkoutTemplateExercise], sets: [WorkoutTemplateSet]) throws {}
    func getWorkoutTemplates() throws -> [WorkoutTemplate] { [] }
    func getWorkoutTemplateDetail(templateId: String) throws -> (WorkoutTemplate, [WorkoutTemplateExercise], [WorkoutTemplateSet])? { nil }
    func deleteWorkoutTemplate(_ templateId: String) throws {}
    func createWorkoutFromTemplate(_ templateId: String) throws -> (Workout, [WorkoutExerciseDisplay])? { nil }
}

private final class MockCatalogWorkoutTimer: WorkoutTiming {
    var onTick: ((TimeInterval) -> Void)?
    func start(from startDate: Date) {}
    func stop() {}
}

private struct MockPlanCatalogService: ExerciseCatalogProviding {
    let items: [ExerciseCatalogItem]

    func loadCatalogItems() throws -> [ExerciseCatalogItem] {
        items
    }
}

private final class MockCoveragePreferences: TrainingPlanPreferencesStoring {
    var value = TrainingPlanPreferences.default
    func load() -> TrainingPlanPreferences { value }
    func save(_ preferences: TrainingPlanPreferences) { value = preferences }
}

import XCTest
@testable import RockFit

final class GuidanceTests: XCTestCase {
    func testNewProfileIsOptionalAndDoesNotInventHistory() {
        let store = GuidanceStore(persistence: MemoryGuidancePersistence())
        XCTAssertNil(store.state.profile)
        XCTAssertTrue(store.state.feedback.isEmpty)
        XCTAssertNil(store.state.proposal)
        XCTAssertFalse(GuidanceRecommendationEngine.suggestions(state: store.state).isEmpty)
    }

    func testProfileProducesDraftWithoutChangingPreferences() {
        let persistence = MemoryGuidancePersistence()
        let store = GuidanceStore(persistence: persistence)
        let preferences = MemoryGuidancePreferences()
        let before = preferences.load()
        var proposed = before
        proposed.preferredDaysPerWeek = 2
        proposed.equipmentPreference = .machine
        XCTAssertTrue(store.saveProfile(GuidanceProfile(sports: ["跑步"]), before: before, proposed: proposed))
        XCTAssertEqual(preferences.load(), before)
        XCTAssertEqual(store.state.proposal?.fields, [.days, .equipment])
        XCTAssertTrue(store.state.feedback.isEmpty)
        XCTAssertEqual(GuidanceStore(persistence: persistence).state, store.state)
    }

    func testProfileNoPreferenceChangeHasNoAdjustment() {
        let store = GuidanceStore(persistence: MemoryGuidancePersistence())
        store.saveProfile(GuidanceProfile(), before: .default, proposed: .default)
        XCTAssertNil(store.state.proposal)
    }

    func testSaveFailureKeepsPreviousData() {
        let persistence = MemoryGuidancePersistence()
        let store = GuidanceStore(persistence: persistence)
        persistence.failSave = true
        XCTAssertFalse(store.saveProfile(GuidanceProfile(), before: .default, proposed: .default))
        XCTAssertNil(store.state.profile)
        XCTAssertNotNil(store.error)
    }

    func testLoadFailureCannotOverwriteUnknownData() {
        let persistence = MemoryGuidancePersistence()
        persistence.failLoad = true
        let store = GuidanceStore(persistence: persistence)
        XCTAssertFalse(store.canEdit)
        XCTAssertFalse(store.deletePersonalData())
        XCTAssertEqual(persistence.saves, 0)
    }

    func testLearningAndBookmarksPersistWithContentVersion() {
        let persistence = MemoryGuidancePersistence()
        let store = GuidanceStore(persistence: persistence)
        let lesson = GuidanceContent.lessons[0]
        store.setStatus(.unsure, for: lesson)
        store.toggleBookmark(lesson.id)
        let reopened = GuidanceStore(persistence: persistence)
        XCTAssertEqual(reopened.state.learning[lesson.id]?.status, .unsure)
        XCTAssertEqual(reopened.state.learning[lesson.id]?.contentVersion, lesson.version)
        XCTAssertTrue(reopened.state.bookmarks.contains(lesson.id))
        reopened.toggleBookmark(lesson.id)
        XCTAssertFalse(reopened.state.bookmarks.contains(lesson.id))
    }

    func testDeleteGuidanceKeepsConfirmedPlanPreferences() {
        let store = GuidanceStore(persistence: MemoryGuidancePersistence())
        let preferences = MemoryGuidancePreferences()
        preferences.value.excludedExerciseNames = ["杠铃卧推"]
        let before = preferences.load()
        store.saveProfile(GuidanceProfile(sports: ["步行"]), before: before, proposed: before)
        store.toggleBookmark("G1")
        store.saveFeedback(feedback(), preferences: before)
        XCTAssertTrue(store.deletePersonalData())
        XCTAssertEqual(store.state, GuidanceState())
        XCTAssertEqual(preferences.load(), before)
    }

    func testApplyingDraftPreservesAdvancedPreferences() throws {
        let preferences = MemoryGuidancePreferences()
        let before = preferences.load()
        var after = before
        after.preferredDaysPerWeek = 2
        after.maxSessionMinutes = 30
        preferences.value.excludedExerciseNames = ["杠铃卧推"]
        preferences.value.lockedExerciseNames = ["坐姿划船"]
        preferences.value.avoidedBodyParts = [.chest]
        let proposal = draft(before: before, after: after)
        try GuidancePreferenceApplier.apply(proposal, to: preferences)
        XCTAssertEqual(preferences.value.preferredDaysPerWeek, 2)
        XCTAssertEqual(preferences.value.maxSessionMinutes, 30)
        XCTAssertEqual(preferences.value.excludedExerciseNames, ["杠铃卧推"])
        XCTAssertEqual(preferences.value.lockedExerciseNames, ["坐姿划船"])
        XCTAssertEqual(preferences.value.avoidedBodyParts, [.chest])
    }

    func testStaleDraftDoesNotOverwriteNewChoice() {
        let preferences = MemoryGuidancePreferences()
        let before = preferences.load()
        var after = before
        after.preferredDaysPerWeek = 2
        preferences.value.preferredDaysPerWeek = 6
        XCTAssertThrowsError(try GuidancePreferenceApplier.apply(draft(before: before, after: after), to: preferences))
        XCTAssertEqual(preferences.value.preferredDaysPerWeek, 6)
    }

    func testPreferenceSaveFailureIsReported() {
        let preferences = MemoryGuidancePreferences()
        preferences.failSave = true
        var after = preferences.value
        after.maxSessionMinutes = 30
        XCTAssertThrowsError(try GuidancePreferenceApplier.apply(draft(before: preferences.value, after: after), to: preferences))
    }

    func testReapplyingConfirmedDraftIsIdempotent() throws {
        let preferences = MemoryGuidancePreferences()
        var after = preferences.value
        after.maxSessionMinutes = 30
        let proposal = draft(before: preferences.value, after: after)
        try GuidancePreferenceApplier.apply(proposal, to: preferences)
        try GuidancePreferenceApplier.apply(proposal, to: preferences)
        XCTAssertEqual(preferences.saves, 1)
        XCTAssertTrue(proposal.isAlreadyApplied(to: preferences.load()))
    }

    func testFeedbackCreatesExplainableTimeAndRotationSuggestion() {
        let store = GuidanceStore(persistence: MemoryGuidancePersistence())
        var preferences = TrainingPlanPreferences.default
        preferences.maxSessionMinutes = 60
        let input = feedback()
        store.saveFeedback(input, preferences: preferences)
        XCTAssertEqual(store.state.proposal?.after.maxSessionMinutes, 45)
        XCTAssertEqual(store.state.proposal?.after.rotationLevel, .stable)
        XCTAssertEqual(store.state.proposal?.sourceID, input.id)
        XCTAssertEqual(store.state.proposal?.reasons.count, 2)
        XCTAssertEqual(preferences.maxSessionMinutes, 60)
    }

    func testFeedbackDoesNotInventShorterTimeWhenNoReferenceExists() {
        let store = GuidanceStore(persistence: MemoryGuidancePersistence())
        let feedback = GuidanceFeedback(workoutID: "workout", workoutDate: Date(), wantsShorterSession: true, unfamiliarExercise: nil)
        store.saveFeedback(feedback, preferences: .default)
        XCTAssertNil(store.state.proposal)
        XCTAssertEqual(store.state.feedback.count, 1)
    }

    func testFeedbackUpdatesRatherThanDuplicatesWorkout() {
        let store = GuidanceStore(persistence: MemoryGuidancePersistence())
        store.saveFeedback(feedback(), preferences: .default)
        store.saveFeedback(feedback(), preferences: .default)
        XCTAssertEqual(store.state.feedback.count, 1)
    }

    func testDeletedIncompleteAndUnknownExercisesCannotReceiveFeedback() throws {
        let completed = Workout(id: "workout", exercises: [WorkoutExercise(exerciseId: "row", exerciseName: "坐姿划船", bodyPart: .back)], isCompleted: true)
        XCTAssertNoThrow(try GuidanceFeedbackValidator.validate(feedback(), workouts: [completed]))
        XCTAssertThrowsError(try GuidanceFeedbackValidator.validate(feedback(), workouts: []))
        var incomplete = completed
        incomplete.isCompleted = false
        XCTAssertThrowsError(try GuidanceFeedbackValidator.validate(feedback(), workouts: [incomplete]))
        let wrongExercise = GuidanceFeedback(workoutID: "workout", workoutDate: Date(), wantsShorterSession: false, unfamiliarExercise: "不存在")
        XCTAssertThrowsError(try GuidanceFeedbackValidator.validate(wrongExercise, workouts: [completed]))
    }

    func testRecommendationsDifferWithActualAnswersAndRemainDeterministic() {
        var nutrition = GuidanceState()
        nutrition.profile = GuidanceProfile(interest: .nutrition)
        var rest = GuidanceState()
        rest.profile = GuidanceProfile(interest: .rest)
        XCTAssertEqual(GuidanceRecommendationEngine.suggestions(state: nutrition).first?.id, "N1")
        XCTAssertEqual(GuidanceRecommendationEngine.suggestions(state: rest).first?.id, "S1")
        XCTAssertEqual(GuidanceRecommendationEngine.suggestions(state: rest).map(\.id), GuidanceRecommendationEngine.suggestions(state: rest).map(\.id))
        rest.learning["S1"] = GuidanceLearningRecord(status: .tried, contentVersion: 1, updatedAt: Date())
        XCTAssertFalse(GuidanceRecommendationEngine.suggestions(state: rest).contains { $0.id == "S1" })
    }

    func testNewPreferencesActuallyAffectGeneratedPlan() throws {
        let preferences = MemoryGuidancePreferences()
        var after = preferences.value
        after.preferredDaysPerWeek = 2
        after.maxSessionMinutes = 30
        try GuidancePreferenceApplier.apply(draft(before: preferences.value, after: after), to: preferences)
        let plan = TrainingPlanRecommendationEngine().recommend(workouts: [], heatmapSummary: MuscleHeatmapSummary(intensities: [], overloaded: [], missing: [], rawVolumes: [:]), preferences: preferences.load())
        XCTAssertEqual(plan.trainingDaysPerWeek, 2)
        XCTAssertEqual(plan.recommendedSessionMinutes, 30)
    }

    func testFileRoundTripAndBackupExclusion() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let persistence = FileGuidancePersistence(url: folder.appendingPathComponent("guidance.json"))
        var state = GuidanceState()
        state.profile = GuidanceProfile(sports: ["跑步"])
        try persistence.save(state)
        XCTAssertEqual(try persistence.load(), state)
        XCTAssertEqual(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        state.version = 99
        try persistence.save(state)
        XCTAssertThrowsError(try persistence.load())
    }

    func testContentIdentifiersAndSourcesAreValid() {
        XCTAssertEqual(GuidanceContent.lessons.count, 18)
        XCTAssertEqual(Set(GuidanceContent.lessons.map(\.id)).count, 18)
        for lesson in GuidanceContent.lessons {
            XCTAssertFalse(lesson.paragraphs.isEmpty)
            XCTAssertFalse(lesson.action.isEmpty)
            for source in lesson.sources { XCTAssertEqual(source.url.scheme, "https") }
        }
    }

    private func feedback() -> GuidanceFeedback {
        GuidanceFeedback(workoutID: "workout", workoutDate: Date(), wantsShorterSession: true, unfamiliarExercise: "坐姿划船")
    }

    private func draft(before: TrainingPlanPreferences, after: TrainingPlanPreferences) -> GuidanceProposal {
        GuidanceProposal(before: before, after: after, sourceID: "test-answer", sourceDescription: "测试回答", reasons: ["用户选择"])
    }
}

private final class MemoryGuidancePersistence: GuidancePersisting {
    var state = GuidanceState()
    var failSave = false
    var failLoad = false
    var saves = 0
    func load() throws -> GuidanceState {
        if failLoad { throw GuidanceError.newerVersion }
        return state
    }
    func save(_ state: GuidanceState) throws {
        if failSave { throw GuidanceError.saveFailed }
        self.state = state
        saves += 1
    }
}

private final class MemoryGuidancePreferences: TrainingPlanPreferencesStoring {
    var value = TrainingPlanPreferences.default
    var saves = 0
    var failSave = false
    func load() -> TrainingPlanPreferences { value }
    func save(_ preferences: TrainingPlanPreferences) {
        if !failSave { value = preferences; saves += 1 }
    }
}

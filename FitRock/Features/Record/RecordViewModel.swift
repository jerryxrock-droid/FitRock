import SwiftUI
import Combine

final class RecordViewModel: ObservableObject {
    @Published var isWorkoutActive = false
    @Published var currentWorkout: Workout?
    @Published var workoutExercises: [WorkoutExerciseDisplay] = []
    @Published var elapsedTime: TimeInterval = 0
    @Published var pendingNewPRs: [PersonalRecordEvent] = []
    @Published var coverageScore = TrainingCoverageScore.empty
    @Published var coverageImpact = TrainingCoverageImpact.empty
    @Published var operationError: String?

    private let workoutRepository: WorkoutRepository
    private let exerciseRepository: ExerciseRepository
    private let templateRepository: TemplateRepository
    private let prService: PRService
    private let workoutTimer: WorkoutTiming
    private let trainingPlanRepository: TrainingPlanRepository
    private let trainingPlanCompletionMatcher: TrainingPlanCompletionMatcher
    private let exerciseCatalogService: ExerciseCatalogProviding
    private let trainingPlanPrescriptionBuilder: TrainingPlanPrescriptionBuilder
    private let exerciseSearchScorer = ExerciseSearchScorer()
    private let coverageScoreCalculator = TrainingCoverageScoreCalculator()
    private let preferencesStore: TrainingPlanPreferencesStoring
    private var expandedIds: Set<String> = []
    private var workoutStartTime: Date?

    init(
        workoutRepository: WorkoutRepository = DatabaseManager.shared,
        exerciseRepository: ExerciseRepository = DatabaseManager.shared,
        templateRepository: TemplateRepository = DatabaseManager.shared,
        prService: PRService = .shared,
        workoutTimer: WorkoutTiming = WorkoutTimer(),
        trainingPlanRepository: TrainingPlanRepository = UserDefaultsTrainingPlanRepository.shared,
        trainingPlanCompletionMatcher: TrainingPlanCompletionMatcher = TrainingPlanCompletionMatcher(),
        exerciseCatalogService: ExerciseCatalogProviding = ExerciseCatalogService(),
        trainingPlanPrescriptionBuilder: TrainingPlanPrescriptionBuilder = TrainingPlanPrescriptionBuilder(),
        preferencesStore: TrainingPlanPreferencesStoring = UserDefaultsTrainingPlanPreferencesStore.shared
    ) {
        self.workoutRepository = workoutRepository
        self.exerciseRepository = exerciseRepository
        self.templateRepository = templateRepository
        self.prService = prService
        self.workoutTimer = workoutTimer
        self.trainingPlanRepository = trainingPlanRepository
        self.trainingPlanCompletionMatcher = trainingPlanCompletionMatcher
        self.exerciseCatalogService = exerciseCatalogService
        self.trainingPlanPrescriptionBuilder = trainingPlanPrescriptionBuilder
        self.preferencesStore = preferencesStore
        self.workoutTimer.onTick = { [weak self] elapsedTime in
            self?.elapsedTime = elapsedTime
        }
    }

    var totalSets: Int {
        workoutExercises.flatMap { $0.sets }.filter { $0.setType != .warmup }.count
    }

    var formattedElapsedTime: String {
        let minutes = Int(elapsedTime) / 60
        let seconds = Int(elapsedTime) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    func startWorkout() {
        let workout = Workout()
        workoutStartTime = Date()
        currentWorkout = workout
        isWorkoutActive = true
        workoutExercises = []
        elapsedTime = 0

        startTimer()

        do {
            try workoutRepository.connect()
            try workoutRepository.saveWorkout(workout)
        } catch {
            print("Error starting workout: \(error)")
        }

        Haptic.medium.trigger()
    }

    func refreshCoverageScore() {
        do {
            try workoutRepository.connect()
            coverageScore = coverageScoreCalculator.calculate(
                workouts: try workoutRepository.getAllCompletedWorkouts()
            )
        } catch {
            coverageScore = .empty
            print("Error loading coverage score: \(error)")
        }
    }

    func startWorkoutFromCoverageSuggestion() {
        guard !isWorkoutActive else { return }
        let targetBodyParts = coverageScore.suggestedBodyParts.isEmpty ? [.legs, .back] : coverageScore.suggestedBodyParts
        let names = coverageExerciseNames(for: coverageScore, targetBodyParts: targetBodyParts)
        guard !names.isEmpty else {
            operationError = "当前偏好下没有可用的补强动作，请在训练管理中调整排除动作或避免部位。"
            return
        }
        let day = TrainingPlanDay(
            date: Date(),
            title: "覆盖补强",
            targetBodyParts: targetBodyParts,
            suggestedExerciseNames: names,
            note: coverageScore.nextWorkoutSuggestion
        )
        var workout = Workout()
        workout.exercises = plannedExercises(for: day)

        do {
            try workoutRepository.connect()
            try workoutRepository.saveWorkout(workout)
        } catch {
            operationError = "补强训练保存失败，请重试。"
            return
        }

        operationError = nil
        workoutStartTime = workout.startTime
        currentWorkout = workout
        isWorkoutActive = true
        elapsedTime = 0
        loadWorkoutExercises()
        expandedIds = Set(workoutExercises.map(\.id))
        startTimer()
        Haptic.success.trigger()
    }

    func resumeWorkout(from workout: Workout) {
        workoutStartTime = workout.startTime
        currentWorkout = workout
        isWorkoutActive = true
        elapsedTime = Date().timeIntervalSince(workout.startTime)
        expandedIds = []

        do {
            try workoutRepository.connect()
            workoutExercises = try workout.exercises.map { we in
                let lastSets = try workoutRepository.getLastWorkoutSets(for: we.exerciseId)
                return WorkoutExerciseDisplay(
                    from: we,
                    lastSets: lastSets.map { ExerciseSetDisplay(from: $0) },
                    unit: try resolvedUnit(for: we)
                )
            }
        } catch {
            print("Error resuming workout: \(error)")
            workoutExercises = workout.exercises.map { WorkoutExerciseDisplay(from: $0, lastSets: nil) }
        }

        for we in workoutExercises {
            expandedIds.insert(we.id)
        }

        startTimer()
        Haptic.success.trigger()
    }

    @discardableResult
    func finishWorkout() -> Bool {
        guard var workout = currentWorkout else { return false }

        guard workout.exercises.contains(where: { $0.sets.contains { $0.isCompleted && ($0.weight > 0 || $0.reps > 0) } }) else {
            operationError = "请至少完成一组训练，再结束。"
            return false
        }
        workout.exercises = workout.exercises.map { exercise in
            var completed = exercise
            completed.sets = exercise.sets.filter { $0.isCompleted && ($0.weight > 0 || $0.reps > 0) }
            return completed
        }.filter { !$0.sets.isEmpty }
        workout.endTime = Date()
        workout.isCompleted = true
        do {
            try workoutRepository.connect()
            try workoutRepository.saveWorkout(workout)
        } catch {
            operationError = "训练未保存，请重试。当前记录仍保留在训练页面。"
            return false
        }
        stopTimer()
        currentWorkout = workout
        loadWorkoutExercises()
        operationError = nil
        do {
            pendingNewPRs = try prService.evaluateAndSave(workout: workout)
            try autoMatchTrainingPlan(for: workout)
            let completedWorkouts = try workoutRepository.getAllCompletedWorkouts()
            coverageImpact = coverageScoreCalculator.impact(
                before: completedWorkouts.filter { $0.id != workout.id },
                after: completedWorkouts
            )
            coverageScore = coverageScoreCalculator.calculate(workouts: completedWorkouts)
        } catch {
            print("Error finishing workout: \(error)")
            pendingNewPRs = []
        }

        Haptic.success.trigger()
        return true
    }

    func dismissWorkoutSummary() {
        pendingNewPRs = []
        currentWorkout = nil
        isWorkoutActive = false
        workoutExercises = []
        expandedIds = []
        workoutStartTime = nil
        coverageImpact = .empty
    }

    func cancelWorkout() {
        stopTimer()

        if let workout = currentWorkout {
            try? workoutRepository.deleteWorkout(workout.id)
        }

        currentWorkout = nil
        isWorkoutActive = false
        workoutExercises = []
        expandedIds = []
        workoutStartTime = nil

        Haptic.medium.trigger()
    }

    func addExercise(_ exercise: Exercise) {
        let item = ExerciseCatalogItem(
            catalogId: exercise.isUserCreated ? "user:\(exercise.id)" : "db:\(exercise.id)",
            source: exercise.isUserCreated ? .user : .db,
            dbExerciseId: exercise.id,
            jsonExerciseId: nil,
            nameZh: exercise.name,
            nameEn: nil,
            bodyPart: exercise.bodyPart,
            unit: exercise.unit,
            equipmentId: nil,
            equipmentNameZh: nil,
            equipmentNameEn: nil,
            primaryMuscles: ExerciseMuscleMappingProvider.mapping(for: exercise.bodyPart).primaryMuscles,
            secondaryMuscles: ExerciseMuscleMappingProvider.mapping(for: exercise.bodyPart).secondaryMuscles,
            isUserCreated: exercise.isUserCreated,
            images: []
        )
        addExercise(item)
    }

    func addExercise(_ item: ExerciseCatalogItem) {
        guard var workout = currentWorkout else { return }
        guard let bodyPart = item.bodyPart else { return }
        let recordExerciseId = item.recordExerciseId
        guard !workout.exercises.contains(where: { $0.exerciseId == recordExerciseId }) else { return }

        let workoutExercise = WorkoutExercise(
            exerciseId: recordExerciseId,
            exerciseName: item.nameZh,
            bodyPart: bodyPart
        )

        workout.exercises.append(workoutExercise)
        currentWorkout = workout

        do {
            try workoutRepository.connect()
            try workoutRepository.saveWorkout(workout)
        } catch {
            print("Error adding exercise: \(error)")
        }

        loadWorkoutExercises()
        Haptic.light.trigger()
    }

    func replaceExercise(_ exercise: WorkoutExerciseDisplay, with item: ExerciseCatalogItem) {
        guard var workout = currentWorkout,
              let index = workout.exercises.firstIndex(where: { $0.id == exercise.id }),
              let bodyPart = item.bodyPart else { return }
        guard !workout.exercises[index].sets.contains(where: \.isCompleted) else {
            operationError = "这个动作已有完成记录，请保留它并添加新动作。"
            return
        }
        guard !workout.exercises.contains(where: { $0.id != exercise.id && $0.exerciseId == item.recordExerciseId }) else {
            operationError = "本次训练已经包含这个动作。"
            return
        }
        workout.exercises[index] = WorkoutExercise(id: exercise.id, exerciseId: item.recordExerciseId,
            exerciseName: item.nameZh, bodyPart: bodyPart)
        do {
            try workoutRepository.connect()
            try workoutRepository.saveWorkout(workout)
            currentWorkout = workout
            loadWorkoutExercises()
        } catch { operationError = "动作替换未保存，请重试。" }
    }

    func deleteExercise(_ workoutExercise: WorkoutExerciseDisplay) {
        guard var workout = currentWorkout else { return }

        workout.exercises.removeAll { $0.id == workoutExercise.id }
        currentWorkout = workout

        do {
            try workoutRepository.connect()
            try workoutRepository.saveWorkout(workout)
        } catch {
            print("Error deleting exercise: \(error)")
        }

        loadWorkoutExercises()
    }

    func updateExerciseName(_ workoutExercise: WorkoutExerciseDisplay, newName: String) {
        guard var workout = currentWorkout,
              let index = workout.exercises.firstIndex(where: { $0.id == workoutExercise.id }) else { return }

        workout.exercises[index].exerciseName = newName
        currentWorkout = workout

        do {
            try workoutRepository.connect()
            try workoutRepository.saveWorkout(workout)
        } catch {
            print("Error updating exercise name: \(error)")
        }

        loadWorkoutExercises()
    }

    func saveAsUserExercise(name: String, bodyPart: BodyPart) {
        do {
            try exerciseRepository.connect()
            try exerciseRepository.saveUserExercise(name: name, bodyPart: bodyPart)
            Haptic.success.trigger()
        } catch {
            print("Error saving user exercise: \(error)")
        }
    }

    func addSet(to workoutExercise: WorkoutExerciseDisplay, prefill: Bool) {
        guard var workout = currentWorkout,
              let index = workout.exercises.firstIndex(where: { $0.id == workoutExercise.id }) else { return }

        let lastSetNumber = workout.exercises[index].sets.count + 1

        // Pre-fill with last workout's values if enabled
        var defaultWeight: Double = 0
        var defaultReps: Int = 0
        if prefill, let lastSet = workoutExercise.lastSets?.last {
            defaultWeight = lastSet.weight
            defaultReps = lastSet.reps
        }

        let newSet = ExerciseSet(setNumber: lastSetNumber, weight: defaultWeight, reps: defaultReps)

        workout.exercises[index].sets.append(newSet)
        currentWorkout = workout

        do {
            try workoutRepository.connect()
            try workoutRepository.saveWorkout(workout)
        } catch {
            print("Error adding set: \(error)")
        }

        loadWorkoutExercises()
        expandedIds.insert(workoutExercise.id)
        Haptic.light.trigger()
    }

    func deleteSet(_ setId: String, from workoutExercise: WorkoutExerciseDisplay) {
        guard var workout = currentWorkout,
              let index = workout.exercises.firstIndex(where: { $0.id == workoutExercise.id }) else { return }

        workout.exercises[index].sets.removeAll { $0.id == setId }

        for i in 0..<workout.exercises[index].sets.count {
            workout.exercises[index].sets[i].setNumber = i + 1
        }

        currentWorkout = workout

        do {
            try workoutRepository.connect()
            try workoutRepository.saveWorkout(workout)
        } catch {
            print("Error deleting set: \(error)")
        }

        loadWorkoutExercises()
    }

    func toggleSetCompletion(_ setId: String, in exercise: WorkoutExerciseDisplay) {
        guard var workout = currentWorkout,
              let exerciseIndex = workout.exercises.firstIndex(where: { $0.id == exercise.id }),
              let setIndex = workout.exercises[exerciseIndex].sets.firstIndex(where: { $0.id == setId }) else { return }
        let set = workout.exercises[exerciseIndex].sets[setIndex]
        let valid = exercise.unit == .duration ? set.weight > 0 : set.reps > 0 && set.weight >= 0
        guard valid || set.isCompleted else {
            operationError = exercise.unit == .duration ? "请先填写有效分钟数。" : "请先填写有效次数，重量可以为0。"
            return
        }
        workout.exercises[exerciseIndex].sets[setIndex].isCompleted.toggle()
        do {
            try workoutRepository.connect()
            try workoutRepository.saveWorkout(workout)
            currentWorkout = workout
            loadWorkoutExercises()
            Haptic.light.trigger()
        } catch { operationError = "完成状态未保存，请重试。" }
    }

    func updateSet(_ setId: String, weight: Double, reps: Int, in workoutExercise: WorkoutExerciseDisplay) {
        guard var workout = currentWorkout,
              let weIndex = workout.exercises.firstIndex(where: { $0.id == workoutExercise.id }),
              let setIndex = workout.exercises[weIndex].sets.firstIndex(where: { $0.id == setId }) else { return }

        guard weight.isFinite, weight >= 0, reps >= 0 else {
            operationError = "训练数值不能为负数。"
            return
        }
        workout.exercises[weIndex].sets[setIndex].weight = weight
        workout.exercises[weIndex].sets[setIndex].reps = reps
        let valid = workoutExercise.unit == .duration ? weight > 0 : reps > 0
        if !valid { workout.exercises[weIndex].sets[setIndex].isCompleted = false }

        do {
            try workoutRepository.connect()
            try workoutRepository.saveWorkout(workout)
            currentWorkout = workout
            loadWorkoutExercises()
        } catch {
            operationError = "组记录未保存，请重试。"
        }
    }

    func toggleWarmUp(_ setId: String, in workoutExercise: WorkoutExerciseDisplay) {
        guard var workout = currentWorkout,
              let weIndex = workout.exercises.firstIndex(where: { $0.id == workoutExercise.id }),
              let setIndex = workout.exercises[weIndex].sets.firstIndex(where: { $0.id == setId }) else { return }

        let currentType = workout.exercises[weIndex].sets[setIndex].setType
        workout.exercises[weIndex].sets[setIndex].setType = currentType == .warmup ? .normal : .warmup
        currentWorkout = workout

        do {
            try workoutRepository.connect()
            try workoutRepository.saveWorkout(workout)
        } catch {
            print("Error toggling warm up: \(error)")
        }

        loadWorkoutExercises()
        Haptic.light.trigger()
    }

    func toggleExpand(for id: String) {
        if expandedIds.contains(id) {
            expandedIds.remove(id)
        } else {
            expandedIds.insert(id)
        }
    }

    func isExpanded(_ id: String) -> Bool {
        expandedIds.contains(id)
    }

    func startWorkoutFromTemplate(_ templateId: String) {
        do {
            try templateRepository.connect()
            guard let result = try templateRepository.createWorkoutFromTemplate(templateId) else { return }
            let (workout, exercisesDisplay) = result

            workoutStartTime = workout.startTime
            currentWorkout = workout
            isWorkoutActive = true
            workoutExercises = exercisesDisplay
            elapsedTime = 0
            expandedIds = Set(exercisesDisplay.map { $0.id })

            try workoutRepository.connect()
            try workoutRepository.saveWorkout(workout)
            startTimer()
            Haptic.success.trigger()
        } catch {
            print("Error starting workout from template: \(error)")
        }
    }

    func startWorkoutFromPlan(day: TrainingPlanDay, planId: String) {
        var workout = Workout(trainingPlanId: planId, plannedDayId: day.id)
        workoutStartTime = workout.startTime
        workout.exercises = plannedExercises(for: day)
        currentWorkout = workout
        isWorkoutActive = true
        elapsedTime = 0
        expandedIds = []

        do {
            try workoutRepository.connect()
            try workoutRepository.saveWorkout(workout)
        } catch {
            print("Error starting workout from plan: \(error)")
        }

        loadWorkoutExercises()
        expandedIds = Set(workoutExercises.map { $0.id })
        startTimer()
        Haptic.success.trigger()
    }

    private func loadWorkoutExercises() {
        guard let workout = currentWorkout else {
            workoutExercises = []
            return
        }

        do {
            try workoutRepository.connect()
            workoutExercises = try workout.exercises.map { we in
                let lastSets = try workoutRepository.getLastWorkoutSets(for: we.exerciseId)
                return WorkoutExerciseDisplay(
                    from: we,
                    lastSets: lastSets.map { ExerciseSetDisplay(from: $0) },
                    unit: try resolvedUnit(for: we)
                )
            }
        } catch {
            print("Error loading workout exercises: \(error)")
            workoutExercises = workout.exercises.map { WorkoutExerciseDisplay(from: $0, lastSets: nil) }
        }
    }

    private func startTimer() {
        guard let workoutStartTime else {
            return
        }
        workoutTimer.start(from: workoutStartTime)
    }

    private func stopTimer() {
        workoutTimer.stop()
    }

    private func resolvedUnit(for workoutExercise: WorkoutExercise) throws -> ExerciseUnit {
        if workoutExercise.exerciseId.hasPrefix("plan:"), let unit = GoalExerciseRules.unit(for: workoutExercise.exerciseName) { return unit }
        if let exercise = try exerciseRepository.getExercise(by: workoutExercise.exerciseId) {
            return exercise.unit
        }

        return ExerciseUnitResolver.unit(
            forRecordExerciseId: workoutExercise.exerciseId,
            exerciseName: workoutExercise.exerciseName,
            bodyPart: workoutExercise.bodyPart
        )
    }

    private func autoMatchTrainingPlan(for workout: Workout) throws {
        guard let plan = try trainingPlanRepository.getActivePlan(),
              let match = trainingPlanCompletionMatcher.matchCompletedWorkout(workout, in: plan) else {
            return
        }
        try trainingPlanRepository.updateDayStatus(
            planId: plan.id,
            dayId: match.dayId,
            status: match.status,
            matchedWorkoutId: workout.id
        )
    }

    private func plannedExercises(for day: TrainingPlanDay) -> [WorkoutExercise] {
        let fallbackBodyPart = day.targetBodyParts.first ?? .chest
        let catalogItems = (try? exerciseCatalogService.loadCatalogItems()) ?? []
        let prescriptions = trainingPlanPrescriptionBuilder.fallbackPrescriptions(
            for: day,
            workouts: (try? workoutRepository.getAllCompletedWorkouts()) ?? [],
            catalogItems: catalogItems
        )
        var usedExerciseIds: Set<String> = []

        return prescriptions.compactMap { prescription in
            let matchedItem = prescription.bodyPart != nil
                ? catalogItems.first { $0.nameZh == prescription.exerciseName || $0.nameEn == prescription.exerciseName }
                : bestCatalogItem(for: prescription.exerciseName, in: catalogItems)
            let exerciseId = (prescription.bodyPart != nil && GoalExerciseRules.unit(for: prescription.exerciseName) == prescription.unit ? nil : matchedItem?.recordExerciseId) ?? "plan:\(exerciseSearchScorer.normalize(prescription.exerciseName))"
            guard !usedExerciseIds.contains(exerciseId) else { return nil }
            usedExerciseIds.insert(exerciseId)

            return WorkoutExercise(
                exerciseId: exerciseId,
                exerciseName: matchedItem?.nameZh ?? prescription.exerciseName,
                bodyPart: prescription.bodyPart ?? matchedItem?.bodyPart ?? fallbackBodyPart,
                sets: plannedSets(for: prescription)
            )
        }
    }

    private func coverageExerciseNames(for score: TrainingCoverageScore, targetBodyParts: [BodyPart]) -> [String] {
        var preferred: [String] = []
        if score.missingMuscles.contains(.hamstring) || score.missingMuscles.contains(.gluteal) {
            preferred += ["罗马尼亚硬拉", "腿弯举", "臀桥"]
        }
        if score.missingMuscles.contains(.calves) {
            preferred += ["小腿提踵"]
        }
        if score.missingMuscles.contains(.lowerBack) || score.missingMuscles.contains(.upperBack) {
            preferred += ["坐姿划船", "高位下拉", "山羊挺身"]
        }
        if score.missingMuscles.contains(.deltoids) {
            preferred += ["杠铃推举", "哑铃侧平举", "面拉"]
        }
        if score.missingMuscles.contains(.abs) {
            preferred += ["平板支撑", "卷腹", "俄语转体"]
        }

        let defaults: [BodyPart: [String]] = [
            .chest: ["杠铃卧推", "上斜卧推", "哑铃飞鸟"],
            .back: ["高位下拉", "坐姿划船", "山羊挺身"],
            .shoulders: ["杠铃推举", "哑铃侧平举", "面拉"],
            .arms: ["杠铃弯举", "绳索下压", "锤式弯举"],
            .legs: ["深蹲", "罗马尼亚硬拉", "腿弯举"],
            .core: ["平板支撑", "卷腹", "俄语转体"]
        ]
        preferred += targetBodyParts.flatMap { defaults[$0] ?? [] }

        let preferences = preferencesStore.load()
        let normalize = exerciseSearchScorer.normalize
        let excluded = Set(preferences.excludedExerciseNames.map(normalize))
        let locked = Set(preferences.lockedExerciseNames.map(normalize))
        let history = (try? workoutRepository.getAllCompletedWorkouts()) ?? []
        let recentNames = Set(history.filter { $0.isCompleted && HeatmapPeriod.week.contains($0.startTime) }.flatMap(\.exercises).map { normalize($0.exerciseName) })
        let catalog = (try? exerciseCatalogService.loadCatalogItems()) ?? []
        let ranked = catalog.filter { item in
            guard let part = item.bodyPart else { return false }
            return targetBodyParts.contains(part) && !preferences.avoidedBodyParts.contains(part)
                && !excluded.contains(normalize(item.nameZh)) && !excluded.contains(normalize(item.nameEn ?? ""))
        }.map { item -> (ExerciseCatalogItem, Int) in
            let mapping = ExerciseMuscleMappingProvider.mapping(for: WorkoutExercise(exerciseId: item.recordExerciseId, exerciseName: item.nameZh, bodyPart: item.bodyPart!))
            var score = mapping.primaryMuscles.filter { coverageScore.missingMuscles.contains($0) }.count * 20
            score += preferred.contains(item.nameZh) ? 5 : 0
            score += item.source == .json ? 0 : 2
            score += locked.contains(normalize(item.nameZh)) ? 100 : 0
            score -= recentNames.contains(normalize(item.nameZh)) ? 15 : 0
            if preferences.equipmentPreference == .machine && (item.equipmentId != nil || item.nameZh.contains("机")) { score += 30 }
            if preferences.equipmentPreference == .freeWeight && (item.nameZh.contains("杠铃") || item.nameZh.contains("哑铃")) { score += 30 }
            return (item, score)
        }.sorted { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            return lhs.0.catalogId < rhs.0.catalogId
        }
        var seen: Set<String> = []
        return ranked.map { $0.0.nameZh }.filter { seen.insert(normalize($0)).inserted }.prefix(3).map { $0 }
    }

    private func plannedSets(for prescription: TrainingPlanExercisePrescription) -> [ExerciseSet] {
        let count = max(prescription.setCount, 0)
        guard count > 0 else { return [] }

        return (1...count).map { setNumber in
            switch prescription.unit {
            case .duration:
                return ExerciseSet(
                    setNumber: setNumber,
                    weight: prescription.targetDurationMinutes ?? 0,
                    reps: 0
                )
            case .weight:
                return ExerciseSet(
                    setNumber: setNumber,
                    weight: prescription.targetWeight ?? 0,
                    reps: prescription.targetRepsMax ?? prescription.targetRepsMin ?? 0
                )
            case .reps:
                return ExerciseSet(
                    setNumber: setNumber,
                    weight: 0,
                    reps: prescription.targetRepsMax ?? prescription.targetRepsMin ?? 0
                )
            }
        }
    }

    private func bestCatalogItem(for exerciseName: String, in items: [ExerciseCatalogItem]) -> ExerciseCatalogItem? {
        let query = exerciseSearchScorer.normalize(exerciseName)
        guard !query.isEmpty else { return nil }
        if let exact = items.first(where: {
            exerciseSearchScorer.normalize($0.nameZh) == query ||
            exerciseSearchScorer.normalize($0.nameEn ?? "") == query
        }) {
            return exact
        }
        return exerciseSearchScorer.sortedCatalogItems(items, query: exerciseName).first
    }
}

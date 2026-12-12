import SwiftUI

@main
struct RockFitApp: App {
    @StateObject private var appState = AppState()

    init() {
        configureAppearance()
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--ui-testing"), arguments.contains("--reset-ui-data") {
            UserDefaults.standard.removeObject(forKey: "fitrock.activeTrainingPlan")
            UserDefaults.standard.removeObject(forKey: "fitrock.trainingPlanHistory")
            UserDefaults.standard.removeObject(forKey: "fitrock.trainingPlanPreferences")
            try? FileManager.default.removeItem(at: TrainingJourneyStore.localURL)
        }
        if arguments.contains("--ui-testing"), arguments.contains("--reset-guidance-data") {
            try? FileManager.default.removeItem(at: FileGuidancePersistence.local.url)
            UserDefaults.standard.removeObject(forKey: "fitrock.trainingPlanPreferences")
        }
        if arguments.contains("--ui-testing"), arguments.contains("--seed-completed-goal-stage") {
            seedCompletedGoalStage()
        }
        #endif
    }

    #if DEBUG
    private func seedCompletedGoalStage() {
        do {
            try DatabaseManager.shared.connect()
            let start = Calendar.current.date(byAdding: .day, value: -28, to: Date())!
            let preferences = TrainingPlanPreferences(goal: .hypertrophy, preferredDaysPerWeek: 3,
                maxSessionMinutes: 45, splitStyle: .fullBody, rotationLevel: .stable,
                enableWeakPointBoost: false, experience: .starting, environment: .gym)
            let catalog = try ExerciseCatalogService().loadCatalogItems()
            let plan = TrainingPlanRecommendationEngine().recommend(workouts: [],
                heatmapSummary: MuscleHeatmapCalculator().calculate(workouts: [], period: .month),
                preferences: preferences, catalogItems: catalog, startDate: start)
            try UserDefaultsTrainingPlanRepository.shared.savePlan(plan)
            UserDefaultsTrainingPlanPreferencesStore.shared.save(preferences)
            for day in plan.weeks.flatMap(\.days).prefix(9) {
                let date = day.availableFrom ?? day.date
                let workout = Workout(startTime: date, endTime: date.addingTimeInterval(1800),
                    exercises: [WorkoutExercise(exerciseId: "test-stage", exerciseName: "阶段测试动作", bodyPart: .chest,
                        sets: [ExerciseSet(setNumber: 1, weight: 10, reps: 10, isCompleted: true)])],
                    isCompleted: true, trainingPlanId: plan.id, plannedDayId: day.id)
                try DatabaseManager.shared.saveWorkout(workout)
            }
        } catch { assertionFailure("Goal UI fixture could not be created: \(error)") }
    }
    #endif

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .preferredColorScheme(.dark)
                .onAppear {
                    appState.prepareForLaunch()
                }
                .fullScreenCover(isPresented: $appState.showConsentGate) {
                    PrivacyConsentView(
                        onAccept: {
                            appState.acceptPrivacyConsent()
                        }
                    )
                }
                .fullScreenCover(isPresented: $appState.showOnboarding) {
                    OnboardingView(
                        onStartFirstWorkout: {
                            appState.completeOnboarding(startFirstWorkout: false)
                        },
                        onFinish: {
                            appState.completeOnboarding(startFirstWorkout: false)
                        }
                    )
                }
                .alert("检测到未保存的训练", isPresented: $appState.showRecoveryAlert) {
                    Button("恢复训练") {
                        appState.resumeWorkout()
                    }
                    Button("放弃", role: .destructive) {
                        appState.discardUnfinishedWorkout()
                    }
                } message: {
                    if let workout = appState.unfinishedWorkout {
                        Text("\(formatDate(workout.startTime)) · \(formatDuration(Date().timeIntervalSince(workout.startTime)))")
                    }
                }
        }
    }

    private func configureAppearance() {
        let tabBarAppearance = UITabBarAppearance()
        tabBarAppearance.configureWithOpaqueBackground()
        tabBarAppearance.backgroundColor = UIColor(Theme.Colors.background)
        UITabBar.appearance().standardAppearance = tabBarAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabBarAppearance

        let navBarAppearance = UINavigationBarAppearance()
        navBarAppearance.configureWithOpaqueBackground()
        navBarAppearance.backgroundColor = UIColor(Theme.Colors.background)
        navBarAppearance.titleTextAttributes = [.foregroundColor: UIColor(Theme.Colors.textPrimary)]
        navBarAppearance.largeTitleTextAttributes = [.foregroundColor: UIColor(Theme.Colors.textPrimary)]
        UINavigationBar.appearance().standardAppearance = navBarAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navBarAppearance
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: date)
    }

    private func formatDuration(_ interval: TimeInterval) -> String {
        let minutes = Int(interval) / 60
        return "\(minutes) 分钟"
    }
}

// MARK: - AppState
final class AppState: ObservableObject {
    @Published var unfinishedWorkout: Workout?
    @Published var showRecoveryAlert = false
    @Published var shouldResumeWorkout = false
    /// 默认进入目标与当前训练安排；自由训练始终可用。
    @Published var selectedTab = 1
    @Published var workoutStartedExternally = false
    @Published var showOnboarding = false
    @Published var showConsentGate = false

    private let db: WorkoutRepository
    private let onboardingStore: OnboardingStateStore
    private let privacyConsentStore: PrivacyConsentStore

    init(
        db: WorkoutRepository = DatabaseManager.shared,
        onboardingStore: OnboardingStateStore = .shared,
        privacyConsentStore: PrivacyConsentStore = .shared
    ) {
        self.db = db
        self.onboardingStore = onboardingStore
        self.privacyConsentStore = privacyConsentStore
    }

    func prepareForLaunch(arguments: [String] = ProcessInfo.processInfo.arguments) {
        checkForUnfinishedWorkout()
        showConsentOrOnboardingIfNeeded(arguments: arguments)
    }

    func checkForUnfinishedWorkout() {
        do {
            try db.connect()
            if try db.hasUnfinishedWorkout() {
                unfinishedWorkout = try db.getUnfinishedWorkout()
                if unfinishedWorkout != nil {
                    showRecoveryAlert = true
                }
            } else {
                clearRecoveryState()
            }
        } catch {
            print("Error checking for unfinished workout: \(error)")
        }
    }

    func resumeWorkout() {
        shouldResumeWorkout = true
        showRecoveryAlert = false
        selectedTab = 1
    }

    func discardUnfinishedWorkout() {
        showRecoveryAlert = false
        if let workout = unfinishedWorkout {
            try? db.deleteWorkout(workout.id)
        }
        clearRecoveryState()
    }

    func markWorkoutCompleted(_ workoutId: String?) {
        guard workoutId == nil || unfinishedWorkout?.id == workoutId else { return }
        clearRecoveryState()
    }

    func showConsentOrOnboardingIfNeeded(arguments: [String] = ProcessInfo.processInfo.arguments) {
        if arguments.contains("--ui-testing"), arguments.contains("--reset-privacy-consent") {
            privacyConsentStore.resetForTesting()
        }
        if arguments.contains("--ui-testing"), arguments.contains("--accept-privacy-consent") {
            privacyConsentStore.accept()
        }

        guard privacyConsentStore.hasAcceptedCurrentConsent else {
            showConsentGate = true
            showOnboarding = false
            return
        }

        showConsentGate = false
        showOnboardingIfNeeded(arguments: arguments)
    }

    func showOnboardingIfNeeded(arguments: [String] = ProcessInfo.processInfo.arguments) {
        if arguments.contains("--skip-onboarding") {
            onboardingStore.markSeen()
            showOnboarding = false
            return
        }
        if arguments.contains("--reset-onboarding") {
            onboardingStore.resetForReplay()
        }
        guard !onboardingStore.hasSeenOnboarding else { return }
        showOnboarding = true
    }

    func completeOnboarding(startFirstWorkout: Bool) {
        onboardingStore.markSeen()
        showOnboarding = false
        if startFirstWorkout {
            selectedTab = 1
        }
    }

    func replayOnboarding() {
        showOnboarding = true
    }

    func acceptPrivacyConsent() {
        privacyConsentStore.accept()
        showConsentGate = false
        showOnboardingIfNeeded()
    }

    private func clearRecoveryState() {
        unfinishedWorkout = nil
        shouldResumeWorkout = false
        showRecoveryAlert = false
        workoutStartedExternally = false
    }
}

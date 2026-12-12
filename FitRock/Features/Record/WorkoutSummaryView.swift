import SwiftUI

struct WorkoutSummaryView: View {
    let workout: Workout?
    let exercises: [WorkoutExerciseDisplay]
    let duration: TimeInterval
    let newPRs: [PersonalRecordEvent]
    let coverageImpact: TrainingCoverageImpact
    let onComplete: () -> Void

    init(workout: Workout?, exercises: [WorkoutExerciseDisplay], duration: TimeInterval, newPRs: [PersonalRecordEvent] = [], coverageImpact: TrainingCoverageImpact = .empty, onComplete: @escaping () -> Void) {
        self.workout = workout
        self.exercises = exercises
        self.duration = duration
        self.newPRs = newPRs
        self.coverageImpact = coverageImpact
        self.onComplete = onComplete
    }

    @Environment(\.dismiss) private var dismiss
    @StateObject private var journey = TrainingJourneyStore()
    @State private var selectedEffort: WorkoutEffort?
    @State private var showCoverage = false

    private var totalVolume: Double {
        exercises.flatMap { $0.sets }.reduce(0) { $0 + ($1.weight * Double($1.reps)) }
    }

    private var totalSets: Int {
        exercises.flatMap { $0.sets }.filter { $0.setType != .warmup }.count
    }

    private var formattedDuration: String {
        let minutes = Int(duration) / 60
        if minutes < 60 {
            return "\(minutes)分钟"
        } else {
            let hours = minutes / 60
            let remainingMinutes = minutes % 60
            return "\(hours)小时\(remainingMinutes)分钟"
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.Colors.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: Theme.Spacing.lg) {
                        summaryHeader

                        feedbackCard

                        DisclosureGroup("查看覆盖变化", isExpanded: $showCoverage) {
                            coverageImpactCard
                        }

                        if !newPRs.isEmpty {
                            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                                HStack {
                                    Image(systemName: "trophy.fill")
                                        .foregroundColor(Theme.Colors.warning)
                                    Text("新纪录")
                                        .font(Theme.Fonts.headline)
                                        .foregroundColor(Theme.Colors.textPrimary)
                                }

                                ForEach(newPRs) { event in
                                    HStack(spacing: Theme.Spacing.sm) {
                                        Image(systemName: event.prType.icon)
                                            .font(.title2)
                                            .foregroundColor(Theme.Colors.warning)
                                            .frame(width: 28)

                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack {
                                                Text(event.exerciseName)
                                                    .font(Theme.Fonts.body)
                                                    .foregroundColor(Theme.Colors.textPrimary)
                                                Spacer()
                                                Text(event.formattedNewValue)
                                                    .font(.system(size: 16, weight: .bold))
                                                    .foregroundColor(Theme.Colors.accent)
                                            }
                                            HStack {
                                                Text(event.prType.displayName)
                                                    .font(Theme.Fonts.caption)
                                                    .foregroundColor(Theme.Colors.textMuted)
                                                Spacer()
                                                if event.isNewRecord {
                                                    Text("新纪录")
                                                        .font(.system(size: 11, weight: .semibold))
                                                        .foregroundColor(Theme.Colors.success)
                                                } else if !event.formattedImprovement.isEmpty {
                                                    Text(event.formattedImprovement)
                                                        .font(.system(size: 11, weight: .semibold))
                                                        .foregroundColor(Theme.Colors.success)
                                                }
                                            }
                                        }
                                    }
                                    .padding(.vertical, Theme.Spacing.xs)
                                    if event.id != newPRs.last?.id {
                                        Divider()
                                    }
                                }
                            }
                            .padding()
                            .background(Theme.Colors.surface)
                            .cornerRadius(Theme.CornerRadius.medium)
                        }

                        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                            Text("训练详情")
                                .font(Theme.Fonts.headline)
                                .foregroundColor(Theme.Colors.textPrimary)

                            ForEach(exercises) { we in
                                ExerciseSummaryRow(workoutExercise: we)
                            }
                        }
                        .padding()
                        .background(Theme.Colors.surface)
                        .cornerRadius(Theme.CornerRadius.medium)
                    }
                    .padding()
                }
            }
            .navigationTitle("训练完成")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") {
                        onComplete()
                        dismiss()
                    }
                    .foregroundColor(Theme.Colors.accent)
                }
            }
        }
    }

    private var feedbackCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("今天感觉如何？").font(.headline)
            Text("可选反馈，用于阶段回顾，不会直接更改计划。")
                .font(.caption).foregroundColor(Theme.Colors.textSecondary)
            HStack {
                ForEach(WorkoutEffort.allCases, id: \.self) { effort in
                    Button {
                        guard let workout, workout.isCompleted else { return }
                        journey.reload()
                        if journey.setEffort(effort, for: workout.id) { selectedEffort = effort }
                    } label: {
                        Text(effort.rawValue).frame(maxWidth: .infinity).padding(.vertical, 12)
                            .foregroundColor(selectedEffort == effort ? Theme.Colors.onAccent : Theme.Colors.textPrimary)
                            .background(selectedEffort == effort ? Theme.Colors.accent : Theme.Colors.surface2)
                            .cornerRadius(Theme.CornerRadius.small)
                    }.disabled(!journey.canEdit)
                }
            }
            if selectedEffort != nil {
                Button("撤回感受反馈") {
                    guard let workout else { return }
                    journey.reload()
                    if journey.setEffort(nil, for: workout.id) { selectedEffort = nil }
                }.font(.caption)
            }
            if let error = journey.error { Text(error).foregroundColor(Theme.Colors.error) }
        }
        .padding().background(Theme.Colors.surface).cornerRadius(Theme.CornerRadius.medium)
        .onAppear {
            journey.reload()
            if let workout { selectedEffort = journey.state.efforts[workout.id] }
        }
    }

    private var summaryHeader: some View {
        VStack(spacing: Theme.Spacing.md) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 60))
                .foregroundColor(Theme.Colors.success)

            Text("本次训练已保存")
                .font(Theme.Fonts.title)
                .foregroundColor(Theme.Colors.textPrimary)

            HStack(spacing: Theme.Spacing.xl) {
                SummaryStatItem(title: "时长", value: formattedDuration)
                SummaryStatItem(title: "容量", value: "\(Int(totalVolume))kg")
                SummaryStatItem(title: "组数", value: "\(totalSets)")
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(Theme.Colors.surface)
        .cornerRadius(Theme.CornerRadius.medium)
    }

    private var coverageImpactCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack {
                Label("本次覆盖变化", systemImage: "scope")
                    .font(Theme.Fonts.headline)
                    .foregroundColor(Theme.Colors.textPrimary)
                Spacer()
                if let afterScore = coverageImpact.afterScore {
                    Text("\(afterScore) 分")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Theme.Colors.accent)
                }
            }

            if coverageImpact.scoreDelta != 0 {
                Text("覆盖分 \(coverageImpact.scoreDelta > 0 ? "+" : "")\(coverageImpact.scoreDelta)")
                    .font(Theme.Fonts.body)
                    .foregroundColor(coverageImpact.scoreDelta >= 0 ? Theme.Colors.success : Theme.Colors.warning)
            }

            if !coverageImpact.newlyCoveredMuscles.isEmpty {
                Text("新增覆盖：" + coverageImpact.newlyCoveredMuscles.map(\.displayName).joined(separator: "、"))
                    .font(Theme.Fonts.body)
                    .foregroundColor(Theme.Colors.textSecondary)
            } else {
                Text("本次训练已计入最近 7 天肌群覆盖统计")
                    .font(Theme.Fonts.body)
                    .foregroundColor(Theme.Colors.textSecondary)
            }

            Text(coverageImpact.nextWorkoutSuggestion)
                .font(Theme.Fonts.caption)
                .foregroundColor(Theme.Colors.accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Theme.Colors.surface)
        .cornerRadius(Theme.CornerRadius.medium)
        .accessibilityIdentifier("coverage-impact-card")
    }
}

struct SummaryStatItem: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: Theme.Spacing.xs) {
            Text(value)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(Theme.Colors.accent)
            Text(title)
                .font(Theme.Fonts.caption)
                .foregroundColor(Theme.Colors.textMuted)
        }
    }
}

struct ExerciseSummaryRow: View {
    let workoutExercise: WorkoutExerciseDisplay

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack {
                Text(workoutExercise.exerciseName)
                    .font(Theme.Fonts.body)
                    .foregroundColor(Theme.Colors.textPrimary)
                Spacer()
                Text(workoutExercise.bodyPart.displayName)
                    .font(Theme.Fonts.caption)
                    .foregroundColor(workoutExercise.bodyPart.themeColor)
            }

            Text(formatSets(workoutExercise.sets))
                .font(Theme.Fonts.caption)
                .foregroundColor(Theme.Colors.textMuted)
        }
        .padding(.vertical, Theme.Spacing.xs)
    }

    private func formatSets(_ sets: [ExerciseSetDisplay]) -> String {
        let validSets = sets.filter { $0.setType != .warmup }
        let parts = validSets.prefix(5).map { set in
            if workoutExercise.unit == .duration {
                if set.weight.truncatingRemainder(dividingBy: 1) == 0 {
                    return String(format: "%.0f分钟", set.weight)
                }
                return String(format: "%.1f分钟", set.weight)
            }
            return String(format: "%.1fkg × %d次", set.weight, set.reps)
        }
        let result = parts.joined(separator: " | ")
        if validSets.count > 5 {
            return result + " ..."
        }
        return result
    }
}

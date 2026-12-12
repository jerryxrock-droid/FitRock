import SwiftUI

struct TrainingGoalSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var preferences: TrainingPlanPreferences
    @State private var preview: TrainingPlan?
    @State private var error: String?
    private let initialPlan: TrainingPlan?
    private let initialPreferences: TrainingPlanPreferences
    private let adjustment: StageAdjustment?
    private let onSaved: () -> Void
    private let repository = UserDefaultsTrainingPlanRepository.shared

    init(plan: TrainingPlan?, adjustment: StageAdjustment? = nil, onSaved: @escaping () -> Void) {
        initialPlan = plan
        self.adjustment = adjustment
        self.onSaved = onSaved
        let saved = UserDefaultsTrainingPlanPreferencesStore.shared.load()
        initialPreferences = saved
        var draft = plan?.goalPreferences ?? saved
        if let plan, let adjustment { draft = adjustment.preferences(from: plan) }
        draft.equipmentPreference = saved.equipmentPreference
        if saved != .default {
            draft.rotationLevel = saved.rotationLevel
            draft.enableWeakPointBoost = saved.enableWeakPointBoost
            if adjustment == nil || saved.splitStyle == .custom {
                draft.splitStyle = saved.splitStyle
                draft.customSessionTemplates = saved.customSessionTemplates
            }
        }
        draft.excludedExerciseNames = saved.excludedExerciseNames
        draft.lockedExerciseNames = saved.lockedExerciseNames
        draft.avoidedBodyParts = saved.avoidedBodyParts
        if !TrainingPlanGoal.userGoals.contains(draft.goal) { draft.goal = .wellness }
        draft.preferredDaysPerWeek = draft.preferredDaysPerWeek ?? 3
        draft.maxSessionMinutes = draft.maxSessionMinutes ?? 45
        draft.experience = draft.experience ?? .starting
        draft.environment = draft.environment ?? .gym
        _preferences = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let preview {
                    Section("你的下一阶段") {
                        Text(preview.goal.displayName).font(.title2.bold())
                        Text("每周 \(preview.trainingDaysPerWeek) 次 · 每次约 \(preview.recommendedSessionMinutes ?? 45) 分钟 · 4周")
                        Text(preview.recommendationReason).font(.subheadline).foregroundColor(.secondary)
                        ForEach(preview.weeks.first?.days ?? []) { day in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(day.title).font(.headline)
                                Text(day.suggestedExerciseNames.joined(separator: " / ")).font(.subheadline).foregroundColor(.secondary)
                            }.padding(.vertical, 4)
                        }
                    }
                    Section {
                        Text("组数、重量和次数是可修改的起始参考；无记录的动作请先选择可控目标。")
                        if initialPlan != nil {
                            Text("确认会结束当前阶段并保存到阶段历史，不删除训练与评估。")
                        }
                        Button(initialPlan == nil ? "确认并开始训练阶段" : "确认并开始下一阶段", action: confirm)
                            .font(.headline).accessibilityIdentifier("goal-confirm")
                        Button("再调整") { self.preview = nil }
                    }
                } else {
                    Section {
                        Text(adjustment == nil ? "你想怎样改变？" : "让安排更适合你").font(.title2.bold())
                        if let adjustment { Text("调整方向：\(adjustment.rawValue)。确认前不会更改当前计划。") }
                        ForEach(TrainingPlanGoal.userGoals, id: \.self) { goal in
                            Button { preferences.goal = goal } label: {
                                HStack {
                                    Image(systemName: goal.symbol).frame(width: 28)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(goal.displayName).font(.headline)
                                        Text(goal.goalDescription).font(.caption).foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: preferences.goal == goal ? "checkmark.circle.fill" : "circle")
                                }.foregroundColor(Theme.Colors.textPrimary).padding(.vertical, 6)
                            }.accessibilityIdentifier("goal-option-\(goal.rawValue)")
                        }
                    }
                    Section("按你的时间和条件安排") {
                        Picker("训练经验", selection: Binding(get: { preferences.experience ?? .starting }, set: { preferences.experience = $0 })) {
                            ForEach(TrainingExperience.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Picker("每周次数", selection: Binding(get: { preferences.preferredDaysPerWeek ?? 3 }, set: { preferences.preferredDaysPerWeek = $0 })) {
                            ForEach(1...6, id: \.self) { Text("\($0) 次").tag($0) }
                        }
                        Picker("单次时间", selection: Binding(get: { preferences.maxSessionMinutes ?? 45 }, set: { preferences.maxSessionMinutes = $0 })) {
                            ForEach([30, 45, 60, 75], id: \.self) { Text("\($0) 分钟").tag($0) }
                        }
                        Picker("训练环境", selection: Binding(get: { preferences.environment ?? .gym }, set: { preferences.environment = $0 })) {
                            ForEach(TrainingEnvironment.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    }
                    Section {
                        Button("生成我的安排", action: generate).font(.headline).accessibilityIdentifier("goal-generate")
                        Text("不需要填写体重或体脂。生成只是预览，确认后才开始。排除动作和避免部位沿用训练管理中的设置。")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
                if let error { Section { Text(error).foregroundColor(Theme.Colors.error) } }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.Colors.background)
            .navigationTitle(preview == nil ? "设定训练目标" : "确认训练安排")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("暂不调整") { dismiss() } } }
            .tint(Theme.Colors.accent)
        }
    }

    private func generate() {
        do {
            try DatabaseManager.shared.connect()
            let workouts = try DatabaseManager.shared.getAllCompletedWorkouts()
            let catalog = try ExerciseCatalogService().loadCatalogItems()
            if initialPreferences == .default {
                preferences.rotationLevel = .stable
                preferences.enableWeakPointBoost = false
                preferences.splitStyle = (preferences.preferredDaysPerWeek ?? 3) <= 3 ? .fullBody : .upperLower
            }
            var plan = TrainingPlanRecommendationEngine().recommend(workouts: workouts,
                heatmapSummary: MuscleHeatmapCalculator().calculate(workouts: workouts, period: .month),
                preferences: preferences, catalogItems: catalog)
            guard plan.weeks.allSatisfy({ !$0.days.isEmpty && $0.days.allSatisfy { !$0.suggestedExerciseNames.isEmpty } }) else {
                error = "当前器械条件和排除设置下没有足够动作，请调整环境或在训练管理中检查排除项。"
                return
            }
            plan.recommendationReason = "\(preferences.goal.goalDescription)。依据你选择的\(preferences.experience?.rawValue ?? "训练经验")、\(preferences.environment?.rawValue ?? "训练环境")和可用时间安排；动作按已保存的偏好安排，目标参数可在训练中调整。"
            error = nil
            preview = plan
        } catch { self.error = "暂时无法生成安排：\(error.localizedDescription)" }
    }

    private func confirm() {
        guard let preview else { return }
        do {
            guard UserDefaultsTrainingPlanPreferencesStore.shared.load() == initialPreferences else {
                error = "训练偏好已发生变化，请关闭后重新生成，以保留新的选择。"
                return
            }
            let current = try repository.getActivePlan()
            guard current?.id == initialPlan?.id, current?.updatedAt == initialPlan?.updatedAt else {
                error = "当前计划已发生变化，请关闭后重新生成，避免覆盖新的安排。"
                return
            }
            try DatabaseManager.shared.connect()
            guard try DatabaseManager.shared.getUnfinishedWorkout() == nil else {
                error = "请先结束或取消正在进行的训练，再开始新阶段。"
                return
            }
            try repository.savePlan(preview)
            UserDefaultsTrainingPlanPreferencesStore.shared.save(preferences)
            onSaved()
            dismiss()
        } catch { self.error = "安排未能保存：\(error.localizedDescription)" }
    }
}

struct TrainingStageReviewView: View {
    let plan: TrainingPlan
    var onPlanChanged: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @StateObject private var journey = TrainingJourneyStore()
    @State private var evaluation: StageEvaluation?
    @State private var adjustment = StageAdjustment.maintain
    @State private var showNextStage = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(plan.goal.displayName).font(.title2.bold())
                    Text("\(plan.startDate.formatted(date: .abbreviated, time: .omitted)) — \(plan.endDate.formatted(date: .abbreviated, time: .omitted))")
                    Text("由你主动评估，只使用截至评估时间的记录。不会自动结束阶段。")
                        .font(.caption).foregroundColor(.secondary)
                    NavigationLink("查看评估示例（只读）") { StageEvaluationExampleView() }
                    Button(evaluation == nil ? "评估本阶段" : "重新评估并保存快照", action: evaluate)
                        .accessibilityIdentifier("stage-evaluate").disabled(!journey.canEdit)
                }
                if let evaluation {
                    Section("这段时间，你做到了什么") {
                        Text("真实训练完成 \(evaluation.completedSessions) / \(evaluation.plannedSessions) 次")
                            .font(.headline).accessibilityIdentifier("stage-progress")
                        if let score = evaluation.score {
                            HStack {
                                Text("已结束周执行分")
                                Spacer()
                                Text("\(score)").font(.largeTitle.bold()).foregroundColor(Theme.Colors.accent)
                            }
                            Text("已结束周完成 \(evaluation.scoredCompleted) / \(evaluation.scoredExpected) 次；本周尚未到期的任务不扣分。")
                        } else {
                            Text("第一周尚未结束，暂不打分。当前进度已保存。")
                        }
                        if evaluation.manuallyMarkedSessions > 0 {
                            Text("另有 \(evaluation.manuallyMarkedSessions) 次仅手动标记完成，缺少有效训练记录，未计入执行分。")
                        }
                        Text("只计有已完成非热身组的训练。执行分不代表减脂、增肌效果或身体健康水平；记录不完整时结果也不完整。")
                            .font(.caption).foregroundColor(.secondary)
                        Text("评估时间：\(evaluation.evaluatedAt.formatted())").font(.caption)
                    }
                    Section("下一阶段建议") {
                        Text(evaluation.suggestionReason)
                        Picker("调整方向", selection: $adjustment) {
                            ForEach(StageAdjustment.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Text("增加一点仅提出增加每周次数或单次时长的草稿，不自动增加重量；请结合自身情况确认。")
                            .font(.caption).foregroundColor(.secondary)
                        Button("预览下一阶段安排") { showNextStage = true }
                            .disabled(evaluation.score == nil).accessibilityIdentifier("stage-next")
                    }
                }
                if plan.goal == .fatLoss {
                    Section { NavigationLink("体重记录") { BodyMassHistoryView() } }
                }
                Section {
                    NavigationLink("查看历次评估") { TrainingStageHistoryView() }
                }
                if let message = error ?? journey.error { Section { Text(message).foregroundColor(Theme.Colors.error) } }
                if !journey.canEdit { Button("重新读取阶段资料") { journey.reload() } }
            }
            .scrollContentBackground(.hidden).background(Theme.Colors.background)
            .navigationTitle("阶段评估").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .sheet(isPresented: $showNextStage) {
                TrainingGoalSetupView(plan: plan, adjustment: adjustment) {
                    onPlanChanged()
                    dismiss()
                }
            }
        }
    }

    private func evaluate() {
        do {
            guard let current = try UserDefaultsTrainingPlanRepository.shared.getActivePlan(), current.id == plan.id else {
                error = "当前阶段已更换，请返回训练页评估新阶段。"
                return
            }
            try DatabaseManager.shared.connect()
            journey.reload()
            let result = StageEvaluationCalculator().evaluate(plan: current,
                workouts: try DatabaseManager.shared.getAllCompletedWorkouts(), efforts: journey.state.efforts)
            guard journey.record(result) else { return }
            evaluation = result
            adjustment = result.suggestedAdjustment
            error = nil
        } catch { self.error = "无法评估，请重试：\(error.localizedDescription)" }
    }
}

struct TrainingStageHistoryView: View {
    @StateObject private var journey = TrainingJourneyStore()
    @State private var archived: [TrainingPlan] = []
    @State private var error: String?
    @State private var showDelete = false

    var body: some View {
        List {
            Section("历次评估 · 保留当时快照") {
                if journey.state.evaluations.isEmpty { Text("暂无评估，在训练页手动评估后会保存在这里。") }
                ForEach(journey.state.evaluations.reversed()) { evaluation in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(evaluation.goalName).font(.headline)
                        Text(evaluation.evaluatedAt.formatted()).font(.caption).foregroundColor(.secondary)
                        Text("真实完成 \(evaluation.completedSessions) / \(evaluation.plannedSessions) 次")
                        Text(evaluation.score.map { "已结束周执行分 \($0)" } ?? "尚无已结束周，未评分")
                        Text(evaluation.suggestionReason).font(.caption).foregroundColor(.secondary)
                    }.padding(.vertical, 4)
                }
            }
            Section("已结束的训练阶段") {
                if archived.isEmpty { Text("替换或停用计划后，原阶段将保留在这里。") }
                ForEach(archived.reversed()) { plan in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plan.name).font(.headline)
                        Text("\(plan.startDate.formatted(date: .abbreviated, time: .omitted)) · 每周\(plan.trainingDaysPerWeek)次")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
            }
            if let message = error ?? journey.error { Text(message).foregroundColor(Theme.Colors.error) }
            Section {
                Button("删除阶段历史、感受与体重记录", role: .destructive) { showDelete = true }.disabled(!journey.canEdit)
                Text("不删除真实训练、当前计划、指导资料或已确认偏好。阶段评估、感受与手动体重在本机单独保存并排除系统备份；已结束计划可能随系统备份保留。")
                    .font(.caption).foregroundColor(.secondary)
            }
        }
        .scrollContentBackground(.hidden).background(Theme.Colors.background)
        .navigationTitle("阶段历史")
        .onAppear(perform: reload)
        .alert("删除阶段历史、感受与体重记录？", isPresented: $showDelete) {
            Button("取消", role: .cancel) { }
            Button("删除", role: .destructive) {
                guard journey.deletePersonalData() else { return }
                UserDefaultsTrainingPlanRepository.shared.deleteArchivedPlans()
                reload()
            }
        } message: { Text("评估快照、已结束计划、训练感受和手动体重记录将被删除，真实训练与当前计划保留。") }
    }

    private func reload() {
        journey.reload()
        do { archived = try UserDefaultsTrainingPlanRepository.shared.getArchivedPlans(); error = nil }
        catch { self.error = "阶段历史读取失败，请稍后重新进入。" }
    }
}

extension TrainingPlanGoal {
    var symbol: String {
        switch self {
        case .fatLoss: return "flame"
        case .hypertrophy: return "dumbbell"
        case .strength: return "bolt"
        case .wellness, .fullBody, .ppl: return "heart"
        }
    }

    var goalDescription: String {
        switch self {
        case .fatLoss: return "建立规律训练，体重趋势可选记录"
        case .hypertrophy: return "稳定执行力量训练，回看动作进展"
        case .strength: return "保持主要动作稳定，积累可比较的表现"
        case .wellness, .fullBody, .ppl: return "从可完成的安排开始，养成运动习惯"
        }
    }
}

struct StageEvaluationExampleView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Label("只读示例 · 不是你的训练记录", systemImage: "eye")
                    .font(.subheadline).foregroundColor(Theme.Colors.accent)
                Text("这4周，你做到了什么").font(.title2.bold())
                VStack(alignment: .leading, spacing: 12) {
                    Text("示例目标：增肌 · 每周3次").font(.headline)
                    Text("完成 9 / 12 次训练")
                    ProgressView(value: 0.75).tint(Theme.Colors.accent)
                    Text("执行分 75").font(.largeTitle.bold()).foregroundColor(Theme.Colors.accent)
                    Text("示例阶段已结束，按9÷12计算；这不是增肌效果或健康评分。")
                        .font(.subheadline).foregroundColor(Theme.Colors.textSecondary)
                }.padding().background(Theme.Colors.surface).cornerRadius(Theme.CornerRadius.medium)
                Text("下一阶段 · 示例建议").font(.headline)
                Text("保持每周3次、每次45分钟的安排；先预览，再决定是否确认。")
                Text("真实使用时，你可以保持、减少或增加安排。只有确认后才更新计划，原阶段与评估会保留。")
                    .foregroundColor(Theme.Colors.textSecondary)
                Text("本页不创建训练、不保存评分，也不会修改你的目标或计划。示例不构成针对你的训练建议。")
                    .font(.caption).foregroundColor(Theme.Colors.textSecondary)
            }.padding()
        }
        .background(Theme.Colors.background)
        .navigationTitle("阶段评估示例").navigationBarTitleDisplayMode(.inline)
    }
}

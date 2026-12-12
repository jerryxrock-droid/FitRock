import SwiftUI

enum GuidanceFeedbackValidator {
    static func validate(_ feedback: GuidanceFeedback, workouts: [Workout]) throws {
        guard let workout = workouts.first(where: { $0.id == feedback.workoutID && $0.isCompleted }),
              feedback.unfamiliarExercise == nil || workout.exercises.contains(where: { $0.exerciseName == feedback.unfamiliarExercise }) else {
            throw GuidanceError.invalidWorkout
        }
    }
}

struct GuidanceWorkoutList: View {
    @ObservedObject var store: GuidanceStore
    @State private var workouts: [Workout] = []
    @State private var error: String?
    private let repository: WorkoutRepository = DatabaseManager.shared

    var body: some View {
        List {
            if let error {
                Text(error).foregroundColor(.red)
                Button("重试") { load() }
            } else if workouts.isEmpty {
                Text("完成一次真实训练后，可以在这里记录反馈。")
                    .foregroundColor(.secondary)
            }
            ForEach(workouts) { workout in
                NavigationLink {
                    GuidanceFeedbackView(workout: workout, store: store, repository: repository)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(workout.startTime, style: .date)
                        Text(workout.exercises.map(\.exerciseName).prefix(3).joined(separator: "、"))
                            .font(.caption).foregroundColor(.secondary)
                        if store.state.feedback.contains(where: { $0.workoutID == workout.id }) {
                            Text("已反馈，可修改").font(.caption).foregroundColor(Theme.Colors.accent)
                        }
                    }
                }
            }
        }
        .navigationTitle("最近训练反馈")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
    }

    private func load() {
        do {
            try repository.connect()
            workouts = Array(try repository.getAllCompletedWorkouts().sorted { $0.startTime > $1.startTime }.prefix(10))
            error = nil
        } catch { self.error = "训练记录读取失败，请重试。" }
    }
}

struct GuidanceFeedbackView: View {
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    @ObservedObject var store: GuidanceStore
    let repository: WorkoutRepository
    @State private var wantsShorter: Bool?
    @State private var needsPractice: Bool?
    @State private var exerciseName = ""
    @State private var error: String?

    var body: some View {
        Form {
            Section { Text(workout.startTime, style: .date) }
            Section("下次的时间安排") {
                choice("希望更短", selected: wantsShorter == true) { wantsShorter = true }
                choice("保持现有安排", selected: wantsShorter == false) { wantsShorter = false }
            }
            Section("有仍不熟悉的动作吗？") {
                choice("有，想再了解", selected: needsPractice == true) { needsPractice = true }
                    .disabled(workout.exercises.isEmpty)
                choice("暂时没有", selected: needsPractice == false) { needsPractice = false }
                if needsPractice == true {
                    Picker("选择动作", selection: $exerciseName) {
                        Text("请选择").tag("")
                        ForEach(Array(Set(workout.exercises.map(\.exerciseName))).sorted(), id: \.self) { Text($0).tag($0) }
                    }
                }
            }
            Section {
                Button("保存反馈") { save() }
                    .disabled(wantsShorter == nil || needsPractice == nil || (needsPractice == true && exerciseName.isEmpty))
                if let error { Text(error).foregroundColor(.red) }
                if let error = store.error { Text(error).foregroundColor(.red) }
            } footer: {
                Text("只形成下一次的偏好建议，需在训练管理确认。不修改本次训练，不评估姿势或自动增加重量。新的反馈会替换尚未确认的旧建议。")
            }
        }
        .navigationTitle("训练反馈")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let previous = store.state.feedback.first(where: { $0.workoutID == workout.id }) {
                wantsShorter = previous.wantsShorterSession
                needsPractice = previous.unfamiliarExercise != nil
                exerciseName = previous.unfamiliarExercise ?? ""
            }
        }
    }

    private func choice(_ text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(text).foregroundColor(Theme.Colors.textPrimary)
                Spacer()
                if selected { Image(systemName: "checkmark") }
            }
        }.accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func save() {
        let feedback = GuidanceFeedback(workoutID: workout.id, workoutDate: workout.startTime,
                                        wantsShorterSession: wantsShorter == true,
                                        unfamiliarExercise: needsPractice == true ? exerciseName : nil)
        do {
            try repository.connect()
            try GuidanceFeedbackValidator.validate(feedback, workouts: repository.getAllCompletedWorkouts())
            if store.saveFeedback(feedback, preferences: UserDefaultsTrainingPlanPreferencesStore.shared.load()) { dismiss() }
        } catch { self.error = error.localizedDescription }
    }
}

struct GuidanceProposalPanel: View {
    let proposal: GuidanceProposal
    let applied: Bool
    let onApply: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(applied ? "偏好已确认" : "指导建议 · 待确认", systemImage: applied ? "checkmark.circle" : "list.bullet.clipboard")
                .font(.headline)
            Text(proposal.sourceDescription).font(.subheadline).foregroundColor(.secondary)
            ForEach(proposal.fields, id: \.self) { field in
                VStack(alignment: .leading, spacing: 4) {
                    Text(field.title).font(.caption).foregroundColor(.secondary)
                    Text("\(field.value(in: proposal.before)) → \(field.value(in: proposal.after))")
                }
            }
            ForEach(proposal.reasons, id: \.self) { Text($0).font(.subheadline) }
            Text(proposal.createdAt, style: .date).font(.caption).foregroundColor(.secondary)
            Text("规则 v\(proposal.ruleVersion) · 仅更新默认偏好。已有计划和进行中的训练不会自动改变；生成或重新生成计划需另行操作。")
                .font(.caption).foregroundColor(.secondary)
            if !applied {
                Button("确认更新偏好", action: onApply)
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("guidance-apply-proposal")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Theme.Colors.surface)
        .cornerRadius(8)
        .padding(.horizontal)
    }
}

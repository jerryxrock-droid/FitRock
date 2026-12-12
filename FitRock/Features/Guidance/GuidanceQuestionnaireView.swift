import SwiftUI

struct GuidanceQuestionnaireView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: GuidanceStore
    @State private var step = 0
    @State private var profile: GuidanceProfile
    @State private var preferences: TrainingPlanPreferences
    private let initialPreferences: TrainingPlanPreferences
    private let titles = ["你常做哪些运动？", "这次想优先安排什么？", "每周能安排几次？", "单次愿意安排多久？", "更偏好哪类器械？", "对训练动作有多熟悉？", "更想了解哪类知识？"]

    init(store: GuidanceStore) {
        self.store = store
        _profile = State(initialValue: store.state.profile ?? GuidanceProfile())
        let initial = UserDefaultsTrainingPlanPreferencesStore.shared.load()
        initialPreferences = initial
        _preferences = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ProgressView(value: Double(step + 1), total: 7).tint(Theme.Colors.accent).padding()
                Text("\(step + 1) / 7").font(.caption).foregroundColor(.secondary)
                List {
                    Section {
                        Text(titles[step]).font(.title3.bold()).accessibilityIdentifier("guidance-question")
                        choices
                    }
                    if step == 4 {
                        Text("这里只设置选择偏好，不代表器械一定可用。排除动作和避免部位仍以训练管理中的设置为准。")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    if step == 1 {
                        Text("这里生成的是偏好草稿，保存后仍需你确认，不会自动更换当前训练阶段。")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    if step == 6 {
                        Text("保存不会改变当前计划。新的建档回答会替换尚未确认的旧建议。")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    if let error = store.error { Text(error).foregroundColor(.red) }
                }.id(step)
                HStack {
                    if step > 0 { Button("上一步") { step -= 1 } }
                    Spacer()
                    if step < 6 {
                        Button("继续") { step += 1 }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("guidance-next")
                    } else {
                        Button("保存档案") { save() }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("guidance-save-profile")
                    }
                }.padding()
            }
            .navigationTitle("训练档案")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("暂不填写") { dismiss() } }
            }
        }
    }

    @ViewBuilder private var choices: some View {
        switch step {
        case 0:
            ForEach(["力量训练", "跑步", "步行", "骑行", "球类", "其他"], id: \.self) { sport in
                choice(sport, selected: profile.sports.contains(sport)) {
                    if profile.sports.contains(sport) { profile.sports.removeAll { $0 == sport } }
                    else { profile.sports.append(sport) }
                }
            }
        case 1:
            ForEach(TrainingPlanGoal.userGoals, id: \.self) { goal in
                choice(goal.displayName, selected: preferences.goal == goal) {
                    preferences.goal = goal
                    if goal == .fullBody { preferences.splitStyle = .fullBody }
                    if goal == .ppl { preferences.splitStyle = .ppl }
                }
            }
        case 2:
            ForEach(2...6, id: \.self) { days in
                choice("\(days) 天", selected: preferences.preferredDaysPerWeek == days) { preferences.preferredDaysPerWeek = days }
            }
        case 3:
            ForEach([30, 45, 60, 75], id: \.self) { minutes in
                choice("\(minutes) 分钟", selected: preferences.maxSessionMinutes == minutes) { preferences.maxSessionMinutes = minutes }
            }
        case 4:
            ForEach(TrainingEquipmentPreference.allCases, id: \.self) { equipment in
                choice(equipment.displayName, selected: preferences.equipmentPreference == equipment) { preferences.equipmentPreference = equipment }
            }
        case 5:
            ForEach(GuidanceExperience.allCases, id: \.self) { experience in
                choice(experience.rawValue, selected: profile.experience == experience) { profile.experience = experience }
            }
        default:
            ForEach(GuidanceInterest.allCases, id: \.self) { interest in
                choice(interest.rawValue, selected: profile.interest == interest) { profile.interest = interest }
            }
        }
    }

    private func choice(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundColor(Theme.Colors.textPrimary)
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(selected ? Theme.Colors.accent : Theme.Colors.textMuted)
            }.padding(.vertical, 6).contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func save() {
        profile.updatedAt = Date()
        profile.responseID = UUID().uuidString
        if store.saveProfile(profile, before: initialPreferences, proposed: preferences) { dismiss() }
    }
}

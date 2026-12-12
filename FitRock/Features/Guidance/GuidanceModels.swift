import Foundation

enum GuidanceExperience: String, Codable, CaseIterable {
    case starting = "刚开始"
    case learning = "部分熟悉"
    case familiar = "比较熟悉"
}

enum GuidanceInterest: String, Codable, CaseIterable {
    case training = "训练安排"
    case nutrition = "饮食基础"
    case rest = "睡眠休息"
}

struct GuidanceProfile: Codable, Equatable {
    var sports: [String] = []
    var experience: GuidanceExperience?
    var interest: GuidanceInterest?
    var responseID = UUID().uuidString
    var updatedAt = Date()
}

enum GuidanceLearningStatus: String, Codable, CaseIterable {
    case read = "看过"
    case tried = "已尝试"
    case unsure = "仍不确定"
}

struct GuidanceLearningRecord: Codable, Equatable {
    var status: GuidanceLearningStatus
    var contentVersion: Int
    var updatedAt: Date
}

struct GuidanceFeedback: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    let workoutID: String
    let workoutDate: Date
    let wantsShorterSession: Bool
    let unfamiliarExercise: String?
    var createdAt = Date()
}

enum GuidancePreferenceField: String, Codable, CaseIterable {
    case goal, split, days, minutes, equipment, rotation

    var title: String {
        switch self {
        case .goal: return "训练目标"
        case .split: return "周结构"
        case .days: return "每周训练"
        case .minutes: return "单次时长"
        case .equipment: return "器械偏好"
        case .rotation: return "动作轮换"
        }
    }

    func value(in preferences: TrainingPlanPreferences) -> String {
        switch self {
        case .goal: return preferences.goal.displayName
        case .split: return preferences.splitStyle.displayName
        case .days: return preferences.preferredDaysPerWeek.map { "\($0) 天" } ?? "自动建议"
        case .minutes: return preferences.maxSessionMinutes.map { "\($0) 分钟" } ?? "自动建议"
        case .equipment: return preferences.equipmentPreference.displayName
        case .rotation: return preferences.rotationLevel.displayName
        }
    }

    func copy(from source: TrainingPlanPreferences, to target: inout TrainingPlanPreferences) {
        switch self {
        case .goal: target.goal = source.goal
        case .split: target.splitStyle = source.splitStyle
        case .days: target.preferredDaysPerWeek = source.preferredDaysPerWeek
        case .minutes: target.maxSessionMinutes = source.maxSessionMinutes
        case .equipment: target.equipmentPreference = source.equipmentPreference
        case .rotation: target.rotationLevel = source.rotationLevel
        }
    }
}

struct GuidanceProposal: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    let before: TrainingPlanPreferences
    let after: TrainingPlanPreferences
    let sourceID: String
    let sourceDescription: String
    let reasons: [String]
    var createdAt = Date()
    var ruleVersion = 1

    var fields: [GuidancePreferenceField] {
        GuidancePreferenceField.allCases.filter { $0.value(in: before) != $0.value(in: after) }
    }

    func isAlreadyApplied(to current: TrainingPlanPreferences) -> Bool {
        fields.allSatisfy { $0.value(in: current) == $0.value(in: after) }
    }
}

struct GuidanceState: Codable, Equatable {
    var version = 1
    var profile: GuidanceProfile?
    var learning: [String: GuidanceLearningRecord] = [:]
    var bookmarks: Set<String> = []
    var feedback: [GuidanceFeedback] = []
    var proposal: GuidanceProposal?
}

enum GuidanceError: LocalizedError {
    case newerVersion, staleProposal, saveFailed, invalidWorkout

    var errorDescription: String? {
        switch self {
        case .newerVersion: return "指导资料来自更新版本，请更新 App 后再打开。原资料未被覆盖。"
        case .staleProposal: return "计划偏好已发生变化。这份建议已过期，请返回指导重新填写；现有设置未被覆盖。"
        case .saveFailed: return "资料未能保存，请重试。"
        case .invalidWorkout: return "这条训练已删除或尚未完成，无法保存反馈。"
        }
    }
}

enum GuidancePreferenceApplier {
    static func apply(_ proposal: GuidanceProposal, to store: TrainingPlanPreferencesStoring) throws {
        let current = store.load()
        if proposal.isAlreadyApplied(to: current) { return }
        guard proposal.fields.allSatisfy({ $0.value(in: current) == $0.value(in: proposal.before) }) else {
            throw GuidanceError.staleProposal
        }
        // Only the reviewed fields change; exclusions and other advanced preferences survive.
        var next = current
        for field in proposal.fields { field.copy(from: proposal.after, to: &next) }
        store.save(next)
        guard store.load() == next else { throw GuidanceError.saveFailed }
    }
}

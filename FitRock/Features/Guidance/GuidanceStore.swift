import Foundation

protocol GuidancePersisting {
    func load() throws -> GuidanceState
    func save(_ state: GuidanceState) throws
}

struct FileGuidancePersistence: GuidancePersisting {
    let url: URL

    static var local: FileGuidancePersistence {
        let arguments = ProcessInfo.processInfo.arguments
        let base = arguments.contains("--ui-testing")
            ? FileManager.default.temporaryDirectory.appendingPathComponent("rockfit-guidance-ui", isDirectory: true)
            : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("RockFitGuidance", isDirectory: true)
        return FileGuidancePersistence(url: base.appendingPathComponent("guidance.json"))
    }

    func load() throws -> GuidanceState {
        guard FileManager.default.fileExists(atPath: url.path) else { return GuidanceState() }
        let state = try JSONDecoder().decode(GuidanceState.self, from: Data(contentsOf: url))
        guard state.version == 1 else { throw GuidanceError.newerVersion }
        return state
    }

    func save(_ state: GuidanceState) throws {
        var folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try JSONEncoder().encode(state).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

final class GuidanceStore: ObservableObject {
    @Published private(set) var state = GuidanceState()
    @Published var error: String?
    @Published private(set) var canEdit = false
    private let persistence: GuidancePersisting

    init(persistence: GuidancePersisting = FileGuidancePersistence.local) {
        self.persistence = persistence
        reload()
    }

    func reload() {
        do {
            state = try persistence.load()
            canEdit = true
            error = nil
        } catch {
            canEdit = false
            self.error = "指导资料读取失败：\(error.localizedDescription)"
        }
    }

    @discardableResult
    private func update(_ change: (inout GuidanceState) -> Void) -> Bool {
        guard canEdit else { return false }
        var next = state
        change(&next)
        do {
            try persistence.save(next)
            state = next
            error = nil
            return true
        } catch {
            self.error = "指导资料保存失败：\(error.localizedDescription)"
            return false
        }
    }

    @discardableResult
    func saveProfile(_ profile: GuidanceProfile, before: TrainingPlanPreferences, proposed: TrainingPlanPreferences) -> Bool {
        let proposal = GuidanceProposal(before: before, after: proposed, sourceID: profile.responseID,
                                        sourceDescription: "你的建档回答", reasons: GuidancePreferenceField.allCases
            .filter { $0.value(in: before) != $0.value(in: proposed) }
            .map { "你选择了\($0.title)：\($0.value(in: proposed))。" })
        return update {
            $0.profile = profile
            $0.proposal = proposal.fields.isEmpty ? nil : proposal
        }
    }

    func setStatus(_ status: GuidanceLearningStatus, for lesson: GuidanceLesson) {
        update { $0.learning[lesson.id] = GuidanceLearningRecord(status: status, contentVersion: lesson.version, updatedAt: Date()) }
    }

    func toggleBookmark(_ id: String) {
        update {
            if $0.bookmarks.contains(id) { $0.bookmarks.remove(id) } else { $0.bookmarks.insert(id) }
        }
    }

    @discardableResult
    func saveFeedback(_ feedback: GuidanceFeedback, preferences: TrainingPlanPreferences) -> Bool {
        var next = preferences
        var reasons: [String] = []
        if feedback.wantsShorterSession, let minutes = preferences.maxSessionMinutes,
           let shorter = [30, 45, 60, 75].last(where: { $0 < minutes }) {
            next.maxSessionMinutes = shorter
            reasons.append("你希望下次安排更短，建议将默认时长由 \(minutes) 分钟改为 \(shorter) 分钟。")
        }
        if let exercise = feedback.unfamiliarExercise {
            next.rotationLevel = .stable
            reasons.append("你对「\(exercise)」仍不确定，建议采用稳定轮换，减少动作变化；这不是姿势评估。")
        }
        let proposal = GuidanceProposal(before: preferences, after: next, sourceID: feedback.id,
                                        sourceDescription: "你的训练反馈", reasons: reasons)
        return update {
            $0.feedback.removeAll { $0.workoutID == feedback.workoutID }
            $0.feedback.append(feedback)
            $0.feedback = Array($0.feedback.suffix(50))
            $0.proposal = proposal.fields.isEmpty ? nil : proposal
        }
    }

    func discardProposal() { update { $0.proposal = nil } }

    @discardableResult
    func deletePersonalData() -> Bool {
        update { $0 = GuidanceState() }
    }
}

struct GuidanceSuggestion: Identifiable {
    let lesson: GuidanceLesson
    let reason: String
    var id: String { lesson.id }
}

enum GuidanceRecommendationEngine {
    static func suggestions(state: GuidanceState) -> [GuidanceSuggestion] {
        var candidates: [(String, String)] = []
        if let feedback = state.feedback.last, let exercise = feedback.unfamiliarExercise {
            candidates.append(("M5", "你的训练反馈：对「\(exercise)」仍不确定。"))
        }
        for lesson in GuidanceContent.lessons where state.learning[lesson.id]?.status == .unsure {
            candidates.append((lesson.id, "你将这项学习标记为仍不确定。"))
        }
        if state.profile?.experience == .starting {
            candidates += [("P3", "你的建档回答：刚开始接触训练。"), ("M1", "你的建档回答：需要熟悉动作准备。")]
        }
        switch state.profile?.interest {
        case .nutrition: candidates.append(("N1", "你的学习兴趣：饮食基础。"))
        case .rest: candidates.append(("S1", "你的学习兴趣：睡眠休息。"))
        case .training: candidates.append(("P6", "你的学习兴趣：训练安排。"))
        case nil: break
        }
        candidates += [("G3", "基础学习建议；不是根据健康数据评估。"), ("R5", "了解本 App 覆盖评分的适用范围。")]
        var seen: Set<String> = []
        return candidates.compactMap { id, reason in
            guard seen.insert(id).inserted, state.learning[id]?.status != .tried,
                  let lesson = GuidanceContent.lessons.first(where: { $0.id == id }) else { return nil }
            return GuidanceSuggestion(lesson: lesson, reason: reason)
        }
    }
}

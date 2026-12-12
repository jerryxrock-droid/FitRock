import Foundation

protocol TrainingPlanRepository {
    func getActivePlan() throws -> TrainingPlan?
    func savePlan(_ plan: TrainingPlan) throws
    func clearActivePlan() throws
    func updateDayStatus(planId: String, dayId: String, status: TrainingPlanDayStatus, matchedWorkoutId: String?) throws
    func markPastDueSessionsSkipped(currentDate: Date) throws
}

final class UserDefaultsTrainingPlanRepository: TrainingPlanRepository {
    static let shared = UserDefaultsTrainingPlanRepository()

    private let defaults: UserDefaults
    private let key = "fitrock.activeTrainingPlan"
    private let historyKey = "fitrock.trainingPlanHistory"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // v2026-11-30: discard removed HealthKit fields from existing plans.
        _ = try? getActivePlan()
        _ = try? getArchivedPlans()
    }

    func getActivePlan() throws -> TrainingPlan? {
        guard let data = defaults.data(forKey: key) else { return nil }
        var plan = try JSONDecoder().decode(TrainingPlan.self, from: data)
        plan.recommendationReason = removeLegacyHealthReason(plan.recommendationReason)
        defaults.set(try JSONEncoder().encode(plan), forKey: key)
        _ = try getArchivedPlans()
        return plan
    }

    func savePlan(_ plan: TrainingPlan) throws {
        let data = try JSONEncoder().encode(plan)
        if let previous = try getActivePlan(), previous.id != plan.id {
            try archive(previous)
        }
        defaults.set(data, forKey: key)
    }

    func getArchivedPlans() throws -> [TrainingPlan] {
        guard let data = defaults.data(forKey: historyKey) else { return [] }
        var plans = try JSONDecoder().decode([TrainingPlan].self, from: data)
        for index in plans.indices {
            plans[index].recommendationReason = removeLegacyHealthReason(plans[index].recommendationReason)
        }
        defaults.set(try JSONEncoder().encode(plans), forKey: historyKey)
        return plans
    }

    private func removeLegacyHealthReason(_ reason: String) -> String {
        reason.replacingOccurrences(of: "已参考近30天活动能量 [^。]*。", with: "", options: .regularExpression)
    }

    private func archive(_ plan: TrainingPlan) throws {
        var history = try getArchivedPlans()
        history.removeAll { $0.id == plan.id }
        history.append(plan)
        defaults.set(try JSONEncoder().encode(history), forKey: historyKey)
    }

    func clearActivePlan() throws {
        if let previous = try getActivePlan() { try archive(previous) }
        defaults.removeObject(forKey: key)
    }

    func deleteArchivedPlans() { defaults.removeObject(forKey: historyKey) }

    func updateDayStatus(planId: String, dayId: String, status: TrainingPlanDayStatus, matchedWorkoutId: String?) throws {
        guard var plan = try getActivePlan(), plan.id == planId else { return }
        for weekIndex in plan.weeks.indices {
            guard let dayIndex = plan.weeks[weekIndex].days.firstIndex(where: { $0.id == dayId }) else { continue }
            plan.weeks[weekIndex].days[dayIndex].status = status
            plan.weeks[weekIndex].days[dayIndex].matchedWorkoutId = matchedWorkoutId
            plan.weeks[weekIndex].days[dayIndex].completedAt = status == .completed ? Date() : nil
            plan.updatedAt = Date()
            try savePlan(plan)
            return
        }
    }

    func markPastDueSessionsSkipped(currentDate: Date = Date()) throws {
        guard var plan = try getActivePlan() else { return }
        var didChange = false
        for weekIndex in plan.weeks.indices {
            for dayIndex in plan.weeks[weekIndex].days.indices {
                let day = plan.weeks[weekIndex].days[dayIndex]
                guard day.status == .planned || day.status == .moved else { continue }
                let availableUntil = day.availableUntil ?? day.date
                if availableUntil < Calendar.current.startOfDay(for: currentDate) {
                    plan.weeks[weekIndex].days[dayIndex].status = .skipped
                    didChange = true
                }
            }
        }
        if didChange {
            plan.updatedAt = Date()
            try savePlan(plan)
        }
    }
}

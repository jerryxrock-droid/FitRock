import XCTest
@testable import RockFit

final class TrainingPlanRepositoryTests: XCTestCase {
    func testMigrationRemovesHealthCopiesFromCurrentAndArchivedPlans() throws {
        let suite = "migration.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let plan = TrainingPlan(name: "Old", goal: .hypertrophy, trainingDaysPerWeek: 3,
            recommendationReason: "训练参考。已参考近30天活动能量 12000 kcal。", startDate: Date(), endDate: Date(), weeks: [])
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(plan)) as? [String: Any])
        object["healthSnapshot"] = ["bodyMassKg": 72, "activeEnergyKcal30d": 12000]
        defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: "fitrock.activeTrainingPlan")
        defaults.set(try JSONSerialization.data(withJSONObject: [object]), forKey: "fitrock.trainingPlanHistory")
        let repository = UserDefaultsTrainingPlanRepository(defaults: defaults)
        XCTAssertEqual(try repository.getActivePlan()?.name, "Old")
        XCTAssertEqual(try repository.getArchivedPlans().count, 1)
        for key in ["fitrock.activeTrainingPlan", "fitrock.trainingPlanHistory"] {
            let text = String(decoding: try XCTUnwrap(defaults.data(forKey: key)), as: UTF8.self)
            XCTAssertFalse(text.contains("healthSnapshot"))
            XCTAssertFalse(text.contains("12000"))
        }
    }

    func testPastDuePlannedSessionsAreMarkedSkipped() throws {
        let suiteName = "fitrock.plan.repository.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let repository = UserDefaultsTrainingPlanRepository(defaults: defaults)
        let calendar = Calendar(identifier: .gregorian)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let weekEnd = calendar.date(byAdding: .day, value: 6, to: start)!
        let nextWeek = calendar.date(byAdding: .day, value: 8, to: start)!
        let session = TrainingPlanDay(
            id: "session-1",
            date: start,
            sequenceIndex: 1,
            availableFrom: start,
            availableUntil: weekEnd,
            title: "Push",
            targetBodyParts: [.chest],
            suggestedExerciseNames: []
        )
        let plan = TrainingPlan(
            id: "plan-1",
            name: "Plan",
            goal: .hypertrophy,
            trainingDaysPerWeek: 1,
            recommendationReason: "",
            startDate: start,
            endDate: weekEnd,
            weeks: [TrainingPlanWeek(weekIndex: 1, days: [session])]
        )

        try repository.savePlan(plan)
        try repository.markPastDueSessionsSkipped(currentDate: nextWeek)

        XCTAssertEqual(try repository.getActivePlan()?.weeks.first?.days.first?.status, .skipped)
    }
}

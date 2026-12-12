import Foundation

struct TrainingPlanPreferenceDefaultsResolver {
    func resolve(
        savedPreferences: TrainingPlanPreferences,
        workouts: [Workout],
        heatmapSummary: MuscleHeatmapSummary,
        catalogItems: [ExerciseCatalogItem] = [],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> TrainingPlanPreferences {
        let completed = workouts.filter(\.isCompleted)
        let recent30 = completed.filter {
            $0.startTime >= (calendar.date(byAdding: .day, value: -30, to: referenceDate) ?? referenceDate)
        }

        var resolved = savedPreferences
        let resolvedDays = savedPreferences.preferredDaysPerWeek ?? defaultDaysPerWeek(from: recent30)
        resolved.preferredDaysPerWeek = resolvedDays
        resolved.maxSessionMinutes = savedPreferences.maxSessionMinutes ?? defaultSessionMinutes(from: recent30)
        resolved.splitStyle = savedPreferences.experience != nil ? savedPreferences.splitStyle : resolvedSplitStyle(savedPreferences.splitStyle, daysPerWeek: resolvedDays, hasCustomSessions: !savedPreferences.customSessionTemplates.isEmpty)

        if savedPreferences.equipmentPreference == .noPreference && savedPreferences.environment == nil {
            resolved.equipmentPreference = defaultEquipmentPreference(from: completed, catalogItems: catalogItems)
        }

        if !heatmapSummary.missing.isEmpty {
            resolved.enableWeakPointBoost = savedPreferences.enableWeakPointBoost
        }

        return resolved
    }

    private func defaultDaysPerWeek(from recent30: [Workout]) -> Int {
        guard !recent30.isEmpty else { return 3 }
        let weeklyAverage = Double(recent30.count) / 4.0
        if weeklyAverage < 1.5 { return 2 }
        if weeklyAverage < 3.5 { return 3 }
        if weeklyAverage < 5.0 { return 4 }
        return 5
    }

    private func defaultSessionMinutes(from recent30: [Workout]) -> Int {
        guard !recent30.isEmpty else { return 45 }
        let averageMinutes = recent30.reduce(0) { $0 + $1.duration } / Double(recent30.count) / 60
        if averageMinutes < 40 { return 30 }
        if averageMinutes < 55 { return 45 }
        if averageMinutes < 70 { return 60 }
        return 75
    }

    private func resolvedSplitStyle(_ current: TrainingPlanSplitStyle, daysPerWeek: Int, hasCustomSessions: Bool) -> TrainingPlanSplitStyle {
        if current == .custom || hasCustomSessions {
            return .custom
        }
        if daysPerWeek <= 3 {
            return .fullBody
        }
        if daysPerWeek == 4 {
            return .upperLower
        }
        return .ppl
    }

    private func defaultEquipmentPreference(from workouts: [Workout], catalogItems: [ExerciseCatalogItem]) -> TrainingEquipmentPreference {
        let exerciseIds = Set(workouts.flatMap { $0.exercises.map(\.exerciseId) })
        let names = workouts.flatMap { $0.exercises.map(\.exerciseName) }
        let jsonCount = exerciseIds.filter { $0.hasPrefix("json:") }.count
        let machineNameCount = names.filter(isMachineLikeName).count
        let freeWeightNameCount = names.filter(isFreeWeightLikeName).count

        if jsonCount + machineNameCount > freeWeightNameCount + 1 {
            return .machine
        }
        if freeWeightNameCount > jsonCount + machineNameCount + 1 {
            return .freeWeight
        }

        let catalogMachineMatches = catalogItems.filter { item in
            exerciseIds.contains(item.recordExerciseId) && item.source == .json
        }.count
        if catalogMachineMatches > 0 {
            return .machine
        }
        return .noPreference
    }

    private func isMachineLikeName(_ name: String) -> Bool {
        ["器械", "绳索", "坐姿", "高位", "腿举", "跑步机", "椭圆机", "划船机", "动感单车", "史密斯"].contains { name.contains($0) }
    }

    private func isFreeWeightLikeName(_ name: String) -> Bool {
        ["杠铃", "哑铃", "壶铃", "深蹲", "硬拉", "卧推", "自由重量"].contains { name.contains($0) }
    }
}

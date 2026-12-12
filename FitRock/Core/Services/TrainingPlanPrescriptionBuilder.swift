import Foundation

struct TrainingPlanPrescriptionBuilder {
    func prescriptions(
        for exerciseNames: [String],
        targetBodyParts: [BodyPart],
        weekIndex: Int,
        workouts: [Workout],
        catalogItems: [ExerciseCatalogItem]
    ) -> [TrainingPlanExercisePrescription] {
        exerciseNames.enumerated().map { index, name in
            prescription(
                for: name,
                bodyPart: bestCatalogItem(for: name, in: catalogItems)?.bodyPart ?? targetBodyParts[safe: index] ?? targetBodyParts.first ?? .chest,
                orderIndex: index,
                weekIndex: weekIndex,
                workouts: workouts,
                catalogItems: catalogItems
            )
        }
    }

    func fallbackPrescriptions(
        for day: TrainingPlanDay,
        workouts: [Workout] = [],
        catalogItems: [ExerciseCatalogItem] = []
    ) -> [TrainingPlanExercisePrescription] {
        if !day.exercisePrescriptions.isEmpty {
            return day.exercisePrescriptions
        }
        return prescriptions(
            for: day.suggestedExerciseNames,
            targetBodyParts: day.targetBodyParts,
            weekIndex: 0,
            workouts: workouts,
            catalogItems: catalogItems
        )
    }

    private func prescription(
        for name: String,
        bodyPart: BodyPart,
        orderIndex: Int,
        weekIndex: Int,
        workouts: [Workout],
        catalogItems: [ExerciseCatalogItem]
    ) -> TrainingPlanExercisePrescription {
        let unit = resolvedUnit(for: name, bodyPart: bodyPart, catalogItems: catalogItems)
        let category = category(for: name, bodyPart: bodyPart, orderIndex: orderIndex, unit: unit)
        let range = repRange(for: category, weekIndex: weekIndex)
        let setCount = sets(for: category, weekIndex: weekIndex)
        let targetWeight = unit == .weight ? recentWeight(for: name, workouts: workouts, catalogItems: catalogItems, weekIndex: weekIndex) : nil
        let duration = unit == .duration ? durationMinutes(for: category, weekIndex: weekIndex) : nil

        return TrainingPlanExercisePrescription(
            exerciseName: name,
            unit: unit,
            setCount: setCount,
            targetWeight: targetWeight,
            targetRepsMin: unit == .duration ? nil : range.min,
            targetRepsMax: unit == .duration ? nil : range.max,
            targetDurationMinutes: duration,
            restSeconds: restSeconds(for: category),
            note: note(for: category, hasWeight: targetWeight != nil)
        )
    }

    private func resolvedUnit(for name: String, bodyPart: BodyPart, catalogItems: [ExerciseCatalogItem]) -> ExerciseUnit {
        if let item = bestCatalogItem(for: name, in: catalogItems) {
            return item.unit
        }
        return ExerciseUnitResolver.unit(forRecordExerciseId: "", exerciseName: name, bodyPart: bodyPart)
    }

    private func recentWeight(
        for name: String,
        workouts: [Workout],
        catalogItems: [ExerciseCatalogItem],
        weekIndex: Int
    ) -> Double? {
        let normalizedName = normalize(name)
        let aliases = catalogItems
            .filter { normalize($0.nameZh) == normalizedName || normalize($0.nameEn ?? "") == normalizedName }
            .flatMap { [$0.nameZh, $0.nameEn ?? "", $0.recordExerciseId] }
            .map(normalize)
        let matchKeys = Set([normalizedName] + aliases)

        let recentSet = workouts
            .filter(\.isCompleted)
            .sorted { $0.startTime > $1.startTime }
            .flatMap(\.exercises)
            .first { exercise in
                matchKeys.contains(normalize(exercise.exerciseName)) || matchKeys.contains(normalize(exercise.exerciseId))
            }?
            .sets
            .filter { $0.isCompleted && $0.setType != .warmup && $0.weight > 0 && $0.reps > 0 }
            .sorted { $0.setNumber > $1.setNumber }
            .first

        guard let recentSet else { return nil }
        let multiplier: Double
        switch weekIndex {
        case 0: multiplier = 0.9
        case 1: multiplier = 0.95
        case 2: multiplier = 1.0
        default: multiplier = 0.85
        }
        return roundedWeight(recentSet.weight * multiplier)
    }

    private func bestCatalogItem(for exerciseName: String, in items: [ExerciseCatalogItem]) -> ExerciseCatalogItem? {
        let query = normalize(exerciseName)
        guard !query.isEmpty else { return nil }
        if let exact = items.first(where: {
            normalize($0.nameZh) == query || normalize($0.nameEn ?? "") == query
        }) {
            return exact
        }
        return items.first { normalize($0.nameZh).contains(query) || query.contains(normalize($0.nameZh)) }
    }

    private func category(for name: String, bodyPart: BodyPart, orderIndex: Int, unit: ExerciseUnit) -> PrescriptionCategory {
        if unit == .duration && bodyPart != .cardio && !["跑步", "有氧", "爬坡", "treadmill", "elliptical"].contains(where: { name.lowercased().contains($0) }) {
            return .core
        }
        if unit == .duration || bodyPart == .cardio {
            return .duration
        }
        if bodyPart == .core {
            return .core
        }
        if orderIndex == 0 || isFoundational(name) {
            return .compound
        }
        if isIsolation(name) {
            return .isolation
        }
        return .accessory
    }

    private func sets(for category: PrescriptionCategory, weekIndex: Int) -> Int {
        let base: Int
        switch category {
        case .compound: base = 3
        case .accessory: base = 3
        case .isolation: base = 2
        case .core: base = 3
        case .duration: base = 1
        }
        switch weekIndex {
        case 1:
            return category == .duration ? base : min(base + 1, 4)
        case 3:
            return max(base - 1, 1)
        default:
            return base
        }
    }

    private func repRange(for category: PrescriptionCategory, weekIndex: Int) -> (min: Int, max: Int) {
        switch (category, weekIndex) {
        case (.compound, 2): return (6, 8)
        case (.compound, _): return (8, 10)
        case (.accessory, _): return (10, 12)
        case (.isolation, _): return (12, 15)
        case (.core, _): return (12, 15)
        case (.duration, _): return (0, 0)
        }
    }

    private func durationMinutes(for category: PrescriptionCategory, weekIndex: Int) -> Double {
        switch category {
        case .duration:
            switch weekIndex {
            case 0: return 15
            case 1: return 20
            case 2: return 25
            default: return 12
            }
        case .core:
            return weekIndex == 3 ? 0.75 : 1
        default:
            return 0
        }
    }

    private func restSeconds(for category: PrescriptionCategory) -> Int {
        switch category {
        case .compound: return 120
        case .accessory: return 90
        case .isolation, .core: return 60
        case .duration: return 60
        }
    }

    private func note(for category: PrescriptionCategory, hasWeight: Bool) -> String? {
        switch category {
        case .compound:
            return hasWeight ? "按近期训练重量保守推荐，可保留 1-2 次余力。" : "先用可控重量完成目标次数。"
        case .accessory:
            return "动作控制优先，顶峰收缩稳定。"
        case .isolation:
            return "轻重量高质量，避免借力。"
        case .core:
            return "保持躯干稳定，动作质量优先。"
        case .duration:
            return "按分钟记录，可根据状态上下调整。"
        }
    }

    private func roundedWeight(_ value: Double) -> Double {
        guard value > 0 else { return 0 }
        return (value / 2.5).rounded() * 2.5
    }

    private func isFoundational(_ name: String) -> Bool {
        ["深蹲", "硬拉", "卧推", "划船", "推举", "引体", "下拉", "腿举"].contains { name.contains($0) }
    }

    private func isIsolation(_ name: String) -> Bool {
        ["飞鸟", "侧平举", "弯举", "下压", "腿弯举", "腿伸展", "提踵", "卷腹", "夹胸", "转体"].contains { name.contains($0) }
    }

    private func normalize(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

private enum PrescriptionCategory {
    case compound
    case accessory
    case isolation
    case core
    case duration
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

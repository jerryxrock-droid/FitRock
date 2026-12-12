import Foundation

struct TrainingCoverageScore: Equatable {
    let score: Int?
    let levelTitle: String
    let summaryText: String
    let overloadedMuscles: [Muscle]
    let missingMuscles: [Muscle]
    let suggestedBodyParts: [BodyPart]
    let nextWorkoutSuggestion: String

    var isAvailable: Bool { score != nil }

    static let empty = TrainingCoverageScore(
        score: nil,
        levelTitle: "暂无评分",
        summaryText: "完成 1 次训练后生成覆盖评分",
        overloadedMuscles: [],
        missingMuscles: [],
        suggestedBodyParts: [],
        nextWorkoutSuggestion: "先完成一条真实训练记录"
    )
}

struct TrainingCoverageImpact: Equatable {
    let beforeScore: Int?
    let afterScore: Int?
    let scoreDelta: Int
    let newlyCoveredMuscles: [Muscle]
    let nextWorkoutSuggestion: String

    static let empty = TrainingCoverageImpact(
        beforeScore: nil,
        afterScore: nil,
        scoreDelta: 0,
        newlyCoveredMuscles: [],
        nextWorkoutSuggestion: TrainingCoverageScore.empty.nextWorkoutSuggestion
    )
}

struct TrainingCoverageScoreCalculator {
    private let heatmapCalculator = MuscleHeatmapCalculator()

    private func workingSetWorkouts(_ workouts: [Workout], now: Date) -> [Workout] {
        workouts.filter { $0.isCompleted && $0.startTime <= now && HeatmapPeriod.week.contains($0.startTime, now: now) }.map { workout in
            var normalized = workout
            normalized.exercises = workout.exercises.map { exercise in
                var result = exercise
                // Coverage compares completed working sets, never kilograms with minutes.
                result.sets = exercise.sets.filter { $0.isCompleted && $0.setType != .warmup && ($0.weight > 0 || $0.reps > 0) }.map { set in
                    ExerciseSet(setNumber: set.setNumber, weight: 0, reps: 1, isCompleted: true)
                }
                return result
            }
            return normalized
        }.filter { $0.exercises.contains { !$0.sets.isEmpty } }
    }

    func calculate(workouts: [Workout], now: Date = Date()) -> TrainingCoverageScore {
        let recentWorkouts = workingSetWorkouts(workouts, now: now)
        guard !recentWorkouts.isEmpty else { return .empty }

        let summary = heatmapCalculator.calculate(workouts: recentWorkouts, period: .week, now: now)
        let bodyPartVolumes = aggregateBodyPartVolumes(from: recentWorkouts)
        let trainedBodyParts = bodyPartVolumes.filter { $0.value > 0 }.map(\.key)
        let targetBodyParts: [BodyPart] = [.chest, .back, .shoulders, .arms, .legs, .core]
        let coveredTargetCount = targetBodyParts.filter { (bodyPartVolumes[$0] ?? 0) > 0 }.count
        let coverageScore = Double(coveredTargetCount) / Double(targetBodyParts.count) * 52

        let values = targetBodyParts.compactMap { bodyPartVolumes[$0] }.filter { $0 > 0 }
        let average = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
        let maxValue = values.max() ?? 0
        let balanceRatio = average > 0 ? min(average / maxValue, 1) : 0
        let balanceScore = balanceRatio * 30

        let total = values.reduce(0, +)
        let concentrationPenalty = total > 0 ? max(0, (maxValue / total - 0.45) * 45) : 0
        let missingMuscles = missingKeyMuscles(from: summary.rawVolumes, trainedBodyParts: Set(trainedBodyParts))
        let missingPenalty = Double(min(missingMuscles.count, 4)) * 4
        let rawScore = coverageScore + balanceScore + 18 - concentrationPenalty - missingPenalty
        let score = Int(max(0, min(100, rawScore)).rounded())

        let overloaded = overloadedMuscles(from: summary.rawVolumes, totalVolume: summary.rawVolumes.values.reduce(0, +))
        return TrainingCoverageScore(
            score: score,
            levelTitle: levelTitle(for: score),
            summaryText: summaryText(score: score, overloaded: overloaded, missing: missingMuscles),
            overloadedMuscles: overloaded,
            missingMuscles: missingMuscles,
            suggestedBodyParts: suggestedBodyParts(for: missingMuscles, bodyPartVolumes: bodyPartVolumes),
            nextWorkoutSuggestion: nextWorkoutSuggestion(missing: missingMuscles, bodyPartVolumes: bodyPartVolumes)
        )
    }

    func impact(before: [Workout], after: [Workout], now: Date = Date()) -> TrainingCoverageImpact {
        let beforeScore = calculate(workouts: before, now: now)
        let afterScore = calculate(workouts: after, now: now)
        let beforeHeatmap = heatmapCalculator.calculate(workouts: workingSetWorkouts(before, now: now), period: .week, now: now)
        let afterHeatmap = heatmapCalculator.calculate(workouts: workingSetWorkouts(after, now: now), period: .week, now: now)
        let previouslyCovered = Set(beforeHeatmap.rawVolumes.filter { $0.value > 0 }.map(\.key))
        let newlyCovered = afterHeatmap.rawVolumes
            .filter { $0.value > 0 && !previouslyCovered.contains($0.key) && !$0.key.isCosmeticPart }
            .sorted { $0.value > $1.value }
            .prefix(4)
            .map(\.key)

        return TrainingCoverageImpact(
            beforeScore: beforeScore.score,
            afterScore: afterScore.score,
            scoreDelta: (afterScore.score ?? 0) - (beforeScore.score ?? 0),
            newlyCoveredMuscles: newlyCovered,
            nextWorkoutSuggestion: afterScore.nextWorkoutSuggestion
        )
    }

    private func aggregateBodyPartVolumes(from workouts: [Workout]) -> [BodyPart: Double] {
        var volumes: [BodyPart: Double] = [:]
        for workout in workouts {
            for exercise in workout.exercises {
                volumes[exercise.bodyPart, default: 0] += heatmapCalculator.trainingLoad(for: exercise)
            }
        }
        return volumes
    }

    private func missingKeyMuscles(from rawVolumes: [Muscle: Double], trainedBodyParts: Set<BodyPart>) -> [Muscle] {
        let keyMuscles: [Muscle] = [.hamstring, .lowerBack, .calves, .gluteal, .upperBack, .deltoids, .abs]
        let maxVolume = rawVolumes.values.max() ?? 0
        let weakCoverageThreshold = maxVolume * 0.5

        return keyMuscles.filter { muscle in
            let volume = rawVolumes[muscle] ?? 0
            if volume >= weakCoverageThreshold && volume > 0 { return false }
            switch muscle {
            case .hamstring, .calves, .gluteal:
                return true
            case .lowerBack, .upperBack:
                return trainedBodyParts.contains(.back) || trainedBodyParts.contains(.legs) || volume == 0
            case .deltoids:
                return trainedBodyParts.contains(.shoulders) || volume == 0
            case .abs:
                return trainedBodyParts.contains(.core) || volume == 0
            default:
                return true
            }
        }
        .prefix(4)
        .map { $0 }
    }

    private func overloadedMuscles(from rawVolumes: [Muscle: Double], totalVolume: Double) -> [Muscle] {
        guard totalVolume > 0 else { return [] }
        return rawVolumes
            .filter { muscle, volume in
                volume / totalVolume >= 0.34 && !muscle.isCosmeticPart
            }
            .sorted { $0.value > $1.value }
            .prefix(3)
            .map(\.key)
    }

    private func levelTitle(for score: Int) -> String {
        switch score {
        case 85...100: return "覆盖均衡"
        case 70..<85: return "覆盖良好"
        case 50..<70: return "有明显偏重"
        default: return "需要补强"
        }
    }

    private func summaryText(score: Int, overloaded: [Muscle], missing: [Muscle]) -> String {
        if !overloaded.isEmpty && !missing.isEmpty {
            return "\(displayName(for: overloaded[0]))偏高，\(missing.prefix(2).map(displayName).joined(separator: "、"))覆盖不足"
        }
        if !missing.isEmpty {
            return "\(missing.prefix(2).map(displayName).joined(separator: "、"))覆盖不足"
        }
        if !overloaded.isEmpty {
            return "\(displayName(for: overloaded[0]))训练量偏高，注意均衡安排"
        }
        return score >= 85 ? "本周主要肌群覆盖均衡" : "本周训练覆盖良好，可继续保持"
    }

    private func nextWorkoutSuggestion(missing: [Muscle], bodyPartVolumes: [BodyPart: Double]) -> String {
        if missing.contains(.hamstring) || missing.contains(.gluteal) || missing.contains(.calves) {
            return "下一练建议：Legs 或腿后侧补强"
        }
        if missing.contains(.lowerBack) || missing.contains(.upperBack) {
            return "下一练建议：Pull 或背部补强"
        }
        if missing.contains(.deltoids) {
            return "下一练建议：Push 或肩部补强"
        }
        if missing.contains(.abs) {
            return "下一练建议：核心稳定训练"
        }
        let leastTrained = [.chest, .back, .shoulders, .arms, .legs, .core]
            .min { (bodyPartVolumes[$0] ?? 0) < (bodyPartVolumes[$1] ?? 0) }
        switch leastTrained {
        case .chest, .shoulders, .arms:
            return "下一练建议：Push 或上肢补强"
        case .back:
            return "下一练建议：Pull 或背部补强"
        case .legs:
            return "下一练建议：Legs 或下肢补强"
        case .core:
            return "下一练建议：核心稳定训练"
        default:
            return "下一练建议：按周训练池继续推进"
        }
    }

    private func suggestedBodyParts(from muscle: Muscle) -> [BodyPart] {
        switch muscle {
        case .hamstring, .gluteal, .calves, .quadriceps, .innerQuad, .outerQuad, .adductors, .hipFlexors, .tibialis:
            return [.legs]
        case .lowerBack, .upperBack, .rhomboids, .trapezius, .upperTrapezius, .lowerTrapezius:
            return [.back]
        case .deltoids, .frontDeltoid, .rearDeltoid:
            return [.shoulders]
        case .abs, .upperAbs, .lowerAbs, .obliques, .serratus:
            return [.core]
        case .chest, .upperChest, .lowerChest:
            return [.chest]
        case .biceps, .triceps, .forearm:
            return [.arms]
        default:
            return []
        }
    }

    private func suggestedBodyParts(for missing: [Muscle], bodyPartVolumes: [BodyPart: Double]) -> [BodyPart] {
        var parts: [BodyPart] = []
        for muscle in missing {
            for part in suggestedBodyParts(from: muscle) where !parts.contains(part) {
                parts.append(part)
            }
        }
        if parts.isEmpty,
           let leastTrained = [BodyPart.chest, .back, .shoulders, .arms, .legs, .core]
            .min(by: { (bodyPartVolumes[$0] ?? 0) < (bodyPartVolumes[$1] ?? 0) }) {
            parts.append(leastTrained)
        }
        return Array(parts.prefix(2))
    }

    private func displayName(for muscle: Muscle) -> String {
        switch muscle {
        case .abs, .upperAbs, .lowerAbs: return "腹肌"
        case .biceps: return "肱二头肌"
        case .calves: return "小腿"
        case .chest, .upperChest, .lowerChest: return "胸部"
        case .deltoids, .frontDeltoid, .rearDeltoid: return "肩部"
        case .gluteal: return "臀部"
        case .hamstring: return "腘绳肌"
        case .lowerBack: return "下背部"
        case .quadriceps, .innerQuad, .outerQuad: return "股四头肌"
        case .triceps: return "肱三头肌"
        case .upperBack, .rhomboids: return "上背部"
        default: return muscle.displayName
        }
    }
}

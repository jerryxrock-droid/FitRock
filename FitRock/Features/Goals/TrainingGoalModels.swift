import Foundation

enum TrainingExperience: String, Codable, CaseIterable {
    case starting = "刚开始"
    case occasional = "偶尔训练"
    case regular = "规律训练"
}

enum TrainingEnvironment: String, Codable, CaseIterable {
    case gym = "健身房"
    case dumbbells = "居家 · 有哑铃"
    case bodyweight = "居家 · 无器械"
}

enum WorkoutEffort: String, Codable, CaseIterable {
    case easy = "轻松"
    case suitable = "合适"
    case hard = "吃力"
}

enum StageAdjustment: String, CaseIterable {
    case maintain = "保持安排"
    case reduce = "减少一点"
    case increase = "增加一点"

    func preferences(from plan: TrainingPlan) -> TrainingPlanPreferences {
        var next = plan.goalPreferences ?? TrainingPlanPreferences(goal: plan.goal,
            preferredDaysPerWeek: plan.trainingDaysPerWeek,
            maxSessionMinutes: plan.recommendedSessionMinutes ?? 45)
        next.experience = next.experience ?? .occasional
        next.environment = next.environment ?? .gym
        switch self {
        case .maintain: break
        case .reduce:
            if (next.maxSessionMinutes ?? 45) > 30 {
                next.maxSessionMinutes = max(30, (next.maxSessionMinutes ?? 45) - 15)
            } else {
                next.preferredDaysPerWeek = max(1, (next.preferredDaysPerWeek ?? 3) - 1)
            }
        case .increase:
            let days = next.preferredDaysPerWeek ?? 3
            if days < 6 { next.preferredDaysPerWeek = days + 1 }
            else { next.maxSessionMinutes = min(75, (next.maxSessionMinutes ?? 45) + 15) }
        }
        next.splitStyle = (next.preferredDaysPerWeek ?? 3) <= 3 ? .fullBody : .upperLower
        return next
    }
}

struct StageEvaluation: Identifiable, Codable {
    var id = UUID().uuidString
    let planID: String
    let planName: String
    let goalName: String
    let stageStart: Date
    let stageEnd: Date
    let evaluatedAt: Date
    let completedSessions: Int
    let plannedSessions: Int
    let scoredCompleted: Int
    let scoredExpected: Int
    let manuallyMarkedSessions: Int
    let completedDayIDs: [String]
    let completedWorkoutIDs: [String]
    let hardFeedbackCount: Int
    let algorithmVersion: Int

    var score: Int? {
        guard scoredExpected > 0 else { return nil }
        return min(100, Int((Double(scoredCompleted) / Double(scoredExpected) * 100).rounded()))
    }

    var suggestedAdjustment: StageAdjustment {
        hardFeedbackCount >= 2 || (score.map { $0 < 65 } ?? false) ? .reduce : .maintain
    }

    var suggestionReason: String {
        if hardFeedbackCount >= 2 { return "你有多次吃力反馈，建议先降低执行负担；不自动增加重量。" }
        guard let score else { return "第一周尚未结束，先继续记录；结束周后再评估执行情况。" }
        if score < 65 { return "已结束周的计划完成较少，建议缩短单次时间或减少每周安排。" }
        return "先保持当前安排，让训练持续可执行；是否增加由你决定。"
    }
}

struct StageEvaluationCalculator {
    func displayPlan(_ plan: TrainingPlan, workouts: [Workout], now: Date = Date()) -> TrainingPlan {
        let progress = evaluate(plan: plan, workouts: workouts, efforts: [:], now: now)
        let completed = Set(progress.completedDayIDs)
        var result = plan
        for weekIndex in result.weeks.indices {
            for dayIndex in result.weeks[weekIndex].days.indices {
                let day = result.weeks[weekIndex].days[dayIndex]
                if completed.contains(day.id) { result.weeks[weekIndex].days[dayIndex].status = .completed }
                else if day.status == .completed { result.weeks[weekIndex].days[dayIndex].status = .planned }
            }
        }
        return result
    }

    func evaluate(plan: TrainingPlan, workouts: [Workout], efforts: [String: WorkoutEffort],
                  now: Date = Date(), calendar: Calendar = .current) -> StageEvaluation {
        let valid = Dictionary(workouts.filter { workout in
            workout.isCompleted && workout.startTime >= plan.startDate && workout.startTime <= now
                && (workout.endTime ?? workout.startTime) <= now
                && workout.exercises.contains { exercise in
                    exercise.sets.contains { $0.isCompleted && $0.setType != .warmup && ($0.reps > 0 || $0.weight > 0) }
                }
        }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var used = Set<String>()
        var completedDays = Set<String>()
        var completed = 0
        var scoredCompleted = 0
        var scoredExpected = 0
        var manual = 0
        for week in plan.weeks.sorted(by: { $0.weekIndex < $1.weekIndex }) {
            let sessions = week.days.filter(\.isTrainingSession)
            let weekEnd = sessions.map { $0.availableUntil ?? $0.date }.max() ?? plan.endDate
            let closed = calendar.startOfDay(for: now) > calendar.startOfDay(for: weekEnd)
            if closed { scoredExpected += sessions.count }
            for day in sessions {
                let candidates = valid.values.filter { workout in
                    let explicitlyLinked = workout.trainingPlanId == plan.id && workout.plannedDayId == day.id
                    let matched = day.matchedWorkoutId == workout.id && workout.plannedDayId == nil
                        && (workout.trainingPlanId == nil || workout.trainingPlanId == plan.id)
                    let start = calendar.startOfDay(for: day.availableFrom ?? day.date)
                    let end = calendar.startOfDay(for: day.availableUntil ?? day.date)
                    let recorded = calendar.startOfDay(for: workout.startTime)
                    return (explicitlyLinked || matched) && recorded >= start && recorded <= end && !used.contains(workout.id)
                }.sorted { $0.startTime < $1.startTime }
                if let workout = candidates.first {
                    used.insert(workout.id)
                    completedDays.insert(day.id)
                    completed += 1
                    if closed { scoredCompleted += 1 }
                } else if day.status == .completed {
                    manual += 1
                }
            }
        }
        return StageEvaluation(planID: plan.id, planName: plan.name, goalName: plan.goal.displayName,
            stageStart: plan.startDate, stageEnd: plan.endDate, evaluatedAt: now,
            completedSessions: completed, plannedSessions: plan.weeks.flatMap(\.days).filter(\.isTrainingSession).count,
            scoredCompleted: scoredCompleted, scoredExpected: scoredExpected, manuallyMarkedSessions: manual,
            completedDayIDs: completedDays.sorted(), completedWorkoutIDs: used.sorted(), hardFeedbackCount: used.filter { efforts[$0] == .hard }.count,
            algorithmVersion: 1)
    }
}

// Explicit home choices avoid treating an equipment preference as equipment availability.
enum GoalExerciseRules {
    static let bodyweight: [BodyPart: [String]] = [
        .chest: ["俯卧撑"], .back: ["俯卧挺身"], .shoulders: ["俯卧Y字抬臂"],
        .arms: ["窄距俯卧撑"], .legs: ["徒手深蹲", "臀桥", "站姿提踵"],
        .core: ["平板支撑", "死虫", "卷腹"], .cardio: ["原地快走"]
    ]
    static let dumbbells: [BodyPart: [String]] = [
        .chest: ["哑铃地板卧推"], .back: ["哑铃俯身划船"], .shoulders: ["哑铃推举", "哑铃侧平举"],
        .arms: ["哑铃弯举"], .legs: ["哑铃深蹲", "哑铃罗马尼亚硬拉"]
    ]

    static func bodyPart(for name: String) -> BodyPart? {
        for source in [bodyweight, dumbbells] {
            if let entry = source.first(where: { $0.value.contains(name) }) { return entry.key }
        }
        return nil
    }

    static func unit(for name: String) -> ExerciseUnit? {
        if name == "平板支撑" || name == "原地快走" { return .duration }
        if bodyweight.values.contains(where: { $0.contains(name) }) { return .reps }
        if dumbbells.values.contains(where: { $0.contains(name) }) { return .weight }
        return nil
    }
}

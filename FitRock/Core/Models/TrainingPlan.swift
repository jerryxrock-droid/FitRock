import Foundation

enum TrainingPlanGoal: String, Codable, CaseIterable {
    case ppl
    case fullBody
    case hypertrophy
    case fatLoss
    case strength
    case wellness

    static let userGoals: [TrainingPlanGoal] = [.fatLoss, .hypertrophy, .strength, .wellness]

    var displayName: String {
        switch self {
        case .ppl: return "Push/Pull/Legs"
        case .fullBody: return "全身训练"
        case .hypertrophy: return "增肌"
        case .fatLoss: return "减脂减重"
        case .strength: return "提升力量"
        case .wellness: return "保持健康"
        }
    }
}

enum TrainingPlanDayStatus: String, Codable, CaseIterable {
    case planned
    case completed
    case skipped
    case moved
    case rest

    var displayName: String {
        switch self {
        case .planned: return "计划中"
        case .completed: return "已完成"
        case .skipped: return "已跳过"
        case .moved: return "已调整"
        case .rest: return "休息"
        }
    }
}

struct TrainingPlan: Identifiable, Codable {
    let id: String
    var name: String
    var goal: TrainingPlanGoal
    var trainingDaysPerWeek: Int
    var recommendationReason: String
    var startDate: Date
    var endDate: Date
    var weeks: [TrainingPlanWeek]
    var recommendedSessionMinutes: Int?
    var equipmentPreference: TrainingEquipmentPreference?
    var goalPreferences: TrainingPlanPreferences?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        name: String,
        goal: TrainingPlanGoal,
        trainingDaysPerWeek: Int,
        recommendationReason: String,
        startDate: Date,
        endDate: Date,
        weeks: [TrainingPlanWeek],
        recommendedSessionMinutes: Int? = nil,
        equipmentPreference: TrainingEquipmentPreference? = nil,
        goalPreferences: TrainingPlanPreferences? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.goal = goal
        self.trainingDaysPerWeek = trainingDaysPerWeek
        self.recommendationReason = recommendationReason
        self.startDate = startDate
        self.endDate = endDate
        self.weeks = weeks
        self.recommendedSessionMinutes = recommendedSessionMinutes
        self.equipmentPreference = equipmentPreference
        self.goalPreferences = goalPreferences
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

struct TrainingPlanWeek: Identifiable, Codable {
    let id: String
    var weekIndex: Int
    var days: [TrainingPlanDay]

    init(id: String = UUID().uuidString, weekIndex: Int, days: [TrainingPlanDay]) {
        self.id = id
        self.weekIndex = weekIndex
        self.days = days
    }
}

struct TrainingPlanDay: Identifiable, Codable {
    let id: String
    var date: Date
    var sequenceIndex: Int?
    var availableFrom: Date?
    var availableUntil: Date?
    var title: String
    var targetBodyParts: [BodyPart]
    var suggestedExerciseNames: [String]
    var exercisePrescriptions: [TrainingPlanExercisePrescription]
    var status: TrainingPlanDayStatus
    var matchedWorkoutId: String?
    var completedAt: Date?
    var note: String?

    init(
        id: String = UUID().uuidString,
        date: Date,
        sequenceIndex: Int? = nil,
        availableFrom: Date? = nil,
        availableUntil: Date? = nil,
        title: String,
        targetBodyParts: [BodyPart],
        suggestedExerciseNames: [String],
        exercisePrescriptions: [TrainingPlanExercisePrescription] = [],
        status: TrainingPlanDayStatus = .planned,
        matchedWorkoutId: String? = nil,
        completedAt: Date? = nil,
        note: String? = nil
    ) {
        self.id = id
        self.date = date
        self.sequenceIndex = sequenceIndex
        self.availableFrom = availableFrom
        self.availableUntil = availableUntil
        self.title = title
        self.targetBodyParts = targetBodyParts
        self.suggestedExerciseNames = suggestedExerciseNames
        self.exercisePrescriptions = exercisePrescriptions
        self.status = status
        self.matchedWorkoutId = matchedWorkoutId
        self.completedAt = completedAt
        self.note = note
    }

    var isTrainingSession: Bool {
        status != .rest
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case date
        case sequenceIndex
        case availableFrom
        case availableUntil
        case title
        case targetBodyParts
        case suggestedExerciseNames
        case exercisePrescriptions
        case status
        case matchedWorkoutId
        case completedAt
        case note
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        date = try container.decode(Date.self, forKey: .date)
        sequenceIndex = try container.decodeIfPresent(Int.self, forKey: .sequenceIndex)
        availableFrom = try container.decodeIfPresent(Date.self, forKey: .availableFrom)
        availableUntil = try container.decodeIfPresent(Date.self, forKey: .availableUntil)
        title = try container.decode(String.self, forKey: .title)
        targetBodyParts = try container.decode([BodyPart].self, forKey: .targetBodyParts)
        suggestedExerciseNames = try container.decode([String].self, forKey: .suggestedExerciseNames)
        exercisePrescriptions = try container.decodeIfPresent([TrainingPlanExercisePrescription].self, forKey: .exercisePrescriptions) ?? []
        status = try container.decodeIfPresent(TrainingPlanDayStatus.self, forKey: .status) ?? .planned
        matchedWorkoutId = try container.decodeIfPresent(String.self, forKey: .matchedWorkoutId)
        completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
        note = try container.decodeIfPresent(String.self, forKey: .note)
    }
}

struct TrainingPlanExercisePrescription: Identifiable, Codable, Equatable {
    var id: String
    var exerciseName: String
    var unit: ExerciseUnit
    var setCount: Int
    var targetWeight: Double?
    var targetRepsMin: Int?
    var targetRepsMax: Int?
    var targetDurationMinutes: Double?
    var restSeconds: Int
    var bodyPart: BodyPart?
    var note: String?

    init(
        id: String = UUID().uuidString,
        exerciseName: String,
        unit: ExerciseUnit,
        setCount: Int,
        targetWeight: Double? = nil,
        targetRepsMin: Int? = nil,
        targetRepsMax: Int? = nil,
        targetDurationMinutes: Double? = nil,
        restSeconds: Int,
        bodyPart: BodyPart? = nil,
        note: String? = nil
    ) {
        self.id = id
        self.exerciseName = exerciseName
        self.unit = unit
        self.setCount = setCount
        self.targetWeight = targetWeight
        self.targetRepsMin = targetRepsMin
        self.targetRepsMax = targetRepsMax
        self.targetDurationMinutes = targetDurationMinutes
        self.restSeconds = restSeconds
        self.bodyPart = bodyPart
        self.note = note
    }
}

struct TrainingPlanCompletion {
    let completed: Int
    let skipped: Int
    let planned: Int
    let rest: Int

    var completionRate: Double {
        let total = completed + skipped + planned
        guard total > 0 else { return 0 }
        return Double(completed) / Double(total)
    }
}


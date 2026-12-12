import Foundation

struct BodyMassEntry: Codable, Identifiable {
    var id = UUID().uuidString
    let date: Date
    let kilograms: Double
}

struct TrainingJourneyState: Codable {
    var version = 1
    var evaluations: [StageEvaluation] = []
    var efforts: [String: WorkoutEffort] = [:]
    var bodyMass: [BodyMassEntry] = []

    init() {}

    private enum CodingKeys: String, CodingKey { case version, evaluations, efforts, bodyMass }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        evaluations = try container.decodeIfPresent([StageEvaluation].self, forKey: .evaluations) ?? []
        efforts = try container.decodeIfPresent([String: WorkoutEffort].self, forKey: .efforts) ?? [:]
        bodyMass = try container.decodeIfPresent([BodyMassEntry].self, forKey: .bodyMass) ?? []
    }
}

final class TrainingJourneyStore: ObservableObject {
    @Published private(set) var state = TrainingJourneyState()
    @Published var error: String?
    @Published private(set) var canEdit = false
    private let url: URL

    static var localURL: URL {
        let base = ProcessInfo.processInfo.arguments.contains("--ui-testing")
            ? FileManager.default.temporaryDirectory.appendingPathComponent("rockfit-journey-ui")
            : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("RockFitJourney")
        return base.appendingPathComponent("journey.json")
    }

    init(url: URL = TrainingJourneyStore.localURL) {
        self.url = url
        reload()
    }

    func reload() {
        do {
            let loaded = FileManager.default.fileExists(atPath: url.path)
                ? try JSONDecoder().decode(TrainingJourneyState.self, from: Data(contentsOf: url)) : TrainingJourneyState()
            guard loaded.version == 1 else { throw CocoaError(.coderReadCorrupt) }
            state = loaded
            canEdit = true
            error = nil
        } catch {
            canEdit = false
            self.error = "阶段资料读取失败，原文件未被覆盖。请重试。"
        }
    }

    @discardableResult
    private func save(_ next: TrainingJourneyState) -> Bool {
        guard canEdit else { return false }
        do {
            var folder = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            try JSONEncoder().encode(next).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            state = next
            error = nil
            return true
        } catch {
            self.error = "阶段资料保存失败，请重试。"
            return false
        }
    }

    @discardableResult
    func record(_ evaluation: StageEvaluation) -> Bool {
        var next = state
        next.evaluations.append(evaluation)
        return save(next)
    }

    @discardableResult
    func setEffort(_ effort: WorkoutEffort?, for workoutID: String) -> Bool {
        var next = state
        next.efforts[workoutID] = effort
        return save(next)
    }

    @discardableResult
    func recordBodyMass(_ kilograms: Double, date: Date, calendar: Calendar = .current) -> Bool {
        guard kilograms.isFinite, kilograms > 0, kilograms <= 1000, date <= Date() else {
            error = "请输入有效体重，并选择今天或更早的日期。"
            return false
        }
        var next = state
        next.bodyMass.removeAll { calendar.isDate($0.date, inSameDayAs: date) }
        next.bodyMass.append(BodyMassEntry(date: calendar.startOfDay(for: date), kilograms: kilograms))
        next.bodyMass.sort { $0.date < $1.date }
        return save(next)
    }

    @discardableResult
    func deleteBodyMass(_ ids: Set<String>) -> Bool {
        var next = state
        next.bodyMass.removeAll { ids.contains($0.id) }
        return save(next)
    }

    @discardableResult
    func deletePersonalData() -> Bool { save(TrainingJourneyState()) }
}

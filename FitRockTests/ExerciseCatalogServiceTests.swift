import XCTest
@testable import RockFit

final class ExerciseCatalogServiceTests: XCTestCase {
    func testBuildsStableIdsForDbUserAndJsonItems() throws {
        let repository = MockCatalogExerciseRepository()
        repository.exercises = [
            Exercise(id: "bench", name: "杠铃卧推", bodyPart: .chest, isUserCreated: false, unit: .weight),
            Exercise(id: "custom", name: "自定义动作", bodyPart: .core, isUserCreated: true, unit: .reps)
        ]
        let localData = MockCatalogLocalData(exercises: [
            ExerciseInfo(
                id: "seated-cable-row",
                nameEn: "Seated Cable Row",
                nameZh: "坐姿绳索划船",
                equipmentId: "cable-row",
                equipmentType: "machine",
                primaryMuscles: ["middle back"],
                primaryMusclesZh: ["中背"],
                secondaryMuscles: ["biceps"],
                secondaryMusclesZh: ["肱二头肌"],
                images: ["Seated_Cable_Rows/0.jpg"],
                stepsZh: [],
                commonMistakesZh: [],
                difficulty: "beginner"
            )
        ])
        let service = ExerciseCatalogService(exerciseRepository: repository, localExerciseDataService: localData)

        let items = try service.loadCatalogItems()

        XCTAssertTrue(items.contains { $0.catalogId == "db:bench" && $0.source == .db && $0.dbExerciseId == "bench" })
        XCTAssertTrue(items.contains { $0.catalogId == "user:custom" && $0.source == .user && $0.unit == .reps })
        XCTAssertTrue(items.contains { $0.catalogId == "json:seated-cable-row" && $0.source == .json && $0.equipmentId == "cable-row" && !$0.images.isEmpty })
    }

    func testSameNameDbAndJsonDoNotCollide() throws {
        let repository = MockCatalogExerciseRepository()
        repository.exercises = [Exercise(id: "row-db", name: "坐姿划船", bodyPart: .back)]
        let localData = MockCatalogLocalData(exercises: [
            ExerciseInfo(
                id: "row-json",
                nameEn: "Seated Cable Row",
                nameZh: "坐姿划船",
                equipmentId: nil,
                equipmentType: nil,
                primaryMuscles: ["middle back"],
                primaryMusclesZh: ["中背"],
                secondaryMuscles: [],
                secondaryMusclesZh: [],
                images: [],
                stepsZh: [],
                commonMistakesZh: [],
                difficulty: "beginner"
            )
        ])

        let items = try ExerciseCatalogService(exerciseRepository: repository, localExerciseDataService: localData).loadCatalogItems()

        XCTAssertEqual(Set(items.map(\.catalogId)), ["db:row-db", "json:row-json"])
    }

    func testJsonCardioExercisesResolveToDurationUnit() throws {
        let repository = MockCatalogExerciseRepository()
        let localData = MockCatalogLocalData(exercises: [
            ExerciseInfo(
                id: "treadmill_run",
                nameEn: "Treadmill Running",
                nameZh: "跑步机跑步",
                equipmentId: "treadmill",
                equipmentType: "cardio",
                primaryMuscles: ["quadriceps"],
                primaryMusclesZh: ["股四头肌"],
                secondaryMuscles: [],
                secondaryMusclesZh: [],
                images: [],
                stepsZh: [],
                commonMistakesZh: [],
                difficulty: "beginner"
            ),
            ExerciseInfo(
                id: "treadmill_walk",
                nameEn: "Treadmill Walking",
                nameZh: "跑步机爬坡走",
                equipmentId: "treadmill",
                equipmentType: "cardio",
                primaryMuscles: ["glutes"],
                primaryMusclesZh: ["臀大肌"],
                secondaryMuscles: [],
                secondaryMusclesZh: [],
                images: [],
                stepsZh: [],
                commonMistakesZh: [],
                difficulty: "beginner"
            ),
            ExerciseInfo(
                id: "elliptical_ex",
                nameEn: "Elliptical Trainer",
                nameZh: "椭圆机有氧",
                equipmentId: "elliptical",
                equipmentType: "cardio",
                primaryMuscles: ["quadriceps"],
                primaryMusclesZh: ["股四头肌"],
                secondaryMuscles: [],
                secondaryMusclesZh: [],
                images: [],
                stepsZh: [],
                commonMistakesZh: [],
                difficulty: "beginner"
            )
        ])

        let items = try ExerciseCatalogService(exerciseRepository: repository, localExerciseDataService: localData).loadCatalogItems()

        XCTAssertEqual(items.first { $0.catalogId == "json:treadmill_run" }?.unit, .duration)
        XCTAssertEqual(items.first { $0.catalogId == "json:treadmill_walk" }?.unit, .duration)
        XCTAssertEqual(items.first { $0.catalogId == "json:elliptical_ex" }?.unit, .duration)
    }
}

private final class MockCatalogExerciseRepository: ExerciseRepository {
    var exercises: [Exercise] = []

    func connect() throws {}
    func getAllExercises() throws -> [Exercise] { exercises }
    func getExercise(by id: String) throws -> Exercise? { exercises.first { $0.id == id } }
    func saveUserExercise(name: String, bodyPart: BodyPart, unit: ExerciseUnit) throws {}
    func deleteExercise(_ exerciseId: String) throws {}
    func seedExercises() throws {}
}

private struct MockCatalogLocalData: LocalExerciseDataProviding {
    var equipments: [Equipment] = []
    var exercises: [ExerciseInfo]
    var musclesZh: [String: String] = [:]

    func loadIfNeeded() {}
    func equipment(by id: String) -> Equipment? { nil }
    func exercise(by id: String) -> ExerciseInfo? { exercises.first { $0.id == id } }
    func exercises(for equipmentId: String) -> [ExerciseInfo] { exercises.filter { $0.equipmentId == equipmentId } }
    func equipmentExerciseCount(_ equipmentId: String) -> Int { exercises(for: equipmentId).count }
    func chineseName(for englishMuscle: String) -> String { musclesZh[englishMuscle] ?? englishMuscle }
}

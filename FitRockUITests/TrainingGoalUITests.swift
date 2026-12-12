import XCTest

final class TrainingGoalUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--accept-privacy-consent", "--skip-onboarding", "--reset-ui-data"]
        app.launch()
    }

    private func reveal(_ id: String) -> XCUIElement {
        let button = app.buttons[id]
        for _ in 0..<6 {
            if button.exists && button.isHittable { break }
            app.swipeUp()
        }
        return button
    }

    private func tap(_ id: String) {
        let button = reveal(id)
        let exists = button.waitForExistence(timeout: 8)
        if !exists { print(app.debugDescription) }
        XCTAssertTrue(exists, id)
        button.tap()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testGoalPreviewCanBeCancelledWithoutChangingCurrentPlan() {
        tap("goal-setup")
        tap("goal-option-wellness")
        tap("goal-generate")
        XCTAssertTrue(app.navigationBars["确认训练安排"].waitForExistence(timeout: 5))
        tap("暂不调整")
        XCTAssertTrue(app.buttons["goal-setup"].waitForExistence(timeout: 5))
    }

    func testConfirmedGoalSupportsManualAssessmentAndPersistsAfterRelaunch() {
        capture("01-home")
        tap("goal-setup")
        tap("goal-option-hypertrophy")
        tap("goal-generate")
        let preview = XCTAttachment(screenshot: app.screenshot())
        preview.name = "goal-plan-preview"; preview.lifetime = .keepAlways; add(preview)
        tap("goal-confirm")
        XCTAssertTrue(app.buttons["开始本次训练"].waitForExistence(timeout: 5))
        let sheetDismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
            object: app.navigationBars["确认训练安排"])
        XCTAssertEqual(XCTWaiter.wait(for: [sheetDismissed], timeout: 5), .completed)
        let startButton = app.buttons["开始本次训练"]
        let homeReady = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            startButton.exists && startButton.isHittable
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [homeReady], timeout: 5), .completed)
        let home = XCTAttachment(screenshot: app.screenshot())
        home.name = "goal-training-home"; home.lifetime = .keepAlways; add(home)
        tap("goal-review")
        tap("stage-evaluate")
        XCTAssertTrue(app.staticTexts["第一周尚未结束，暂不打分。当前进度已保存。"].waitForExistence(timeout: 5))
        XCTAssertFalse(reveal("stage-next").isEnabled)
        tap("关闭")
        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-ui-data" }
        app.launch()
        XCTAssertTrue(app.buttons["goal-review"].waitForExistence(timeout: 8))
        tap("goal-review")
        tap("查看历次评估")
        XCTAssertTrue(app.staticTexts["真实完成 0 / 12 次"].waitForExistence(timeout: 5))
    }

    func testPlanWorkoutRequiresExplicitSetCompletionAndSavesFeedback() {
        tap("goal-setup")
        tap("goal-option-hypertrophy")
        tap("goal-generate")
        tap("goal-confirm")
        tap("开始本次训练")
        let complete = app.buttons["完成本组"].firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout: 10))
        complete.tap()
        XCTAssertTrue(app.buttons["撤销本组完成"].firstMatch.waitForExistence(timeout: 5))
        capture("03-workout")
        tap("结束")
        XCTAssertTrue(app.staticTexts["本次训练已保存"].waitForExistence(timeout: 10))
        tap("合适")
        XCTAssertTrue(app.buttons["撤回感受反馈"].waitForExistence(timeout: 5))
        tap("完成")
        tap("goal-review")
        tap("stage-evaluate")
        XCTAssertTrue(app.staticTexts["真实训练完成 1 / 12 次"].waitForExistence(timeout: 5))
    }

    func testEndedStageEvaluationCreatesNextStageOnlyAfterConfirmation() {
        app.terminate()
        app.launchArguments.append("--seed-completed-goal-stage")
        app.launch()
        tap("goal-review")
        tap("stage-evaluate")
        XCTAssertTrue(app.staticTexts["75"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["真实训练完成 9 / 12 次"].waitForExistence(timeout: 5))
        let evaluation = XCTAttachment(screenshot: app.screenshot())
        evaluation.name = "goal-stage-evaluation"; evaluation.lifetime = .keepAlways; add(evaluation)
        tap("stage-next")
        tap("goal-generate")
        tap("暂不调整")
        XCTAssertTrue(app.navigationBars["阶段评估"].waitForExistence(timeout: 5))
        tap("stage-next")
        tap("goal-generate")
        tap("goal-confirm")
        XCTAssertTrue(app.buttons["开始本次训练"].waitForExistence(timeout: 8))
        tap("goal-review")
        tap("stage-evaluate")
        XCTAssertTrue(app.staticTexts["真实训练完成 0 / 12 次"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["第一周尚未结束，暂不打分。当前进度已保存。"].exists)
    }

    func testFreeTrainingStillAvailableWithoutGoal() {
        tap("自由训练")
        XCTAssertTrue(app.buttons["添加动作"].waitForExistence(timeout: 8))
    }
}

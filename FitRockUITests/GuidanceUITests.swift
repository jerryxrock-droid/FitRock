import XCTest

final class GuidanceUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--accept-privacy-consent", "--skip-onboarding", "--reset-ui-data", "--reset-guidance-data"]
        app.launch()
        openGuidance()
    }

    private func openGuidance() {
        let library = app.tabBars.buttons["动作库"]
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        library.tap()
        app.navigationBars.buttons["训练指导"].tap()
    }

    func testOptionalQuestionnaireAndEmptyFeedback() {
        app.buttons["guidance-start-profile"].tap()
        XCTAssertTrue(app.buttons["暂不填写"].waitForExistence(timeout: 5))
        app.buttons["暂不填写"].tap()
        XCTAssertTrue(app.buttons["guidance-start-profile"].waitForExistence(timeout: 5))
        app.buttons["回顾最近训练"].tap()
        XCTAssertTrue(app.staticTexts["完成一次真实训练后，可以在这里记录反馈。"].waitForExistence(timeout: 5))
        app.tabBars.buttons["训练"].tap()
        XCTAssertTrue(app.navigationBars["训练"].exists)
    }

    func testFourCoreTabsRemainAvailable() {
        for title in ["日历", "训练", "动作库", "统计"] {
            let tab = app.tabBars.buttons[title]
            XCTAssertTrue(tab.exists)
            tab.tap()
            XCTAssertTrue(tab.isSelected)
        }
    }

    func testQuestionnaireCreatesReviewableDraft() {
        app.buttons["guidance-start-profile"].tap()
        app.buttons["guidance-next"].tap()
        app.buttons["guidance-next"].tap()
        app.buttons["2 天"].tap()
        app.buttons["guidance-next"].tap()
        app.buttons["30 分钟"].tap()
        for _ in 0..<3 { app.buttons["guidance-next"].tap() }
        app.buttons["guidance-save-profile"].tap()
        XCTAssertTrue(app.buttons["guidance-review-proposal"].waitForExistence(timeout: 5))
        app.buttons["guidance-review-proposal"].tap()
        XCTAssertTrue(app.buttons["guidance-apply-proposal"].waitForExistence(timeout: 5))
        app.buttons["guidance-apply-proposal"].tap()
        XCTAssertTrue(app.staticTexts["偏好已确认"].waitForExistence(timeout: 5))
        app.buttons["关闭"].tap()
        XCTAssertTrue(app.buttons["我的训练档案"].waitForExistence(timeout: 5))
        app.buttons["我的训练档案"].tap()
        XCTAssertTrue(app.staticTexts["未填写常做运动"].waitForExistence(timeout: 5))
        app.terminate()
        app.launchArguments = ["--ui-testing", "--accept-privacy-consent", "--skip-onboarding"]
        app.launch()
        openGuidance()
        XCTAssertFalse(app.buttons["guidance-review-proposal"].exists)
        app.buttons["我的训练档案"].tap()
        XCTAssertTrue(app.staticTexts["2 天"].waitForExistence(timeout: 5))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testKnowledgeBookmarkAndLearningState() {
        app.buttons["知识"].tap()
        let search = app.textFields["guidance-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("覆盖")
        app.swipeUp()
        let lesson = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "覆盖")).firstMatch
        XCTAssertTrue(lesson.waitForExistence(timeout: 5))
        lesson.tap()
        XCTAssertTrue(app.buttons["收藏内容"].waitForExistence(timeout: 5))
        app.buttons["收藏内容"].tap()
        XCTAssertTrue(app.buttons["取消收藏"].exists)
        for _ in 0..<3 {
            if app.buttons["guidance-status-看过"].isHittable { break }
            app.swipeUp()
        }
        app.buttons["guidance-status-看过"].tap()
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

import XCTest

final class MotionLogUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testFirstLaunchShowsRealEmptyStateAndCanOpenEditor() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing-reset-store"]
        app.launch()
        XCTAssertTrue(app.navigationBars["今日"].waitForExistence(timeout: 5))
        app.buttons["新增游泳记录"].tap()
        XCTAssertTrue(app.navigationBars["新增游泳"].waitForExistence(timeout: 2))
        let saveButton = app.buttons["save-completed-workout"]
        for _ in 0..<4 where !saveButton.exists { app.swipeUp() }
        XCTAssertTrue(saveButton.waitForExistence(timeout: 2))
    }

    func testAccessibilityLabelsOnFirstLaunch() throws {
        let app=XCUIApplication();app.launchArguments=["-ui-testing-reset-store"];app.launch()
        XCTAssertTrue(app.navigationBars["今日"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["新增游泳记录"].isHittable)
        XCTAssertTrue(app.buttons["新增力量记录"].isHittable)
        XCTAssertTrue(app.buttons["新增有氧及其他记录"].isHittable)
        try app.performAccessibilityAudit(for:.sufficientElementDescription)
    }

    func testAccessibilityExtraLargeTextAndDarkModeNavigation() throws {
        let app=XCUIApplication()
        app.launchArguments=["-ui-testing-reset-store","-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityExtraExtraExtraLarge","-AppleInterfaceStyle","Dark"]
        app.launch()
        XCTAssertTrue(app.navigationBars["今日"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["新增游泳记录"].isHittable)
        for title in ["记录","统计","我的"]{app.tabBars.buttons[title].tap();XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout:3),"大字体下无法打开 \(title)")}
    }
}

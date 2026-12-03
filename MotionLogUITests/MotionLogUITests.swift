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
}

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
        XCTAssertTrue(app.buttons["保存完成记录"].exists)
    }
}

import XCTest

final class WorkoutFlowTests: XCTestCase {
    func testFirstRunCanCountSaveAndFindWorkoutInHistory() {
        let app = XCUIApplication(); app.launchArguments = ["--uitesting"]; app.launch()
        let quickStart = app.buttons["onboarding.quickStart"]
        XCTAssertTrue(quickStart.waitForExistence(timeout: 15))
        if !quickStart.isHittable { app.swipeUp() }; quickStart.tap()
        let counter = app.buttons["workout.count"]
        XCTAssertTrue(counter.waitForExistence(timeout: 10))
        counter.tap(); counter.tap(); counter.tap()
        XCTAssertEqual(counter.value as? String, "3")
        let active = XCTAttachment(screenshot: app.screenshot()); active.name = "Active workout"; active.lifetime = .keepAlways; add(active)
        app.buttons["workout.finish"].tap()
        XCTAssertTrue(app.tabBars.buttons["History"].waitForExistence(timeout: 10)); app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["3 reps"].waitForExistence(timeout: 5))
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = "Saved workout history"; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testClosePreservesDraftAndResumeKeepsCount() {
        let app = XCUIApplication(); app.launchArguments = ["--uitesting"]; app.launch()
        let quickStart = app.buttons["onboarding.quickStart"]
        XCTAssertTrue(quickStart.waitForExistence(timeout: 15))
        if !quickStart.isHittable { app.swipeUp() }; quickStart.tap()
        let counter = app.buttons["workout.count"]
        XCTAssertTrue(counter.waitForExistence(timeout: 10)); counter.tap()
        app.buttons["Close"].tap()
        let resume = app.buttons["workout.quickStart"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10)); resume.tap()
        XCTAssertTrue(app.buttons["workout.resume"].waitForExistence(timeout: 10)); app.buttons["workout.resume"].tap()
        XCTAssertEqual(app.buttons["workout.count"].value as? String, "1")
    }
}

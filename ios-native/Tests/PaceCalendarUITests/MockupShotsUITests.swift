import XCTest

/// Captures every mockup screen of the real app for side-by-side checks.
final class MockupShotsUITests: XCTestCase {
    func testMockupScreens() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-PaceTwinConfig"]
        app.launch()
        TwinSignIn.signIn(app)
        XCTAssertTrue(app.staticTexts["proof.greeting"].waitForExistence(timeout: 25))
        Thread.sleep(forTimeInterval: 3)
        func dismiss() {
            let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            for l in ["Not Now", "Allow Full Access", "Allow While Using App", "Allow", "OK"] {
                let b = sb.alerts.buttons[l]; if b.exists { b.tap(); Thread.sleep(forTimeInterval: 0.8) }
            }
        }
        func snap(_ n: String) {
            dismiss()
            let a = XCTAttachment(screenshot: app.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a)
        }
        func tapText(_ t: String) -> Bool {
            for q in [app.buttons[t], app.staticTexts[t], app.cells.staticTexts[t]] where q.exists {
                q.tap(); Thread.sleep(forTimeInterval: 1.5); return true
            }
            return false
        }
        func back() {
            let b = app.navigationBars.buttons.element(boundBy: 0)
            if b.exists { b.tap(); Thread.sleep(forTimeInterval: 1) }
        }
        dismiss()
        snap("01-today")
        app.swipeUp(); Thread.sleep(forTimeInterval: 1); snap("02-today-down")
        app.swipeUp(); Thread.sleep(forTimeInterval: 1); snap("03-today-down2")
        app.buttons["tab.goals"].tap(); Thread.sleep(forTimeInterval: 2); snap("04-goals")
        let goalRow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'French'")).firstMatch
        if goalRow.exists { goalRow.tap(); Thread.sleep(forTimeInterval: 2); snap("05-goal-detail"); app.swipeUp(); snap("06-goal-detail-down"); back() }
        app.buttons["tab.calendar"].tap(); Thread.sleep(forTimeInterval: 2); snap("07-calendar-month")
        for (i, v) in ["Day", "Week", "Year", "Agenda"].enumerated() {
            if tapText(v) { snap("08-cal-\(i)-\(v)") }
        }
        app.buttons["tab.habits"].tap(); Thread.sleep(forTimeInterval: 2); snap("09-habits")
        app.swipeUp(); snap("10-habits-down")
        app.buttons["tab.talk"].tap(); Thread.sleep(forTimeInterval: 2); snap("11-talk")
        app.buttons["tab.more"].tap(); Thread.sleep(forTimeInterval: 2)
        for (i, n) in ["To do", "Progress", "How Pace helps", "Tools"].enumerated() {
            if tapText(n) { snap("12-more-\(i)-\(n)"); app.swipeUp(); snap("12-more-\(i)-\(n)-down"); back() }
        }
        if tapText("Settings") {
            snap("13-settings"); app.swipeUp(); snap("14-settings-down")
            if tapText("Plans") { snap("15-plans") }
        }
        app.buttons["tab.add"].tap(); Thread.sleep(forTimeInterval: 1.5); snap("16-plus")
        if tapText("Goal") { snap("17-goal-wizard"); }
    }
}

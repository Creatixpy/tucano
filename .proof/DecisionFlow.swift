import XCTest

@MainActor
final class DecisionFlow: XCTestCase {
    func testDecisions() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["TUCANO_PAIR"] = "DEMO_LINK"
        app.launchEnvironment["TUCANO_CHAT"] = "planning"
        app.launchEnvironment["TUCANO_TAB"] = "1"
        app.launchEnvironment["TUCANO_AI_OK"] = "1"
        app.launchEnvironment["TUCANO_THEME"] = "light"
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        func save(_ name: String) {
            let file = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            file.name = name
            file.lifetime = .keepAlways
            add(file)
        }
        func button(_ title: String) -> XCUIElement {
            let item = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", title)).firstMatch
            if !item.waitForExistence(timeout: 18) {
                save("missing")
                print(app.debugDescription.prefix(8500))
                XCTFail("Cannot find " + title)
            }
            return item
        }
        func tapCard(_ title: String, nearBottom: Bool, picture: String? = nil) {
            let control = button(title)
            for _ in 0..<3 {
                let bounds = control.frame
                if control.isHittable, bounds.midY > 95, bounds.midY < app.frame.height - 148 { break }
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.49, dy: nearBottom ? 0.69 : 0.29))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.49, dy: nearBottom ? 0.29 : 0.69))
                start.press(forDuration: 0.08, thenDragTo: end)
                sleep(1)
            }
            if let picture { save(picture) }
            XCTAssertTrue(control.isHittable)
            control.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        tapCard("Review proposal", nearBottom: true, picture: "chat")
        let apply = button("Apply")
        save("proposal")
        apply.tap()
        XCTAssertTrue(app.staticTexts["Applied"].waitForExistence(timeout: 30))
        save("applied")
        tapCard("Review proposal", nearBottom: true)
        button("Undo").tap()
        XCTAssertTrue(app.staticTexts["Undone"].waitForExistence(timeout: 30))
        save("undone")
        tapCard("Ask before each use", nearBottom: false, picture: "access")
        sleep(3)
        save("approved")
        XCTAssertFalse(app.buttons["Ask before each use"].exists)
    }
}

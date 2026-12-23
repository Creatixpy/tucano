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
        let first = button("Review proposal")
        sleep(1)
        save("chat")
        first.tap()
        let apply = button("Apply")
        save("proposal")
        apply.tap()
        sleep(2)
        save("applied")
        button("Review proposal").tap()
        button("Undo").tap()
        sleep(2)
        save("undone")
        let request = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Ask before each use")).firstMatch
        for _ in 0..<4 where !request.exists || !request.isHittable { app.swipeDown() }
        save("access")
        button("Ask before each use").tap()
        sleep(2)
        save("approved")
        XCTAssertFalse(request.isHittable)
    }
}

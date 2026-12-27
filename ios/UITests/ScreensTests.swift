import XCTest

/// A picture of every screen. CI runs this on a small and a large iPhone.
@MainActor
final class ScreensTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    @discardableResult
    private func open(_ demo: String, sheet: String? = nil, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", demo, "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + (sheet.map { ["-sheet", $0] } ?? []) + extra
        app.launch()
        XCTAssertTrue(app.buttons["yard"].waitForExistence(timeout: 90))
        return app
    }
    private func snap(_ app: XCUIApplication, _ name: String) {
        sleep(1)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testMoods() { for s in ["alive", "worried", "sick", "dead", "small", "week", "month", "hundred", "used", "duty", "party", "danger"] { snap(open(s), s) } }
    func testOutfits() { for s in ["bow", "shades", "pirate", "astro", "gold", "tophat", "cowboy", "chef"] { snap(open(s), "outfit-\(s)") } }
    func testSheets() {
        for s in ["yard", "cards", "badges", "today", "wardrobe", "name", "about"] { snap(open("alive", sheet: s), "sheet-\(s)") }
        let app = open("golden", sheet: "today")
        app.swipeUp(); app.swipeUp()
        snap(app, "sheet-today-next")
        for s in ["buy", "share"] { snap(open("dead", sheet: s), "sheet-\(s)") }
    }
    func testTheFall() {
        let app = open("fall")
        sleep(9); snap(app, "fall-midway")
        sleep(8); snap(app, "fall-end")
    }
    func testLargeText() {
        let big = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        snap(open("alive", extra: big), "large-alive"); snap(open("dead", extra: big), "large-dead")
    }

    func testPressThenShowOff() {
        let app = open("alive")
        app.buttons["press"].tap()
        XCTAssertTrue(app.buttons["share"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["press"].isEnabled)
        snap(app, "pressed")
        app.buttons["share"].tap()
        XCTAssertTrue(app.buttons["close"].waitForExistence(timeout: 30))
        snap(app, "sheet-show-off")
    }

    func testVote() {
        let app = open("alive")
        app.buttons["today"].tap()
        XCTAssertTrue(app.buttons["vote-yes"].waitForExistence(timeout: 30))
        app.buttons["vote-yes"].tap()
        snap(app, "voted")
        XCTAssertFalse(app.buttons["vote-no"].isEnabled)
    }

    func testCard() {
        let app = open("alive", sheet: "cards")
        XCTAssertTrue(app.buttons["card-46"].waitForExistence(timeout: 30))
        app.buttons["card-46"].tap()
        snap(app, "card")
    }

    func testGrave() {
        let app = open("alive", sheet: "yard")
        let grave = app.descendants(matching: .any)["grave-44"].firstMatch
        XCTAssertTrue(grave.waitForExistence(timeout: 30))
        grave.tap()
        snap(app, "grave")
    }

    func testBadgeToast() {
        let app = open("sick")
        app.buttons["press"].tap()
        snap(app, "new-badge")
    }

    func testBringItBack() {
        let app = open("dead")
        app.buttons["revive"].tap()
        XCTAssertTrue(app.buttons["pay"].waitForExistence(timeout: 30))
        app.buttons["pay"].tap()
        XCTAssertTrue(app.buttons["press"].waitForExistence(timeout: 30))
    }
}

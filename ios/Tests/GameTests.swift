import XCTest
@testable import DontLetItDie

@MainActor
final class GameTests: XCTestCase {
    func testReadsTheServersAnswer() throws {
        let json = #"{"state":{"now":1000,"n":1,"name":"Kevin","born":0,"died":null,"stage":0,"window":60000,"deadline":31000,"saves":1,"revived":0,"players":1,"last":{"country":"NO","at":900,"left":5},"revive":null,"feed":[{"id":1,"country":"NO","at":900,"left":5,"kind":"press"}]},"me":{"nextPress":5,"canPress":false,"dutyUntil":null,"dutyDone":false,"saves":1,"best":"legend","streak":1,"credits":0,"names":[]},"left":5,"rank":"legend"}"#
        let r = try JSONDecoder().decode(Reply.self, from: Data(json.utf8))
        XCTAssertEqual(r.rank, .legend)
        XCTAssertEqual(r.state.left(at: 1000), 30_000)
        XCTAssertEqual(r.state.mood(at: 1000), .worried)
        XCTAssertEqual(r.state.mood(at: 0), .happy)
        XCTAssertEqual(r.state.mood(at: 25_000), .sick)
    }

    func testCountdown() {
        XCTAssertEqual(Say.countdown(51_200), "52")
        XCTAssertEqual(Say.countdown(60_000), "1:00")
        XCTAssertEqual(Say.countdown(754_000), "12:34")
        XCTAssertEqual(Say.countdown(18_728_000), "5:12:08")
        XCTAssertEqual(Say.countdown(0), "0")
    }

    func testPressUsesTheDayAndGivesARank() async {
        let g = Game(api: DemoAPI(scene: "sick"))
        await g.refresh()
        await g.press()
        XCTAssertEqual(g.result?.rank, .coldblood)
        XCTAssertEqual(g.me?.canPress, false)
        XCTAssertGreaterThan(g.world!.left(at: g.now), 55_000)
    }

    func testRefusalKeepsTheWorldAndExplains() async {
        let g = Game(api: DemoAPI(scene: "alive"))
        await g.refresh()
        let r = await g.run { throw Refusal(status: 429, code: "used") }
        XCTAssertNil(r)
        XCTAssertNotNil(g.notice)
        XCTAssertNotNil(g.world)
        XCTAssertFalse(g.offline)
    }

    func testUnknownCountryIsNotNamed() {
        XCTAssertNil(Say.country("XX"))
        XCTAssertNotNil(Say.country("NO"))
    }
}

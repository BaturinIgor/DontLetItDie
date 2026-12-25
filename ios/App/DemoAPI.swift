import Foundation

/// A small pretend world for screenshots and tests. Only used with the -demo launch argument.
actor DemoAPI: WorldAPI {
    static let scene = UserDefaults.standard.string(forKey: "demo")
    private var world: World
    private var mine = Me(nextPress: 0, canPress: true, dutyUntil: nil, dutyDone: false, saves: 11, best: .coldblood, streak: 6, credits: 0, leaves: 23, voted: nil, cards: 4, place: .init(country: "NO", place: 5, saves: 1_861), names: [],
                          badges: ["coldblood", "night", "streak3", "witness", "first"].map { .init(key: $0, at: 0) },
                          shares: ["first": 1, "streak3": 0.41, "duty": 0.22, "witness": 0.37, "streak7": 0.12, "coldblood": 0.09, "three": 0.08, "week": 0.31, "night": 0.04, "needless": 0.18, "newborn": 0.002, "legend": 0.006, "streak30": 0.011, "necro": 0.0004, "lastone": 0.0021])
    private static var ms: Double { Date().timeIntervalSince1970 * 1000 }

    private let falls: Bool
    init(scene: String) {
        falls = scene == "fall"
        let now = Self.ms, day = 86_400_000.0
        var w = World(now: now, n: 47, name: "Kevin", born: now - 6 * day - 15_000_000, died: nil, stage: 1, window: 3_600_000, deadline: now + 2_592_000, saves: 41_208, revived: 0, players: 18_430, party: scene == "party",
                      last: .init(country: "BR", at: now - 8000, left: 9000), revive: nil,
                      feed: [.init(id: 4, country: "BR", at: now - 8000, left: 9000, kind: "press"), .init(id: 3, country: "JP", at: now - 40_000, left: 31_000, kind: "press")])
        switch scene {
        case "worried": w.window = 60_000; w.deadline = now + 27_000
        case "sick": w.window = 60_000; w.deadline = now + 11_500
        case "fall": w.window = 60_000; w.deadline = now + 6_000 // dies while we watch
        case "dead": w.died = now - 20_000; w.revive = .init(until: now + 580_000, product: "revive.1", held: false)
        case "small": w.window = 19_800_000; w.deadline = now + 18_600_000; w.stage = 0; w.born = now - 9_000_000; w.players = 3
        case "week": w.stage = 2; w.born = now - 8 * day
        case "month": w.stage = 3; w.born = now - 34 * day
        case "hundred": w.stage = 4; w.born = now - 101 * day
        case "bow", "shades", "pirate", "astro", "gold", "tophat", "cowboy", "chef":
            w.outfit = .init(key: scene, country: scene.count > 5 ? "JP" : nil, until: scene.count > 5 ? now + 40_000_000 : nil)
        case "used": mine.canPress = false; mine.nextPress = now + 70_000_000
        case "duty": mine.dutyUntil = now + 590_000
        default: break
        }
        w.total = 7312; w.goal = 10_000
        w.danger = scene == "danger"
        if scene != "nopoll" { w.poll = .init(id: 9, kind: "danger", options: ["yes", "no"], counts: ["yes": 8123, "no": 7940], until: now + 31_000_000, result: nil) }
        w.pool = ["outfit": 412, "name": 388]
        w.golden = scene == "golden" ? .init(found: now - 3_000_000, country: "JP") : .init(found: nil, country: nil)
        w.countries = [("BR", 9_412), ("US", 9_377), ("JP", 5_120), ("DE", 2_204), ("NO", 1_861)].map { .init(country: $0.0, saves: $0.1) }
        world = w
    }

    private func reply(left: Double? = nil, rank: Rank? = nil, revived: Bool? = nil) -> Reply {
        world.now = Self.ms
        if falls, world.died == nil, world.now >= world.deadline { world.died = world.deadline; world.revive = .init(until: world.deadline + 600_000, product: "revive.1", held: false) }
        return Reply(state: world, me: mine, left: left, rank: rank, revived: revived)
    }
    func me() async throws -> Reply { reply() }
    func press(n: Int) async throws -> Reply {
        let now = Self.ms, left = world.deadline - now
        world.deadline = now + world.window
        mine.canPress = false; mine.nextPress = now + 72_000_000; mine.saves += 1
        if !mine.badges.contains(where: { $0.key == "legend" }), left < 13_000 { mine.badges.insert(.init(key: "legend", at: now), at: 0) }
        world.last = .init(country: "NO", at: now, left: left)
        return reply(left: left, rank: left > 45_000 ? .overprotective : left > 12_000 ? .calm : .coldblood)
    }
    func hold() async throws -> Reply { reply() }
    func egg(_ key: String) async throws -> Reply { mine.badges.insert(.init(key: key, at: 0), at: 0); return reply() }
    func revive(jws: String?) async throws -> Reply {
        world.died = nil; world.revive = nil; world.revived += 1; world.deadline = Self.ms + world.window
        return reply(revived: true)
    }
    func name(_ name: String, jws: String?) async throws -> Reply { mine.names = [.init(name: name, status: "pending")]; return reply() }
    func dress(_ key: String, jws: String?) async throws -> Reply { world.outfit = .init(key: key, country: "NO", until: Self.ms + 86_400_000); return reply() }
    func leaves(jws: String) async throws -> Reply { mine.leaves += 20; return reply() }
    func back(_ kind: String, leaves: Int) async throws -> Reply { mine.leaves -= leaves; world.pool[kind, default: 0] += leaves; return reply() }
    func cards() async throws -> [Card] {
        let now = Self.ms, h = 3_600_000.0
        return [.init(n: 47, name: "Kevin", no: 214, edition: 9_120, saves: 6, golden: 1, last: false, gone: false, born: now - 148 * h, died: nil),
                .init(n: 46, name: "Brenda", no: 3_051, edition: 3_120, saves: 2, golden: 0, last: true, gone: true, born: now - 210 * h, died: now - 155 * h),
                .init(n: 44, name: "Dumpling", no: 88, edition: 11_402, saves: 14, golden: 0, last: false, gone: true, born: now - 1020 * h, died: now - 212 * h),
                .init(n: 43, name: "Greg", no: 9, edition: 61, saves: 1, golden: 0, last: false, gone: true, born: now - 1025 * h, died: now - 1021 * h)]
    }
    func vote(_ poll: Int, _ choice: String) async throws -> Reply { world.poll?.counts[choice, default: 0] += 1; mine.voted = choice; return reply() }
    func push(token: String, sandbox: Bool) async throws {}
    func graves() async throws -> [Grave] {
        let now = Self.ms, h = 3_600_000.0
        return [.init(n: 46, name: "Brenda", born: now - 210 * h, died: now - 155 * h, saves: 9120, revived: 0, country: "NO", top: "BR", first: "IT", people: 3_120, flowers: 1204, candles: 31, lit: "BR"),
                .init(n: 45, name: "Mr. Soup", born: now - 211 * h - 60_000, died: now - 211 * h, saves: 0, revived: 0, country: nil),
                .init(n: 44, name: "Dumpling", born: now - 670 * h, died: now - 212 * h, saves: 80_311, revived: 2, country: "JP", top: "JP", first: "CA", people: 11_402, flowers: 18_930, candles: 212, lit: "JP"),
                .init(n: 43, name: "Greg", born: now - 675 * h, died: now - 671 * h, saves: 214, revived: 1, country: "DE", top: "US", first: "US", people: 61, flowers: 3)]
    }
    private var laid: [Int: Int] = [46: 1204, 44: 18_930, 43: 3]
    private var lit: [Int: Int] = [46: 31, 44: 212]
    func candle(_ n: Int, jws: String) async throws -> Reply { lit[n, default: 0] += 1; var r = reply(); r.candles = lit[n]; return r }
    func flower(_ n: Int) async throws -> Int { laid[n, default: 0] += 1; return laid[n] ?? 1 }
    func forgetMe() async throws {}
    func drain() async throws -> Reply { world.deadline = Self.ms + 8000; return reply() }
}

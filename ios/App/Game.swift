import Observation
import SwiftUI
import WidgetKit

@MainActor @Observable
final class Game {
    private(set) var world: World?
    private(set) var me: Me?
    private(set) var offline = false
    private(set) var busy = false
    /// Set right after the player's own press: how late it was and what that makes them.
    var result: (left: Double, rank: Rank)?
    /// The last press was the golden one.
    private(set) var golden = false
    var notice: String?
    private(set) var pressed = 0
    /// Badges earned but not shown yet.
    private(set) var news: [Badge] = []
    @ObservationIgnored let api: WorldAPI
    @ObservationIgnored private var shift = 0.0
    @ObservationIgnored private var synced = false
    @ObservationIgnored private var loop: Task<Void, Never>?

    init(api: WorldAPI? = nil) {
        self.api = api ?? DemoAPI.scene.map { DemoAPI(scene: $0) } ?? LiveAPI()
    }

    /// The server's clock, so that a wrong clock on the phone changes nothing.
    var now: Double { Date().timeIntervalSince1970 * 1000 + shift }
    /// The live page, with this person's code: a friend who presses through it counts as called by them.
    var link: URL { me?.ref.flatMap { URL(string: "\(Server.base.absoluteString)/?r=\($0)") } ?? Server.base }

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            await self?.refresh()
            var turn = 0
            while !Task.isCancelled {
                guard let self else { return }
                // Look often while the world is visible, faster when something is about to happen.
                let left = self.world?.left(at: self.now) ?? 0
                // With a long timer little happens, so ask less often: every request counts towards the server's limit.
                let calm = min(20, max(4, (self.world?.window ?? 0) / 60_000))
                try? await Task.sleep(for: .seconds(self.offline ? 5 : self.world?.isDead == true ? (self.world?.revive?.pool == true ? 4 : 15) : left < 10_000 ? 1.5 : left < 60_000 ? 4 : calm))
                if Task.isCancelled { return }
                turn += 1
                if turn % 12 == 0 || self.me == nil || self.offline { await self.refresh() } else { await self.look() }
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
        if DemoAPI.scene == nil { WidgetCenter.shared.reloadAllTimelines() }
    }

    func refresh() async { await run { try await self.api.me() } }

    private func look() async {
        if DemoAPI.scene != nil { return await refresh() }
        do { take(try await Server.world()); offline = false } catch { if !Task.isCancelled { offline = true } }
    }

    private func take(_ w: World) {
        // Every answer is a little late (the network, the server's cache), and by a different amount each time. Taking each one
        // as the truth made the clock, and the battery with it, twitch at every poll. The least late answer is the closest,
        // so the clock only ever moves forward to it; a jump of half a minute means the phone's own clock was changed.
        let seen = w.now - Date().timeIntervalSince1970 * 1000
        shift = synced && abs(seen - shift) < 30_000 ? max(shift, seen) : seen
        synced = true
        if let old = world, old.n != w.n { result = nil }
        let died = w.isDead && world?.isDead == false
        world = w
        if died { Sound.play(.death); Track.log("death_seen", ["creature": w.n]); Task { await refresh() } } // tells the server that the player saw it
    }

    private func take(_ m: Me) {
        me = m
        let keys = m.badges.map(\.key), store = UserDefaults.standard
        // On a new phone the old badges are not news.
        guard DemoAPI.scene != nil ? demoSeen != nil : store.array(forKey: "seenBadges") != nil else { return remember(keys) }
        let seen = Set(DemoAPI.scene != nil ? demoSeen ?? [] : store.stringArray(forKey: "seenBadges") ?? [])
        let fresh = keys.reversed().filter { !seen.contains($0) }.compactMap(Badge.init)
        if !fresh.isEmpty { news += fresh; remember(keys); for b in fresh { Track.log("badge_new", ["badge": b.rawValue]) } }
    }
    @ObservationIgnored private var demoSeen: [String]?
    private func remember(_ keys: [String]) {
        if DemoAPI.scene != nil { demoSeen = keys } else { UserDefaults.standard.set(keys, forKey: "seenBadges") }
    }
    func newsShown() { if !news.isEmpty { news.removeFirst() } }

    @discardableResult
    func run(_ call: () async throws -> Reply) async -> Reply? {
        do {
            let r = try await call()
            take(r.state); take(r.me); offline = false
            return r
        } catch let e as Refusal where e.status != 0 && e.status < 500 {
            offline = false
            notice = Self.text(for: e.code)
        } catch {
            if !Task.isCancelled { offline = true }
        }
        return nil
    }

    private static func text(for code: String) -> String? {
        switch code {
        case "used": String(localized: "You have already used your press today.")
        case "dead", "changed": String(localized: "Too late. It is already gone.")
        case "held": String(localized: "Someone is paying for it right now. Give them a minute.")
        case "alive": String(localized: "It is alive again. Someone was faster.")
        case "once": String(localized: "You had your chance to pay this time.")
        case "voted": String(localized: "You have already voted.")
        case "closed": String(localized: "This vote is over.")
        case "press first": String(localized: "Press the button once, then you can vote.")
        case "leaves": String(localized: "Not enough leaves yet.")
        case "name": String(localized: "Use 2 to 12 letters.")
        case "payment": String(localized: "The App Store has not confirmed the purchase. If you were charged, it will arrive by itself.")
        default: String(localized: "That did not work. Try again.")
        }
    }

    func found(_ egg: Badge) {
        guard let me, !me.badges.contains(where: { $0.key == egg.rawValue }) else { return }
        Task { await run { try await self.api.egg(egg.rawValue) } }
    }

    func press() async {
        guard let world, !busy else { return }
        busy = true
        defer { busy = false }
        if let r = await run({ try await self.api.press(n: world.n) }), let left = r.left, let rank = r.rank {
            result = (left, rank)
            golden = r.golden == true
            pressed += 1
            Sound.play(.saved)
            if let next = me?.nextPress { Watch.remind(at: next, name: world.name) }
            Track.log("press", ["rank": "\(rank)", "creature": world.n, "golden": golden ? 1 : 0, "streak": me?.streak ?? 0])
            if !UserDefaults.standard.bool(forKey: "pressedOnce") { UserDefaults.standard.set(true, forKey: "pressedOnce"); Track.log("first_press") }
        } else if !offline { await refresh() }
    }
}

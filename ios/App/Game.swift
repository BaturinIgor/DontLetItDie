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
    var notice: String?
    private(set) var pressed = 0
    @ObservationIgnored let api: WorldAPI
    @ObservationIgnored private var shift = 0.0
    @ObservationIgnored private var loop: Task<Void, Never>?

    init(api: WorldAPI? = nil) {
        self.api = api ?? DemoAPI.scene.map { DemoAPI(scene: $0) } ?? LiveAPI()
    }

    /// The server's clock, so that a wrong clock on the phone changes nothing.
    var now: Double { Date().timeIntervalSince1970 * 1000 + shift }

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            await self?.refresh()
            var turn = 0
            while !Task.isCancelled {
                guard let self else { return }
                // Look often while the world is visible, faster when something is about to happen.
                let left = self.world?.left(at: self.now) ?? 0
                try? await Task.sleep(for: .seconds(self.offline ? 5 : left < 10_000 ? 1.5 : 4))
                if Task.isCancelled { return }
                turn += 1
                if turn % 15 == 0 || self.me == nil || self.offline { await self.refresh() } else { await self.look() }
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
        shift = w.now - Date().timeIntervalSince1970 * 1000
        if let old = world, old.n != w.n { result = nil }
        world = w
    }

    @discardableResult
    func run(_ call: () async throws -> Reply) async -> Reply? {
        do {
            let r = try await call()
            take(r.state); me = r.me; offline = false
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
        case "name": String(localized: "Use 2 to 12 letters.")
        case "payment": String(localized: "The App Store has not confirmed the purchase. If you were charged, it will arrive by itself.")
        default: String(localized: "That did not work. Try again.")
        }
    }

    func press() async {
        guard let world, !busy else { return }
        busy = true
        defer { busy = false }
        if let r = await run({ try await self.api.press(n: world.n) }), let left = r.left, let rank = r.rank {
            result = (left, rank)
            pressed += 1
        } else if !offline { await refresh() }
    }
}

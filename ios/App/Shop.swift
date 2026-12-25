import Observation
import StoreKit

/// Consumables only. A purchase is finished after the server has recorded it, so a lost connection never loses money.
@MainActor @Observable
final class Shop {
    static let prefix = "com.baturin.dontletitdie."
    static let ids = ["revive.1", "revive.2", "name.1", "outfit.1", "leaves.20", "candle.1"].map { prefix + $0 }
    private(set) var products: [String: Product] = [:]
    private(set) var buying = false
    /// The grave that just got a candle and how many burn there now.
    private(set) var lit: (n: Int, count: Int)?
    @ObservationIgnored private let game: Game
    @ObservationIgnored private var updates: Task<Void, Never>?

    init(game: Game) {
        self.game = game
        guard DemoAPI.scene == nil else { return }
        updates = Task { [weak self] in
            for await t in Transaction.unfinished { await self?.deliver(t) }
            for await t in Transaction.updates { await self?.deliver(t) }
        }
    }

    /// The price from the App Store. The demo shows the planned US prices.
    func price(_ id: String) -> String? {
        if DemoAPI.scene != nil { return ["revive.1": "$0.99", "revive.2": "$1.99", "name.1": "$2.99", "outfit.1": "$1.99", "leaves.20": "$1.99", "candle.1": "$0.99"][id] }
        return products[Self.prefix + id]?.displayPrice
    }

    func load() async {
        guard products.count < Self.ids.count, let list = try? await Product.products(for: Self.ids) else { return }
        products = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
    }

    @discardableResult
    private func deliver(_ result: VerificationResult<Transaction>) async -> Bool {
        guard case .verified(let t) = result else { return false }
        if t.revocationDate != nil { await t.finish(); return false }
        let jws = result.jwsRepresentation
        let r: Reply?
        if t.productID == Self.prefix + "name.1" {
            // Without the chosen name (a reinstall, another phone) the server keeps the purchase for later.
            let name = UserDefaults.standard.string(forKey: "wantedName")
            r = await game.run { try await self.game.api.name(name ?? "", jws: jws) }
            if r != nil { UserDefaults.standard.removeObject(forKey: "wantedName") }
            if r != nil, name == nil { game.notice = String(localized: "Your paid name is waiting. Choose it again, it will not cost anything.") }
        } else if t.productID == Self.prefix + "leaves.20" {
            r = await game.run { try await self.game.api.leaves(jws: jws) }
        } else if t.productID == Self.prefix + "candle.1" {
            // Without the chosen grave (a reinstall, another phone) the server puts the candle on the newest one.
            let n = UserDefaults.standard.integer(forKey: "wantedGrave")
            r = await game.run { try await self.game.api.candle(n, jws: jws) }
            if let c = r?.candles { lit = (n, c) }
        } else if t.productID == Self.prefix + "outfit.1" {
            let key = UserDefaults.standard.string(forKey: "wantedOutfit")
            r = await game.run { try await self.game.api.dress(key ?? "", jws: jws) }
            if r != nil { UserDefaults.standard.removeObject(forKey: "wantedOutfit") }
            if r != nil, key == nil { game.notice = String(localized: "Your paid outfit is waiting. Choose it again, it will not cost anything.") }
        } else {
            r = await game.run { try await self.game.api.revive(jws: jws) }
            if r?.joined == true { game.notice = Self.joined(r) }
            else if r?.revived == false { game.notice = String(localized: "Someone was faster. Your life is saved for the next time it dies.") }
        }
        guard r != nil else { return false }
        await t.finish()
        return true
    }

    private func buy(_ id: String) async -> Bool {
        await load()
        Track.log("purchase_start", ["product": id])
        guard let product = products[Self.prefix + id] else { game.notice = String(localized: "The App Store is not answering. Try again in a moment."); return false }
        do {
            switch try await product.purchase() {
            case .success(let t):
                let done = await deliver(t)
                if done { Track.log("purchase_done", ["product": id]) }
                return done
            case .pending: game.notice = String(localized: "Waiting for approval. We will finish it as soon as it is confirmed."); return false
            default: return false
            }
        } catch { game.notice = String(localized: "The purchase did not go through. You were not charged."); return false }
    }

    private static func joined(_ r: Reply?) -> String {
        String(localized: "You are in. \(r?.state.revive?.missing ?? 0) more needed. If the world falls short, you keep your life.")
    }

    func revive() async -> Bool {
        guard !buying else { return false }
        buying = true
        defer { buying = false }
        if DemoAPI.scene != nil || (game.me?.credits ?? 0) > 0 {
            let r = await game.run { try await self.game.api.revive(jws: nil) }
            if r?.joined == true { game.notice = Self.joined(r) }
            return r?.revived == true || r?.joined == true
        }
        // Reserve first, so that two people don't pay for the same life.
        guard let r = await game.run({ try await self.game.api.hold() }), let id = r.state.revive?.product else { return false }
        return await buy(id)
    }

    func leaves() async -> Bool {
        guard !buying else { return false }
        buying = true
        defer { buying = false }
        if DemoAPI.scene != nil { return await game.run { try await self.game.api.leaves(jws: "") } != nil }
        return await buy("leaves.20")
    }

    func candle(_ n: Int) async -> Bool {
        guard !buying else { return false }
        buying = true
        defer { buying = false }
        if DemoAPI.scene != nil {
            guard let r = await game.run({ try await self.game.api.candle(n, jws: "") }) else { return false }
            lit = (n, r.candles ?? 1)
            return true
        }
        UserDefaults.standard.set(n, forKey: "wantedGrave")
        return await buy("candle.1")
    }

    func dress(_ o: Outfit) async -> Bool {
        guard !buying else { return false }
        buying = true
        defer { buying = false }
        if DemoAPI.scene != nil || (game.me?.owedOutfit ?? 0) > 0 { return await game.run { try await self.game.api.dress(o.rawValue, jws: nil) } != nil }
        UserDefaults.standard.set(o.rawValue, forKey: "wantedOutfit")
        return await buy("outfit.1")
    }

    /// `paid`: a rejected name is replaced free of charge.
    func name(_ name: String, paid: Bool) async -> Bool {
        guard !buying else { return false }
        buying = true
        defer { buying = false }
        if paid || DemoAPI.scene != nil || (game.me?.owedName ?? 0) > 0 { return await game.run { try await self.game.api.name(name, jws: nil) } != nil }
        UserDefaults.standard.set(name, forKey: "wantedName")
        return await buy("name.1")
    }
}

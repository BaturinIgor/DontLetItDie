import Foundation
import Security

enum Rank: String, Codable, CaseIterable {
    case overprotective, responsible, calm, coldblood, legend

    var title: String {
        switch self {
        case .overprotective: String(localized: "Overprotective")
        case .responsible: String(localized: "Responsible")
        case .calm: String(localized: "Calm")
        case .coldblood: String(localized: "Cold blood")
        case .legend: String(localized: "Legend")
        }
    }
}

struct Me: Codable, Equatable {
    struct Got: Codable, Equatable { var key: String; var at: Double }
    struct Place: Codable, Equatable { var country: String; var place: Int; var saves: Int }
    struct Named: Codable, Equatable { var name: String; var status: String }
    var nextPress: Double
    var canPress: Bool
    var dutyUntil: Double?
    var dutyDone: Bool
    var saves: Int
    var best: Rank?
    var streak: Int
    /// How many times this person has pressed for the creature that is alive now.
    var here: Int? = nil
    var credits: Int
    /// The code in this person's own link, and how many friends pressed through it.
    var ref: String? = nil
    var friends: Int? = nil
    /// Paid for and not used yet: the choice was lost before the purchase arrived.
    var owedName: Int? = nil
    var owedOutfit: Int? = nil
    var leaves: Int
    var voted: String?
    var cards: Int = 0
    var place: Place?
    var names: [Named]
    var badges: [Got]
    var shares: [String: Double]
}

struct Reply: Codable {
    var state: World
    var me: Me
    var left: Double?
    var rank: Rank?
    var revived: Bool?
    /// The person's life went into the world's collection for a revival, which is not complete yet.
    var joined: Bool?
    var flowers: Int?
    var candles: Int?
    var golden: Bool?
}

struct Refusal: Error, Equatable { var status: Int; var code: String }

protocol WorldAPI {
    func me() async throws -> Reply
    func press(n: Int) async throws -> Reply
    func hold() async throws -> Reply
    func egg(_ key: String) async throws -> Reply
    func revive(jws: String?) async throws -> Reply
    func name(_ name: String, jws: String?) async throws -> Reply
    func dress(_ key: String, jws: String?) async throws -> Reply
    func leaves(jws: String) async throws -> Reply
    func back(_ kind: String, leaves: Int) async throws -> Reply
    func cards() async throws -> [Card]
    func vote(_ poll: Int, _ choice: String) async throws -> Reply
    func push(token: String, sandbox: Bool) async throws
    func graves() async throws -> [Grave]
    /// Leaves today's flower on a grave and says how many lie there now.
    func flower(_ n: Int) async throws -> Int
    /// Lights a paid candle on a grave and says how many burn there now.
    func candle(_ n: Int, jws: String) async throws -> Reply
    func forgetMe() async throws
    /// Test world only: empties the battery, so that a death can be seen without waiting.
    func drain() async throws -> Reply
}

/// The real server. The account is a random key in the Keychain: no name, no email.
actor LiveAPI: WorldAPI {
    private var token = Keychain.read()
    private var joining: Task<String, Error>?

    private struct Joined: Codable { var token: String }
    private struct Failure: Codable { var error: String }
    private struct Empty: Codable {}
    private struct Album: Codable { var cards: [Card] }
    private struct Yard: Codable { var graves: [Grave] }

    private func account() async throws -> String {
        if let token { return token }
        if let joining { return try await joining.value }
        let task = Task { () throws -> String in
            let j: Joined = try await self.send("POST", "v1/join", nil, token: nil)
            return j.token
        }
        joining = task
        defer { joining = nil }
        let t = try await task.value
        Keychain.write(t)
        token = t
        return t
    }

    private func send<T: Decodable>(_ method: String, _ path: String, _ body: [String: Any]?, token: String?) async throws -> T {
        var r = URLRequest(url: Server.base.appending(path: path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        r.httpMethod = method
        if Server.test { r.setValue("test", forHTTPHeaderField: "X-World") }
        if let token { r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body { r.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: r)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Refusal(status: status, code: (try? JSONDecoder().decode(Failure.self, from: data))?.error ?? "") }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func call<T: Decodable>(_ method: String, _ path: String, _ body: [String: Any]? = nil) async throws -> T {
        do { return try await send(method, path, body, token: account()) } catch let e as Refusal where e.status == 401 {
            // The server no longer knows this account: start a new one, once.
            token = nil
            return try await send(method, path, body, token: account())
        }
    }

    func me() async throws -> Reply { try await call("GET", "v1/me") }
    func press(n: Int) async throws -> Reply { try await call("POST", "v1/press", ["n": n, "tz": TimeZone.current.secondsFromGMT() / 60]) }
    func egg(_ key: String) async throws -> Reply { try await call("POST", "v1/egg", ["key": key]) }
    func hold() async throws -> Reply { try await call("POST", "v1/revive/hold") }
    func revive(jws: String?) async throws -> Reply { try await call("POST", "v1/revive", jws.map { ["jws": $0] } ?? [:]) }
    func name(_ name: String, jws: String?) async throws -> Reply { try await call("POST", "v1/name", ["name": name].merging(jws.map { ["jws": $0] } ?? [:]) { a, _ in a }) }
    func dress(_ key: String, jws: String?) async throws -> Reply { try await call("POST", "v1/outfit", ["key": key].merging(jws.map { ["jws": $0] } ?? [:]) { a, _ in a }) }
    func leaves(jws: String) async throws -> Reply { try await call("POST", "v1/leaves", ["jws": jws]) }
    func back(_ kind: String, leaves: Int) async throws -> Reply { try await call("POST", "v1/poll", ["kind": kind, "leaves": leaves]) }
    func cards() async throws -> [Card] { let a: Album = try await call("GET", "v1/cards"); return a.cards }
    func vote(_ poll: Int, _ choice: String) async throws -> Reply { try await call("POST", "v1/vote", ["poll": poll, "choice": choice]) }
    func push(token: String, sandbox: Bool) async throws {
        let _: Reply = try await call("POST", "v1/push", ["token": token, "sandbox": sandbox, "tz": TimeZone.current.secondsFromGMT() / 60])
    }
    func flower(_ n: Int) async throws -> Int { let r: Reply = try await call("POST", "v1/flower", ["n": n]); return r.flowers ?? 0 }
    func candle(_ n: Int, jws: String) async throws -> Reply { try await call("POST", "v1/candle", ["n": n, "jws": jws]) }
    func graves() async throws -> [Grave] { let y: Yard = try await send("GET", "v1/graves", nil, token: nil); return y.graves }
    func drain() async throws -> Reply { try await call("POST", "v1/test/drain") }
    func forgetMe() async throws {
        let _: Empty = try await call("DELETE", "v1/me")
        token = nil
        Keychain.delete()
    }
}

enum Keychain {
    private static let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "world", kSecAttrAccount as String: "account"]

    static func read() -> String? {
        var out: CFTypeRef?
        let q = query.merging([kSecReturnData as String: true]) { a, _ in a }
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func write(_ s: String) {
        delete()
        let q = query.merging([kSecValueData as String: Data(s.utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]) { a, _ in a }
        SecItemAdd(q as CFDictionary, nil)
    }
    static func delete() { SecItemDelete(query as CFDictionary) }
}

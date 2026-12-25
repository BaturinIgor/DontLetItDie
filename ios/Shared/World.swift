import Foundation

/// What the server says about the one creature. Times are milliseconds since 1970 on the server's clock.
struct World: Codable, Equatable {
    struct Last: Codable, Equatable { var country: String?; var at: Double; var left: Double? }
    /// `need` is how many people it takes to bring this one back (more than one: the world collects), `have` how many are in.
    struct Revive: Codable, Equatable { var until: Double; var product: String; var held: Bool; var need: Int? = nil; var have: Int? = nil
        var pool: Bool { (need ?? 1) > 1 }
        var missing: Int { max(0, (need ?? 1) - (have ?? 0)) } }
    struct Worn: Codable, Equatable { var key: String; var country: String?; var until: Double? }
    struct Poll: Codable, Equatable { var id: Int; var kind: String; var options: [String]; var counts: [String: Int]; var until: Double; var result: String? }
    struct Golden: Codable, Equatable { var found: Double?; var country: String? }
    struct Score: Codable, Equatable { var country: String; var saves: Int }
    struct Press: Codable, Equatable, Identifiable { var id: Int; var country: String?; var at: Double; var left: Double; var kind: String }

    var now: Double
    var n: Int
    var name: String
    var born: Double
    var died: Double?
    var stage: Int
    var window: Double
    var deadline: Double
    var saves: Int
    var revived: Int
    var players: Int
    var party: Bool
    var outfit: Worn?
    /// For an hour the timer is half as long and leaves are doubled.
    var danger: Bool = false
    /// How many people have pressed for this creature, and when today's minute of danger comes, if it is still ahead.
    var keepers: Int? = nil
    var dangerAt: Double? = nil
    /// The minute of danger: once a day the battery fails and a minute is left.
    var panic: Bool? = nil
    var poll: Poll?
    /// Leaves given to each question. The richest one is asked next.
    var pool: [String: Int] = [:]
    var golden: Golden?
    /// Who saves this creature most. The first five.
    var countries: [Score] = []
    /// Presses of the whole world, ever, and how many unlock the next outfit.
    var total: Int = 0
    var goal: Int?
    /// When the last bought outfit in the queue ends.
    var wardrobeFree: Double?
    var last: Last?
    var revive: Revive?
    var feed: [Press]

    var isDead: Bool { died != nil }
    func left(at time: Double) -> Double { isDead ? 0 : max(0, deadline - time) }
    func mood(at time: Double) -> Mood { isDead ? .dead : panic == true ? .sick : Mood(fraction: charge(at: time)) }
    /// How full the battery is drawn, 0...1. In the minute of danger it has failed: whatever is left of that minute sits in the red.
    func charge(at time: Double) -> Double {
        let f = min(1, max(0, left(at: time) / max(1, window)))
        return isDead ? 0 : panic == true ? f * 0.18 : f
    }
    func age(at time: Double) -> Double { (died ?? time) - born }
}

enum Outfit: String, CaseIterable, Identifiable {
    case bow, shades, pirate, astro, gold
    case tophat, cowboy, chef
    var id: String { rawValue }
    /// Nil for the ones that people buy.
    var needs: Int? {
        switch self {
        case .bow: 100
        case .shades: 1_000
        case .pirate: 10_000
        case .astro: 100_000
        case .gold: 1_000_000
        default: nil
        }
    }
    var title: String {
        switch self {
        case .bow: String(localized: "Bow tie")
        case .shades: String(localized: "Sunglasses")
        case .pirate: String(localized: "Pirate hat")
        case .astro: String(localized: "Space helmet")
        case .gold: String(localized: "Solid gold")
        case .tophat: String(localized: "Top hat")
        case .cowboy: String(localized: "Cowboy hat")
        case .chef: String(localized: "Chef's hat")
        }
    }
}

enum Mood: Int, Comparable {
    case happy, worried, sick, dead
    static func < (a: Mood, b: Mood) -> Bool { a.rawValue < b.rawValue }

    init(fraction f: Double) { self = f > 0.5 ? .happy : f > 0.2 ? .worried : .sick }
}

struct Grave: Codable, Identifiable, Equatable {
    var n: Int; var name: String; var born: Double; var died: Double; var saves: Int; var revived: Int; var country: String?
    /// The country that saved it most.
    var top: String?
    /// Where the first press came from, and how many different people pressed.
    var first: String?
    var people: Int = 0
    /// Flowers left on the grave by everyone, one a person a day.
    var flowers: Int? = nil
    /// Paid candles burning on the grave, and the country that lit the latest one.
    var candles: Int? = nil
    var lit: String? = nil
    var id: Int { n }
}

/// What a player keeps of a creature. Everyone who saved it has one, numbered in the order of their first press.
struct Card: Codable, Identifiable, Equatable {
    var n: Int; var name: String; var no: Int; var edition: Int; var saves: Int; var golden: Int; var last: Bool; var gone: Bool; var born: Double; var died: Double?
    var id: Int { n }
}

enum Server {
    static let host = Bundle.main.object(forInfoDictionaryKey: "WorldHost") as? String ?? ""
    static let base = URL(string: "https://\(host)")!
    /// Builds whose purchases go through Apple's sandbox (development, TestFlight, App Review) play in a separate
    /// test world, so free purchases never reach the real Kevin.
    static let test: Bool = {
        #if DEBUG
        true
        #else
        Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }()

    static func world() async throws -> World {
        var r = URLRequest(url: base.appending(path: "v1/state"), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        r.httpMethod = "GET"
        if test { r.setValue("test", forHTTPHeaderField: "X-World") }
        let (data, response) = try await URLSession.shared.data(for: r)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(World.self, from: data)
    }
}

enum Say {
    /// "52", "12:34" or "5:12:08".
    static func countdown(_ ms: Double) -> String {
        let s = Int((ms / 1000).rounded(.up))
        if s < 60 { return "\(s)" }
        if s < 3600 { return String(format: "%d:%02d", s / 60, s % 60) }
        return String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }

    /// The two largest units: "6 days, 4 hours".
    static func span(_ ms: Double) -> String {
        let f = DateComponentsFormatter()
        f.unitsStyle = .full
        f.maximumUnitCount = 2
        // Two neighbouring units only: "34 days, 3 seconds" reads like a mistake.
        f.allowedUnits = ms >= 86_400_000 ? [.day, .hour] : ms >= 3_600_000 ? [.hour, .minute] : [.minute, .second]
        return f.string(from: max(0, ms / 1000)) ?? ""
    }

    static func country(_ code: String?) -> String? {
        guard let code, code.count == 2, code != "XX", code != "T1" else { return nil }
        return Locale.current.localizedString(forRegionCode: code)
    }

    /// The flag of a country, from its two letters.
    static func flag(_ code: String) -> String {
        guard code.count == 2, code != "XX", code != "T1" else { return "" }
        return String(String.UnicodeScalarView(code.uppercased().unicodeScalars.compactMap { UnicodeScalar(127_397 + $0.value) }))
    }

    static func someone(_ code: String?) -> String {
        if let c = country(code) { return String(localized: "someone in \(c)") }
        return String(localized: "someone, somewhere")
    }
}

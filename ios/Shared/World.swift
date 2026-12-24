import Foundation

/// What the server says about the one creature. Times are milliseconds since 1970 on the server's clock.
struct World: Codable, Equatable {
    struct Last: Codable, Equatable { var country: String?; var at: Double; var left: Double? }
    struct Revive: Codable, Equatable { var until: Double; var product: String; var held: Bool }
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
    var last: Last?
    var revive: Revive?
    var feed: [Press]

    var isDead: Bool { died != nil }
    func left(at time: Double) -> Double { isDead ? 0 : max(0, deadline - time) }
    func mood(at time: Double) -> Mood { isDead ? .dead : Mood(fraction: left(at: time) / max(1, window)) }
    func age(at time: Double) -> Double { (died ?? time) - born }
}

enum Mood: Int, Comparable {
    case happy, worried, sick, dead
    static func < (a: Mood, b: Mood) -> Bool { a.rawValue < b.rawValue }

    init(fraction f: Double) { self = f > 0.5 ? .happy : f > 0.2 ? .worried : .sick }
}

struct Grave: Codable, Identifiable, Equatable {
    var n: Int; var name: String; var born: Double; var died: Double; var saves: Int; var revived: Int; var country: String?
    var id: Int { n }
}

enum Server {
    static let host = Bundle.main.object(forInfoDictionaryKey: "WorldHost") as? String ?? ""
    static let base = URL(string: "https://\(host)")!

    static func world() async throws -> World {
        var r = URLRequest(url: base.appending(path: "v1/state"), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        r.httpMethod = "GET"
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
        f.allowedUnits = [.day, .hour, .minute, .second]
        return f.string(from: max(0, ms / 1000)) ?? ""
    }

    static func country(_ code: String?) -> String? {
        guard let code, code.count == 2, code != "XX", code != "T1" else { return nil }
        return Locale.current.localizedString(forRegionCode: code)
    }

    static func someone(_ code: String?) -> String {
        if let c = country(code) { return String(localized: "someone in \(c)") }
        return String(localized: "someone, somewhere")
    }
}

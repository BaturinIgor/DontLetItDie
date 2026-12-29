import SwiftUI

/// Something Kevin has on: cut out of a drawing of him wearing it, and hung on his face. Every measure is in units of the distance between the
/// two bags under his eyes, and counted from the point midway between them, so the same numbers fit every pose and film.
struct Wear: Equatable {
    var image: String
    var width: CGFloat
    /// Height over width of the picture.
    var ratio: CGFloat
    /// The point of the picture that is pinned, and where it is pinned.
    var anchor: UnitPoint
    var x: CGFloat
    var y: CGFloat
    /// What it moves with. The top of his head stretches away from his eyes when he yawns or droops, so a hat follows
    /// the crown; a bow tie stays on his body while the face above it yawns; the helmet sinks with a yawn.
    var rides = Rides.face
    enum Rides { case face, crown, body, helmet }
    /// The glass of the helmet: a pale tint that lies behind him, so that his face stays clear. In shares of the picture, around the pin.
    static let glass = Color(red: 0.80, green: 0.93, blue: 0.95).opacity(0.45)
    static let wall = (left: 0.484, right: 0.484, up: 0.472, down: 0.472)
    /// Slumped, he is seen a little from the side: the top of his head lies to the right of his eyes, and a hat goes with it.
    /// The helmet has to hold the whole turned head, so it moves less and grows.
    struct Lean { var dx: CGFloat = 0, dy: CGFloat = 0, fit: CGFloat = 1 }
    func lean(_ slumped: Bool) -> Lean {
        guard slumped else { return Lean() }
        switch rides {
        case .crown: return Lean(dx: 0.3, dy: -0.1)
        case .helmet: return Lean(dx: 0.14, dy: 0.02, fit: 1.13)
        case .face, .body: return Lean()
        }
    }

    static let tophat = Wear(image: "wear-tophat", width: 1.661, ratio: 0.871, anchor: UnitPoint(x: 0.5, y: 0.84), x: -0.484, y: -0.966, rides: .crown)
    static let monocle = Wear(image: "wear-monocle", width: 0.896, ratio: 1.382, anchor: UnitPoint(x: 0.42, y: 0.32), x: 0.404, y: -0.305)
    static let cowboy = Wear(image: "wear-cowboy", width: 2.991, ratio: 0.451, anchor: UnitPoint(x: 0.5, y: 0.8), x: -0.098, y: -0.8, rides: .crown)
    static let chef = Wear(image: "wear-chef", width: 2.404, ratio: 0.615, anchor: UnitPoint(x: 0.5, y: 0.93), x: -0.006, y: -0.815, rides: .crown)
    static let pirate = Wear(image: "wear-pirate", width: 2.706, ratio: 0.473, anchor: UnitPoint(x: 0.5, y: 0.85), x: -0.078, y: -0.726, rides: .crown)
    static let crown = Wear(image: "wear-crown", width: 1.886, ratio: 0.546, anchor: UnitPoint(x: 0.5, y: 0.92), x: -0.022, y: -0.745, rides: .crown)
    static let party = Wear(image: "wear-party", width: 0.898, ratio: 1.263, anchor: UnitPoint(x: 0.62, y: 0.9), x: -0.603, y: -0.96, rides: .crown)
    static let shades = Wear(image: "wear-shades", width: 2.063, ratio: 0.403, anchor: UnitPoint(x: 0.5, y: 0.5), x: -0.054, y: -0.247)
    static let bow = Wear(image: "wear-bow", width: 0.671, ratio: 0.583, anchor: UnitPoint(x: 0.5, y: 0.5), x: 0.008, y: 0.455, rides: .body)
    static let astro = Wear(image: "wear-astro", width: 2.235, ratio: 0.92, anchor: UnitPoint(x: 0.5, y: 0.49), x: -0.059, y: -0.521, rides: .helmet)

    /// A party hat beats what he chose, and a hundred days of life earn a crown when he chose nothing.
    static func worn(outfit: Outfit?, party: Bool, stage: Int) -> [Wear] {
        if party { return [.party] }
        switch outfit {
        case .bow: return [.bow]
        case .shades: return [.shades]
        case .pirate: return [.pirate]
        case .astro: return [.astro]
        case .tophat: return [.tophat, .monocle]
        case .cowboy: return [.cowboy]
        case .chef: return [.chef]
        case .gold: return []
        case nil: return stage >= 4 ? [.crown] : []
        }
    }
}

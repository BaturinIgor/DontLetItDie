import SwiftUI

/// Something Kevin has on: a cut-out picture hung on his face. Every measure is in units of the distance between the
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

    static let tophat = Wear(image: "wear-tophat", width: 1.724, ratio: 0.868, anchor: UnitPoint(x: 0.5, y: 0.86), x: -0.034, y: -0.977)
    static let monocle = Wear(image: "wear-monocle", width: 1.006, ratio: 1.123, anchor: UnitPoint(x: 0.36, y: 0.33), x: 0.494, y: -0.253)
    static let cowboy = Wear(image: "wear-cowboy", width: 2.471, ratio: 0.53, anchor: UnitPoint(x: 0.5, y: 0.8), x: 0, y: -0.989)
    static let chef = Wear(image: "wear-chef", width: 1.724, ratio: 0.932, anchor: UnitPoint(x: 0.5, y: 0.92), x: 0, y: -0.862)
    static let pirate = Wear(image: "wear-pirate", width: 2.299, ratio: 0.543, anchor: UnitPoint(x: 0.5, y: 0.85), x: 0, y: -0.948)
    static let crown = Wear(image: "wear-crown", width: 1.494, ratio: 0.726, anchor: UnitPoint(x: 0.5, y: 0.9), x: 0, y: -0.966)
    static let party = Wear(image: "wear-party", width: 0.977, ratio: 1.538, anchor: UnitPoint(x: 0.5, y: 0.95), x: -0.057, y: -0.92)
    static let shades = Wear(image: "wear-shades", width: 2.069, ratio: 0.517, anchor: UnitPoint(x: 0.5, y: 0.5), x: 0.046, y: -0.161)
    static let bow = Wear(image: "wear-bow", width: 0.718, ratio: 0.77, anchor: UnitPoint(x: 0.5, y: 0.5), x: 0, y: 0.287)
    static let astro = Wear(image: "wear-astro", width: 3.218, ratio: 0.819, anchor: UnitPoint(x: 0.5, y: 0.55), x: 0, y: -0.259)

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

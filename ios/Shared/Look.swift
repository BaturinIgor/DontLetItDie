import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

/// The whole screen shows how the creature feels.
struct Look {
    let sky, ink, card, floor, digit: Color

    static func of(_ mood: Mood) -> Look {
        switch mood {
        case .happy: Look(sky: Color(hex: 0xFFD02E), ink: ink, card: Color(hex: 0xFFF6D6), floor: Color(hex: 0xF2AD12), digit: Color(hex: 0xFFF0A8))
        case .worried: Look(sky: Color(hex: 0xFF9D5C), ink: ink, card: Color(hex: 0xFFE9D6), floor: Color(hex: 0xE8793A), digit: Color(hex: 0xFFC79C))
        case .sick: Look(sky: Color(hex: 0xC3BCCB), ink: ink, card: Color(hex: 0xEEEAF2), floor: Color(hex: 0xA49BB0), digit: Color(hex: 0xD3202F))
        case .dead: Look(sky: Color(hex: 0x1F1A22), ink: Color(hex: 0xF6EEF2), card: Color(hex: 0x342C39), floor: Color(hex: 0x120E14), digit: Color(hex: 0x2E2733))
        }
    }

    static let ink = Color(hex: 0x2B1206), paper = Color(hex: 0xFFF6D6), red = Color(hex: 0xE0263A), coral = Color(hex: 0xFF5A4E), wine = Color(hex: 0x2B0A10), empty = Color(hex: 0x5C1A24)
}

/// Kevin: one picture per mood on a 1024 × 1024 field, with the battery in his belly drawn live.
struct Creature: View {
    var mood: Mood
    var stage: Int
    var shadow = true
    var party = false
    var dizzy = false
    var outfit: Outfit?
    /// How full the battery is, 0...1. Without it the battery shows what the mood implies.
    var charge: Double?
    /// Eyes shut for a moment, and the look he has right after someone cared.
    var blink = false
    var saved = false
    /// A moving Kevin to show in place of the standing picture, cut out of its background, and whether it has its first frame.
    var film: AnyView?
    var filmReady = false
    /// Which clip that film is. It decides where the film lies over the picture and where its battery window is.
    var clip: Clip?

    /// The films of Kevin. Each was cut out of a 720-pixel square; `box` lays that square over the 1024 picture so that
    /// the Kevin in it stands exactly where the drawn one does.
    enum Clip: String {
        case fine = "kevin-fine", low = "kevin-low", saved = "kevin-saved", fall = "kevin-fall", critical = "kevin-critical", panic = "kevin-panic", yawn = "kevin-yawn", dead = "kevin-deadlook"
        var loops: Bool { self != .saved && self != .fall && self != .yawn }
        var box: (size: CGFloat, x: CGFloat, y: CGFloat) {
            switch self {
            case .fine: (1101.6, -70.5, -54)
            case .low: (1368, -46.5, -166)
            case .saved: (1384, -140.4, -179.7)
            case .fall: (1384, -315, -180)
            case .critical: (1383.2, -224.6, -177.8)
            case .panic: (1413.6, -224.3, -200.7)
            case .yawn: (1388.7, -187.8, -182.7)
            case .dead: (1388.2, -185.6, -183)
            }
        }
        /// The see-through battery window, with the room it moves in. The falling one keeps its drawn, empty battery.
        var window: CGRect? {
            switch self {
            case .fine: CGRect(x: 397, y: 647, width: 213, height: 95)
            case .low: CGRect(x: 333, y: 651, width: 180, height: 118)
            case .saved: CGRect(x: 382, y: 652, width: 201, height: 97)
            case .fall, .critical, .dead: nil
            case .yawn: CGRect(x: 396, y: 627, width: 214, height: 116)
            case .panic: CGRect(x: 396, y: 645, width: 216, height: 98)
            }
        }
    }

    private var filming: Bool { film != nil && clip != nil && outfit != .gold }

    private var pose: String {
        if clip == .fall { return "kevin-critical" } // what he was doing just before
        if saved, mood != .dead { return "kevin-saved" }
        if clip == .panic { return outfit == .gold ? "kevin-gold" : "kevin-fine" }
        switch mood {
        case .happy: return outfit == .gold ? "kevin-gold" : blink ? "kevin-blink" : "kevin-fine"
        case .worried: return "kevin-low"
        case .sick: return "kevin-critical"
        case .dead: return "kevin-dead"
        }
    }
    /// His face in the standing picture: the point between the bags under his eyes, how far apart they are, and his tilt.
    private var face: (x: CGFloat, y: CGFloat, u: CGFloat, tilt: CGFloat)? {
        switch pose {
        case "kevin-fine", "kevin-blink", "kevin-gold": return (519.2, 505.4, 264.6, 0)
        case "kevin-low": return (385, 527.9, 239.6, -5.3)
        case "kevin-critical": return (549.4, 531.2, 257.3, 2.9)
        case "kevin-saved": return (494.2, 520.2, 259, 0)
        default: return nil // dead, he wears nothing
        }
    }
    private var worn: [Wear] { Wear.worn(outfit: outfit, party: party, stage: stage) }
    /// A widget may not archive a picture of 1024 points square (the limit follows the screen): there a smaller copy is drawn.
    private static func picture(_ name: String) -> Image {
        guard Bundle.main.bundlePath.hasSuffix(".appex"), let small = UIImage(named: name)?.preparingThumbnail(of: CGSize(width: 480, height: 480)) else { return Image(name) }
        return Image(uiImage: small)
    }
    private var level: Double { min(1, max(0, charge ?? (mood == .happy ? 0.8 : mood == .worried ? 0.35 : 0.06))) }
    private var juice: Color { level > 0.5 ? Color(hex: 0x34C759) : level > 0.2 ? Color(hex: 0xFFCC00) : Color(hex: 0xFF3B30) }

    var body: some View {
        Self.picture(pose).resizable().interpolation(.high).scaledToFit()
            .colorMultiply(outfit == .gold && pose != "kevin-gold" ? Color(hex: 0xFFD75E) : .white)
            .opacity(filming && filmReady ? 0 : 1)
            .background {
                // The far wall of the helmet, behind him. In the film it lies under the film instead.
                if !(filming && filmReady), let face, let w = worn.first(where: { $0.rides == .helmet }) {
                    GeometryReader { g in
                        let k = g.size.width / 1024, r = face.tilt * .pi / 180
                        let lean = w.lean(pose == "kevin-low"), wx = w.x * lean.fit + lean.dx, wy = w.y + lean.dy
                        let wide = w.width * lean.fit * face.u * k, high = wide * w.ratio
                        let ew = wide * (Wear.wall.left + Wear.wall.right), eh = high * (Wear.wall.up + Wear.wall.down)
                        let pin = UnitPoint(x: 0.5, y: Wear.wall.up / (Wear.wall.up + Wear.wall.down))
                        Ellipse().fill(Wear.glass).frame(width: ew, height: eh)
                            .rotationEffect(.radians(r), anchor: pin)
                            .offset(x: (face.x + (wx * cos(r) - wy * sin(r)) * face.u) * k - pin.x * ew,
                                    y: (face.y + (wx * sin(r) + wy * cos(r)) * face.u) * k - pin.y * eh)
                    }
                }
            }
            .overlay {
                if filming, let film, let clip {
                    // The clip is 720 wide with Kevin smaller in it; this lays him exactly over the picture.
                    // Its battery window is see-through, so the charge is drawn behind and his outline frames it.
                    GeometryReader { g in
                        let k = g.size.width / 1024
                        ZStack(alignment: .topLeading) {
                            Canvas { c, size in
                                c.scaleBy(x: size.width / 1024, y: size.height / 1024)
                                if let w = clip.window {
                                    // The window sways with him while this stands still, so glass and charge both run on
                                    // under his outline: a gap of any width would show as a flickering cream edge.
                                    let under = w.insetBy(dx: -14, dy: -16)
                                    c.fill(Path(under), with: .color(Color(hex: 0x141412)))
                                    c.fill(Path(CGRect(x: under.minX, y: under.minY, width: 14 + max(18, w.width * level), height: under.height)), with: .color(juice))
                                }
                            }
                            .frame(width: g.size.width, height: g.size.height) // the film is wider than the picture and must not stretch this
                            film.frame(width: clip.box.size * k, height: clip.box.size * k).offset(x: clip.box.x * k, y: clip.box.y * k)
                        }
                        .opacity(filmReady ? 1 : 0)
                    }
                }
            }
            .overlay { Canvas { c, size in paint(&c, size) } }
            .overlay {
                // In the film his things ride on the film itself, frame by frame; here they hang on the picture.
                if !(filming && filmReady), let face, !worn.isEmpty {
                    GeometryReader { g in
                        let k = g.size.width / 1024, r = face.tilt * .pi / 180
                        ZStack(alignment: .topLeading) {
                            ForEach(worn, id: \.image) { w in
                                let lean = w.lean(pose == "kevin-low"), wide = w.width * lean.fit * face.u * k, high = wide * w.ratio
                                let wx = w.x * lean.fit + lean.dx, wy = w.y + lean.dy
                                Self.picture(w.image).resizable().interpolation(.high).frame(width: wide, height: high)
                                    .rotationEffect(.radians(r), anchor: w.anchor)
                                    .offset(x: (face.x + (wx * cos(r) - wy * sin(r)) * face.u) * k - w.anchor.x * wide,
                                            y: (face.y + (wx * sin(r) + wy * cos(r)) * face.u) * k - w.anchor.y * high)
                            }
                        }
                        .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
                    }
                }
            }
            .environment(\.layoutDirection, .leftToRight) // he is a picture: nothing in him mirrors for Arabic
            .background(alignment: .bottom) {
                if shadow { Ellipse().fill(Look.wine.opacity(0.22)).frame(height: 18).padding(.horizontal, 36).offset(y: -6) }
            }
            .scaleEffect(stage == 0 ? 0.7 : 1, anchor: .bottom)
            .rotationEffect(.degrees(dizzy && mood != .dead ? -9 : 0), anchor: .bottom)
            .aspectRatio(1, contentMode: .fit)
            .accessibilityHidden(true)
    }

    private func paint(_ c: inout GraphicsContext, _ size: CGSize) {
        c.scaleBy(x: size.width / 1024, y: size.height / 1024)
        let dark = Color(hex: 0x141412)
        if filming && filmReady { // the film has its own battery window, and the charge lies behind it
        } else if saved, mood != .dead { cell(&c, CGRect(x: 382, y: 652, width: 199, height: 89), dark)
        } else if mood == .happy { cell(&c, CGRect(x: 397, y: 647, width: 213, height: 95), dark)
        } else if mood == .worried { cell(&c, CGRect(x: 349, y: 682, width: 168, height: 76), dark) }
        // sitting, the plug covers the battery; dead, it is painted black in the picture
    }

    /// The inside of the battery: dark glass and as much colour as there is charge.
    private func cell(_ c: inout GraphicsContext, _ r: CGRect, _ dark: Color) {
        c.fill(Path(roundedRect: r, cornerRadius: 14), with: .color(dark))
        let inner = r.insetBy(dx: 12, dy: 12)
        c.fill(Path(roundedRect: CGRect(x: inner.minX, y: inner.minY, width: max(14, inner.width * level), height: inner.height), cornerRadius: 8), with: .color(juice))
    }
}

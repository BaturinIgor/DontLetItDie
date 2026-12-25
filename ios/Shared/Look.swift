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
        if clip == .panic { return "kevin-fine" }
        switch mood {
        case .happy: return blink ? "kevin-blink" : "kevin-fine"
        case .worried: return "kevin-low"
        case .sick: return "kevin-critical"
        case .dead: return "kevin-dead"
        }
    }
    /// Where the top of the head is, and how wide the head is next to the old drawing, for things he wears.
    private var head: (x: CGFloat, y: CGFloat, k: CGFloat)? {
        if saved, mood != .dead { return (490, 196, 2.19) }
        if clip == .panic { return (495, 170, 2.19) }
        switch mood {
        case .happy: return (495, 170, 2.19)
        case .worried: return (390, 150, 2.2)
        case .sick: return (515, 160, 2.3)
        case .dead: return nil
        }
    }
    /// A widget may not archive a picture of 1024 points square (the limit follows the screen): there a smaller copy is drawn.
    private static func picture(_ name: String) -> Image {
        guard Bundle.main.bundlePath.hasSuffix(".appex"), let small = UIImage(named: name)?.preparingThumbnail(of: CGSize(width: 480, height: 480)) else { return Image(name) }
        return Image(uiImage: small)
    }
    private var level: Double { min(1, max(0, charge ?? (mood == .happy ? 0.8 : mood == .worried ? 0.35 : 0.06))) }
    private var juice: Color { level > 0.5 ? Color(hex: 0x34C759) : level > 0.2 ? Color(hex: 0xFFCC00) : Color(hex: 0xFF3B30) }

    var body: some View {
        Self.picture(pose).resizable().interpolation(.high).scaledToFit()
            .colorMultiply(outfit == .gold ? Color(hex: 0xFFD75E) : .white)
            .opacity(filming && filmReady ? 0 : 1)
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
        guard let head else { return }
        c.translateBy(x: head.x, y: head.y); c.scaleBy(x: head.k, y: head.k); c.translateBy(x: -150, y: -62)
        let ink = Color(hex: 0x141412)
        // Whatever sits on him is drawn twice: first as a fat black shape, then in colour on top. That gives every hat
        // the same thick outline as Kevin himself, also where its parts overlap.
        for pass in 0...1 {
            func fill(_ p: Path, _ shading: GraphicsContext.Shading) {
                if pass == 0 { c.fill(p, with: .color(ink)); c.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round)) } else { c.fill(p, with: shading) }
            }
            if party {
                var h = Path(); h.move(to: pt(104, 78)); h.addLine(to: pt(150, -4)); h.addLine(to: pt(196, 78)); h.addQuadCurve(to: pt(104, 78), control: pt(150, 62))
                fill(h, .linearGradient(Gradient(colors: [Color(hex: 0x4DB6FF), Color(hex: 0x1763C6)]), startPoint: pt(110, 0), endPoint: pt(196, 80)))
                if pass == 1 { for (x, y, r) in [(150.0, 30.0, 6.0), (132, 54, 7), (168, 56, 7)] { dot(&c, x, y, r, Color(hex: 0xFFE27A)) } }
                fill(Path(ellipseIn: CGRect(x: 139, y: -11, width: 22, height: 22)), .color(.white))
            } else if let outfit, outfit != .gold {
                var w = c
                if outfit == .shades || outfit == .bow { w.translateBy(x: 0, y: 28) } // his face sits lower than the old one
                wear(&w, outfit, pass)
            } else if stage >= 4 { // a hundred days: royalty
                var k = Path()
                k.move(to: pt(100, 74)); k.addLine(to: pt(88, 18)); k.addLine(to: pt(122, 42)); k.addLine(to: pt(150, 4)); k.addLine(to: pt(178, 42)); k.addLine(to: pt(212, 18)); k.addLine(to: pt(200, 74))
                k.addCurve(to: pt(100, 74), control1: pt(172, 60), control2: pt(128, 60))
                fill(k, .linearGradient(Gradient(colors: [Color(hex: 0xFFF0A8), Color(hex: 0xE29A00)]), startPoint: pt(100, 10), endPoint: pt(200, 80)))
                if pass == 1 { dot(&c, 150, 48, 7, Look.red) }
            }
        }
    }

    /// The inside of the battery: dark glass and as much colour as there is charge.
    private func cell(_ c: inout GraphicsContext, _ r: CGRect, _ dark: Color) {
        c.fill(Path(roundedRect: r, cornerRadius: 14), with: .color(dark))
        let inner = r.insetBy(dx: 12, dy: 12)
        c.fill(Path(roundedRect: CGRect(x: inner.minX, y: inner.minY, width: max(14, inner.width * level), height: inner.height), cornerRadius: 8), with: .color(juice))
    }

    private func line(_ c: inout GraphicsContext, _ color: Color, _ w: CGFloat, _ build: (inout Path) -> Void) {
        var p = Path(); build(&p)
        c.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
    }
    private func dot(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(color))
    }
    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func wear(_ c: inout GraphicsContext, _ o: Outfit, _ pass: Int) {
        let black = Color(hex: 0x231C2B), ink = Color(hex: 0x141412), fat: CGFloat = 10
        let round = StrokeStyle(lineWidth: fat, lineCap: .round, lineJoin: .round)
        func fill(_ p: Path, _ color: Color) {
            if pass == 0 { c.fill(p, with: .color(ink)); c.stroke(p, with: .color(ink), style: round) } else { c.fill(p, with: .color(color)) }
        }
        func shape(_ color: Color, _ build: (inout Path) -> Void) { var p = Path(); build(&p); p.closeSubpath(); fill(p, color) }
        func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color) { fill(Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h)), color) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: Color) { fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), color) }
        func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) { oval(x - r, y - r, 2 * r, 2 * r, color) }
        /// A stroke. With `edge` it gets the black outline too; details inside a shape go without.
        func line(_ color: Color, _ w: CGFloat, edge: Bool = true, _ build: (inout Path) -> Void) {
            var p = Path(); build(&p)
            if pass == 0 { if edge { c.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: w + fat, lineCap: .round, lineJoin: .round)) } }
            else { c.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round)) }
        }
        /// Something drawn inside a shape: no outline of its own.
        func detail(_ draw: () -> Void) { if pass == 1 { draw() } }
        switch o {
        case .bow:
            shape(Color(hex: 0x2456C4)) { $0.move(to: pt(150, 224)); $0.addLine(to: pt(104, 204)); $0.addQuadCurve(to: pt(104, 246), control: pt(94, 225)) }
            shape(Color(hex: 0x2F6BE8)) { $0.move(to: pt(150, 224)); $0.addLine(to: pt(196, 204)); $0.addQuadCurve(to: pt(196, 246), control: pt(206, 225)) }
            dot(150, 225, 11, Color(hex: 0x173A8A))
        case .shades:
            line(black, 8, edge: false) { $0.move(to: pt(44, 128)); $0.addLine(to: pt(256, 128)) }
            for x in [74.0, 158.0] {
                shape(black) { $0.move(to: pt(x, 120)); $0.addLine(to: pt(x + 68, 120)); $0.addQuadCurve(to: pt(x + 34, 170), control: pt(x + 66, 168)); $0.addQuadCurve(to: pt(x, 120), control: pt(x + 2, 168)) }
                line(.white.opacity(0.55), 6, edge: false) { $0.move(to: pt(x + 16, 144)); $0.addLine(to: pt(x + 30, 130)) }
            }
        case .pirate:
            shape(black) { $0.move(to: pt(58, 88)); $0.addQuadCurve(to: pt(150, 6), control: pt(84, 14)); $0.addQuadCurve(to: pt(242, 88), control: pt(216, 14)); $0.addQuadCurve(to: pt(58, 88), control: pt(150, 60)) }
            detail { dot(150, 40, 13, .white); box(143, 48, 14, 10, 3, .white); dot(145, 40, 3.4, black); dot(155, 40, 3.4, black) }
            line(black, 6, edge: false) { $0.move(to: pt(60, 104)); $0.addLine(to: pt(236, 150)) }
            oval(168, 114, 50, 52, black)
        case .astro:
            // A glass bowl: the same black line as everything else, a faint tint and one highlight.
            let bowl = Path(ellipseIn: CGRect(x: 18, y: -2, width: 264, height: 226))
            if pass == 1 {
                c.fill(bowl, with: .color(Color(hex: 0xCDEBFF).opacity(0.22)))
                c.stroke(bowl, with: .color(ink), lineWidth: fat)
            }
            line(.white.opacity(0.9), 10, edge: false) { $0.move(to: pt(52, 88)); $0.addQuadCurve(to: pt(100, 30), control: pt(64, 48)) }
            box(76, 208, 148, 22, 11, Color(hex: 0xDFE4EA)); detail { dot(112, 219, 6, Look.red); dot(134, 219, 6, Color(hex: 0x2F6BE8)) }
        case .tophat:
            oval(70, 62, 160, 28, black); box(100, -4, 100, 82, 8, black); detail { box(100, 48, 100, 18, 0, Look.red) }
            line(Color(hex: 0xE2A100), 5) { $0.addEllipse(in: CGRect(x: 164, y: 110, width: 58, height: 58)) }
            line(Color(hex: 0xE2A100), 3, edge: false) { $0.move(to: pt(220, 148)); $0.addQuadCurve(to: pt(240, 208), control: pt(242, 172)) }
        case .cowboy:
            shape(Color(hex: 0x8A5226)) { $0.move(to: pt(36, 58)); $0.addQuadCurve(to: pt(150, 74), control: pt(76, 78)); $0.addQuadCurve(to: pt(264, 58), control: pt(224, 78)); $0.addQuadCurve(to: pt(150, 96), control: pt(230, 104)); $0.addQuadCurve(to: pt(36, 58), control: pt(70, 104)) }
            shape(Color(hex: 0xA9692F)) { $0.move(to: pt(98, 76)); $0.addQuadCurve(to: pt(124, 4), control: pt(98, 10)); $0.addQuadCurve(to: pt(176, 4), control: pt(150, 22)); $0.addQuadCurve(to: pt(202, 76), control: pt(202, 10)); $0.addQuadCurve(to: pt(98, 76), control: pt(150, 90)) }
            line(Color(hex: 0x4A2812), 9, edge: false) { $0.move(to: pt(101, 68)); $0.addQuadCurve(to: pt(199, 68), control: pt(150, 82)) }
        case .chef:
            for (x, y, r) in [(112.0, 30.0, 27.0), (150, 18, 31), (188, 30, 27)] { dot(x, y, r, .white) }
            box(106, 34, 88, 48, 6, .white)
            line(Color(hex: 0xD9D2DE), 4, edge: false) { for x in [128.0, 150, 172] { $0.move(to: pt(x, 48)); $0.addLine(to: pt(x, 70)) } }
        case .gold: break
        }
    }
}

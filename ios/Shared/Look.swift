import SwiftUI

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

/// The creature, drawn on a 300 × 275 field.
struct Creature: View {
    var mood: Mood
    var stage: Int
    var shadow = true
    var party = false
    var dizzy = false
    var outfit: Outfit?

    var body: some View {
        Canvas { c, size in
            let k = min(size.width / 300, size.height / 275)
            c.translateBy(x: (size.width - 300 * k) / 2, y: size.height - 275 * k)
            c.scaleBy(x: k, y: k)
            if shadow { c.fill(Path(ellipseIn: CGRect(x: 52, y: 251, width: 208, height: 22)), with: .color(Look.wine.opacity(0.25))) }
            if stage == 0 { // newborn: the same body, much smaller
                c.translateBy(x: 150, y: 262); c.scaleBy(x: 0.66, y: 0.66); c.translateBy(x: -150, y: -262)
            }
            if mood == .dead { // on its back, legs up
                c.translateBy(x: 150, y: 134); c.rotate(by: .degrees(180)); c.translateBy(x: -150, y: -156)
            }
            draw(&c)
        }
        .aspectRatio(300 / 275, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func line(_ c: inout GraphicsContext, _ color: Color, _ w: CGFloat, _ build: (inout Path) -> Void) {
        var p = Path(); build(&p)
        c.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
    }
    private func dot(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(color))
    }
    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func draw(_ c: inout GraphicsContext) {
        let leaf = Color(hex: 0x3FA866), stem = Color(hex: 0x2E7D4F), ink = Look.wine
        line(&c, Color(hex: 0xA82535), 22) { $0.move(to: pt(104, 238)); $0.addLine(to: pt(104, 262)); $0.move(to: pt(196, 238)); $0.addLine(to: pt(196, 262)) }
        line(&c, stem, 8) { $0.move(to: pt(150, 66)); $0.addCurve(to: pt(164, 18), control1: pt(146, 44), control2: pt(152, 30)) }
        var right = Path()
        right.move(to: pt(162, 24)); right.addCurve(to: pt(212, 10), control1: pt(170, 2), control2: pt(196, 0)); right.addCurve(to: pt(162, 24), control1: pt(202, 30), control2: pt(180, 36))
        c.fill(right, with: .color(leaf))
        if stage >= 1 {
            var left = Path()
            left.move(to: pt(160, 26)); left.addCurve(to: pt(120, 22), control1: pt(146, 8), control2: pt(128, 12)); left.addCurve(to: pt(160, 26), control1: pt(130, 36), control2: pt(148, 38))
            c.fill(left, with: .color(stem))
        }
        if stage == 2 || stage == 3 { // a week old: it flowers
            for i in 0..<6 { let a = Double(i) * .pi / 3; dot(&c, 164 + 13 * cos(a), 16 + 13 * sin(a), 9, .white) }
            dot(&c, 164, 16, 8, Color(hex: 0xFFB400))
        }
        var body = Path()
        body.move(to: pt(150, 62))
        body.addCurve(to: pt(264, 172), control1: pt(212, 58), control2: pt(262, 108))
        body.addCurve(to: pt(150, 252), control1: pt(266, 232), control2: pt(218, 252))
        body.addCurve(to: pt(36, 172), control1: pt(82, 252), control2: pt(34, 232))
        body.addCurve(to: pt(150, 62), control1: pt(38, 108), control2: pt(88, 58))
        c.fill(body, with: .radialGradient(Gradient(stops: outfit == .gold ? [.init(color: Color(hex: 0xFFF7C2), location: 0), .init(color: Color(hex: 0xF5BE2A), location: 0.5), .init(color: Color(hex: 0xA86A00), location: 1)]
                                           : [.init(color: Color(hex: 0xFF9A86), location: 0), .init(color: Color(hex: 0xF9604F), location: 0.55), .init(color: Color(hex: 0xCF3440), location: 1)]),
                                           center: pt(118, 108), startRadius: 0, endRadius: 185))
        c.fill(Path(ellipseIn: CGRect(x: 84, y: 168, width: 124, height: 76)), with: .color(Color(hex: 0xFFC9B0).opacity(0.75)))
        line(&c, Color(hex: 0xD63E45), 18) {
            $0.move(to: pt(42, 160)); $0.addCurve(to: pt(20, 204), control1: pt(20, 168), control2: pt(14, 188))
            $0.move(to: pt(258, 160)); $0.addCurve(to: pt(280, 204), control1: pt(280, 168), control2: pt(286, 188))
        }
        var shine = c
        shine.translateBy(x: 98, y: 100); shine.rotate(by: .degrees(-32))
        shine.fill(Path(ellipseIn: CGRect(x: -24, y: -11, width: 48, height: 22)), with: .color(.white.opacity(0.45)))
        face(&c, ink)
        if stage == 3 { // a month old: a moustache
            var m = Path()
            m.move(to: pt(150, 168))
            m.addCurve(to: pt(96, 168), control1: pt(134, 152), control2: pt(112, 180)); m.addCurve(to: pt(150, 180), control1: pt(104, 194), control2: pt(138, 194))
            m.addCurve(to: pt(204, 168), control1: pt(162, 194), control2: pt(196, 194)); m.addCurve(to: pt(150, 168), control1: pt(188, 180), control2: pt(166, 152))
            c.fill(m, with: .color(Color(hex: 0x4A1D12)))
        }
        if party, mood != .dead {
            var h = Path(); h.move(to: pt(104, 78)); h.addLine(to: pt(150, -4)); h.addLine(to: pt(196, 78)); h.addQuadCurve(to: pt(104, 78), control: pt(150, 62))
            c.fill(h, with: .linearGradient(Gradient(colors: [Color(hex: 0x4DB6FF), Color(hex: 0x1763C6)]), startPoint: pt(110, 0), endPoint: pt(196, 80)))
            for (x, y, r) in [(150.0, 30.0, 6.0), (132, 54, 7), (168, 56, 7)] { dot(&c, x, y, r, Color(hex: 0xFFE27A)) }
            dot(&c, 150, 0, 11, .white)
        } else if let outfit, outfit != .gold { wear(&c, outfit)
        } else if stage >= 4 { // a hundred days: royalty
            var k = Path()
            k.move(to: pt(100, 74)); k.addLine(to: pt(88, 18)); k.addLine(to: pt(122, 42)); k.addLine(to: pt(150, 4)); k.addLine(to: pt(178, 42)); k.addLine(to: pt(212, 18)); k.addLine(to: pt(200, 74))
            k.addCurve(to: pt(100, 74), control1: pt(172, 60), control2: pt(128, 60))
            c.fill(k, with: .linearGradient(Gradient(colors: [Color(hex: 0xFFF0A8), Color(hex: 0xE29A00)]), startPoint: pt(100, 10), endPoint: pt(200, 80)))
            dot(&c, 150, 48, 7, Look.red)
        }
    }

    private func wear(_ c: inout GraphicsContext, _ o: Outfit) {
        let black = Color(hex: 0x231C2B)
        func shape(_ color: Color, _ build: (inout Path) -> Void) { var p = Path(); build(&p); p.closeSubpath(); c.fill(p, with: .color(color)) }
        func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color) { c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h)), with: .color(color)) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: Color) { c.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), with: .color(color)) }
        switch o {
        case .bow:
            shape(Color(hex: 0x2456C4)) { $0.move(to: pt(150, 224)); $0.addLine(to: pt(104, 204)); $0.addQuadCurve(to: pt(104, 246), control: pt(94, 225)) }
            shape(Color(hex: 0x2F6BE8)) { $0.move(to: pt(150, 224)); $0.addLine(to: pt(196, 204)); $0.addQuadCurve(to: pt(196, 246), control: pt(206, 225)) }
            dot(&c, 150, 225, 11, Color(hex: 0x173A8A))
        case .shades:
            line(&c, black, 8) { $0.move(to: pt(44, 128)); $0.addLine(to: pt(256, 128)) }
            for x in [74.0, 158.0] {
                shape(black) { $0.move(to: pt(x, 120)); $0.addLine(to: pt(x + 68, 120)); $0.addQuadCurve(to: pt(x + 34, 170), control: pt(x + 66, 168)); $0.addQuadCurve(to: pt(x, 120), control: pt(x + 2, 168)) }
                line(&c, .white.opacity(0.55), 6) { $0.move(to: pt(x + 16, 144)); $0.addLine(to: pt(x + 30, 130)) }
            }
        case .pirate:
            shape(black) { $0.move(to: pt(58, 88)); $0.addQuadCurve(to: pt(150, 6), control: pt(84, 14)); $0.addQuadCurve(to: pt(242, 88), control: pt(216, 14)); $0.addQuadCurve(to: pt(58, 88), control: pt(150, 60)) }
            dot(&c, 150, 40, 13, .white); box(143, 48, 14, 10, 3, .white); dot(&c, 145, 40, 3.4, black); dot(&c, 155, 40, 3.4, black)
            line(&c, black, 6) { $0.move(to: pt(60, 104)); $0.addLine(to: pt(236, 150)) }
            oval(168, 114, 50, 52, black)
        case .astro:
            c.fill(Path(ellipseIn: CGRect(x: 18, y: -2, width: 264, height: 226)), with: .color(Color(hex: 0xCDEBFF).opacity(0.32)))
            c.stroke(Path(ellipseIn: CGRect(x: 18, y: -2, width: 264, height: 226)), with: .color(.white), lineWidth: 9)
            line(&c, .white.opacity(0.8), 10) { $0.move(to: pt(52, 88)); $0.addQuadCurve(to: pt(100, 30), control: pt(64, 48)) }
            box(76, 208, 148, 22, 11, Color(hex: 0xDFE4EA)); dot(&c, 112, 219, 6, Look.red); dot(&c, 134, 219, 6, Color(hex: 0x2F6BE8))
        case .tophat:
            oval(70, 62, 160, 28, black); box(100, -4, 100, 82, 8, black); box(100, 48, 100, 18, 0, Look.red)
            c.stroke(Path(ellipseIn: CGRect(x: 164, y: 110, width: 58, height: 58)), with: .color(Color(hex: 0xE2A100)), lineWidth: 6)
            line(&c, Color(hex: 0xE2A100), 3) { $0.move(to: pt(220, 148)); $0.addQuadCurve(to: pt(240, 208), control: pt(242, 172)) }
        case .cowboy:
            shape(Color(hex: 0x8A5226)) { $0.move(to: pt(36, 58)); $0.addQuadCurve(to: pt(150, 74), control: pt(76, 78)); $0.addQuadCurve(to: pt(264, 58), control: pt(224, 78)); $0.addQuadCurve(to: pt(150, 96), control: pt(230, 104)); $0.addQuadCurve(to: pt(36, 58), control: pt(70, 104)) }
            shape(Color(hex: 0xA9692F)) { $0.move(to: pt(98, 76)); $0.addQuadCurve(to: pt(124, 4), control: pt(98, 10)); $0.addQuadCurve(to: pt(176, 4), control: pt(150, 22)); $0.addQuadCurve(to: pt(202, 76), control: pt(202, 10)); $0.addQuadCurve(to: pt(98, 76), control: pt(150, 90)) }
            line(&c, Color(hex: 0x4A2812), 9) { $0.move(to: pt(101, 68)); $0.addQuadCurve(to: pt(199, 68), control: pt(150, 82)) }
        case .chef:
            for (x, y, r) in [(112.0, 30.0, 27.0), (150, 18, 31), (188, 30, 27)] { dot(&c, x, y, r, .white) }
            box(106, 34, 88, 48, 6, .white)
            line(&c, Color(hex: 0xD9D2DE), 4) { for x in [128.0, 150, 172] { $0.move(to: pt(x, 48)); $0.addLine(to: pt(x, 70)) } }
        case .gold: break
        }
    }

    private func face(_ c: inout GraphicsContext, _ ink: Color) {
        if dizzy, mood != .dead {
            for x in [108.0, 192.0] {
                dot(&c, x, 140, 26, .white)
                line(&c, ink, 5) { p in
                    p.move(to: pt(x, 140))
                    for i in 1...44 { let a = Double(i) * 0.32, r = Double(i) * 0.45; p.addLine(to: pt(x + r * cos(a), 140 + r * sin(a))) }
                }
            }
            line(&c, ink, 8) { $0.move(to: pt(124, 192)); $0.addQuadCurve(to: pt(150, 192), control: pt(137, 176)); $0.addQuadCurve(to: pt(176, 192), control: pt(163, 208)) }
            return
        }
        switch mood {
        case .happy:
            for (x, px) in [(108.0, 112.0), (192.0, 188.0)] { dot(&c, x, 138, 21, .white); dot(&c, px, 140, 12, ink); dot(&c, px + 4, 135, 4, .white) }
            var m = Path(); m.move(to: pt(124, 172)); m.addQuadCurve(to: pt(176, 172), control: pt(150, 206)); m.closeSubpath()
            c.fill(m, with: .color(Color(hex: 0x7A1424)))
            c.stroke(m, with: .color(ink), style: StrokeStyle(lineWidth: 7, lineJoin: .round))
        case .worried:
            for x in [108.0, 192.0] { dot(&c, x, 140, 24, .white); dot(&c, x, 134, 9, ink) }
            line(&c, ink, 8) { $0.move(to: pt(86, 108)); $0.addLine(to: pt(114, 98)); $0.move(to: pt(214, 108)); $0.addLine(to: pt(186, 98)); $0.move(to: pt(130, 188)); $0.addLine(to: pt(170, 188)) }
            var drop = Path(); drop.move(to: pt(244, 84)); drop.addCurve(to: pt(244, 116), control1: pt(258, 102), control2: pt(258, 116)); drop.addCurve(to: pt(244, 84), control1: pt(230, 116), control2: pt(230, 102))
            c.fill(drop, with: .color(Color(hex: 0xBFE8FF)))
        case .sick:
            for x in [108.0, 192.0] { dot(&c, x, 140, 28, .white); dot(&c, x, 142, 5, ink) }
            line(&c, ink, 8) { p in p.move(to: pt(118, 194)); for i in 0..<4 { let x = 118 + CGFloat(i) * 16; p.addQuadCurve(to: pt(x + 16, 194), control: pt(x + 8, i % 2 == 0 ? 180 : 208)) } }
        case .dead:
            line(&c, ink, 8) { p in
                for x in [108.0, 192.0] { p.move(to: pt(x - 14, 126)); p.addLine(to: pt(x + 14, 154)); p.move(to: pt(x + 14, 126)); p.addLine(to: pt(x - 14, 154)) }
                p.move(to: pt(128, 192)); p.addQuadCurve(to: pt(172, 192), control: pt(150, 174))
            }
        }
    }
}

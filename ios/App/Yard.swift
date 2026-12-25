import SwiftUI

/// How a grave looks follows how the creature lived: a minute earns a cracked stub, a week a monument, the record gold.
enum Stone {
    case cracked, plank, plain, grand, gold

    static func of(_ g: Grave, record: Bool) -> Stone {
        let life = g.died - g.born
        if record { return .gold }
        if life < 600_000 { return .cracked }
        if life < 86_400_000 { return .plank }
        return life < 7 * 86_400_000 ? .plain : .grand
    }

    /// Width and height of the stone when the scene is drawn at full size.
    var size: CGSize {
        switch self {
        case .cracked: CGSize(width: 84, height: 70)
        case .plank: CGSize(width: 78, height: 104)
        case .plain: CGSize(width: 112, height: 124)
        case .grand, .gold: CGSize(width: 128, height: 168)
        }
    }
    var fill: Color {
        switch self {
        case .gold: Color(hex: 0xFFD02E)
        case .plank: Color(hex: 0xC69A66)
        default: Color(hex: 0xD8D2DF)
        }
    }
    var shade: Color {
        switch self {
        case .gold: Color(hex: 0xF2AD12)
        case .plank: Color(hex: 0xA67C4E)
        default: Color(hex: 0xB9B0C6)
        }
    }
    var tilt: Double { self == .cracked ? -7 : self == .plank ? 4 : 0 }
}

/// One grave, drawn the way Kevin is: flat colour and a thick dark outline. The words on it are real text.
struct Tomb: View {
    var grave: Grave
    var stone: Stone
    var scale: CGFloat = 1
    /// The detail page carves more into the stone than the row of the graveyard does.
    var lines: [String] = []

    static let ink = Color(hex: 0x141412)

    var body: some View {
        let s = stone.size, w = s.width * scale, h = s.height * scale, edge = 4.5 * scale
        let top: CGFloat = stone == .plank ? 6 * scale : w / 2
        return ZStack(alignment: .bottom) {
            Ellipse().fill(Color(hex: 0x2A2330)).frame(width: w * 1.5, height: 26 * scale).offset(y: 10 * scale)
            ZStack {
                if stone == .grand || stone == .gold {
                    RoundedRectangle(cornerRadius: 5 * scale).fill(stone.shade).stroke(Self.ink, lineWidth: edge)
                        .frame(width: w * 1.18, height: 20 * scale).frame(maxHeight: .infinity, alignment: .bottom)
                }
                UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: 5 * scale, bottomTrailingRadius: 5 * scale, topTrailingRadius: top)
                    .fill(stone.fill)
                    .overlay(alignment: .trailing) {
                        // one flat band of shade down the right side, as on the drawn Kevin
                        UnevenRoundedRectangle(topTrailingRadius: top).fill(stone.shade).frame(width: w * 0.16).padding(.top, top * 0.45)
                    }
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: 5 * scale, bottomTrailingRadius: 5 * scale, topTrailingRadius: top))
                    .overlay { UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: 5 * scale, bottomTrailingRadius: 5 * scale, topTrailingRadius: top).stroke(Self.ink, lineWidth: edge) }
                    .padding(.bottom, stone == .grand || stone == .gold ? 14 * scale : 0)
                if stone == .cracked {
                    Path { p in
                        p.move(to: CGPoint(x: w * 0.8, y: h * 0.1)); p.addLine(to: CGPoint(x: w * 0.7, y: h * 0.26))
                        p.addLine(to: CGPoint(x: w * 0.84, y: h * 0.4)); p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.58))
                    }
                    .stroke(Self.ink, style: StrokeStyle(lineWidth: 3 * scale, lineCap: .round, lineJoin: .round))
                }
                VStack(spacing: 2 * scale) {
                    Text(verbatim: grave.name).font(.system(size: (stone == .cracked ? 13 : 17) * scale, weight: .black, design: .rounded)).lineLimit(1).minimumScaleFactor(0.4)
                    Text(verbatim: "#\(grave.n)").font(.system(size: 12 * scale, weight: .heavy, design: .rounded)).opacity(0.75)
                    ForEach(lines, id: \.self) { line in
                        Text(verbatim: line).font(.system(size: 11 * scale, weight: .bold, design: .rounded)).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.6)
                    }
                }
                .foregroundStyle(stone == .gold ? Look.ink : Color(hex: 0x2B2430))
                .padding(.leading, 12 * scale).padding(.trailing, (stone == .cracked ? 26 : 12) * scale)
                .padding(.top, (stone == .plank ? 14 : stone == .cracked ? 14 : 30) * scale)
                .padding(.bottom, (stone == .grand || stone == .gold ? 26 : 8) * scale)
                .frame(maxHeight: .infinity, alignment: lines.isEmpty ? .center : .top)
            }
            .frame(width: w, height: h)
            .rotationEffect(.degrees(stone.tilt), anchor: .bottom)
        }
        .frame(width: w * 1.5, height: h + 12 * scale)
        .accessibilityHidden(true)
    }
}

/// What is carved under the name. Chosen by how it went, and always the same line for the same creature.
enum Epitaph {
    static func line(_ g: Grave) -> String {
        let life = g.died - g.born, span = Say.span(life), pick = g.n % 3
        if g.saves == 0 {
            return [String(localized: "Presses: 0. Witnesses: all of you."), String(localized: "Everyone assumed someone would."), String(localized: "Never plugged in. Not even once.")][pick]
        }
        if g.revived > 0 {
            return [String(localized: "Brought back \(g.revived) times. Took the hint."), String(localized: "Someone paid for this. Still dead."), String(localized: "Refunds unavailable. So is \(g.name).")][pick]
        }
        if life < 600_000 {
            return [String(localized: "Lived \(span). The socket was right there."), String(localized: "Here for \(span). We were busy."), String(localized: "Arrived. Looked around. Left.")][pick]
        }
        if life > 7 * 86_400_000 {
            let top = Say.country(g.top)
            return [String(localized: "\(g.saves.formatted()) presses. One short."), String(localized: "Kept alive \(span). Then everyone had plans."),
                    top.map { String(localized: "Loved most by \($0). Not enough, evidently.") } ?? String(localized: "\(g.saves.formatted()) presses. One short.")][pick]
        }
        return [String(localized: "Lived \(span). Everyone assumed someone would."), String(localized: "\(g.saves.formatted()) presses. One short."), String(localized: "The socket was right there.")][pick]
    }
}

/// The graveyard: a hill at night, the newest grave nearest, the first one far up by the socket nobody used.
struct YardView: View {
    var open: (Sheet) -> Void
    @Environment(Game.self) private var game
    @Environment(Shop.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @State private var graves: [Grave]?
    @State private var failed = false
    @State private var chosen: Grave?

    private let night = Color(hex: 0x1F1A22), hill = Color(hex: 0x342C39), pale = Color(hex: 0xF6EEF2)

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("They trusted us").font(.system(.title, design: .rounded, weight: .black))
                        if let graves, !graves.isEmpty { Text("\(graves.count) graves. Tap one to visit.").font(.system(.subheadline, design: .rounded, weight: .semibold)).opacity(0.7) }
                    }
                    Spacer(minLength: 8)
                    Button { dismiss() } label: { Image(systemName: "xmark") }.buttonStyle(Pill(fill: Color(hex: 0x4A4051), ink: pale, side: 13)).accessibilityLabel(Text("Close")).accessibilityIdentifier("close")
                }
                .padding(.horizontal, 24).padding(.top, 24)
                .background(alignment: .topTrailing) { sky }
                if let graves {
                    plot
                    if graves.isEmpty { Text("Nobody has died yet. Let's keep it that way.").padding(24) }
                    let longest = graves.count > 1 ? graves.max { $0.died - $0.born < $1.died - $1.born }?.n : nil
                    ForEach(Array(graves.enumerated()), id: \.element.id) { item in row(item.element, Stone.of(item.element, record: item.element.n == longest), left: item.offset % 2 == 0) }
                    socket
                } else if failed {
                    Text("The graveyard is closed right now. Try again later.").padding(24)
                } else { ProgressView().tint(pale).frame(maxWidth: .infinity).padding(40) }
                Button { open(.name) } label: { Text("Name a future creature").frame(maxWidth: .infinity) }.buttonStyle(Pill(fill: Color(hex: 0x4A4051), ink: pale)).padding(24)
            }
        }
        .font(.system(.body, design: .rounded, weight: .medium))
        .foregroundStyle(pale)
        .presentationBackground(night)
        .task { do { graves = try await game.api.graves() } catch { failed = true } }
        .sheet(item: $chosen) { g in
            GravePage(grave: g, stone: Stone.of(g, record: isRecord(g))) { n, count in
                if let i = graves?.firstIndex(where: { $0.n == n }) { graves?[i].flowers = count }
            } onCandle: { n, count in
                if let i = graves?.firstIndex(where: { $0.n == n }) { graves?[i].candles = count }
            }
            .environment(game).environment(shop).presentationDragIndicator(.visible)
        }
    }

    private func isRecord(_ g: Grave) -> Bool {
        guard let graves, graves.count > 1 else { return false }
        return graves.max { $0.died - $0.born < $1.died - $1.born }?.n == g.n
    }

    private var sky: some View {
        ZStack(alignment: .topTrailing) {
            Circle().fill(Color(hex: 0xFFF6D6)).frame(width: 54, height: 54)
                .overlay(alignment: .topLeading) { Circle().fill(night).frame(width: 46, height: 46).offset(x: -10, y: -4) }
                .offset(x: -78, y: 96)
            ForEach(0..<7, id: \.self) { i in
                Circle().fill(Color(hex: 0xFFF6D6)).frame(width: i % 2 == 0 ? 4 : 3).offset(x: CGFloat(-70 - i * 43), y: CGFloat(118 + (i * 37) % 70))
            }
        }
        .accessibilityHidden(true)
    }

    /// The living one's place, kept ready. It is the first thing a visitor sees.
    private var plot: some View {
        VStack(spacing: 6) {
            if let w = game.world, !w.isDead {
                Text("Reserved for \(w.name) #\(w.n)").font(.system(size: 14, weight: .black, design: .rounded)).foregroundStyle(Look.ink)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Color(hex: 0xFFF6D6), in: .rect(cornerRadius: 6)).overlay { RoundedRectangle(cornerRadius: 6).stroke(Tomb.ink, lineWidth: 3.5) }
                    .rotationEffect(.degrees(-3))
                Rectangle().fill(Tomb.ink).frame(width: 5, height: 22)
                Ellipse().fill(Color(hex: 0x2A2330)).frame(width: 150, height: 22)
            }
        }
        .frame(maxWidth: .infinity).padding(.top, 76).padding(.bottom, 8)
    }

    private func row(_ g: Grave, _ stone: Stone, left: Bool) -> some View {
        let words = VStack(alignment: left ? .leading : .trailing, spacing: 3) {
            Text(verbatim: Say.span(g.died - g.born)).font(.system(.headline, design: .rounded, weight: .heavy))
            Text(verbatim: Epitaph.line(g)).font(.system(.footnote, design: .rounded, weight: .semibold)).opacity(0.75).multilineTextAlignment(left ? .leading : .trailing)
            HStack(spacing: 6) {
                if let top = g.top, !Say.flag(top).isEmpty { Text(verbatim: Say.flag(top)) }
                if (g.flowers ?? 0) > 0 { Label { Text(verbatim: (g.flowers ?? 0).formatted()) } icon: { Image(systemName: "camera.macro") }.font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(Color(hex: 0xFF9D5C)) }
                if (g.candles ?? 0) > 0 { Label { Text(verbatim: (g.candles ?? 0).formatted()) } icon: { Image(systemName: "flame.fill") }.font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(Color(hex: 0xFFD23F)) }
            }
        }
        .frame(maxWidth: .infinity, alignment: left ? .leading : .trailing)
        return HStack(alignment: .bottom, spacing: 10) {
            let tomb = Tomb(grave: g, stone: stone).overlay(alignment: left ? .bottomTrailing : .bottomLeading) { if (g.candles ?? 0) > 0 { Candle(count: g.candles ?? 0).scaleEffect(0.7, anchor: .bottom).offset(y: -4) } }
            if left { tomb; words } else { words; tomb }
        }
        .padding(.horizontal, 18).padding(.top, 26)
        .background(alignment: .bottom) { Ellipse().fill(hill).frame(height: 70).offset(y: 40).padding(.horizontal, -60) }
        .contentShape(.rect)
        .onTapGesture { chosen = g }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(g.name) #\(g.n). \(Say.span(g.died - g.born)). \(Epitaph.line(g))"))
        .accessibilityAddTraits(.isButton).accessibilityIdentifier("grave-\(g.n)")
    }

    /// The far end of the path, and the running joke.
    private var socket: some View {
        VStack(spacing: 8) {
            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 7).fill(Color(hex: 0xFFF6D6)).stroke(Tomb.ink, lineWidth: 4).frame(width: 46, height: 46)
                    .overlay { HStack(spacing: 10) { Capsule().fill(Tomb.ink).frame(width: 6, height: 15); Capsule().fill(Tomb.ink).frame(width: 6, height: 15) } }
                Rectangle().fill(Color(hex: 0xA67C4E)).stroke(Tomb.ink, lineWidth: 4).frame(width: 13, height: 60)
            }
            Text("The socket was right there.").font(.system(.footnote, design: .rounded, weight: .bold)).opacity(0.7)
        }
        .frame(maxWidth: .infinity).padding(.top, 54).padding(.bottom, 10)
        .accessibilityElement(children: .combine)
    }
}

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

    var asset: String {
        switch self {
        case .cracked: "StoneCracked"
        case .plank: "StonePlank"
        case .plain: "StonePlain"
        case .grand: "StoneGrand"
        case .gold: "StoneGold"
        }
    }
    /// Width and height of the picture when the scene is drawn at full size.
    var size: CGSize {
        switch self {
        case .cracked: CGSize(width: 76, height: 92)
        case .plank: CGSize(width: 103, height: 110)
        case .plain: CGSize(width: 96, height: 122)
        case .grand: CGSize(width: 104, height: 156)
        case .gold: CGSize(width: 130, height: 160)
        }
    }
    /// The blank face of the stone inside its picture, as fractions of it: the name is carved there.
    var face: CGRect {
        switch self {
        case .cracked: CGRect(x: 0.22, y: 0.27, width: 0.42, height: 0.38)
        case .plank: CGRect(x: 0.28, y: 0.4, width: 0.44, height: 0.42)
        case .plain: CGRect(x: 0.2, y: 0.16, width: 0.7, height: 0.52)
        case .grand: CGRect(x: 0.26, y: 0.32, width: 0.45, height: 0.44)
        case .gold: CGRect(x: 0.23, y: 0.22, width: 0.48, height: 0.5)
        }
    }
}

/// One grave: a drawn stone in Kevin's style, with the name and the number as real text on its face.
struct Tomb: View {
    var grave: Grave
    var stone: Stone
    var scale: CGFloat = 1

    static let ink = Color(hex: 0x141412)

    var body: some View {
        let s = stone.size, w = s.width * scale, h = s.height * scale, f = stone.face
        return ZStack(alignment: .bottom) {
            Ellipse().fill(Color(hex: 0x2A2330)).frame(width: w * 1.35, height: 26 * scale).offset(y: 9 * scale)
            Image(stone.asset).resizable().interpolation(.high).frame(width: w, height: h)
                .overlay(alignment: .topLeading) {
                    VStack(spacing: 1 * scale) {
                        Text(verbatim: grave.name).font(.system(size: 17 * scale, weight: .black, design: .rounded)).lineLimit(1).minimumScaleFactor(0.35)
                        Text(verbatim: "#\(grave.n)").font(.system(size: 12 * scale, weight: .heavy, design: .rounded)).opacity(0.7).lineLimit(1).minimumScaleFactor(0.5)
                    }
                    .foregroundStyle(Color(hex: 0x2B2430))
                    .frame(width: w * f.width, height: h * f.height)
                    .offset(x: w * f.minX, y: h * f.minY)
                }
        }
        .frame(width: max(w * 1.35, 120 * scale), height: h + 10 * scale)
        .accessibilityHidden(true)
        .environment(\.layoutDirection, .leftToRight) // the face of a stone is where it is drawn, in any language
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
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var ghostReady = false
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
                // Hung from the bottom of the heading: a title of two lines must not grow up into the moon.
                .background(alignment: .bottomTrailing) { sky.frame(height: 0, alignment: .top).offset(y: -84) }
                if let graves {
                    plot.overlay(alignment: .leading) { ghost.padding(.leading, 18).offset(y: 34) }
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

    /// The last one to go still hangs around. It drifts slowly and never quite leaves.
    private var ghost: some View {
        // The film has him float by itself; the still picture stands in until it is ready and for reduced motion.
        ZStack {
            Image("Ghost").resizable().interpolation(.high).scaledToFit().frame(height: 92).opacity(ghostReady ? 0 : 0.88)
            if !calm, DemoAPI.scene == nil, let film = Film.view("kevin-ghost", playing: chosen == nil, ready: $ghostReady) {
                film.frame(width: 174, height: 174).offset(x: -3, y: 2).opacity(ghostReady ? 0.9 : 0)
            }
        }
        .frame(width: 92, height: 100)
        .accessibilityHidden(true)
    }

    /// The living one's place, kept ready. It is the first thing a visitor sees.
    private var plot: some View {
        VStack(spacing: 6) {
            if let w = game.world, !w.isDead {
                Text("Reserved for \u{2066}\(w.name)\u{2069} #\(w.n)").font(.system(size: 14, weight: .black, design: .rounded)).foregroundStyle(Look.ink)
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
                if (g.flowers ?? 0) > 0 { Label { Text(verbatim: (g.flowers ?? 0).formatted()) } icon: { Image("Flower").resizable().scaledToFit().frame(height: 18) }.font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(Color(hex: 0xFF9D5C)) }
                if (g.candles ?? 0) > 0 { Label { Text(verbatim: (g.candles ?? 0).formatted()) } icon: { Image(systemName: "flame.fill") }.font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(Color(hex: 0xFFD23F)) }
            }
        }
        .frame(maxWidth: .infinity, alignment: left ? .leading : .trailing)
        return HStack(alignment: .bottom, spacing: 10) {
            let tomb = Tomb(grave: g, stone: stone).overlay(alignment: left ? .bottomTrailing : .bottomLeading) { if (g.candles ?? 0) > 0 { Candle(count: g.candles ?? 0, still: true).scaleEffect(0.7, anchor: .bottom).offset(y: -4) } }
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
            Image("SocketPost").resizable().interpolation(.high).scaledToFit().frame(height: 150)
            Text("The socket was right there.").font(.system(.footnote, design: .rounded, weight: .bold)).opacity(0.7)
        }
        .frame(maxWidth: .infinity).padding(.top, 54).padding(.bottom, 10)
        .accessibilityElement(children: .combine)
    }
}

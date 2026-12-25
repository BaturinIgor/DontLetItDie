import SwiftUI

/// The grave of one creature as a picture: its stone on the hill at night, what is carved on it, and its numbers below.
struct Gravestone: View {
    var grave: Grave
    var stone: Stone = .plain
    var flowers = 0
    var candles = 0
    /// The shared picture is a still, so its flame does not move.
    var still = false

    var body: some View {
        VStack(spacing: 14) {
            Tomb(grave: grave, stone: stone, scale: 1.75)
                .overlay(alignment: .bottom) { bouquet.offset(y: 6) }
                .overlay(alignment: .bottomTrailing) { if candles > 0 { Candle(count: candles, still: still).offset(x: -6, y: 4) } }
            VStack(spacing: 4) {
                Text("Lived \(Say.span(grave.died - grave.born))").font(.system(size: 20, weight: .black, design: .rounded))
                Text(verbatim: Epitaph.line(grave)).font(.system(size: 16, weight: .semibold, design: .rounded)).opacity(0.8).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 6)
            VStack(spacing: 7) {
                if grave.saves == 0 {
                    plaque("Presses", "0")
                } else {
                    plaque("Presses", grave.saves.formatted())
                    if grave.people > 0 { plaque("People", grave.people.formatted()) }
                    if let c = Say.country(grave.country) { plaque("Last pressed by", "\(Say.flag(grave.country ?? "")) \(c)") }
                    if let c = Say.country(grave.top) { plaque("Cared the most", "\(Say.flag(grave.top ?? "")) \(c)") }
                    if grave.revived > 0 { plaque("Brought back", grave.revived.formatted()) }
                }
                if candles > 0 { plaque("Candles", candles.formatted()) }
                plaque("Let down by", String(localized: "everyone else"))
            }
        }
        .foregroundStyle(Color(hex: 0xF6EEF2))
        .frame(width: 300)
        .environment(\.dynamicTypeSize, .large)
    }

    /// A few flowers at the foot of the stone: one, three or a heap, by how many were left.
    private var bouquet: some View {
        let n = flowers >= 10 ? 5 : flowers >= 3 ? 3 : flowers > 0 ? 1 : 0
        return HStack(spacing: -14) {
            ForEach(0..<n, id: \.self) { i in
                Image("Flower").resizable().interpolation(.high).scaledToFit().frame(height: 46)
                    .scaleEffect(x: i % 2 == 0 ? 1 : -1).rotationEffect(.degrees(Double(i - n / 2) * 9), anchor: .bottom)
            }
        }
        .accessibilityHidden(true)
    }

    private func plaque(_ name: LocalizedStringKey, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).opacity(0.75)
            Spacer(minLength: 10)
            Text(verbatim: value).fontWeight(.black).multilineTextAlignment(.trailing)
        }
        .font(.system(size: 16, weight: .semibold, design: .rounded))
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Color(hex: 0x342C39), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}

/// One to three candles by how many were lit. The flame sways slowly, so the grave is never quite still.
struct Candle: View {
    var count = 1
    var still = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let n = count >= 25 ? 3 : count >= 5 ? 2 : 1
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: still || calm || Film.frugal)) { t in
            let s = still || calm ? 0 : t.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: -8) {
                ForEach(0..<n, id: \.self) { i in
                    let sway = sin(s * 2.1 + Double(i) * 1.7), breath = sin(s * 3.3 + Double(i))
                    Image("Candle").resizable().interpolation(.high).scaledToFit().frame(height: [44.0, 34, 39][i])
                        .background(alignment: .top) {
                            // A gradient, not a blur: a blur under a moving opacity is filtered again on every frame.
                            Circle().fill(RadialGradient(colors: [Color(hex: 0xFFB13D), Color(hex: 0xFFB13D).opacity(0)], center: .center, startRadius: 2, endRadius: 29)).frame(width: 58, height: 58)
                                .opacity(0.5 + 0.18 * breath).scaleEffect(1 + 0.1 * sway).offset(y: -24)
                        }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct GravePage: View {
    var grave: Grave
    var stone: Stone = .plain
    /// Tells the graveyard that the count on a grave changed.
    var onFlower: (Int, Int) -> Void = { _, _ in }
    var onCandle: (Int, Int) -> Void = { _, _ in }
    @Environment(Game.self) private var game
    @Environment(\.dismiss) private var dismiss
    @State private var image: Image?
    @State private var flowers = 0
    @State private var left = false
    @State private var candles = 0
    @Environment(Shop.self) private var shop

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Text("Rest in peace").font(.system(.title, design: .rounded, weight: .black))
                    Spacer(minLength: 8)
                    Button { dismiss() } label: { Image(systemName: "xmark") }.buttonStyle(Pill(fill: Color(hex: 0x4A4051), ink: Color(hex: 0xF6EEF2), side: 13)).accessibilityLabel(Text("Close")).accessibilityIdentifier("close")
                }
                Gravestone(grave: grave, stone: stone, flowers: flowers, candles: candles).frame(maxWidth: .infinity)
                Button {
                    Task {
                        guard let n = try? await game.api.flower(grave.n) else { return }
                        withAnimation(.spring) { flowers = n; left = true }
                        onFlower(grave.n, n)
                        game.found(.respect)
                        Track.log("flower", ["creature": grave.n])
                    }
                } label: {
                    Group { if left { Text("\(flowers.formatted()) flowers lie here") } else { Text("Leave a flower") } }
                        .font(.system(.title3, design: .rounded, weight: .black)).frame(maxWidth: .infinity)
                }
                .buttonStyle(Pill(fill: Color(hex: 0xFFF6D6), ink: Look.wine, height: 60)).disabled(left).accessibilityIdentifier("flower")
                if !left, flowers > 0 { Text("\(flowers.formatted()) flowers lie here. One a day from each of us.").font(.system(.footnote, design: .rounded, weight: .semibold)).opacity(0.7) }
                Button {
                    Task {
                        Track.log("candle_tap", ["creature": grave.n])
                        guard await shop.candle(grave.n) else { return }
                        withAnimation(.spring) { candles = shop.lit?.n == grave.n ? shop.lit?.count ?? candles + 1 : candles + 1 }
                        onCandle(grave.n, candles)
                        Sound.play(.candle)
                    }
                } label: {
                    Text("Light a candle, \(shop.price("candle.1") ?? "")").font(.system(.title3, design: .rounded, weight: .black)).frame(maxWidth: .infinity)
                }
                .buttonStyle(Pill(fill: Color(hex: 0xFFD23F), ink: Look.wine, height: 60)).disabled(shop.buying).accessibilityIdentifier("candle")
                Group {
                    if candles > 0, let c = Say.country(grave.lit) { Text("\(candles.formatted()) candles burn here. The latest was lit in \(c). A candle stays for good and everyone sees it.") }
                    else { Text("A candle stays on \(grave.name)'s grave for good, and everyone in the world sees it burn.") }
                }
                .font(.system(.footnote, design: .rounded, weight: .semibold)).opacity(0.7).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                if let image {
                    ShareLink(item: image, message: Text(verbatim: game.link.absoluteString), preview: SharePreview(Text(verbatim: "Don't Let It Die"), image: image)) {
                        Text("Share the grave").font(.system(.title3, design: .rounded, weight: .black)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(Pill(fill: Look.coral, ink: Look.wine, height: 60))
                }
            }
            .padding(24)
        }
        .font(.system(.body, design: .rounded, weight: .medium))
        .foregroundStyle(Color(hex: 0xF6EEF2))
        .presentationBackground(Color(hex: 0x1F1A22))
        .onAppear { flowers = grave.flowers ?? 0; candles = grave.candles ?? 0 }
        .task { await shop.load() }
        .task(id: flowers + candles * 1_000_000) {
            let story = VStack(spacing: 22) {
                Gravestone(grave: grave, stone: stone, flowers: flowers, candles: candles, still: true)
                Text(verbatim: "Don't Let It Die").font(.system(size: 22, weight: .black, design: .rounded)).foregroundStyle(Color(hex: 0xF6EEF2))
            }
            .frame(width: 360, height: 640).background(Color(hex: 0x1F1A22))
            let r = ImageRenderer(content: story)
            r.scale = 3
            image = r.uiImage.map { Image(uiImage: $0) }
        }
    }
}

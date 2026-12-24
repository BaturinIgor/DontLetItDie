import SwiftUI

extension Card {
    /// The longer it lived, the rarer the card.
    var tier: Tier {
        let days = ((died ?? Date().timeIntervalSince1970 * 1000) - born) / 86_400_000
        return days >= 30 ? .mythic : days >= 7 ? .legendary : days >= 1 ? .rare : .common
    }
    var stage: Int {
        let days = ((died ?? Date().timeIntervalSince1970 * 1000) - born) / 86_400_000
        return [1.0, 7, 30, 100].filter { days >= $0 }.count
    }
    var line: String {
        if last { return String(localized: "Last hope. The only one in the world.") }
        if golden > 0 { return String(localized: "Golden moment") }
        return tier.title
    }
}

/// Everything a player keeps: cards of the creatures they saved, and badges.
struct CollectionView: View {
    enum Tab { case cards, badges }
    @State var tab = Tab.cards
    @Environment(Game.self) private var game
    @State private var cards: [Card]?
    @State private var failed = false
    @State private var chosen: Card?

    var body: some View {
        Page(title: "Collection") {
            Picker("Collection", selection: $tab) {
                Text("Cards").tag(Tab.cards)
                Text("Badges").tag(Tab.badges)
            }
            .pickerStyle(.segmented)
            if tab == .badges { BadgesView() } else { album }
        }
        .task(id: failed) {
            guard cards == nil, !failed else { return }
            do { cards = try await game.api.cards() } catch { failed = true }
        }
        .sheet(item: $chosen) { c in CardPage(card: c).environment(game).presentationDragIndicator(.visible) }
    }

    @ViewBuilder private var album: some View {
        Text("Save a creature and you get its card. Once it is gone, nobody can get that card any more. They are never for sale.")
        if let cards {
            if cards.isEmpty { Text("No cards yet. Press the button to get your first one.").font(.system(.headline, design: .rounded, weight: .heavy)) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 14)], spacing: 14) {
                ForEach(cards) { c in
                    Button { chosen = c } label: { CardFace(card: c) }.buttonStyle(.plain).accessibilityIdentifier("card-\(c.n)")
                }
            }
        } else if failed {
            Button { failed = false } label: { Text("Try again").frame(maxWidth: .infinity) }.buttonStyle(Pill(fill: Color(hex: 0xF2DFA0)))
        } else { ProgressView().frame(maxWidth: .infinity) }
    }
}

/// Drawn at one size and scaled, so that the small one, the large one and the shared one are the same picture.
struct CardFace: View {
    var card: Card
    /// Where the light falls: from -1 to 1.
    var tilt = CGSize.zero

    var body: some View {
        Color.clear.aspectRatio(5 / 7, contentMode: .fit)
            .overlay { GeometryReader { g in face.scaleEffect(g.size.width / 300, anchor: .topLeading) } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(card.name) #\(card.n). \(card.line). Card \(card.no) of \(card.edition)."))
    }

    private var special: Bool { card.golden > 0 || card.last }

    private var face: some View {
        let t = card.tier
        let edge: [Color] = card.last ? [Color(hex: 0x2B0A10), Color(hex: 0xE0263A), Color(hex: 0x2B0A10)] : card.golden > 0 ? [Color(hex: 0xFFF3B0), Color(hex: 0xD98A00), Color(hex: 0xFFE27A)] : [t.light, t.dark]
        return VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: card.name).font(.system(size: 30, weight: .black, design: .rounded)).lineLimit(1).minimumScaleFactor(0.5)
                Spacer(minLength: 6)
                Text(verbatim: "#\(card.n)").font(.system(size: 20, weight: .heavy, design: .rounded))
            }
            Creature(mood: .happy, stage: card.stage, outfit: card.golden > 0 ? .gold : nil)
                .padding(18).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(LinearGradient(colors: [t.light.opacity(0.75), t.light.opacity(0.25)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 18))
            VStack(spacing: 3) {
                Text(verbatim: card.line).font(.system(size: 21, weight: .black, design: .rounded)).foregroundStyle(card.last ? Look.red : t.dark).multilineTextAlignment(.center).minimumScaleFactor(0.7)
                Group {
                    if card.gone { Text("Lived \(Say.span((card.died ?? card.born) - card.born))") } else { Text("Still alive") }
                }
                .font(.system(size: 17, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                Text("\(card.no) of \(card.edition)").font(.system(size: 17, weight: .bold, design: .rounded)).monospacedDigit()
            }
            .frame(height: 100)
        }
        .foregroundStyle(Look.wine)
        .padding(16)
        .frame(width: 276, height: 396)
        .background(.white, in: .rect(cornerRadius: 24))
        .frame(width: 300, height: 420)
        .background(LinearGradient(colors: edge, startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 32))
        .overlay { if t.rawValue >= Tier.legendary.rawValue || special { foil } }
        .clipShape(.rect(cornerRadius: 32))
        .environment(\.dynamicTypeSize, .large)
    }

    private var foil: some View {
        let x = 0.5 + tilt.width / 2, y = 0.5 + tilt.height / 2
        return LinearGradient(colors: [.clear, Color(hex: 0x8FD3F4).opacity(0.35), .white.opacity(0.6), Color(hex: 0xFF9BD2).opacity(0.35), .clear],
                              startPoint: UnitPoint(x: x - 0.45, y: y - 0.45), endPoint: UnitPoint(x: x + 0.45, y: y + 0.45))
            .allowsHitTesting(false)
    }
}

/// One card, large. It follows the finger.
struct CardPage: View {
    var card: Card
    @Environment(Game.self) private var game
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var tilt = CGSize.zero
    @State private var image: Image?

    var body: some View {
        Page(title: "Your card") {
            CardFace(card: card, tilt: tilt)
                .frame(maxWidth: 300).shadow(color: .black.opacity(0.25), radius: 14, y: 8)
                .rotation3DEffect(.degrees(still ? 0 : tilt.width * 16), axis: (x: 0, y: 1, z: 0))
                .rotation3DEffect(.degrees(still ? 0 : -tilt.height * 16), axis: (x: 1, y: 0, z: 0))
                .gesture(DragGesture(minimumDistance: 4)
                    .onChanged { d in tilt = CGSize(width: max(-1, min(1, d.translation.width / 130)), height: max(-1, min(1, d.translation.height / 130))) }
                    .onEnded { _ in withAnimation(.spring(duration: 0.6, bounce: 0.5)) { tilt = .zero } })
                .frame(maxWidth: .infinity)
            if card.gone { Text("Your presses: \(card.saves). This card can no longer be earned.") }
            else { Text("Your presses so far: \(card.saves). The longer it lives, the rarer your card.") }
            if let image {
                ShareLink(item: image, message: Text(verbatim: game.link.absoluteString), preview: SharePreview(Text(verbatim: "Don't Let It Die"), image: image)) {
                    Text("Share the card").font(.system(.title3, design: .rounded, weight: .black)).frame(maxWidth: .infinity)
                }
                .buttonStyle(Pill(fill: Look.coral, ink: Look.wine, height: 60))
            }
        }
        .task {
            let story = VStack(spacing: 26) {
                CardFace(card: card).frame(width: 290)
                Text(verbatim: "Don't Let It Die").font(.system(size: 22, weight: .black, design: .rounded)).foregroundStyle(Look.wine)
            }
            .frame(width: 360, height: 640).background(Look.of(.happy).sky)
            let r = ImageRenderer(content: story)
            r.scale = 3
            image = r.uiImage.map { Image(uiImage: $0) }
        }
    }
}

import SwiftUI

/// The grave of one creature as a picture: its stone on the hill at night, what is carved on it, and its numbers below.
struct Gravestone: View {
    var grave: Grave
    var stone: Stone = .plain
    var flowers = 0

    var body: some View {
        VStack(spacing: 14) {
            Tomb(grave: grave, stone: stone, scale: 1.7, lines: [String(localized: "Lived \(Say.span(grave.died - grave.born))"), Epitaph.line(grave)])
                .overlay(alignment: .bottom) { bouquet.offset(y: 6) }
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
        return HStack(spacing: -3) {
            ForEach(0..<n, id: \.self) { i in
                Image(systemName: "camera.macro").font(.system(size: 24, weight: .black)).foregroundStyle(Color(hex: i % 2 == 0 ? 0xFF9D5C : 0xFFF6D6))
                    .rotationEffect(.degrees(Double(i - n / 2) * 12)).shadow(color: Tomb.ink, radius: 0, x: 0, y: 2)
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

struct GravePage: View {
    var grave: Grave
    var stone: Stone = .plain
    /// Tells the graveyard that the count on a grave changed.
    var onFlower: (Int, Int) -> Void = { _, _ in }
    @Environment(Game.self) private var game
    @Environment(\.dismiss) private var dismiss
    @State private var image: Image?
    @State private var flowers = 0
    @State private var left = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Text("Rest in peace").font(.system(.title, design: .rounded, weight: .black))
                    Spacer(minLength: 8)
                    Button { dismiss() } label: { Image(systemName: "xmark") }.buttonStyle(Pill(fill: Color(hex: 0x4A4051), ink: Color(hex: 0xF6EEF2), side: 13)).accessibilityLabel(Text("Close")).accessibilityIdentifier("close")
                }
                Gravestone(grave: grave, stone: stone, flowers: flowers).frame(maxWidth: .infinity)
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
        .onAppear { flowers = grave.flowers ?? 0 }
        .task(id: flowers) {
            let story = VStack(spacing: 22) {
                Gravestone(grave: grave, stone: stone, flowers: flowers)
                Text(verbatim: "Don't Let It Die").font(.system(size: 22, weight: .black, design: .rounded)).foregroundStyle(Color(hex: 0xF6EEF2))
            }
            .frame(width: 360, height: 640).background(Color(hex: 0x1F1A22))
            let r = ImageRenderer(content: story)
            r.scale = 3
            image = r.uiImage.map { Image(uiImage: $0) }
        }
    }
}

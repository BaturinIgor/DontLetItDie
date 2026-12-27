import SwiftUI

struct WardrobeView: View {
    @Environment(Game.self) private var game
    @Environment(Shop.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @State private var chosen = Outfit.tophat

    var body: some View {
        let w = game.world, total = w?.total ?? 0, name = w?.name ?? "Kevin"
        Page(title: "Wardrobe") {
            Text("There is only one creature, so whatever it wears, the whole world sees.")
            Text("Dress \(name) for a day").font(.system(.title3, design: .rounded, weight: .black)).accessibilityAddTraits(.isHeader)
            HStack(spacing: 10) {
                ForEach(Outfit.allCases.filter { $0.needs == nil }) { o in
                    Button { chosen = o } label: { tile(o, open: true).overlay { if chosen == o { RoundedRectangle(cornerRadius: 22).strokeBorder(Look.red, lineWidth: 4) } } }
                        .buttonStyle(.plain).accessibilityAddTraits(chosen == o ? .isSelected : [])
                }
            }
            Button { Task { if await shop.dress(chosen) { dismiss() } } } label: {
                Group {
                    if shop.buying { ProgressView().tint(Look.wine) }
                    else if let p = shop.price("outfit.1") { Text("Dress \(name), \(p)") }
                    else { Text("Dress \(name)") }
                }
                .font(.system(.title3, design: .rounded, weight: .black)).frame(maxWidth: .infinity)
            }
            .buttonStyle(Pill(fill: Look.coral, ink: Look.wine, height: 60)).disabled(shop.buying).accessibilityIdentifier("dress")
            Group {
                if let free = w?.wardrobeFree, free > game.now { Text("It is already dressed. Yours goes on in \(Say.span(free - game.now)) and stays for 24 hours.") }
                else { Text("Goes on right away and stays for 24 hours. Everyone sees which country it came from.") }
            }
            .font(.system(.footnote, design: .rounded))
            Text("Unlocked by everyone together").font(.system(.title3, design: .rounded, weight: .black)).accessibilityAddTraits(.isHeader)
            if let goal = w?.goal {
                ProgressView(value: min(1, Double(total) / Double(goal))).tint(Look.red)
                Text("\(total) of \(goal) presses until the next one").monospacedDigit()
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                ForEach(Outfit.allCases.filter { $0.needs != nil }) { o in tile(o, open: total >= o.needs!) }
            }
            Text("It wears the unlocked ones in turn, a new one every day.").font(.system(.footnote, design: .rounded))
        }
        .task { await shop.load() }
    }

    private func tile(_ o: Outfit, open: Bool) -> some View {
        VStack(spacing: 6) {
            // What is still locked is shown as it will look, only paler: a blacked-out shape of layered pictures turned to mud.
            Creature(mood: .happy, stage: 1, shadow: false, outfit: o)
                .padding(.top, 16).padding(.horizontal, 6) // a tall hat stands above his picture and has to stay inside the tile
                .saturation(open ? 1 : 0.15).opacity(open ? 1 : 0.5)
            if open {
                Text(verbatim: o.title)
                    .font(.system(.footnote, design: .rounded, weight: .bold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            } else {
                Label { Text(verbatim: (o.needs ?? 0).formatted(.number.notation(.compactName))) } icon: { Image(systemName: "lock.fill") }
                    .font(.system(.footnote, design: .rounded, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8).opacity(0.7)
            }
        }
        .padding(10).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Look.of(.happy).sky.opacity(open ? 1 : 0.55), in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(open ? Text(verbatim: o.title) : Text("\(o.title), locked"))
    }
}

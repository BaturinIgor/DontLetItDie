import SwiftUI

/// Everything the world remembers about one creature.
struct Gravestone: View {
    var grave: Grave

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text(verbatim: grave.name).font(.system(size: 40, weight: .black, design: .rounded)).lineLimit(1).minimumScaleFactor(0.5)
                Text(verbatim: "#\(grave.n)").font(.system(size: 20, weight: .heavy, design: .rounded))
                Text("Lived \(Say.span(grave.died - grave.born))").font(.system(size: 19, weight: .bold, design: .rounded)).multilineTextAlignment(.center)
            }
            Rectangle().fill(Color(hex: 0x6F6679)).frame(height: 3)
            if grave.saves == 0 {
                Text("Nobody pressed. Not one of us.").font(.system(size: 19, weight: .bold, design: .rounded)).multilineTextAlignment(.center)
            } else {
                VStack(spacing: 9) {
                    row("Presses", grave.saves.formatted())
                    if grave.people > 0 { row("People", grave.people.formatted()) }
                    if let c = Say.country(grave.first) { row("First press", c) }
                    if let c = Say.country(grave.country) { row("Last press", c) }
                    if let c = Say.country(grave.top) { row("Cared the most", c) }
                    if grave.revived > 0 { row("Brought back", grave.revived.formatted()) }
                }
            }
        }
        .foregroundStyle(Color(hex: 0x2B2430))
        .padding(.horizontal, 22).padding(.top, 58).padding(.bottom, 28)
        .frame(width: 300)
        .background(LinearGradient(colors: [Color(hex: 0xD8D2DF), Color(hex: 0xA49BB0)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(topLeadingRadius: 140, bottomLeadingRadius: 12, bottomTrailingRadius: 12, topTrailingRadius: 140))
        .environment(\.dynamicTypeSize, .large)
    }

    private func row(_ name: LocalizedStringKey, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name)
            Spacer(minLength: 10)
            Text(verbatim: value).fontWeight(.black).multilineTextAlignment(.trailing)
        }
        .font(.system(size: 17, weight: .semibold, design: .rounded))
        .accessibilityElement(children: .combine)
    }
}

struct GravePage: View {
    var grave: Grave
    @Environment(Game.self) private var game
    @State private var image: Image?

    var body: some View {
        Page(title: "Rest in peace") {
            Gravestone(grave: grave).frame(maxWidth: .infinity)
            if let image {
                ShareLink(item: image, message: Text(verbatim: game.link.absoluteString), preview: SharePreview(Text(verbatim: "Don't Let It Die"), image: image)) {
                    Text("Share the grave").font(.system(.title3, design: .rounded, weight: .black)).frame(maxWidth: .infinity)
                }
                .buttonStyle(Pill(fill: Look.coral, ink: Look.wine, height: 60))
            }
        }
        .task {
            let story = VStack(spacing: 26) {
                Gravestone(grave: grave)
                Text(verbatim: "Don't Let It Die").font(.system(size: 22, weight: .black, design: .rounded)).foregroundStyle(Look.of(.dead).ink)
            }
            .frame(width: 360, height: 640).background(Look.of(.dead).sky)
            let r = ImageRenderer(content: story)
            r.scale = 3
            image = r.uiImage.map { Image(uiImage: $0) }
        }
    }
}

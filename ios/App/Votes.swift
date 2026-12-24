import SwiftUI

enum Topic: String, CaseIterable, Identifiable {
    case outfit, name, danger
    var id: String { rawValue }

    var question: String {
        switch self {
        case .outfit: String(localized: "What should it wear tomorrow?")
        case .name: String(localized: "What do we call the next one?")
        case .danger: String(localized: "An hour of danger?")
        }
    }
    var detail: String {
        switch self {
        case .outfit: String(localized: "The winner is worn for a day.")
        case .name: String(localized: "The next free creature gets the winning name.")
        case .danger: String(localized: "For one hour the timer is half as long and every press earns twice the leaves.")
        }
    }
    func label(_ option: String) -> String {
        switch self {
        case .outfit: Outfit(rawValue: option)?.title ?? option
        case .name: option
        case .danger: option == "yes" ? String(localized: "Yes, let it sweat") : String(localized: "No, leave it alone")
        }
    }
}

struct VotesView: View {
    @Environment(Game.self) private var game
    @Environment(Shop.self) private var shop
    @State private var topic = Topic.danger
    @State private var sending = false
    private static let cost = 20

    var body: some View {
        let now = game.now, poll = game.world?.poll, leaves = game.me?.leaves ?? 0
        let open = poll.map { $0.until > now && $0.result == nil } ?? false
        Page(title: "The world decides") {
            if let poll, let t = Topic(rawValue: poll.kind) { ballot(poll, t, open, now) }
            if !open { start(leaves) }
            HStack(spacing: 10) {
                Image(systemName: "leaf.fill").foregroundStyle(Color(hex: 0x2E7D4F))
                Text("You have \(leaves) leaves").font(.system(.headline, design: .rounded, weight: .heavy))
            }
            Text("A press earns one, or two from the 7th day in a row. A watch shift earns three more. Voting is free. Starting a vote takes \(Self.cost) leaves.").font(.system(.footnote, design: .rounded))
            Button { Task { await shop.leaves() } } label: {
                Group {
                    if shop.buying { ProgressView().tint(Look.ink) }
                    else if let p = shop.price("leaves.20") { Text("Get 20 leaves, \(p)") }
                    else { Text("Get 20 leaves") }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(Pill(fill: Color(hex: 0xF2DFA0))).disabled(shop.buying)
        }
        .task { await shop.load() }
    }

    private func ballot(_ p: World.Poll, _ t: Topic, _ open: Bool, _ now: Double) -> some View {
        let sum = max(1, p.counts.values.reduce(0, +)), mine = game.me?.voted, show = !open || mine != nil
        return VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: t.question).font(.system(.title2, design: .rounded, weight: .black)).fixedSize(horizontal: false, vertical: true)
            Text(verbatim: t.detail)
            ForEach(p.options, id: \.self) { o in
                let part = Double(p.counts[o] ?? 0) / Double(sum)
                Button {
                    sending = true
                    Task { await game.run { try await game.api.vote(p.id, o) }; sending = false }
                } label: {
                    HStack {
                        if mine == o { Image(systemName: "checkmark") }
                        Text(verbatim: t.label(o)).multilineTextAlignment(.leading)
                        Spacer()
                        if show { Text(part, format: .percent.precision(.fractionLength(0))).monospacedDigit() }
                    }
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .padding(.horizontal, 18).frame(maxWidth: .infinity, minHeight: 56)
                    .background(alignment: .leading) {
                        GeometryReader { g in Color.white; if show { (p.result == o || mine == o ? Look.coral.opacity(0.55) : Color(hex: 0xF2DFA0)).frame(width: g.size.width * part) } }
                    }
                    .clipShape(.rect(cornerRadius: 20))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain).disabled(show || sending).accessibilityIdentifier("vote-\(o)")
            }
            Group {
                if open {
                    if let c = p.country { Text("Ends in \(Say.span(p.until - now)). Started by \(Say.someone(c)).") } else { Text("Ends in \(Say.span(p.until - now)).") }
                } else { Text("This vote is over.") }
            }
            .font(.system(.footnote, design: .rounded))
        }
    }

    private func start(_ leaves: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ask the world").font(.system(.title3, design: .rounded, weight: .black)).accessibilityAddTraits(.isHeader)
            ForEach(Topic.allCases) { t in
                Button { topic = t } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: t.question).font(.system(.headline, design: .rounded, weight: .heavy))
                        Text(verbatim: t.detail).font(.system(.subheadline, design: .rounded))
                    }
                    .multilineTextAlignment(.leading).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white, in: .rect(cornerRadius: 20))
                    .overlay { if topic == t { RoundedRectangle(cornerRadius: 20).strokeBorder(Look.red, lineWidth: 4) } }
                }
                .buttonStyle(.plain).accessibilityAddTraits(topic == t ? .isSelected : [])
            }
            Button {
                sending = true
                Task { await game.run { try await game.api.startPoll(topic.rawValue) }; sending = false }
            } label: { Text("Start the vote for \(Self.cost) leaves").font(.system(.title3, design: .rounded, weight: .black)).frame(maxWidth: .infinity) }
                .buttonStyle(Pill(fill: Look.coral, ink: Look.wine, height: 60)).disabled(leaves < Self.cost || sending).accessibilityIdentifier("startVote")
        }
    }
}

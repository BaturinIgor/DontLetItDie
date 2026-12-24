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

/// What the world is busy with today: one vote, one golden moment, one race.
struct TodayView: View {
    @Environment(Game.self) private var game
    @Environment(Shop.self) private var shop
    @State private var topic: Topic?
    @State private var sending = false

    var body: some View {
        let now = game.now, w = game.world, leaves = game.me?.leaves ?? 0
        Page(title: "The world today") {
            if let poll = w?.poll, let t = Topic(rawValue: poll.kind) { ballot(poll, t, poll.until > now && poll.result == nil, now) }
            golden(w?.golden)
            race(w)
            next(w, leaves)
        }
        .task { await shop.load() }
    }

    private func title(_ t: LocalizedStringKey) -> some View {
        Text(t).font(.system(.title2, design: .rounded, weight: .black)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).padding(.top, 8)
    }

    @ViewBuilder private func golden(_ g: World.Golden?) -> some View {
        title("The golden moment")
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "sparkles").font(.system(size: 30, weight: .bold)).foregroundStyle(Color(hex: 0xB87200)).frame(width: 40)
            Group {
                if g?.found != nil { Text("Caught today by \(Say.someone(g?.country)). A new one hides tomorrow.") }
                else { Text("Still out there. Once a day, at a secret time, the next press turns to gold: a golden card and 10 leaves. Press now, or wait for it?") }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color(hex: 0xFFF3B0), Color(hex: 0xFFD75E)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 20))
    }

    @ViewBuilder private func race(_ w: World?) -> some View {
        if let w, !w.countries.isEmpty {
            title("Who saves \(w.name) most")
            VStack(spacing: 10) {
                ForEach(Array(w.countries.enumerated()), id: \.element.country) { i, c in place(i + 1, c.country, c.saves) }
                if let p = game.me?.place, p.place > w.countries.count { Divider(); place(p.place, p.country, p.saves) }
            }
            .padding(16).background(.white, in: .rect(cornerRadius: 20))
            Text("The winner goes on the gravestone.").font(.system(.footnote, design: .rounded))
        }
    }

    private func place(_ n: Int, _ code: String, _ saves: Int) -> some View {
        let mine = code == game.me?.place?.country
        return HStack(spacing: 12) {
            Text(verbatim: "\(n)").monospacedDigit().frame(minWidth: 24, alignment: .leading)
            Text(verbatim: Say.country(code) ?? code)
            Spacer(minLength: 8)
            Text(saves, format: .number).monospacedDigit()
        }
        .font(.system(.body, design: .rounded, weight: mine ? .black : .semibold))
        .foregroundStyle(mine ? Look.red : Look.ink)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func next(_ w: World?, _ leaves: Int) -> some View {
        let running = w?.poll?.kind
        title("What do we vote on next?")
        Text("One vote a day. The question with the most leaves is asked next, and the others keep theirs. Leaves choose the question, never the answer.")
        ForEach(Topic.allCases) { t in
            Button { topic = t } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: t.question).font(.system(.headline, design: .rounded, weight: .heavy))
                        Text(verbatim: t.rawValue == running ? String(localized: "On today, so not tomorrow.") : t.detail).font(.system(.subheadline, design: .rounded))
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Label { Text(w?.pool[t.rawValue] ?? 0, format: .number).monospacedDigit() } icon: { Image(systemName: "leaf.fill").foregroundStyle(Color(hex: 0x2E7D4F)) }
                        .font(.system(.headline, design: .rounded, weight: .heavy))
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(.white, in: .rect(cornerRadius: 20))
                .overlay { if topic == t { RoundedRectangle(cornerRadius: 20).strokeBorder(Look.red, lineWidth: 4) } }
            }
            .buttonStyle(.plain).accessibilityAddTraits(topic == t ? .isSelected : []).accessibilityIdentifier("topic-\(t.rawValue)")
        }
        HStack(spacing: 10) {
            ForEach([1, 5, 20], id: \.self) { n in
                Button {
                    guard let topic else { return }
                    sending = true
                    Task { await game.run { try await game.api.back(topic.rawValue, leaves: n) }; sending = false }
                } label: { Text("Give \(n)").frame(maxWidth: .infinity) }
                    .buttonStyle(Pill(fill: Look.coral, ink: Look.wine, side: 8, height: 54)).disabled(topic == nil || leaves < n || sending).accessibilityIdentifier("give-\(n)")
            }
        }
        HStack(spacing: 10) {
            Image(systemName: "leaf.fill").foregroundStyle(Color(hex: 0x2E7D4F))
            Text("You have \(leaves) leaves").font(.system(.headline, design: .rounded, weight: .heavy))
        }
        Text("A press earns one, or two from the 7th day in a row. A watch shift earns three more.").font(.system(.footnote, design: .rounded))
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

    private func ballot(_ p: World.Poll, _ t: Topic, _ open: Bool, _ now: Double) -> some View {
        let sum = max(1, p.counts.values.reduce(0, +)), mine = game.me?.voted, show = !open || mine != nil
        return VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: t.question).font(.system(.title2, design: .rounded, weight: .black)).fixedSize(horizontal: false, vertical: true)
            Text(verbatim: t.detail)
            ForEach(p.options, id: \.self) { o in
                let part = Double(p.counts[o] ?? 0) / Double(sum)
                Button {
                    sending = true
                    Task { await game.run { try await game.api.vote(p.id, o) }; Track.log("vote"); sending = false }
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
                if open { Text("Ends in \(Say.span(p.until - now)).") } else { Text("This vote is over.") }
            }
            .font(.system(.footnote, design: .rounded))
        }
    }
}

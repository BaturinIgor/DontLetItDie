import SwiftUI

struct Page<Content: View>: View {
    var title: LocalizedStringKey
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    Text(title).font(.system(.title, design: .rounded, weight: .black)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button { dismiss() } label: { Image(systemName: "xmark") }.buttonStyle(Pill(fill: Color(hex: 0xF2DFA0), side: 13)).accessibilityLabel(Text("Close")).accessibilityIdentifier("close")
                }
                content
            }
            .padding(24)
        }
        .font(.system(.body, design: .rounded, weight: .medium))
        .foregroundStyle(Look.ink)
        .presentationBackground(Look.paper)
    }
}

struct BuyView: View {
    @Environment(Game.self) private var game
    @Environment(Shop.self) private var shop
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let id = game.world?.revive?.product ?? "revive.1"
        let spare = (game.me?.credits ?? 0) > 0
        let pool = game.world?.revive.flatMap { $0.pool ? $0 : nil }
        Page(title: pool == nil ? "Bring \(game.world?.name ?? "Kevin") back for everyone?" : "Bring \(game.world?.name ?? "Kevin") back together?") {
            if let pool {
                Text("This time it takes \(pool.need ?? 0) people, and \(pool.have ?? 0) are in. Each puts in one life, and each one who joins adds a minute. If the world falls short, you keep your life for the next time.")
            } else {
                Text("The whole world gets \(game.world?.name ?? "") back, and everyone sees which country it was. It is safe for an hour after that.")
            }
            Button {
                Task { if await shop.revive() { dismiss() } }
            } label: {
                Group {
                    if shop.buying { ProgressView().tint(Look.wine) }
                    else if spare { Text("Use your saved life") }
                    else if let price = shop.price(id) { if pool != nil { Text("Join the rescue, \(price)") } else { Text("Bring it back, \(price)") } }
                    else { Text("Bring it back") }
                }
                .font(.system(.title3, design: .rounded, weight: .black)).frame(maxWidth: .infinity)
            }
            .buttonStyle(Pill(fill: Look.coral, ink: Look.wine, height: 60)).disabled(shop.buying).accessibilityIdentifier("pay")
            Button { dismiss() } label: { Text("Not my problem").frame(maxWidth: .infinity) }.buttonStyle(Pill(fill: Color(hex: 0xF2DFA0)))
            Text("One-time purchase. If someone else is faster, your life is kept for the next time.").font(.system(.footnote, design: .rounded))
        }
        .presentationDetents([.medium, .large])
        .task { await shop.load() }
        .onChange(of: game.world?.isDead) { if game.world?.isDead == false, !shop.buying { dismiss() } }
    }
}

struct NameView: View {
    @Environment(Game.self) private var game
    @Environment(Shop.self) private var shop
    @State private var name = ""
    @FocusState private var typing: Bool

    private var valid: Bool { name.trimmingCharacters(in: .whitespaces).wholeMatch(of: /[\p{L}\p{M}][\p{L}\p{M} .'\-]{1,11}/) != nil }

    var body: some View {
        let mine = game.me?.names ?? [], rejected = mine.contains { $0.status == "rejected" }
        Page(title: "Name a future creature") {
            Text("Your name joins the queue, and the next free creature gets it. The whole world will have to say it. A person checks every name first.")
            TextField("Name", text: $name).focused($typing).autocorrectionDisabled().textInputAutocapitalization(.words).submitLabel(.done)
                .font(.system(.title2, design: .rounded, weight: .bold)).padding(16)
                .background(.white, in: .rect(cornerRadius: 18)).accessibilityIdentifier("nameField")
            Text("2 to 12 letters").font(.system(.footnote, design: .rounded))
            Button {
                typing = false
                Task { if await shop.name(name.trimmingCharacters(in: .whitespaces), paid: rejected) { name = "" } }
            } label: {
                Group {
                    if shop.buying { ProgressView().tint(Look.wine) }
                    else if rejected { Text("Send the new name") }
                    else if let price = shop.price("name.1") { Text("Name it, \(price)") }
                    else { Text("Name it") }
                }
                .font(.system(.title3, design: .rounded, weight: .black)).frame(maxWidth: .infinity)
            }
            .buttonStyle(Pill(fill: Look.coral, ink: Look.wine, height: 60)).disabled(!valid || shop.buying)
            ForEach(Array(mine.enumerated()), id: \.offset) { _, n in
                HStack {
                    Text(verbatim: n.name).font(.system(.headline, design: .rounded, weight: .heavy))
                    Spacer()
                    switch n.status {
                    case "pending": Text("Being checked")
                    case "approved": Text("In the queue")
                    case "rejected": Text("Pick another, it is paid for")
                    default: Text("Has hatched")
                    }
                }
                .font(.system(.subheadline, design: .rounded))
            }
        }
        .task { await shop.load() }
    }
}

struct YardView: View {
    var open: (Sheet) -> Void
    @Environment(Game.self) private var game
    @State private var graves: [Grave]?
    @State private var flowers: Set<Int> = []
    @State private var failed = false
    @State private var chosen: Grave?

    var body: some View {
        Page(title: "They trusted us") {
            if let graves {
                if graves.isEmpty { Text("Nobody has died yet. Let's keep it that way.") }
                ForEach(graves) { g in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(verbatim: "\(g.name) #\(g.n)").font(.system(.headline, design: .rounded, weight: .heavy))
                            if flowers.contains(g.n) { Image(systemName: "camera.macro").foregroundStyle(Look.red).transition(.scale).accessibilityLabel(Text("A flower")) }
                            Spacer()
                            Text(verbatim: Say.span(g.died - g.born)).multilineTextAlignment(.trailing)
                        }
                        epitaph(g).font(.system(.subheadline, design: .rounded))
                    }
                    .accessibilityElement(children: .combine)
                    .contentShape(.rect)
                    .onTapGesture { chosen = g }
                    .accessibilityAddTraits(.isButton).accessibilityIdentifier("grave-\(g.n)")
                    .onLongPressGesture { withAnimation(.spring) { _ = flowers.insert(g.n) }; game.found(.respect) }
                    Divider().overlay(Color(hex: 0xD9C27A))
                }
            } else if failed {
                Text("The graveyard is closed right now. Try again later.")
            } else { ProgressView().frame(maxWidth: .infinity) }
            Button { open(.name) } label: { Text("Name a future creature").frame(maxWidth: .infinity) }.buttonStyle(Pill(fill: Color(hex: 0xF2DFA0)))
        }
        .task { do { graves = try await game.api.graves() } catch { failed = true } }
        .sheet(item: $chosen) { g in GravePage(grave: g).environment(game).presentationDragIndicator(.visible) }
    }

    private func epitaph(_ g: Grave) -> Text {
        if g.saves == 0 { return Text("Last press: nobody. Not one of us.") }
        if g.revived > 1 { return Text("Brought back \(g.revived) times. Died anyway.") }
        if g.revived == 1 { return Text("Brought back once. Died anyway.") }
        if let top = Say.country(g.top) { return Text("Saved \(g.saves) times, most of all by \(top). Last by \(Say.someone(g.country)).") }
        return Text("Saved \(g.saves) times. Last by \(Say.someone(g.country)).")
    }
}

struct AboutView: View {
    @Environment(Game.self) private var game
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var watching = false
    @State private var confirm = false

    var body: some View {
        Page(title: "Settings") {
            VStack(alignment: .leading, spacing: 8) {
                Text("How it works").font(.system(.headline, design: .rounded, weight: .heavy))
                Text("There is one creature for the whole world. If nobody presses before the timer runs out, it dies. Everyone gets one press a day. The more people play, the shorter the timer.")
            }
            Button {
                Task {
                    if await Watch.undecided() { watching = await Watch.ask() }
                    else if let u = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(u) }
                }
            } label: { HStack { Text("Watch shifts"); Spacer(); if watching { Text("On") } else { Text("Off") } }.frame(maxWidth: .infinity) }
            Link(destination: Server.base.appending(path: "privacy")) { Text("Privacy").frame(maxWidth: .infinity, alignment: .leading) }
            Link(destination: Server.base.appending(path: "terms")) { Text("Terms").frame(maxWidth: .infinity, alignment: .leading) }
            Link(destination: Server.base.appending(path: "support")) { Text("Support").frame(maxWidth: .infinity, alignment: .leading) }
            if let mail = URL(string: "mailto:dawnwell.app+dontletitdie@gmail.com?subject=Report%20a%20name") {
                Link(destination: mail) { Text("Report a name").frame(maxWidth: .infinity, alignment: .leading) }
            }
            if Server.test {
                Button { Task { _ = await game.run { try await game.api.drain() }; dismiss() } } label: { Text(verbatim: "Test world: drain the battery").frame(maxWidth: .infinity, alignment: .leading) }
            }
            Button { confirm = true } label: { Text("Delete my data").frame(maxWidth: .infinity, alignment: .leading) }
        }
        .buttonStyle(Pill(fill: Color(hex: 0xF2DFA0)))
        .task { watching = await Watch.allowed() }
        .confirmationDialog("Delete everything the server knows about you?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task {
                    do { try await game.api.forgetMe(); Track.reset(); dismiss(); await game.refresh() } catch { game.notice = String(localized: "That did not work. Try again.") }
                }
            }
        } message: { Text("Your saves, rank, cards, badges, leaves, saved lives and names in the queue will be gone.") }
    }
}

/// A 9:16 picture for stories.
struct StoryCard: View {
    var world: World
    var result: (left: Double, rank: Rank)?
    var badge: Badge?
    var share: Double?
    /// How the sharer's own country did.
    var mine: Me.Place?

    var body: some View {
        if let badge { medal(badge) } else { creature }
    }

    private func medal(_ b: Badge) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: b.title).font(.system(size: 50, weight: .black, design: .rounded)).minimumScaleFactor(0.5)
            Text(verbatim: b.secret ? String(localized: "Secret badge. I am not telling you how.") : b.how).font(.system(size: 20, weight: .bold, design: .rounded))
            Medal(badge: b, size: 220).frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(verbatim: [b.tier.title, rarity(share)].compactMap { $0 }.joined(separator: ". ")).font(.system(size: 20, weight: .bold, design: .rounded))
            Text(verbatim: "Don't Let It Die").font(.system(size: 19, weight: .black, design: .rounded))
        }
        .padding(.horizontal, 28).padding(.vertical, 56)
        .frame(width: 360, height: 640)
        .foregroundStyle(Look.wine)
        .background(Look.paper)
        .environment(\.dynamicTypeSize, .large)
    }

    private var creature: some View {
        let dead = world.isDead
        return VStack(alignment: .leading, spacing: 14) {
            Group {
                if dead { Text("\(world.name) #\(world.n) is dead.") } else if let r = result { Text("I saved \(world.name) with \(Say.span(r.left)) left.") } else { Text("\(world.name) is alive. For now.") }
            }
            .font(.system(size: 46, weight: .black, design: .rounded)).minimumScaleFactor(0.5).fixedSize(horizontal: false, vertical: true)
            if dead {
                Text("Lived \(Say.span(world.age(at: 0)))").font(.system(size: 30, weight: .black, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1)
            }
            Creature(mood: dead ? .dead : result.map { $0.rank == .legend || $0.rank == .coldblood ? .sick : .happy } ?? .happy, stage: world.stage, party: world.party, outfit: world.outfit.flatMap { Outfit(rawValue: $0.key) }).frame(maxWidth: .infinity, maxHeight: .infinity)
            Group {
                if dead { blame }
                else if let r = result { Text("My rank: \(r.rank.title). What is yours?") }
                else { Text("One creature for the whole world. Somebody has to press.") }
            }
            .font(.system(size: 19, weight: .bold, design: .rounded))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "Don't Let It Die").font(.system(size: 19, weight: .black, design: .rounded))
                Text(verbatim: Server.host).font(.system(size: 15, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6).opacity(0.8)
            }
        }
        .padding(.horizontal, 28).padding(.vertical, 56)
        .frame(width: 360, height: 640)
        .foregroundStyle(Look.wine)
        .background(dead ? Look.coral : Look.of(.happy).sky)
        .environment(\.dynamicTypeSize, .large)
    }

    /// A death needs somebody to blame: who tried, who was last, and what the sharer's own country did.
    @ViewBuilder private var blame: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let top = world.countries.first, let name = Say.country(top.country) {
                Text("\(Say.flag(top.country)) \(name) tried: \(top.saves) presses.")
            }
            if let last = world.last?.country, let name = Say.country(last) {
                Text("\(Say.flag(last)) \(name) pressed last.")
            } else { Text("Nobody pressed. Not one of us.") }
            if let mine, mine.country != world.countries.first?.country, let name = Say.country(mine.country) {
                Text("\(Say.flag(mine.country)) \(name) pressed \(mine.saves) times. Not enough.")
            }
            Text("The socket was right there.")
        }
    }
}

struct ShareView: View {
    var badge: Badge?
    @Environment(Game.self) private var game
    @State private var image: Image?

    var body: some View {
        Page(title: "Tell the world") {
            if let image {
                image.resizable().scaledToFit().clipShape(.rect(cornerRadius: 24)).frame(maxHeight: 460).frame(maxWidth: .infinity).accessibilityLabel(Text("Story picture"))
                ShareLink(item: image, message: Text(verbatim: game.link.absoluteString), preview: SharePreview(Text(verbatim: "Don't Let It Die"), image: image)) {
                    Text("Share the picture").font(.system(.title3, design: .rounded, weight: .black)).frame(maxWidth: .infinity)
                }
                .buttonStyle(Pill(fill: Look.coral, ink: Look.wine, height: 60))
                .simultaneousGesture(TapGesture().onEnded { Track.log("story_share", ["dead": game.world?.isDead == true ? 1 : 0]) })
                ShareLink(item: game.link) { Text("Share the live page").frame(maxWidth: .infinity) }.buttonStyle(Pill(fill: Color(hex: 0xF2DFA0)))
            }
        }
        .task(id: game.world?.n) { // the world may arrive after the sheet
            guard image == nil, let w = game.world else { return }
            let r = ImageRenderer(content: StoryCard(world: w, result: game.result, badge: badge, share: badge.flatMap { game.me?.shares[$0.rawValue] }, mine: game.me?.place))
            r.scale = 3
            image = r.uiImage.map { Image(uiImage: $0) }
        }
    }
}

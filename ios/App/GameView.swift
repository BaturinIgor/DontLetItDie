import SwiftUI

enum Sheet: String, Identifiable { case yard, cards, badges, today, wardrobe, buy, name, share, about; var id: String { rawValue } }

struct GameView: View {
    @Environment(Game.self) private var game
    @Environment(Shop.self) private var shop
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase
    @State private var sheet: Sheet? = UserDefaults.standard.string(forKey: "sheet").flatMap(Sheet.init)
    @State private var squash = false
    @State private var saved = false
    @State private var eggs: Eggs?
    @State private var touched: Date?
    @State private var askWatch = false
    @AppStorage("watchAsked") private var watchAsked = false

    // The body is cut in three: as one expression it is more than the compiler will type-check on a slow Mac.
    private var clock: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let now = game.now
            let mood = game.world?.mood(at: now) ?? .happy
            let look = Look.of(mood)
            ZStack {
                look.sky.ignoresSafeArea()
                if let w = game.world { scene(w, now, mood, look) } else { waiting(look) }
            }
            .ignoresSafeArea(.keyboard) // a keyboard in a sheet above must not push this screen up
            .foregroundStyle(look.ink)
            .animation(.easeInOut(duration: 0.6), value: mood)
            .preferredColorScheme(mood == .dead ? .dark : .light)
        }
    }

    private var live: some View {
        clock.overlay(alignment: .top) {
            if let b = game.news.first {
                BadgeToast(badge: b, share: game.me?.shares[b.rawValue])
                    .padding(.horizontal, 14).padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture { game.newsShown(); sheet = .badges }
                    .accessibilityIdentifier("toast")
                    .task(id: b) { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled { game.newsShown() } }
            }
        }
        .animation(still ? nil : .spring(duration: 0.5), value: game.news)
        .font(.system(.body, design: .rounded, weight: .medium))
        .sensoryFeedback(.success, trigger: game.pressed)
        .sensoryFeedback(.impact(weight: .light), trigger: eggs?.poked ?? 0)
    }

    var body: some View {
        live
        .onReceive(NotificationCenter.default.publisher(for: .shaken)) { _ in eggs?.shaken() }
        .onChange(of: phase, initial: true) {
            if eggs == nil { eggs = Eggs(game: game) }
            if phase == .active { eggs?.watch() } else { eggs?.rest() }
        }
        .onChange(of: game.pressed) {
            guard !still else { return offerWatch() }
            withAnimation(.easeOut(duration: 0.12)) { squash = true }
            saved = true
            Task { try? await Task.sleep(for: .seconds(9)); saved = false } // as long as the film of his relief
            withAnimation(.spring(duration: 0.45, bounce: 0.6).delay(0.12)) { squash = false }
            offerWatch()
        }
        .onChange(of: sheet) { if let sheet { Track.log("sheet_open", ["sheet": sheet.rawValue]) } }
        .sheet(item: $sheet) { which in
            page(which)
            .environment(game).environment(shop)
            .presentationDragIndicator(.visible)
            .preferredColorScheme(.light)
        }
        .alert(game.notice ?? "", isPresented: Binding(get: { game.notice != nil }, set: { if !$0 { game.notice = nil } })) { Button("OK") {} }
        .alert("Want to stand watch?", isPresented: $askWatch) {
            Button("Put me on the list") { Task { _ = await Watch.ask() } }
            Button("Not now", role: .cancel) {}
        } message: { Text("Now and then you get a shift: a few minutes when it is all up to you, with one extra press. We will send a notification when it starts, one if the battery fails during your day, and one if it dies while you were helping.") }
    }

    @ViewBuilder private func page(_ which: Sheet) -> some View {
        switch which {
                case .yard: YardView(open: { sheet = $0 })
                case .cards: CollectionView()
                case .badges: CollectionView(tab: .badges)
                case .today: TodayView()
                case .wardrobe: WardrobeView()
                case .buy: BuyView()
                case .name: NameView()
                case .share: ShareView()
                case .about: AboutView()
        }
    }

    private func offerWatch() {
        guard !watchAsked, DemoAPI.scene == nil else { return }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if await Watch.undecided() { watchAsked = true; askWatch = true }
        }
    }

    private func waiting(_ look: Look) -> some View {
        VStack(spacing: 16) {
            Creature(mood: game.offline ? .worried : .happy, stage: 1).frame(maxWidth: 220)
            if game.offline {
                Text("We can't reach it").font(.system(.title, design: .rounded, weight: .black))
                Text("Check your connection. Somebody else is hopefully pressing.").multilineTextAlignment(.center)
                Button("Try again") { Task { await game.refresh() } }.buttonStyle(Pill(fill: look.card))
            } else { ProgressView().tint(look.ink) }
        }
        .padding(24)
    }

    private func scene(_ w: World, _ now: Double, _ mood: Mood, _ look: Look) -> some View {
        VStack(spacing: 0) {
            header(w, now, look)
            if let until = game.me?.dutyUntil, until > now, game.me?.dutyDone == false, !w.isDead { duty(w, until - now) }
            stage(w, now, mood, look)
            if w.isDead { death(w, now, look) } else { life(w, now, look) }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        // This screen can't scroll: the largest sizes would cut its texts. The sheets follow the setting fully.
        // The dark screen holds the most text; on the smallest phone the largest sizes pushed its title under the clock.
        .dynamicTypeSize(...(w.isDead ? DynamicTypeSize.xLarge : DynamicTypeSize.xxxLarge))
    }

    private func header(_ w: World, _ now: Double, _ look: Look) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "\(w.name) #\(w.n)").font(.system(.title, design: .rounded, weight: .black)).lineLimit(1).minimumScaleFactor(0.6)
                Group {
                    if w.isDead { Text("Lived \(Say.span(w.age(at: now)))") } else { Text("Alive for \(Say.span(w.age(at: now)))") }
                }
                .font(.system(.callout, design: .rounded, weight: .bold)).lineLimit(2)
            }
            .accessibilityElement(children: .combine)
            HStack(alignment: .top, spacing: 8) {
                round("Collection", "cards", look, caption: "Cards") { Image(systemName: "rectangle.stack.fill") } go: { sheet = .cards }
                round("The world today", "today", look, caption: "World") { Image(systemName: "globe") } go: { sheet = .today }
                    .overlay(alignment: .topTrailing) { if canVote(w, now) { Circle().fill(Look.red).frame(width: 13, height: 13).accessibilityHidden(true) } }
                round("Wardrobe", "wardrobe", look, caption: "Outfits") { Image(systemName: "tshirt.fill") } go: { sheet = .wardrobe }
                round("Graveyard", "yard", look, caption: "Graves") { UnevenRoundedRectangle(topLeadingRadius: 9, topTrailingRadius: 9).frame(width: 17, height: 21) } go: { sheet = .yard }
                Spacer(minLength: 0)
                round("Settings", "about", look) { Image(systemName: "gearshape.fill") } go: { sheet = .about }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }

    /// A round button of the row under the name. The four that open a page carry a word under them: icons alone were guessed wrong.
    private func round(_ title: LocalizedStringKey, _ id: String, _ look: Look, caption: LocalizedStringKey? = nil, @ViewBuilder icon: () -> some View, go: @escaping () -> Void) -> some View {
        VStack(spacing: 3) {
            Button(action: go, label: icon).buttonStyle(Pill(fill: look.card, side: 0)).accessibilityLabel(Text(title)).accessibilityIdentifier(id)
            if let caption {
                Text(caption).font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(look.ink.opacity(0.8)).lineLimit(1).fixedSize().accessibilityHidden(true)
            }
        }
    }

    private func canVote(_ w: World, _ now: Double) -> Bool {
        guard let p = w.poll, let me = game.me else { return false }
        return p.until > now && me.voted == nil && me.saves > 0
    }

    private func duty(_ w: World, _ left: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("You are on watch").font(.system(.headline, design: .rounded, weight: .black))
            Text("\(w.name) is your problem for \(Say.countdown(left)). You have one extra press.").font(.system(.subheadline, design: .rounded)).monospacedDigit()
        }
        .foregroundStyle(Look.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 24))
        .padding(.top, 14)
    }

    private func hatted(_ w: World) -> Bool {
        Wear.worn(outfit: w.outfit.flatMap { Outfit(rawValue: $0.key) }, party: w.party, stage: w.stage).contains { $0.rides == .crown }
    }

    private func stage(_ w: World, _ now: Double, _ mood: Mood, _ look: Look) -> some View {
        GeometryReader { g in
            let digits = Say.countdown(w.left(at: now))
            ZStack(alignment: .bottom) {
                Ellipse().fill(look.floor).frame(width: g.size.width * 1.7, height: 150).position(x: g.size.width / 2, y: g.size.height * 0.76 + 75)
                Rectangle().fill(look.floor).frame(width: g.size.width + 60, height: 900).position(x: g.size.width / 2, y: g.size.height * 0.76 + 510)
                if !w.isDead {
                    // The time stands clear above his head, in full contrast: it is the one thing to read.
                    VStack(spacing: 0) {
                        Text(verbatim: digits)
                            .font(.system(size: digits.count > 5 ? 72 : digits.count > 2 ? 104 : min(150, g.size.height * 0.3), weight: .black, design: .rounded))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.3)
                            // The rolling digits are blurred anew every second, which alone kept half a core busy: only the last minute rolls.
                            .contentTransition(digits.count <= 2 && sheet == nil ? .numericText(countsDown: true) : .identity)
                            .animation(still || digits.count > 2 || sheet != nil ? nil : .snappy(duration: 0.25), value: digits)
                        Group { if digits.count <= 2 { Text("seconds until \(w.name)'s battery is flat") } else { Text("until \(w.name)'s battery is flat") } }.font(.system(.footnote, design: .rounded, weight: .bold)).opacity(0.7)
                    }
                    .foregroundStyle(mood == .sick ? Look.red : look.ink)
                    .frame(width: g.size.width - 16, height: g.size.height * 0.34)
                    .position(x: g.size.width / 2, y: g.size.height * 0.17)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Time left: \(digits)"))
                }
                LiveCreature(world: w, mood: mood, dizzy: eggs?.dizzy ?? false, saved: saved, covered: sheet != nil || phase != .active, time: { game.now })
                    .scaleEffect(x: squash ? 1.16 : 1, y: squash ? 0.8 : 1, anchor: .bottom)
                    // A hat stands above his picture: on a short screen he gives it the room, so it stays clear of the words under the time.
                    .frame(width: min(250, g.size.width * 0.68), height: g.size.height * (hatted(w) ? 0.53 : 0.6))
                    .rotationEffect(.degrees(eggs?.flipped == true && !w.isDead ? 180 : 0))
                    .animation(.spring(duration: 0.6), value: eggs?.flipped)
                    .contentShape(.rect)
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { _ in if touched == nil { touched = Date() } }
                        .onEnded { _ in if let t = touched, !w.isDead { eggs?.touch(seconds: Date().timeIntervalSince(t)) }; touched = nil })
                    .overlay(alignment: .top) { if let s = eggs?.says { Bubble(text: s).fixedSize(horizontal: false, vertical: true).offset(y: -34).transition(.scale(scale: 0.6).combined(with: .opacity)) } }
                    .animation(still ? nil : .spring(duration: 0.3), value: eggs?.says)
                    .padding(.bottom, g.size.height * 0.05)
            }
        }
        .frame(minHeight: 200)
    }

    private func life(_ w: World, _ now: Double, _ look: Look) -> some View {
        let can = game.me?.canPress ?? false
        return VStack(spacing: 12) {
            feed(w).font(.system(.callout, design: .rounded, weight: .semibold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
            Button { Task { await game.press() } } label: {
                Group {
                    if can || game.me == nil { Text("Keep \(w.name) alive").font(.system(.title2, design: .rounded, weight: .black)) }
                    else { Text("You did your part. Back in \(Say.span((game.me?.nextPress ?? now) - now)).").font(.system(.headline, design: .rounded, weight: .heavy)) }
                }
                .multilineTextAlignment(.center)
            }
            .buttonStyle(BigButton(fraction: can ? 1 : nil, look: look))
            .disabled(!can || game.busy)
            .accessibilityIdentifier("press")
            HStack(spacing: 10) {
                Group {
                    if game.offline { Text("No connection. Trying again.") }
                    else if w.panic == true, game.result == nil { Text("The battery just failed. \(w.name) has one minute.") }
                    else if w.danger, game.result == nil { Text("An hour of danger: half the time, twice the leaves.") }
                    else if let r = game.result { Text("Rank: \(r.rank.title). The later you dare press, the higher.") }
                    else if let at = w.dangerAt, at > now, at - now < 3 * 3_600_000 { Text("The battery fails in \(Say.countdown(at - now)). Everyone gets a press then.").monospacedDigit() }
                    else if let here = game.me?.here, here > 1, let keepers = w.keepers, keepers > 1, !UserDefaults.standard.bool(forKey: "storeShots") { Text("You kept \(w.name) alive on \(here) days. \(keepers.formatted()) people are with him.") }
                    else if w.players > 1, !UserDefaults.standard.bool(forKey: "storeShots") { Text("One \(w.name) for the whole world. \(w.players.formatted()) people pressed today.") }
                    else { Text("One press a day. The later you dare, the better your rank.") }
                }
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                if game.result != nil { Button("Show off") { sheet = .share }.buttonStyle(Pill(fill: look.card)).accessibilityIdentifier("share") }
                else if !can, game.me != nil, !game.offline {
                    // The press is spent, so the only way left to help is to bring someone else.
                    ShareLink(item: game.link, message: Text("\(w.name) has \(Say.span(w.left(at: now))) left and I already pressed today. Your turn.")) { Text("Call for help") }
                        .buttonStyle(Pill(fill: look.card)).accessibilityIdentifier("help")
                        .simultaneousGesture(TapGesture().onEnded { Track.log("help_share") })
                }
            }
            .frame(minHeight: 46)
        }
    }

    private func feed(_ w: World) -> Text {
        if game.result != nil, game.golden { return Text("You caught the golden moment. Only one person a day does.") }
        if let r = game.result { return Text("You saved \(w.name) with \(Say.span(r.left)) left") }
        if let o = w.outfit, let c = o.country, Int(game.now / 6000) % 3 == 0 { return Text("\(Say.someone(c).capitalizedFirst) dressed \(w.name) today") }
        guard let p = w.feed.first else { return Text("Nobody has pressed yet. This one is on you.") }
        let who = Say.someone(p.country).capitalizedFirst
        if p.kind == "revive" { return Text("\(who) paid to bring \(w.name) back") }
        switch p.id % 4 {
        case 0: return Text("\(who) just saved \(w.name)")
        case 1: return Text("\(who) pressed. Hero.")
        case 2: return Text("\(who) woke up for this")
        default: return Text("\(who) pressed, probably from the bathroom")
        }
    }

    private func death(_ w: World, _ now: Double, _ look: Look) -> some View {
        let left = max(0, (w.revive?.until ?? now) - now)
        return VStack(spacing: 10) {
            Text("\(w.name) is dead.").font(.system(size: 36, weight: .black, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7).layoutPriority(2)
            Group {
                if w.last == nil { Text("The socket was right there. Nobody pressed. Not one of us.") } else { Text("The socket was right there. Last to press: \(Say.someone(w.last?.country)). Everyone else assumed someone would.") }
            }
            .multilineTextAlignment(.center).lineLimit(4).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
            Button { sheet = .buy } label: {
                Group { if let r = w.revive, r.pool { Text("Join the rescue: \(r.have ?? 0) of \(r.need ?? 0)") } else { Text("Bring \(w.name) back") } }
                    .font(.system(.title3, design: .rounded, weight: .black)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
            }
                .buttonStyle(Pill(fill: Look.coral, ink: Look.wine, height: 60)).disabled(left <= 0).accessibilityIdentifier("revive")
            Text("Gone forever in \(Say.countdown(left))").monospacedDigit()
            Button { sheet = .share } label: { Text("Tell everyone who let this happen").multilineTextAlignment(.center).minimumScaleFactor(0.8).font(.system(.headline, design: .rounded, weight: .black)).frame(maxWidth: .infinity) }
                .buttonStyle(Pill(fill: .white, ink: Look.wine, height: 54)).accessibilityIdentifier("share")
            Button { sheet = .name } label: { Text("Name the next one").underline().frame(maxWidth: .infinity, minHeight: 44) }.accessibilityIdentifier("name")
                .buttonStyle(.plain).font(.system(.subheadline, design: .rounded, weight: .bold)).opacity(0.85)
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// Kevin on the main screen. Everything that moves is tied to the display's own clock, so nothing ticks or jumps:
/// he breathes and sways on a sine, trembles when the battery is nearly flat, the battery drains continuously,
/// and a change of pose springs in while the old one fades.
struct LiveCreature: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var world: World
    var mood: Mood
    var dizzy: Bool
    var saved: Bool
    /// A sheet lies over him or the app is not in front: nothing should move or decode then.
    var covered = false
    /// The server's time in milliseconds.
    var time: () -> Double
    @State private var filmReady = false
    /// Whether he was already dead when this screen appeared. If he dies while we are looking, the film of the fall
    /// plays once and he stays as it leaves him; found dead, he lies by the socket as drawn.
    @State private var bornDead: Bool?
    /// Now and then, when all is well, he yawns: one film of seven seconds between the long stretches of breathing.
    @State private var yawning = false

    private var clip: Creature.Clip? {
        if world.isDead { return bornDead == false ? .fall : .dead }
        if saved { return .saved }
        if world.panic == true { return .panic }
        switch mood {
        case .happy: return yawning ? .yawn : .fine
        case .worried: return .low
        case .sick: return .critical
        default: return nil
        }
    }

    private func kevin(_ clip: Creature.Clip?, blink: Bool) -> some View {
        Creature(mood: mood, stage: world.stage, party: world.party, dizzy: dizzy, outfit: world.outfit.flatMap { Outfit(rawValue: $0.key) },
                 charge: world.charge(at: time()), blink: blink, saved: saved,
                 film: still ? nil : clip.flatMap { Film.view($0.rawValue, loops: $0.loops, playing: !covered, wear: Wear.worn(outfit: world.outfit.flatMap { Outfit(rawValue: $0.key) }, party: world.party, stage: world.stage), ready: $filmReady) }, filmReady: filmReady, clip: clip)
            .id(saved && !world.isDead ? 9 : world.panic == true && !world.isDead ? 8 : yawning && mood == .happy ? 7 : mood.rawValue)
            .transition(.asymmetric(insertion: .scale(scale: 0.9, anchor: .bottom).combined(with: .opacity), removal: .opacity))
    }

    var body: some View {
        let clip = clip
        let alive = !world.isDead && !still
        // With a film on screen the drawing under it changes only when the battery does, and this body already runs
        // four times a second: build him once here, and let the display's clock do no more than move him.
        // Only the last minute, when the battery visibly runs out, is drawn frame by frame.
        let steady = clip != nil && filmReady && world.left(at: time()) > 60_000 && world.panic != true
        let built = kevin(clip, blink: false)
        return TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still || DemoAPI.scene != nil || world.isDead || covered || Film.frugal)) { frame in
            let t = frame.date.timeIntervalSinceReferenceDate
            let breath = alive ? sin(t * 2 * .pi / 3.4) : 0
            let tremble = alive && mood == .sick && !filmReady ? sin(t * 2 * .pi * 7) * 1.6 : 0
            ZStack(alignment: .bottom) {
                steady ? built : kevin(clip, blink: alive && !filmReady && t.truncatingRemainder(dividingBy: 4.6) < 0.13)
            }
            .scaleEffect(x: 1 - 0.012 * breath, y: 1 + 0.018 * breath, anchor: .bottom)
            .rotationEffect(.degrees(alive ? sin(t * 2 * .pi / 5.3) * 0.9 : 0), anchor: .bottom)
            .offset(x: tremble)
            .animation(still ? nil : .spring(duration: 0.5, bounce: 0.35), value: mood)
            .animation(still ? nil : .spring(duration: 0.45, bounce: 0.4), value: saved)
        }
        .onAppear { if bornDead == nil { bornDead = world.isDead } }
        .task {
            guard !still, DemoAPI.scene == nil else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(38))
                guard !Task.isCancelled else { return }
                guard !covered, !Film.frugal, mood == .happy, !saved else { continue }
                yawning = true
                try? await Task.sleep(for: .seconds(7)) // as long as the film of the yawn
                yawning = false
            }
        }
        .onChange(of: world.isDead) { _, dead in if !dead { bornDead = false } }
    }
}

struct Pill: ButtonStyle {
    var fill: Color
    var ink: Color?
    var side: CGFloat = 16
    var height: CGFloat = 46
    @Environment(\.isEnabled) private var on

    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(.subheadline, design: .rounded, weight: .bold)).lineLimit(2).minimumScaleFactor(0.8)
            .padding(.horizontal, side).frame(minWidth: 46, minHeight: height)
            .foregroundStyle(ink.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.foreground))
            .background(fill, in: .capsule).contentShape(.capsule)
            .opacity(on ? (c.isPressed ? 0.7 : 1) : 0.45)
    }
}

/// The main button is also the timer: the bright part drains.
struct BigButton: ButtonStyle {
    var fraction: Double?
    var look: Look

    func makeBody(configuration c: Configuration) -> some View {
        let live = fraction != nil, down = c.isPressed && live
        return c.label
            .padding(.horizontal, 18).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 84)
            .foregroundStyle(live ? .white : look.ink)
            .background { if live { GeometryReader { g in Look.empty; Look.red.frame(width: g.size.width * (fraction ?? 0)).animation(.linear(duration: 0.25), value: fraction) } } else { look.card } }
            .clipShape(.rect(cornerRadius: 30))
            .background { if live { RoundedRectangle(cornerRadius: 30).fill(Look.wine).offset(y: down ? 2 : 7) } }
            .offset(y: down ? 5 : 0)
            .padding(.bottom, 7)
    }
}

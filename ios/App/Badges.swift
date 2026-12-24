import SwiftUI

enum Tier: Int, CaseIterable, Identifiable {
    case common, rare, legendary, mythic
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .common: String(localized: "Common")
        case .rare: String(localized: "Rare")
        case .legendary: String(localized: "Legendary")
        case .mythic: String(localized: "Mythic")
        }
    }
    var light: Color { [Color(hex: 0xE9C9A0), Color(hex: 0x8FD3F4), Color(hex: 0xFFE27A), Color(hex: 0xFF9BD2)][rawValue] }
    var dark: Color { [Color(hex: 0xB87A3D), Color(hex: 0x1F78B4), Color(hex: 0xD98A00), Color(hex: 0x8A1C7C)][rawValue] }
}

/// The server decides who earned what. This is only how it looks and reads.
enum Badge: String, CaseIterable, Identifiable {
    case first, streak3, duty, witness
    case streak7, coldblood, three, week, night, needless, newborn, recruiter
    case legend, streak30, necro, month, lastone, golden
    case second, streak100, hundred, thirteen
    // Easter eggs
    case poke, dizzy, upside, respect, sos, party
    var id: String { rawValue }

    var tier: Tier {
        switch self {
        case .first, .streak3, .duty, .witness: .common
        case .streak7, .coldblood, .three, .week, .night, .needless, .newborn, .recruiter, .poke, .dizzy: .rare
        case .legend, .streak30, .necro, .month, .lastone, .golden, .upside, .respect: .legendary
        case .second, .streak100, .hundred, .thirteen, .sos, .party: .mythic
        }
    }
    var secret: Bool { [.night, .needless, .newborn, .lastone, .thirteen].contains(self) || egg }
    var egg: Bool { [.poke, .dizzy, .upside, .respect, .sos, .party].contains(self) }

    var title: String {
        switch self {
        case .first: String(localized: "It begins")
        case .streak3: String(localized: "Not a one-off")
        case .duty: String(localized: "On my watch")
        case .witness: String(localized: "I was there")
        case .streak7: String(localized: "Creature of habit")
        case .coldblood: String(localized: "Cold blood")
        case .three: String(localized: "Serial saviour")
        case .week: String(localized: "It flowers")
        case .night: String(localized: "Go to sleep")
        case .needless: String(localized: "Nobody asked")
        case .newborn: String(localized: "Midwife")
        case .legend: String(localized: "Legend")
        case .streak30: String(localized: "No life of my own")
        case .necro: String(localized: "Necromancer")
        case .recruiter: String(localized: "Recruiter")
        case .month: String(localized: "Moustache club")
        case .lastone: String(localized: "It was not enough")
        case .golden: String(localized: "Golden touch")
        case .second: String(localized: "The last second")
        case .streak100: String(localized: "Seek help")
        case .hundred: String(localized: "Long live the king")
        case .thirteen: String(localized: "Unlucky for some")
        case .poke: String(localized: "Personal space")
        case .dizzy: String(localized: "Handle with care")
        case .upside: String(localized: "Wrong way up")
        case .respect: String(localized: "Never met them")
        case .sos: String(localized: "Message received")
        case .party: String(localized: "World peace")
        }
    }

    var how: String {
        switch self {
        case .first: String(localized: "Press for the first time.")
        case .streak3: String(localized: "Press 3 days in a row.")
        case .duty: String(localized: "Press during a watch shift.")
        case .witness: String(localized: "Look in while it lies dead.")
        case .streak7: String(localized: "Press 7 days in a row.")
        case .coldblood: String(localized: "Press with less than a fifth of the time left.")
        case .three: String(localized: "Save 3 different creatures.")
        case .week: String(localized: "Save one that is over a week old.")
        case .night: String(localized: "You pressed between 2 and 5 at night.")
        case .needless: String(localized: "You pressed when the timer was still full.")
        case .newborn: String(localized: "Yours was the first press of its life.")
        case .legend: String(localized: "Press with almost no time left.")
        case .streak30: String(localized: "Press 30 days in a row.")
        case .necro: String(localized: "Bring one back to life.")
        case .recruiter: String(localized: "Call for help, and have a friend press for the first time.")
        case .month: String(localized: "Save one that is over a month old.")
        case .lastone: String(localized: "You were the last to press. It died anyway.")
        case .golden: String(localized: "Catch the golden moment of the day.")
        case .second: String(localized: "Press in the very last second.")
        case .streak100: String(localized: "Press 100 days in a row.")
        case .hundred: String(localized: "Save one that is over 100 days old.")
        case .thirteen: String(localized: "You pressed with exactly 13 seconds left.")
        case .poke: String(localized: "You poked it until it complained.")
        case .dizzy: String(localized: "You shook the phone. It felt that.")
        case .upside: String(localized: "You turned the phone upside down.")
        case .respect: String(localized: "You left a flower on a grave.")
        case .sos: String(localized: "You tapped SOS in Morse code on it.")
        case .party: String(localized: "Seven countries pressed in a row, and you were one of them.")
        }
    }

    var symbol: String {
        switch self {
        case .first: "hand.tap.fill"
        case .streak3: "calendar"
        case .duty: "binoculars.fill"
        case .witness: "eye.fill"
        case .streak7: "repeat"
        case .coldblood: "snowflake"
        case .three: "heart.fill"
        case .week: "camera.macro"
        case .night: "moon.stars.fill"
        case .needless: "hand.raised.fill"
        case .newborn: "leaf.fill"
        case .legend: "bolt.fill"
        case .streak30: "flame.fill"
        case .necro: "wand.and.stars"
        case .recruiter: "person.2.fill"
        case .month: "mustache.fill"
        case .lastone: "heart.slash.fill"
        case .golden: "sparkles"
        case .second: "stopwatch.fill"
        case .streak100: "infinity"
        case .hundred: "crown.fill"
        case .thirteen: "die.face.3.fill"
        case .poke: "hand.point.up.left.fill"
        case .dizzy: "tornado"
        case .upside: "arrow.up.arrow.down"
        case .respect: "camera.macro.circle.fill"
        case .sos: "antenna.radiowaves.left.and.right"
        case .party: "globe.europe.africa.fill"
        }
    }
}

struct Medal: View {
    var badge: Badge
    var earned = true
    var size: CGFloat = 64

    var body: some View {
        let t = badge.tier
        ZStack {
            Circle().fill(earned ? AnyShapeStyle(LinearGradient(colors: [t.light, t.dark], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color(hex: 0xE3D3A2)))
            Circle().inset(by: size * 0.09).fill(earned ? t.light : Color(hex: 0xEDE0B8))
            Group {
                if !earned, badge.secret { Text(verbatim: "?").font(.system(size: size * 0.48, weight: .black, design: .rounded)) }
                else { Image(systemName: badge.symbol).font(.system(size: size * 0.38, weight: .bold)) }
            }
            .foregroundStyle(earned ? Look.wine : Color(hex: 0x8F7C4A))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// "0.3% of players"
func rarity(_ share: Double?) -> String? {
    guard let share, share > 0 else { return nil }
    let p = share.formatted(.percent.precision(.fractionLength(share < 0.01 ? 1 : 0)))
    return share < 0.001 ? String(localized: "Fewer than 0.1% of players") : String(localized: "\(p) of players")
}

struct BadgesView: View {
    @Environment(Game.self) private var game
    @State private var chosen: Badge?

    var body: some View {
        let mine = Set(game.me?.badges.map(\.key) ?? [])
        VStack(alignment: .leading, spacing: 16) {
            Text("\(Badge.allCases.filter { mine.contains($0.rawValue) }.count) of \(Badge.allCases.count). Some are secret: you find out what you did when you get one.")
            Text("Easter eggs found: \(Badge.allCases.filter { $0.egg && mine.contains($0.rawValue) }.count) of \(Badge.allCases.filter(\.egg).count)").font(.system(.headline, design: .rounded, weight: .heavy))
            ForEach(Tier.allCases) { tier in
                Text(verbatim: tier.title).font(.system(.title3, design: .rounded, weight: .black)).foregroundStyle(tier.dark).accessibilityAddTraits(.isHeader)
                ForEach(Badge.allCases.filter { $0.tier == tier }) { b in row(b, mine.contains(b.rawValue)) }
            }
        }
        .sheet(item: $chosen) { b in ShareView(badge: b).environment(game).presentationDragIndicator(.visible) }
    }

    private func row(_ b: Badge, _ earned: Bool) -> some View {
        HStack(spacing: 14) {
            Medal(badge: b, earned: earned, size: 56)
            VStack(alignment: .leading, spacing: 2) {
                if earned || !b.secret {
                    Text(verbatim: b.title).font(.system(.headline, design: .rounded, weight: .heavy))
                    Text(verbatim: b.how).font(.system(.subheadline, design: .rounded))
                } else {
                    Text("Secret").font(.system(.headline, design: .rounded, weight: .heavy))
                }
                if let r = rarity(game.me?.shares[b.rawValue]) { Text(verbatim: r).font(.system(.footnote, design: .rounded, weight: .semibold)) }
                else { Text("Nobody has it yet").font(.system(.footnote, design: .rounded, weight: .semibold)) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if earned { Button { chosen = b } label: { Image(systemName: "square.and.arrow.up") }.buttonStyle(Pill(fill: Color(hex: 0xF2DFA0), side: 12)).accessibilityLabel(Text("Share \(b.title)")) }
        }
    }
}

/// Drops in from the top when something was earned.
struct BadgeToast: View {
    var badge: Badge
    var share: Double?

    var body: some View {
        HStack(spacing: 14) {
            Medal(badge: badge, size: 54)
            VStack(alignment: .leading, spacing: 1) {
                Text("New badge: \(badge.title)").font(.system(.headline, design: .rounded, weight: .black))
                Text(verbatim: badge.how).font(.system(.subheadline, design: .rounded))
                if let r = rarity(share) { Text(verbatim: r).font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(badge.tier.dark) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Look.ink)
        .padding(14)
        .background(.white, in: .rect(cornerRadius: 26))
        .shadow(color: .black.opacity(0.18), radius: 12, y: 5)
        .accessibilityElement(children: .combine)
    }
}

import SwiftUI
import WidgetKit

struct KevinEntry: TimelineEntry {
    var date: Date
    var world: World?
    var mood: Mood = .happy
    /// The timer ran out after the last look. Somebody probably pressed, but the widget can't know.
    var unknown = false
}

struct KevinProvider: TimelineProvider {
    static let sample = World(now: 0, n: 47, name: "Kevin", born: 0, died: nil, stage: 1, window: 60_000, deadline: 52_000, saves: 0, revived: 0, players: 0, party: false, outfit: nil, last: nil, revive: nil, feed: [])

    func placeholder(in context: Context) -> KevinEntry { KevinEntry(date: Date(), world: nil) }
    func getSnapshot(in context: Context, completion: @escaping (KevinEntry) -> Void) {
        if context.isPreview { return completion(sampleEntry()) }
        Task { completion(await entries().first!) }
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<KevinEntry>) -> Void) {
        Task { completion(Timeline(entries: await entries(), policy: .after(Date(timeIntervalSinceNow: 60 * 60)))) }
    }

    private func sampleEntry() -> KevinEntry {
        var w = Self.sample
        let now = Date().timeIntervalSince1970 * 1000
        w.born = now - 534_000_000; w.window = 5 * 3_600_000; w.deadline = now + 4 * 3_600_000
        return KevinEntry(date: Date(), world: w)
    }

    private func entries() async -> [KevinEntry] {
        let now = Date()
        guard var w = try? await Server.world() else { return [KevinEntry(date: now, world: nil)] }
        // Move every time to this phone's clock.
        let shift = now.timeIntervalSince1970 * 1000 - w.now
        w.deadline += shift; w.born += shift
        if w.isDead { return [KevinEntry(date: now, world: w, mood: .dead)] }
        let end = Date(timeIntervalSince1970: w.deadline / 1000), window = w.window / 1000
        var list = [KevinEntry(date: now, world: w, mood: w.mood(at: now.timeIntervalSince1970 * 1000))]
        for (f, mood) in [(0.5, Mood.worried), (0.2, .sick)] {
            let t = end.addingTimeInterval(-window * f)
            if t > now { list.append(KevinEntry(date: t, world: w, mood: mood)) }
        }
        list.append(KevinEntry(date: max(end, now.addingTimeInterval(1)), world: w, mood: .sick, unknown: true))
        return list
    }
}

struct KevinWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: KevinEntry
    private var look: Look { .of(entry.mood) }
    private var end: Date { Date(timeIntervalSince1970: (entry.world?.deadline ?? 0) / 1000) }

    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading) { title.font(.headline); status.font(.title3.bold().monospacedDigit()) }.frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline: title
            default:
                VStack(spacing: 2) {
                    title.font(.system(.subheadline, design: .rounded, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                    Creature(mood: entry.mood, stage: entry.world?.stage ?? 1, party: entry.world?.party ?? false, outfit: entry.world?.outfit.flatMap { Outfit(rawValue: $0.key) })
                    status.font(.system(.title3, design: .rounded, weight: .black).monospacedDigit()).multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.6)
                }
            }
        }
        .foregroundStyle(look.ink)
        .containerBackground(for: .widget) { look.sky }
    }

    private var title: Text {
        guard let w = entry.world else { return Text("Don't Let It Die") }
        if w.isDead { return Text("\(w.name) is dead") }
        if entry.unknown { return Text("Is \(w.name) still alive?") }
        return Text("\(w.name) is alive")
    }

    @ViewBuilder private var status: some View {
        if entry.world == nil { Text("Tap to check") }
        else if entry.mood == .dead || entry.unknown { Text("Go and look") }
        else { Text(timerInterval: entry.date...max(end, entry.date.addingTimeInterval(1)), countsDown: true) }
    }
}

@main
struct KevinWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "kevin", provider: KevinProvider()) { KevinWidgetView(entry: $0) }
            .configurationDisplayName("Is it still alive?")
            .description("How the creature feels right now, and how long it has left.")
            .supportedFamilies([.systemSmall, .accessoryRectangular, .accessoryInline])
    }
}

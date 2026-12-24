import CoreMotion
import Observation
import SwiftUI

/// Everything that happens when people play with the creature instead of the button.
@MainActor @Observable
final class Eggs {
    private(set) var says: String?
    private(set) var dizzy = false
    private(set) var flipped = false
    private(set) var poked = 0
    @ObservationIgnored private let game: Game
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var hush: Task<Void, Never>?
    @ObservationIgnored private var taps: [(at: Date, long: Bool)] = []

    init(game: Game) { self.game = game }

    private func say(_ s: String, for seconds: Double = 2.2) {
        says = s
        hush?.cancel()
        hush = Task { try? await Task.sleep(for: .seconds(seconds)); if !Task.isCancelled { says = nil; dizzy = false } }
    }

    /// A tap of a given length. Short ones annoy it, and nine of them in the right rhythm are Morse code.
    func touch(seconds: Double, at now: Date = Date()) {
        if let last = taps.last, now.timeIntervalSince(last.at) > 3 { taps = [] }
        taps.append((now, seconds > 0.3))
        poked += 1
        if taps.suffix(9).map(\.long) == [false, false, false, true, true, true, false, false, false] {
            taps = []
            say(String(localized: "Help is on the way."), for: 4)
            return game.found(.sos)
        }
        switch taps.count {
        case 3: say(String(localized: "Yes?"))
        case 6: say(String(localized: "The button is down there."))
        case 12: say(String(localized: "Stop that."))
        case 20: say(String(localized: "I have six fans and you are not one of them."), for: 3.5); game.found(.poke)
        default: break
        }
    }

    func shaken() {
        guard game.world?.isDead == false else { return }
        dizzy = true
        say(String(localized: "Oh no. Oh no no no."), for: 3.5)
        game.found(.dizzy)
    }

    func watch() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 0.4
        var held = 0
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let g = m?.gravity else { return }
            held = g.y > 0.85 ? held + 1 : 0
            let over = held >= 3
            MainActor.assumeIsolated { self?.turned(over) }
        }
    }
    func rest() { motion.stopDeviceMotionUpdates(); turned(false) }

    func turned(_ over: Bool) {
        guard over != flipped else { return }
        flipped = over
        if over, game.world?.isDead == false { say(String(localized: "All my blood is in my leaf."), for: 4); game.found(.upside) }
    }
}

extension Notification.Name { static let shaken = Notification.Name("shaken") }
extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        if motion == .motionShake { NotificationCenter.default.post(name: .shaken, object: nil) }
    }
}

struct Bubble: View {
    var text: String
    var body: some View {
        Text(verbatim: text).font(.system(.headline, design: .rounded, weight: .heavy)).multilineTextAlignment(.center)
            .foregroundStyle(Look.ink).padding(.horizontal, 18).padding(.vertical, 12)
            .background(.white, in: .rect(cornerRadius: 22))
            .frame(maxWidth: 270)
    }
}

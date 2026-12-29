import AVFoundation
import SwiftUI
import UIKit

/// A looping, silent, see-through clip of Kevin (HEVC with alpha), played by the system's own video layer:
/// decoding is done in hardware and costs the interface nothing.
enum Film {
    /// Low Power Mode or a hot phone: keep the picture, drop what moves by itself.
    static var frugal: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled || ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue }

    static func view(_ name: String, loops: Bool = true, playing: Bool = true, wear: [Wear] = [], ready: Binding<Bool>) -> AnyView? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "mov") else { return nil }
        return AnyView(FilmView(url: url, loops: loops, playing: playing, wear: wear, track: tracks[name], ready: ready).id(name).allowsHitTesting(false))
    }

    /// Where his face is in every frame of a film: the point between the bags under his eyes and his tilt in degrees,
    /// in the film's own 720 pixels, with `u` the distance between the bags. Measured from the films themselves.
    struct Track: Decodable {
        var u: CGFloat
        /// Per frame: x, y, tilt, and how far the top of his head has sunk towards his eyes, in `u`.
        var f: [[CGFloat]]
        /// A film in which his body stands still while his face stretches: what he wears on his body keeps its first place.
        var hold: Bool?
        /// The frames over which his things fade away, in the film where he falls over.
        var gone: [CGFloat]?
        /// A film in which he is seen a little from the side: hats lean with the top of his head.
        var side: Bool?
        /// His head is drawn narrower in this film than in the picture the hats were cut from: hats shrink by this much.
        var fit: CGFloat?
        /// When he glances aside in this film only his eyes move: hats breathe with him but neither shift nor tilt.
        var firm: Bool?
    }
    static let tracks: [String: Track] = {
        guard let url = Bundle.main.url(forResource: "wear", withExtension: "json"), let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: Track].self, from: data)) ?? [:]
    }()
}

private struct FilmView: UIViewRepresentable {
    var url: URL
    var loops: Bool
    /// False while something covers the film: a decoder that nobody sees only warms the phone.
    var playing = true
    var wear: [Wear] = []
    var track: Film.Track?
    @Binding var ready: Bool

    func makeUIView(context: Context) -> FilmLayerView {
        let v = FilmLayerView()
        DispatchQueue.main.async { ready = false } // a new player has nothing to show yet
        v.start(url, loops: loops) { ready = true }
        v.dress(wear, track: track)
        return v
    }
    func updateUIView(_ v: FilmLayerView, context: Context) { v.dress(wear, track: track); v.play(playing) }
    static func dismantleUIView(_ v: FilmLayerView, coordinator: ()) { v.stop() }
}

final class FilmLayerView: UIView {
    private let film = AVPlayerLayer()
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var watch: NSKeyValueObservation?
    private var wake: NSObjectProtocol?
    private var worn: [(Wear, CALayer)] = []
    private var track: Film.Track?
    private var link: CADisplayLink?
    private var wall: CAShapeLayer?
    /// The film frame his things were last laid out for: the film shows whole frames, and so do they.
    private var shown = -1

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        film.frame = bounds
        CATransaction.commit()
        shown = -1
        follow()
    }

    /// A clip that does not loop plays once and rests on its last frame.
    func start(_ url: URL, loops: Bool, ready: @escaping () -> Void) {
        backgroundColor = .clear
        isOpaque = false
        layer.addSublayer(film)
        let item = AVPlayerItem(url: url)
        let p = AVQueuePlayer()
        p.isMuted = true
        p.allowsExternalPlayback = false
        p.preventsDisplaySleepDuringVideoPlayback = false
        p.automaticallyWaitsToMinimizeStalling = false
        if loops { looper = AVPlayerLooper(player: p, templateItem: item) } else { p.insert(item, after: nil); p.actionAtItemEnd = .pause }
        film.player = p
        film.videoGravity = .resizeAspect
        film.pixelBufferAttributes = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        film.backgroundColor = UIColor.clear.cgColor
        watch = film.observe(\.isReadyForDisplay, options: [.initial, .new]) { layer, _ in
            if layer.isReadyForDisplay { DispatchQueue.main.async(execute: ready) }
        }
        wake = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak p, weak self] _ in if self?.held != true, loops || (p?.currentItem.map { $0.currentTime() < $0.duration } ?? false) { p?.play() } }
        player = p
        p.play()
    }

    /// Hangs his things over the film. They are moved to his face before every frame the screen shows.
    func dress(_ wear: [Wear], track: Film.Track?) {
        let wear = track == nil ? [] : wear
        self.track = track
        guard wear != worn.map(\.0) else { return }
        worn.forEach { $0.1.removeFromSuperlayer() }
        shown = -1
        worn = wear.map { w in
            let l = CALayer()
            l.contents = UIImage(named: w.image)?.cgImage
            l.anchorPoint = CGPoint(x: w.anchor.x, y: w.anchor.y)
            l.isHidden = true
            layer.addSublayer(l)
            return (w, l)
        }
        wall?.removeFromSuperlayer(); wall = nil
        if wear.contains(where: { $0.rides == .helmet }) {
            let e = CAShapeLayer()
            e.fillColor = UIColor(Wear.glass).cgColor
            e.anchorPoint = CGPoint(x: 0.5, y: Wear.wall.up / (Wear.wall.up + Wear.wall.down))
            e.isHidden = true
            layer.insertSublayer(e, below: film)
            wall = e
        }
        link?.invalidate(); link = nil
        guard !worn.isEmpty else { return }
        let l = CADisplayLink(target: Follower(self), selector: #selector(Follower.tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 30)
        l.isPaused = held
        l.add(to: .main, forMode: .common)
        link = l
        follow()
    }

    /// The link holds its target strongly; this keeps it from holding the view.
    @MainActor private final class Follower: NSObject {
        weak var view: FilmLayerView?
        init(_ view: FilmLayerView) { self.view = view; super.init() }
        @objc func tick(_ l: CADisplayLink) { if let view { view.follow() } else { l.invalidate() } }
    }

    fileprivate func follow() {
        guard !worn.isEmpty, let track, let p = player, bounds.width > 0, !track.f.isEmpty else { return }
        let t = p.currentTime().seconds
        let at = t.isFinite ? max(0, t * 24) : 0, n = track.f.count
        let i = min(Int(at), n - 1), part: CGFloat = 0
        guard i != shown else { return }
        shown = i
        let a = track.f[i], b = track.f[i + 1 < n ? i + 1 : (looper != nil ? 0 : i)]
        guard a.count == 4, b.count == 4, let first = track.f.first, first.count == 4 else { return }
        let k = bounds.width / 720, u = track.u * k
        func mix(_ j: Int) -> CGFloat { a[j] + (b[j] - a[j]) * part }
        let fade: Float = track.gone.flatMap { $0.count == 2 ? Float(max(0, min(1, ($0[1] - CGFloat(at)) / ($0[1] - $0[0])))) : nil } ?? 1
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for (w, l) in worn {
            let hat = w.rides == .crown, still = (w.rides == .body && track.hold == true) || (hat && track.firm == true)
            let x = (still ? first[0] : mix(0)) * k, y = (still && !hat ? first[1] : mix(1)) * k, r = (still ? first[2] : mix(2)) * .pi / 180
            let sink = w.rides == .crown || (w.rides == .helmet && track.hold == true) ? (still ? first[3] : mix(3)) : 0
            let lean = w.lean(track.side == true), fit = (hat ? track.fit ?? 1 : 1) * lean.fit
            let wx = w.x * fit + lean.dx, wy = w.y + lean.dy + sink
            let size = CGSize(width: w.width * fit * u, height: w.width * fit * w.ratio * u)
            let at = CGPoint(x: x + (wx * cos(r) - wy * sin(r)) * u, y: y + (wx * sin(r) + wy * cos(r)) * u)
            let turn = CGAffineTransform(rotationAngle: r)
            l.setAffineTransform(.identity)
            l.bounds = CGRect(origin: .zero, size: size)
            l.position = at
            l.setAffineTransform(turn)
            l.opacity = fade
            l.isHidden = false
            if w.rides == .helmet, let wall {
                let oval = CGRect(x: 0, y: 0, width: size.width * (Wear.wall.left + Wear.wall.right), height: size.height * (Wear.wall.up + Wear.wall.down))
                wall.setAffineTransform(.identity)
                if wall.bounds.size != oval.size { wall.bounds = oval; wall.path = CGPath(ellipseIn: oval, transform: nil) }
                wall.position = at
                wall.setAffineTransform(turn)
                wall.opacity = fade
                wall.isHidden = false
            }
        }
        CATransaction.commit()
    }

    private var held = false
    func play(_ on: Bool) {
        guard held == on, let p = player else { return }
        held = !on
        link?.isPaused = held
        if !on { p.pause() } else if looper != nil || (p.currentItem.map { $0.currentTime() < $0.duration } ?? false) { p.play() }
    }

    func stop() {
        player?.pause()
        link?.invalidate(); link = nil
        watch = nil
        if let wake { NotificationCenter.default.removeObserver(wake) }
        looper = nil
        film.player = nil
        player = nil
    }
}

import AVFoundation
import SwiftUI
import UIKit

/// A looping, silent, see-through clip of Kevin (HEVC with alpha), played by the system's own video layer:
/// decoding is done in hardware and costs the interface nothing.
enum Film {
    /// Low Power Mode or a hot phone: keep the picture, drop what moves by itself.
    static var frugal: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled || ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue }

    static func view(_ name: String, loops: Bool = true, playing: Bool = true, ready: Binding<Bool>) -> AnyView? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "mov") else { return nil }
        return AnyView(FilmView(url: url, loops: loops, playing: playing, ready: ready).id(name).allowsHitTesting(false))
    }
}

private struct FilmView: UIViewRepresentable {
    var url: URL
    var loops: Bool
    /// False while something covers the film: a decoder that nobody sees only warms the phone.
    var playing = true
    @Binding var ready: Bool

    func makeUIView(context: Context) -> FilmLayerView {
        let v = FilmLayerView()
        DispatchQueue.main.async { ready = false } // a new player has nothing to show yet
        v.start(url, loops: loops) { ready = true }
        return v
    }
    func updateUIView(_ v: FilmLayerView, context: Context) { v.play(playing) }
    static func dismantleUIView(_ v: FilmLayerView, coordinator: ()) { v.stop() }
}

final class FilmLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var film: AVPlayerLayer { layer as! AVPlayerLayer }
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var watch: NSKeyValueObservation?
    private var wake: NSObjectProtocol?

    /// A clip that does not loop plays once and rests on its last frame.
    func start(_ url: URL, loops: Bool, ready: @escaping () -> Void) {
        backgroundColor = .clear
        isOpaque = false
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

    private var held = false
    func play(_ on: Bool) {
        guard held == on, let p = player else { return }
        held = !on
        if !on { p.pause() } else if looper != nil || (p.currentItem.map { $0.currentTime() < $0.duration } ?? false) { p.play() }
    }

    func stop() {
        player?.pause()
        watch = nil
        if let wake { NotificationCenter.default.removeObserver(wake) }
        looper = nil
        film.player = nil
        player = nil
    }
}

import AVFoundation
import SwiftUI
import UIKit

/// A looping, silent, see-through clip of Kevin (HEVC with alpha), played by the system's own video layer:
/// decoding is done in hardware and costs the interface nothing.
enum Film {
    static func view(_ name: String, ready: Binding<Bool>) -> AnyView? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "mov") else { return nil }
        return AnyView(FilmView(url: url, ready: ready).allowsHitTesting(false))
    }
}

private struct FilmView: UIViewRepresentable {
    var url: URL
    @Binding var ready: Bool

    func makeUIView(context: Context) -> FilmLayerView {
        let v = FilmLayerView()
        DispatchQueue.main.async { ready = false } // a new player has nothing to show yet
        v.start(url) { ready = true }
        return v
    }
    func updateUIView(_ v: FilmLayerView, context: Context) {}
    static func dismantleUIView(_ v: FilmLayerView, coordinator: ()) { v.stop() }
}

final class FilmLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var film: AVPlayerLayer { layer as! AVPlayerLayer }
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var watch: NSKeyValueObservation?
    private var wake: NSObjectProtocol?

    func start(_ url: URL, ready: @escaping () -> Void) {
        backgroundColor = .clear
        isOpaque = false
        let item = AVPlayerItem(url: url)
        let p = AVQueuePlayer()
        p.isMuted = true
        p.allowsExternalPlayback = false
        p.preventsDisplaySleepDuringVideoPlayback = false
        p.automaticallyWaitsToMinimizeStalling = false
        looper = AVPlayerLooper(player: p, templateItem: item)
        film.player = p
        film.videoGravity = .resizeAspect
        film.pixelBufferAttributes = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        film.backgroundColor = UIColor.clear.cgColor
        watch = film.observe(\.isReadyForDisplay, options: [.initial, .new]) { layer, _ in
            if layer.isReadyForDisplay { DispatchQueue.main.async(execute: ready) }
        }
        wake = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak p] _ in p?.play() }
        player = p
        p.play()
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

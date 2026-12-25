import SwiftUI
import UserNotifications

@main
struct DontLetItDieApp: App {
    @UIApplicationDelegateAdaptor(Delegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    @State private var game: Game
    @State private var shop: Shop

    init() {
        let g = Game()
        _game = State(initialValue: g)
        _shop = State(initialValue: Shop(game: g))
        Delegate.game = g
        Track.start()
    }

    var body: some Scene {
        WindowGroup {
            GameView()
                .environment(game)
                .environment(shop)
                .task { await shop.load() }
                .task { try? await Task.sleep(for: .seconds(2)); Sound.warm() }
        }
        .onChange(of: phase, initial: true) {
            if phase == .active { game.start(); Watch.renew() } else if phase == .background { game.stop() }
        }
    }
}

/// Watch shifts arrive as push notifications.
enum Watch {
    /// Sends the current token and time zone again if the player has already agreed.
    static func renew() {
        guard DemoAPI.scene == nil else { return }
        Task { if await allowed() { await UIApplication.shared.registerForRemoteNotifications() } }
    }
    /// A note on this phone for the moment the next press is free again. Nothing is sent anywhere, and it only shows if notifications are allowed.
    static func remind(at ms: Double, name: String) {
        guard DemoAPI.scene == nil else { return }
        let wait = ms / 1000 - Date().timeIntervalSince1970
        guard wait > 60 else { return }
        let c = UNMutableNotificationContent()
        c.title = String(localized: "Your press is back")
        c.body = String(localized: "\(name) could use it. One press a day.")
        c.sound = .default
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["press-back"])
        center.add(UNNotificationRequest(identifier: "press-back", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)))
    }
    static func allowed() async -> Bool { await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .authorized }
    static func undecided() async -> Bool { await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined }
    static func ask() async -> Bool {
        let yes = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        Track.log(yes ? "push_allowed" : "push_denied")
        if yes { await UIApplication.shared.registerForRemoteNotifications() }
        return yes
    }
}

final class Delegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    @MainActor static var game: Game?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        #if DEBUG
        let sandbox = true
        #else
        let sandbox = false
        #endif
        let hex = token.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in try? await Self.game?.api.push(token: hex, sandbox: sandbox) }
    }
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {}
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        await Self.game?.refresh()
        return [.banner, .sound]
    }
}

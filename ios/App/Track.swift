import Foundation
import StoreKit
import FirebaseCore
import FirebaseAnalytics

/// Anonymous usage events for Firebase. Off in demo scenes, in tests, and in any build made without GoogleService-Info.plist.
/// No advertising identifier is linked (FirebaseAnalyticsCore), and nothing a player typed is ever sent.
enum Track {
    private static var on = false

    static func start() {
        guard !on, DemoAPI.scene == nil, Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return }
        FirebaseApp.configure()
        on = true
        Task { Analytics.setUserProperty(await buildType(), forName: "build_type") }
    }

    /// Where this copy came from, as the App Store itself says: the receipt file's name is deprecated and tells less.
    private static func buildType() async -> String {
        #if DEBUG
        return "debug"
        #else
        guard let result = try? await AppTransaction.shared else { return "unknown" }
        switch result {
        case .verified(let t), .unverified(let t, _): return t.environment == .production ? "appstore" : "testflight"
        }
        #endif
    }

    /// Forgets the analytics identity of this install. Part of "Delete my data".
    static func reset() { if on { Analytics.resetAnalyticsData() } }

    static func log(_ event: String, _ values: [String: Any] = [:]) {
        guard on else { return }
        Analytics.logEvent(event, parameters: values.isEmpty ? nil : values)
    }
}

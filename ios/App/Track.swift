import Foundation
import FirebaseCore
import FirebaseAnalytics

/// Anonymous usage events for Firebase. Off in demo scenes, in tests, and in any build made without GoogleService-Info.plist.
/// No advertising identifier is linked (FirebaseAnalyticsCore), and nothing a player typed is ever sent.
enum Track {
    private static var on = false

    static func start() {
        guard !on, DemoAPI.scene == nil, Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return }
        FirebaseApp.configure()
        Analytics.setUserProperty(buildType, forName: "build_type")
        on = true
    }

    private static var buildType: String {
        #if DEBUG
        "debug"
        #else
        Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" ? "testflight" : "appstore"
        #endif
    }

    /// Forgets the analytics identity of this install. Part of "Delete my data".
    static func reset() { if on { Analytics.resetAnalyticsData() } }

    static func log(_ event: String, _ values: [String: Any] = [:]) {
        guard on else { return }
        Analytics.logEvent(event, parameters: values.isEmpty ? nil : values)
    }
}

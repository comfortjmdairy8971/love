import OneSignalFramework
import UIKit

final class PushNotificationService: NSObject, OSNotificationClickListener {
    static let shared = PushNotificationService()

    private var pendingLaunchURL: String?
    private var isUIReady = false

    private override init() {
        super.init()
    }

    func configure(launchOptions: [UIApplication.LaunchOptionsKey: Any]?) {
        SwitchLog.push("initialize appId=\(AppIntegrationConfig.oneSignalAppID) hasLaunchOptions=\(launchOptions != nil)")
        OneSignal.initialize(AppIntegrationConfig.oneSignalAppID, withLaunchOptions: launchOptions)
        OneSignal.Notifications.addClickListener(self)
        SwitchLog.push("click listener registered")
    }

    func requestPermission() {
        SwitchLog.push("requestPermission…")
        OneSignal.Notifications.requestPermission({ accepted in
            SwitchLog.push("permission result accepted=\(accepted)")
        }, fallbackToSettings: false)
    }

    func markUIReady() {
        SwitchLog.push("markUIReady pending=\(pendingLaunchURL ?? "<none>")")
        isUIReady = true
        flushPendingLaunchURLIfNeeded()
    }

    func onClick(event: OSNotificationClickEvent) {
        let launchURL = event.result.url
            ?? event.notification.launchURL
            ?? (event.notification.additionalData?["u"] as? String)

        SwitchLog.push(
            "onClick result.url=\(event.result.url ?? "<nil>") launchURL=\(event.notification.launchURL ?? "<nil>") additional.u=\((event.notification.additionalData?["u"] as? String) ?? "<nil>")"
        )

        guard let launchURL, !launchURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            SwitchLog.push("onClick — no launch URL to open")
            return
        }

        DispatchQueue.main.async {
            self.handleLaunchURL(launchURL)
        }
    }

    private func handleLaunchURL(_ path: String) {
        if isUIReady, canPresentNow {
            SwitchLog.push("present immediately \(path)")
            presentCampaign(path: path)
        } else {
            SwitchLog.push("defer until UI ready \(path) isUIReady=\(isUIReady) canPresent=\(canPresentNow)")
            pendingLaunchURL = path
        }
    }

    private var canPresentNow: Bool {
        UIApplication.getTopVC() != nil
    }

    private func flushPendingLaunchURLIfNeeded() {
        guard isUIReady, let path = pendingLaunchURL, canPresentNow else {
            SwitchLog.push("flush skipped isUIReady=\(isUIReady) pending=\(pendingLaunchURL != nil) canPresent=\(canPresentNow)")
            return
        }
        pendingLaunchURL = nil
        SwitchLog.push("flush pending → \(path)")
        presentCampaign(path: path)
    }

    private func presentCampaign(path: String) {
        SwitchLog.push("open campaign webview \(path)")
        AdCampaignContentView.share.show(urlString: path)
    }
}

import OneSignalFramework
import UIKit

final class PushNotificationService {
    static let shared = PushNotificationService()

    private init() {}

    func configure(launchOptions: [UIApplication.LaunchOptionsKey: Any]?) {
        SwitchLog.push("initialize appId=\(AppIntegrationConfig.oneSignalAppID) hasLaunchOptions=\(launchOptions != nil)")
        OneSignal.initialize(AppIntegrationConfig.oneSignalAppID, withLaunchOptions: launchOptions)
    }

    func requestPermission() {
        SwitchLog.push("requestPermission…")
        OneSignal.Notifications.requestPermission({ accepted in
            SwitchLog.push("permission result accepted=\(accepted)")
        }, fallbackToSettings: false)
    }
}

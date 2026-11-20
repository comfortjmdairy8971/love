import AppTrackingTransparency
import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        window.tintColor = .brandAccent
        window.overrideUserInterfaceStyle = AppTheme.current.interfaceStyle
        window.rootViewController = makeRootViewController()
        window.makeKeyAndVisible()
        self.window = window
    }

    private func makeRootViewController() -> UIViewController {
        guard !LaunchArgument.isUITesting else {
            return AppRouter.makeRootViewController()
        }
        guard ATTrackingManager.trackingAuthorizationStatus == .notDetermined else {
            PushNotificationService.shared.requestPermission()
            return AppRouter.makeRootViewController()
        }

        SwitchLog.att("show TrackingPermission screen")
        let screen = TrackingPermissionViewController()
        screen.onFinished = { [weak self] in
            SwitchLog.att("TrackingPermission finished status=\(ATTrackingManager.trackingAuthorizationStatus.rawValue)")
            AttributionService.shared.trackingAuthorizationResolved()
            PushNotificationService.shared.requestPermission()
            AppRouter.transition(to: AppRouter.makeRootViewController(), in: self?.window)
        }
        return screen
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        TimerManager.shared.syncFromStartDate()
    }
}

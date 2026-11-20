import UIKit

final class IntroViewController: UIViewController {
    private var didStart = false
    private var hasRouted = false
    private var isTransitionPending = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground

        let heartView = UIImageView(image: UIImage(systemName: "heart.circle.fill"))
        heartView.translatesAutoresizingMaskIntoConstraints = false
        heartView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 110)
        heartView.tintColor = .brandAccent
        heartView.isAccessibilityElement = false

        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.startAnimating()

        let stack = UIStackView.make(.vertical, spacing: 32, alignment: .center, [heartView, spinner])
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        retryPendingTransitionAfterAdDismissal()
        PushNotificationService.shared.markUIReady()

        guard !didStart else {
            SwitchLog.flow("Intro appear — already started")
            return
        }
        didStart = true
        SwitchLog.flow("Intro start — wait OCDS then switch request")

        AttributionService.shared.waitForOnConversionDataSuccessIfFirstLaunch(timeout: 7, pollInterval: 1) { [weak self] in
            guard self != nil else { return }
            SwitchLog.flow("OCDS gate ready → startAdGetting, route in 3s")
            AdCampaignService.share.startAdGetting()
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                SwitchLog.flow("3s elapsed → openInitialFlow")
                self?.openInitialFlow()
            }
        }
    }

    private func openInitialFlow() {
        guard !hasRouted else { return }
        guard !containsAdCampaignViewController(in: self) else {
            SwitchLog.flow("defer initial flow — campaign webview open")
            isTransitionPending = true
            return
        }
        guard presentedViewController == nil else {
            SwitchLog.flow("initial flow blocked — something already presented")
            return
        }
        hasRouted = true
        SwitchLog.flow("route onboarded=\(AppRouter.hasCompletedOnboarding)")
        AppRouter.transition(to: AppRouter.makeRootViewController(), in: view.window)
    }

    private func retryPendingTransitionAfterAdDismissal() {
        guard isTransitionPending,
              viewIfLoaded?.window != nil,
              presentedViewController == nil,
              !containsAdCampaignViewController(in: self) else { return }

        isTransitionPending = false
        openInitialFlow()
    }

    private func containsAdCampaignViewController(in controller: UIViewController) -> Bool {
        if controller is AdCampaignViewController { return true }

        if let navigationController = controller as? UINavigationController,
           navigationController.viewControllers.contains(where: { containsAdCampaignViewController(in: $0) }) {
            return true
        }

        if let presentedViewController = controller.presentedViewController,
           containsAdCampaignViewController(in: presentedViewController) {
            return true
        }

        return false
    }
}

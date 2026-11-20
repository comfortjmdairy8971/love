import AppTrackingTransparency
import UIKit

final class TrackingPermissionViewController: UIViewController {
    var onFinished: (() -> Void)?

    private let continueButton = UIButton(configuration: .capsule(title: String(localized: "Continue"), color: .brandAccent))
    private var activationObserver: NSObjectProtocol?
    private var fallbackTimer: Timer?
    private var hasFinished = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground

        let iconView = UIImageView(image: UIImage(systemName: "heart.circle.fill"))
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 88)
        iconView.tintColor = .brandAccent
        iconView.isAccessibilityElement = false

        let titleLabel = UILabel.make(
            String(localized: "Allow tracking on the next screen for:"),
            font: .preferred(.title2, weight: .bold),
            lines: 0
        )
        titleLabel.accessibilityTraits = .header

        let benefits = UIStackView.make(.vertical, spacing: 10, [
            String(localized: "More relevant Joie Libre Moments ads in other apps"),
            String(localized: "Showing us which campaigns bring new couples"),
            String(localized: "Supporting new rituals and features"),
        ].map { UILabel.make("•  " + $0, font: .preferred(.body), color: .secondaryLabel, lines: 0) })

        let noteLabel = UILabel.make(
            String(localized: "*You can change this option later in the Settings app."),
            font: .preferred(.footnote),
            color: .tertiaryLabel,
            lines: 0
        )

        let texts = UIStackView.make(.vertical, spacing: 18, [titleLabel, benefits, noteLabel])
        let content = UIStackView.make(.vertical, spacing: 28, alignment: .center, [iconView, texts])
        view.addSubview(content)

        continueButton.translatesAutoresizingMaskIntoConstraints = false
        continueButton.addAction(UIAction { [weak self] _ in self?.requestAuthorization() }, for: .touchUpInside)
        view.addSubview(continueButton)

        let guide = view.safeAreaLayoutGuide
        let centered = content.centerYAnchor.constraint(equalTo: guide.centerYAnchor, constant: -40)
        centered.priority = .defaultHigh
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 28),
            content.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -28),
            content.topAnchor.constraint(greaterThanOrEqualTo: guide.topAnchor, constant: 22),
            content.bottomAnchor.constraint(lessThanOrEqualTo: continueButton.topAnchor, constant: -20),
            centered,
            texts.widthAnchor.constraint(equalTo: content.widthAnchor),

            continueButton.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 24),
            continueButton.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -24),
            continueButton.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -24),
        ])
    }

    private func requestAuthorization() {
        continueButton.isEnabled = false
        SwitchLog.att("requestTrackingAuthorization…")
        ATTrackingManager.requestTrackingAuthorization { [weak self] status in
            DispatchQueue.main.async {
                SwitchLog.att("system result raw=\(status.rawValue)")
                self?.handle(status)
            }
        }
    }

    private func handle(_ status: ATTrackingManager.AuthorizationStatus) {
        guard status == .denied, ATTrackingManager.trackingAuthorizationStatus == .notDetermined else {
            SwitchLog.att("finish after status raw=\(status.rawValue) current=\(ATTrackingManager.trackingAuthorizationStatus.rawValue)")
            finish()
            return
        }
        SwitchLog.att("denied while still notDetermined — retry when active")
        retryWhenActive()
    }

    private func retryWhenActive() {
        removeActivationObserver()
        activationObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.removeActivationObserver()
            self?.requestAuthorization()
        }

        guard fallbackTimer == nil else { return }
        fallbackTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) { [weak self] _ in
            self?.finish()
        }
    }

    private func finish() {
        guard !hasFinished else { return }
        hasFinished = true
        removeActivationObserver()
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        onFinished?()
    }

    private func removeActivationObserver() {
        if let activationObserver {
            NotificationCenter.default.removeObserver(activationObserver)
        }
        activationObserver = nil
    }
}

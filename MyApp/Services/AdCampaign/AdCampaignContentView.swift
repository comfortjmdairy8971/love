
import UIKit
import WebKit

protocol AdCampaignViewDelegate {
    func adViewDidShow(adContentView: AdCampaignContentView)
}

class AdCampaignContentView {
    let viewController: AdCampaignViewController

    var delegate: AdCampaignViewDelegate?

    static let share = AdCampaignContentView()

    private var onHide: (()->Void)?

    func show(urlString: String, _ onHide: (() -> Void)? = nil) {
        guard let adUrl = URL(string: urlString) else {
            SwitchLog.ad("webview show skipped — invalid urlString=\(urlString)")
            return
        }

        SwitchLog.ad("webview present url=\(adUrl.absoluteString)")
        viewController.dismissCompletion = onHide
        viewController.webString = nil
        viewController.baseUrl = nil
        viewController.webUrl = adUrl

        let navController = UINavigationController(rootViewController: viewController)

        if let topController = UIApplication.getTopVC() {
            navController.modalPresentationStyle = .fullScreen
            topController.present(navController, animated: true, completion: nil)
        } else {
            SwitchLog.ad("webview present failed — no top VC")
        }
    }

    func show(webString: String, baseUrl: String, _ onHide: (() -> Void)? = nil) {
        SwitchLog.ad("webview present HTML baseUrl=\(baseUrl) bytes=\(webString.utf8.count)")
        viewController.dismissCompletion = onHide
        viewController.webUrl = nil
        viewController.webString = webString
        viewController.baseUrl = URL(string: baseUrl)

        DispatchQueue.main.async {
            let navController = UINavigationController(rootViewController: self.viewController)

            if let topController = UIApplication.getTopVC() {
                navController.modalPresentationStyle = .fullScreen
                topController.present(navController, animated: true, completion: nil)
            } else {
                SwitchLog.ad("HTML webview present failed — no top VC")
            }
        }
    }

    func didShow() {
        delegate?.adViewDidShow(adContentView: self)
    }

    private init() {
        viewController = AdCampaignViewController()
        viewController.adView = self
    }
}

class AdCampaignViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private var queuedReloadURL: URL?

    private let desktopBrowserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 13_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.0 Safari/605.1.15"

    private var usesWebHistoryBackButton = false

    private var webBackButton: UIBarButtonItem!

    private var isTrackingGoogleSignIn = false

    private var mobileBrowserAgent: String = "Mozilla/5.0 (\(UIDevice.current.name); CPU iPhone OS \(UIDevice.current.systemVersion) like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(UIDevice.current.systemVersion) Mobile/\(UIDevice.current.localizedModel) Safari/604.1"

    var baseUrl: URL?

    private var isDesktopBrowsingMode = false

    var webString: String?

    private var adWebView: WKWebView?

    private var queuedGoogleSignInURL: URL?

    var adView: AdCampaignContentView?

    var dismissCompletion: (() -> Void)?

    var webUrl: URL?

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        configureBackNavigationButton()
        configureAdWebView()
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = .white
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        adView?.didShow()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        guard let adWebView else { return }
        let topSafeArea = view.safeAreaInsets.top
        adWebView.frame = CGRect(
            x: 0,
            y: topSafeArea,
            width: view.bounds.width,
            height: view.bounds.height - topSafeArea
        )
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        let completion = dismissCompletion
        dismissCompletion = nil
        tearDownAdWebView()
        webUrl = nil
        webString = nil
        baseUrl = nil
        completion?()
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url, url.host?.contains("apps.apple.com") == true {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            decisionHandler(.cancel)
            showAppStoreNotice()
            return
        }

        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }

        if navigationAction.targetFrame?.isMainFrame == false {
            decisionHandler(.allow)
            return
        }

        if let host = url.host, Self.googleIdentityHosts.contains(where: { host.contains($0) }) {
            if isTrackingGoogleSignIn {
                inspectGoogleSignInRedirect(with: url)
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
                beginGoogleSignIn(for: url)
            }
            return
        }

        inspectGoogleSignInRedirect(with: url)

        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if usesWebHistoryBackButton {
            webBackButton.isEnabled = webView.canGoBack
        }
    }

    @objc func backTapped(_ sender: UIButton) {
        guard let adWebView, adWebView.canGoBack else { return }
        adWebView.goBack()
    }

    func setButton() {
        usesWebHistoryBackButton = true
        let button = webBackButton.customView as? UIButton
        button?.removeTarget(self, action: #selector(dismissAdScreenByButton), for: .touchUpInside)
        button?.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
    }

    private func isCompletedSignInURL(_ url: URL) -> Bool {
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            let queryItems = components.queryItems ?? []
            if queryItems.contains(where: { Self.successfulAuthQueryKeys.contains($0.name.lowercased()) }) {
                return true
            }
        }

        if let fragment = url.fragment?.lowercased() {
            let fragmentPairs = fragment.split(separator: "&")
            for pair in fragmentPairs {
                let parts = pair.split(separator: "=")
                guard let key = parts.first?.lowercased() else { continue }
                if Self.successfulAuthQueryKeys.contains(String(key)) {
                    return true
                }
            }
        }

        return false
    }

    @objc private func dismissAdScreenByButton() {
        self.dismiss(animated: true, completion: nil)
    }

    private func inspectGoogleSignInRedirect(with url: URL) {
        guard isTrackingGoogleSignIn else { return }
        detectSuccessfulSignIn(with: url)
    }

    private func detectSuccessfulSignIn(with url: URL) {
        guard isTrackingGoogleSignIn else { return }
        guard isCompletedSignInURL(url) else { return }

        finishGoogleSignIn()
    }

    private func clearGoogleSignInState() {
        isTrackingGoogleSignIn = false
        queuedReloadURL = nil
    }

    private func configureBackNavigationButton() {
        let button = UIButton(type: .system)
        button.setTitle("Back", for: .normal)

        if let backImage = UIImage(systemName: "chevron.backward") {
            button.setImage(backImage, for: .normal)
        }

        button.titleLabel?.font = UIFont.systemFont(ofSize: 18)
        button.tintColor = navigationController?.navigationBar.tintColor

        button.imageEdgeInsets = UIEdgeInsets(top: 0, left: -10, bottom: 0, right: 0)
        button.titleEdgeInsets = UIEdgeInsets(top: 0, left: -5, bottom: 0, right: 0)

        button.sizeToFit()
        button.addTarget(self, action: #selector(dismissAdScreenByButton), for: .touchUpInside)

        webBackButton = UIBarButtonItem(customView: button)
        self.navigationItem.leftBarButtonItem = webBackButton
    }

    private func enableDesktopAgentForGoogleSignIn(using initialURL: URL) {
        _ = initialURL
        guard !isTrackingGoogleSignIn else { return }

        isTrackingGoogleSignIn = true

        guard let webView = adWebView else { return }
        if !isDesktopBrowsingMode {
            webView.customUserAgent = desktopBrowserAgent
            isDesktopBrowsingMode = true
        }
    }

    private func beginGoogleSignIn(for url: URL) {
        queuedGoogleSignInURL = url
        enableDesktopAgentForGoogleSignIn(using: url)

        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self else { return }
            guard let targetURL = self.queuedGoogleSignInURL else { return }
            guard let webView = self.adWebView else { return }

            let request = URLRequest(url: targetURL)
            webView.load(request)
        }
    }

    private func finishGoogleSignIn() {
        queuedGoogleSignInURL = nil
        restoreMobileAgentAndReload()
    }

    private func restoreMobileAgentAndReload() {
        guard let webView = adWebView else {
            clearGoogleSignInState()
            return
        }

        guard let currentURL = webView.url else {
            clearGoogleSignInState()
            return
        }

        queuedReloadURL = currentURL

        webView.customUserAgent = mobileBrowserAgent
        isDesktopBrowsingMode = false

        webView.stopLoading()

        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self else { return }
            guard let targetURL = self.queuedReloadURL else {
                self.clearGoogleSignInState()
                return
            }
            guard let webView = self.adWebView else {
                self.clearGoogleSignInState()
                return
            }

            let request = URLRequest(url: targetURL)
            webView.load(request)
            self.clearGoogleSignInState()
        }
    }

    private func showAppStoreNotice() {
        let alert = UIAlertController(title: "Apple Store will be opened in a few seconds", message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in
            self.dismiss(animated: true, completion: nil)
        })
        present(alert, animated: true)
    }

    private func configureAdWebView() {
        guard webUrl != nil || webString != nil else { return }

        tearDownAdWebView()

        let webView = WKWebView(frame: .zero)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.customUserAgent = mobileBrowserAgent

        let topSafeArea = view.safeAreaInsets.top
        webView.frame = CGRect(
            x: 0,
            y: topSafeArea,
            width: view.bounds.width,
            height: view.bounds.height - topSafeArea
        )

        view.addSubview(webView)
        adWebView = webView

        if let adUrl = webUrl {
            webView.load(URLRequest(url: adUrl))
        } else if let webString {
            webView.loadHTMLString(webString, baseURL: baseUrl)
        }
    }

    private func tearDownAdWebView() {
        adWebView?.navigationDelegate = nil
        adWebView?.uiDelegate = nil
        adWebView?.stopLoading()
        adWebView?.removeFromSuperview()
        adWebView = nil
        isDesktopBrowsingMode = false
        isTrackingGoogleSignIn = false
        queuedGoogleSignInURL = nil
        queuedReloadURL = nil
    }
}

extension AdCampaignViewController {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard navigationAction.targetFrame == nil else { return nil }
        guard let url = navigationAction.request.url else { return nil }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            guard let webView = self.adWebView else { return }
            let request = URLRequest(url: url)
            webView.load(request)
        }

        return nil
    }
}

extension AdCampaignViewController {
    private static let successfulAuthQueryKeys: Set<String> = [
        "code",
        "access_token",
        "id_token"
    ]

    private static let googleIdentityHosts: [String] = [
        "accounts.google.com",
        "accounts.youtube.com"
    ]
}

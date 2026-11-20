
import Foundation
import UIKit

class AdCampaignBanerView: UIView {
    private var pendingNewAdPresentation = false

    private var isAdPageOpen = false

    private var bannerImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.layer.masksToBounds = true
        return imageView
    }()

    private let adContentPresenter = AdCampaignContentView.share

    private lazy var dismissButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "xmark"), for: .normal)
        button.tintColor = .link
        button.addTarget(self, action: #selector(handleDismissButtonTap), for: .touchUpInside)
        button.backgroundColor = .white.withAlphaComponent(0.4)
        button.layer.cornerRadius = 5
        return button
    }()

    var networkManagerr: AdCampaignManager?

    private var bannerThumbnail: UIImage? = UIImage(named: "banner_empty") {
        didSet {
            DispatchQueue.main.async {
                self.bannerImageView.image = self.bannerThumbnail
            }
        }
    }

    private let bannerDisplayWidth: CGFloat = 300

    var adData: AdCampaignModel? = nil {
        didSet {
            if let imageUrlString = adData?.thumbUrl {
                networkManagerr?.getImage(urlString: imageUrlString) { img in
                    self.bannerThumbnail = img
                }
            }
        }
    }

    var notShowBanner = true

    private let bannerDisplayHeight: CGFloat = 40

    override init(frame: CGRect) {
        super.init(frame: frame)

        adContentPresenter.delegate = self
        configureBannerView()
        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(handleBannerTap)))
    }

    func showNew() {
        pendingNewAdPresentation = true
        presentCurrentAd()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        guard notShowBanner == false else { return }
        guard adData != nil else { return }
        guard adData?.isNew == false else { return }
        guard let parentVC = UIApplication.getTopVC() else { return }
        guard (parentVC as? UIAlertController) == nil else { return }

        if !isAdPageOpen {
            if isAppeared {
                if self.superview !== parentVC.view {
                    dismissBanner() {
                        self.presentBanner(in: parentVC.view )
                    }
                }
            } else {
                self.presentBanner(in: parentVC.view )
            }
        }
    }

    func showAdVieww(from string: String, baseUrl: String) {
        isAdPageOpen = true
        adContentPresenter.show(webString: string, baseUrl: baseUrl) {
            self.isAdPageOpen = false
        }
    }

    private func resolveAdURL() -> String? {
        guard let adUrl = adData?.adUrl else { return nil }
        if !pendingNewAdPresentation {
            return adUrl
        } else {
            pendingNewAdPresentation = false
            return adUrl.addParamsToURL(params: networkManagerr?.newDataPrm() ?? "")
        }
    }

    @objc private func handleDownwardSwipe() {
        dismissBanner()
    }

    @objc private func handleBannerTap() {
        presentCurrentAd()
    }

    private func presentBanner(in parentView: UIView) {
        bannerImageView.image = bannerThumbnail
        let safeAreaBottom = parentView.safeAreaInsets.bottom

        self.frame = CGRect(x: (parentView.frame.width - bannerDisplayWidth) / 2,
                            y: parentView.frame.height,
                            width: bannerDisplayWidth,
                            height: bannerDisplayHeight)

        parentView.addSubview(self)

        UIView.animate(withDuration: 0.3, animations: { [self] in
            self.frame = CGRect(x: (parentView.frame.width - bannerDisplayWidth) / 2,
                                y: parentView.frame.height - bannerDisplayHeight - safeAreaBottom - 0,
                                width: bannerDisplayWidth,
                                height: bannerDisplayHeight)
        }) { _ in
            self.isAppeared = true
        }
    }

    @objc private func handleDismissButtonTap() {
        dismissBanner()
    }

    private func presentCurrentAd() {
        guard let adUrl = resolveAdURL() else { return }
        isAdPageOpen = true
        adContentPresenter.show(urlString: adUrl) {
            self.isAdPageOpen = false
        }
    }

    private func dismissBanner(_ completion: (()->Void)? = nil) {
        if let superview = superview {
            UIView.animate(withDuration: 0.3, animations: {
                self.frame = CGRect(x: self.frame.origin.x,
                                    y: superview.frame.height,
                                    width: self.frame.width,
                                    height: self.frame.height)
            }) { _ in
                self.removeFromSuperview()
                self.isAppeared = false
                completion?()
            }
        } else {
            self.isAppeared = false
            completion?()
        }
    }

    private func configureBannerView() {
        self.clipsToBounds = true
        self.backgroundColor = .green
        self.layer.cornerRadius = 3

        self.addSubview(bannerImageView)

        bannerImageView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            bannerImageView.topAnchor.constraint(equalTo: self.topAnchor),
            bannerImageView.bottomAnchor.constraint(equalTo: self.bottomAnchor),
            bannerImageView.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            bannerImageView.trailingAnchor.constraint(equalTo: self.trailingAnchor)
        ])

        self.addSubview(dismissButton)

        dismissButton.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            dismissButton.topAnchor.constraint(equalTo: self.topAnchor, constant: 4),
            dismissButton.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -4),
            dismissButton.widthAnchor.constraint(equalToConstant: 30),
            dismissButton.heightAnchor.constraint(equalToConstant: 30)
        ])

        let swipeDownGesture = UISwipeGestureRecognizer(target: self, action: #selector(handleDownwardSwipe))
        swipeDownGesture.direction = .down
        self.addGestureRecognizer(swipeDownGesture)
    }

    private(set) var isAppeared = false
}

extension AdCampaignBanerView: AdCampaignViewDelegate {
    func adViewDidShow(adContentView: AdCampaignContentView) {
        guard adData?.isNew == true else { return }
        adContentPresenter.viewController.setButton()
    }
}

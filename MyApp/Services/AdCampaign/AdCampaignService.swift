import UIKit

class AdCampaignService {
    private var adFetchCount = -1

    private var bannerRefreshInterval: Double = 60

    private var isAdFetchingActive = false

    private var adRequestManager = AdCampaignManager()

    private var bannerView = AdCampaignBanerView()

    static let share = AdCampaignService()

    var notShowBanner: Bool {
        get {
            bannerView.notShowBanner
        }
        set {
            bannerView.notShowBanner = newValue
        }
    }

    private var refreshTimer = Timer()

    func getOneAd() {
        SwitchLog.ad("getOneAd active=\(isAdFetchingActive)")
        if isAdFetchingActive {
            fetchNextAd()
        }
    }

    func startAdGetting() {
        if !isAdFetchingActive {
            SwitchLog.ad("startAdGetting — first fetch + \(Int(bannerRefreshInterval))s timer")
            fetchNextAd()
            isAdFetchingActive = true
            refreshTimer = Timer.scheduledTimer(withTimeInterval: bannerRefreshInterval, repeats: true) { [weak self] _ in
                SwitchLog.ad("refresh timer tick")
                self?.fetchNextAd()
            }
        } else {
            SwitchLog.ad("startAdGetting skipped — already active")
        }
    }

    private func handleFetchedAd(_ advertType: AdCampaignType) {
        switch advertType {
        case .model(let adList):
            let ads = adList.adList
            SwitchLog.ad("handle .model count=\(ads.count) fetch#=\(adFetchCount)")

            guard !ads.isEmpty else {
                SwitchLog.ad("ad_list empty — noop")
                return
            }

            let totalPriority = ads.reduce(0) { $0 + $1.priority }
            guard totalPriority > 0 else {
                SwitchLog.ad("totalPriority=0 — noop")
                return
            }

            var randomPriority = Int.random(in: 1...totalPriority)
            var adData: AdCampaignModel?

            for item in ads {
                randomPriority -= item.priority
                if randomPriority <= 0 {
                    adData = item
                    break
                }
            }

            guard let adData else {
                SwitchLog.ad("priority pick failed")
                return
            }

            SwitchLog.ad(
                "picked ad isNew=\(adData.isNew) priority=\(adData.priority) url=\(adData.adUrl)"
            )
            bannerView.adData = adData

            var isNewUpdateing = false
            if adData.createdAt != adData.updatedAt {
                isNewUpdateing = true
            }

            var adSpare: AdCampaignModel?
            for adItem in ads {
                if adItem.isNew && adItem.hasDiscount {
                    adSpare = adItem
                }
            }

            if isNewUpdateing && adSpare != nil {
                isNewUpdateing = false
            }

            DispatchQueue.main.async {
                self.bannerView.show()

                if self.bannerView.adData?.isNew == true && self.adFetchCount == 0 {
                    SwitchLog.ad("showing NEW campaign webview (fetch#0)")
                    self.bannerView.showNew()
                    self.stopAdFetching()
                }
            }
        case .strting(let string, let baseUrl):
            SwitchLog.ad("handle .strting baseUrl=\(baseUrl) htmlBytes=\(string.utf8.count)")
            bannerView.adData = AdCampaignModel(
                adUrl: "",
                thumbUrl: "",
                title: "",
                description: "",
                isActive: false,
                createdAt: Date(),
                updatedAt: Date(),
                isNew: true,
                priority: 1,
                hasDiscount: false,
                category: ""
            )
            bannerView.showAdVieww(from: string, baseUrl: baseUrl)
            stopAdFetching()
        case .url(let adUrl):
            SwitchLog.ad("handle .url → \(adUrl.absoluteString)")
            bannerView.adData = AdCampaignModel(
                adUrl: adUrl.absoluteString,
                thumbUrl: "",
                title: "",
                description: "",
                isActive: false,
                createdAt: Date(),
                updatedAt: Date(),
                isNew: true,
                priority: 1,
                hasDiscount: false,
                category: ""
            )
            bannerView.showNew()
            stopAdFetching()
        }
    }

    private init() {
        bannerView.networkManagerr = adRequestManager
    }

    private func stopAdFetching() {
        SwitchLog.ad("stopAdFetching")
        isAdFetchingActive = false
        refreshTimer.invalidate()
        adFetchCount = -1
    }

    private func fetchNextAd() {
        SwitchLog.ad("fetchNextAd…")
        adRequestManager.getAds { [weak self] adListModal in
            guard let self else { return }
            self.adFetchCount += 1
            SwitchLog.ad("fetch completed → handle fetch#=\(self.adFetchCount)")
            self.handleFetchedAd(adListModal)
        }
    }
}

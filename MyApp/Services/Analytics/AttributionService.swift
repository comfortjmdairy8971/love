import AppTrackingTransparency
import AppsFlyerLib
import Foundation

final class AttributionService: NSObject, AppsFlyerLibDelegate, AppsFlyerDeepLinkDelegate {
    static let shared = AttributionService()

    private let store = AttributionParameterStore.shared
    private let ud = UserDefaults.standard
    private let firstLaunchGateCompletedKey = "af_first_launch_gate_completed"

    private var isStartDeferred = false
    private var hasStartedAppsFlyer = false
    private var didReceiveOCDSThisLaunch = false
    private var waitTimer: DispatchSourceTimer?
    private var ocdsWaitStartedAt: Date?

    private override init() {
        super.init()
    }

    func configure() {
        let af = AppsFlyerLib.shared()
        SwitchLog.af("configure begin appId=\(AppIntegrationConfig.appStoreAppID) ATT=\(Self.attStatusLabel)")
#if DEBUG
        af.isDebug = true
        SwitchLog.af("debug logging enabled")
#endif
        af.initialize(
            devKey: AppIntegrationConfig.appsFlyerDevKey,
            appId: AppIntegrationConfig.appStoreAppID
        )
        let uid = af.getAppsFlyerUID()
        af.customerUserID = uid
        SwitchLog.af("initialized uid=\(uid)")
        af.delegate = self
        af.deepLinkDelegate = self

        af.registerSessionReadyListener { [weak self] in
            SwitchLog.af("sessionReady fired")
            self?.startSession()
        }
    }

    func trackingAuthorizationResolved() {
        SwitchLog.af("trackingAuthorizationResolved deferred=\(isStartDeferred) ATT=\(Self.attStatusLabel)")
        guard isStartDeferred else {
            SwitchLog.af("start was not deferred — nothing to resume")
            return
        }
        isStartDeferred = false
        startAppsFlyer()
    }

    private func startSession() {
        let status = ATTrackingManager.trackingAuthorizationStatus
        SwitchLog.af("startSession ATT=\(Self.attStatusLabel)")
        guard status != .notDetermined else {
            isStartDeferred = true
            SwitchLog.af("ATT notDetermined — deferring AppsFlyer.start()")
            return
        }
        startAppsFlyer()
    }

    private func startAppsFlyer() {
        guard !hasStartedAppsFlyer else {
            SwitchLog.af("start skipped — already started")
            return
        }
        hasStartedAppsFlyer = true
        SwitchLog.af("calling AppsFlyer.start()")
        AppsFlyerLib.shared().start()
        if waitTimer != nil, ocdsWaitStartedAt == nil {
            ocdsWaitStartedAt = Date()
            SwitchLog.af("OCDS wait timeout started after AppsFlyer.start()")
        }
    }

    func didResolveDeepLink(_ result: DeepLinkResult) {
        switch result.status {
        case .notFound:
            SwitchLog.af("deep link not found")
            return
        case .failure:
            SwitchLog.af("deep link failure: \(result.error?.localizedDescription ?? "unknown")")
            return
        case .found:
            SwitchLog.af("deep link found")
        @unknown default:
            SwitchLog.af("deep link unknown status")
            return
        }

        guard let dl = result.deepLink else {
            SwitchLog.af("deep link found but DeepLink object missing")
            return
        }

        store.saveDeepLinkParamIfNeeded(key: "deep_link_value", from: dl.clickEvent)
        store.saveDeepLinkParamIfNeeded(key: "deep_link_sub1", from: dl.clickEvent)
        store.saveDeepLinkParamIfNeeded(key: "deep_link_sub2", from: dl.clickEvent)
        store.saveDeepLinkParamIfNeeded(key: "deep_link_sub3", from: dl.clickEvent)
        store.saveDeepLinkParamIfNeeded(key: "deep_link_sub4", from: dl.clickEvent)
        store.saveDeepLinkParamIfNeeded(key: "deep_link_sub5", from: dl.clickEvent)
        store.saveDeepLinkParamIfNeeded(key: "deep_link_sub6", from: dl.clickEvent)
        store.saveDeepLinkParamIfNeeded(key: "deep_link_sub7", from: dl.clickEvent)
        store.saveDeepLinkParamIfNeeded(key: "deep_link_sub8", from: dl.clickEvent)
        store.saveDeepLinkParamIfNeeded(key: "deep_link_sub9", from: dl.clickEvent)
        store.saveDeepLinkParamIfNeeded(key: "deep_link_sub10", from: dl.clickEvent)

        store.saveAllIfMissing(buildPayload(from: dl))

        SwitchLog.af("deep link payload=\(dl.toString()) deferred=\(dl.isDeferred)")
        ud.set(true, forKey: "udlHandledThisLaunch")
    }

    func onConversionDataSuccess(_ data: [AnyHashable: Any]) {
        var dict: [String: Any] = [:]
        data.forEach { dict[String(describing: $0.key)] = $0.value }
        store.saveAllIfMissing(dict)
        didReceiveOCDSThisLaunch = true
        SwitchLog.af("OCDS success keys=\(Array(dict.keys).sorted())")
        SwitchLog.af("OCDS values=\(dict)")
    }

    func onConversionDataFail(_ error: Error) {
        SwitchLog.af("OCDS fail: \(error.localizedDescription)")
    }

    func waitForOnConversionDataSuccessIfFirstLaunch(
        timeout: TimeInterval = 15,
        pollInterval: TimeInterval = 1,
        onReady: @escaping () -> Void
    ) {
        SwitchLog.af(
            "waitForOCDS needsGate=\(needsFirstLaunchGate) hasOCDS=\(didReceiveOCDSThisLaunch) startedAF=\(hasStartedAppsFlyer)"
        )

        guard needsFirstLaunchGate else {
            SwitchLog.af("first-launch gate already completed — continue")
            onReady()
            return
        }

        if didReceiveOCDSThisLaunch {
            SwitchLog.af("OCDS already received — complete gate")
            completeFirstLaunchGateIfNeeded()
            onReady()
            return
        }

        waitTimer?.cancel()
        waitTimer = nil
        ocdsWaitStartedAt = hasStartedAppsFlyer ? Date() : nil

        let timer = DispatchSource.makeTimerSource(queue: .main)
        waitTimer = timer
        timer.schedule(deadline: .now(), repeating: pollInterval)
        timer.setEventHandler { [weak self] in
            guard let self else { return }

            if self.didReceiveOCDSThisLaunch {
                SwitchLog.af("OCDS arrived during wait — finishing gate")
                self.finishFirstLaunchWait(onReady: onReady)
                return
            }

            guard self.hasStartedAppsFlyer else { return }

            if self.ocdsWaitStartedAt == nil {
                self.ocdsWaitStartedAt = Date()
                SwitchLog.af("OCDS wait clock started")
            }

            guard let startedAt = self.ocdsWaitStartedAt,
                  Date().timeIntervalSince(startedAt) >= timeout else {
                return
            }

            SwitchLog.af("OCDS timeout after \(Int(timeout))s — continue without attribution")
            self.finishFirstLaunchWait(onReady: onReady)
        }
        timer.resume()

        if hasStartedAppsFlyer {
            SwitchLog.af("waiting up to \(Int(timeout))s for OCDS (poll=\(Int(pollInterval))s)")
        } else {
            SwitchLog.af("waiting for AppsFlyer.start() before OCDS timeout (then \(Int(timeout))s)")
        }
    }

    private func finishFirstLaunchWait(onReady: @escaping () -> Void) {
        waitTimer?.cancel()
        waitTimer = nil
        ocdsWaitStartedAt = nil
        completeFirstLaunchGateIfNeeded()
        SwitchLog.af("first-launch wait finished → onReady")
        onReady()
    }

    private var needsFirstLaunchGate: Bool {
        !ud.bool(forKey: firstLaunchGateCompletedKey)
    }

    private func completeFirstLaunchGateIfNeeded() {
        guard needsFirstLaunchGate else { return }
        ud.set(true, forKey: firstLaunchGateCompletedKey)
        SwitchLog.af("persisted af_first_launch_gate_completed=true")
    }

    private func buildPayload(from dl: DeepLink) -> [String: Any] {
        var payload: [String: Any] = dl.clickEvent
        func put(_ k: String, _ v: Any?) {
            if let v { payload[k] = v }
        }

        put("deep_link_value", dl.deeplinkValue)
        put("click_http_referrer", dl.clickHTTPReferrer)
        put("match_type", dl.matchType)
        payload["is_deferred"] = dl.isDeferred

        put("media_source", dl.mediaSource)
        put("campaign", dl.campaign)
        put("campaign_id", dl.campaignId)
        put("af_sub1", dl.afSub1)
        put("af_sub2", dl.afSub2)
        put("af_sub3", dl.afSub3)
        put("af_sub4", dl.afSub4)
        put("af_sub5", dl.afSub5)

        return payload
    }

    private static var attStatusLabel: String {
        switch ATTrackingManager.trackingAuthorizationStatus {
        case .notDetermined: return "notDetermined"
        case .restricted: return "restricted"
        case .denied: return "denied"
        case .authorized: return "authorized"
        @unknown default: return "unknown"
        }
    }
}

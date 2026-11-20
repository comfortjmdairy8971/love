import AdSupport
import AppTrackingTransparency
import Foundation

enum AppIntegrationConfig {
    static let appsFlyerDevKey = "2P6yvoiq7fpNNQGjs7JMZN"
    static let appStoreAppID = "6825926761"
    static let oneSignalAppID = "06f7d739-142f-4a7a-a3ac-c5d3a475d022"

    static let campaignSource = "joilibmo_iosapp"
    static let campaignLandingURL = "https://comfortjmdairy.com/ad/"

    static var advertisingIdentifier: String? {
        guard ATTrackingManager.trackingAuthorizationStatus == .authorized else {
            return nil
        }
        return ASIdentifierManager.shared().advertisingIdentifier.uuidString
    }
}

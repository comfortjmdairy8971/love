import AppsFlyerLib
import OneSignalFramework
import UIKit

final class AdCampaignManager: NSObject {
    private var capturedTrackingRedirectURL: URL?

    private lazy var session: URLSession = {
        URLSession(configuration: .default, delegate: self, delegateQueue: nil)
    }()

    private let requestUserAgent =
        "Mozilla/5.0 (\(UIDevice.current.name); CPU iPhone OS \(UIDevice.current.systemVersion) like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(UIDevice.current.systemVersion) Mobile/\(UIDevice.current.localizedModel) Safari/604.1"

    private var appsFlyerUserID: String {
        AppsFlyerLib.shared().getAppsFlyerUID()
    }

    private var oneSignalPushToken: String {
        OneSignal.User.pushSubscription.token ?? ""
    }

    private var vendorIdentifier: String {
        UIDevice.current.identifierForVendor?.uuidString ?? ""
    }

    private var attributionParameters: [(String, String)] {
        [
            ("device_id", configuredDeviceIdentifier),
            ("utm_source", campaignSource),
            ("push-token", oneSignalPushToken),
            ("appsf_cuid", appsFlyerUserID),
            ("idfv", vendorIdentifier)
        ]
    }

    private var campaignSource: String {
        AppIntegrationConfig.campaignSource
    }

    private var configuredDeviceIdentifier: String {
        AppIntegrationConfig.advertisingIdentifier ?? ""
    }

    private var combinedQueryString: String {
        var paramsStr = ""
        var nonEmptyKeys = Set<String>()
        for val in attributionParameters {
            paramsStr += val.0 + "=" + val.1 + "&"
            if !val.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                nonEmptyKeys.insert(val.0)
            }
        }

        let attributionParameters = String.readAllAFParams()
        SwitchLog.ad("AF params from store count=\(attributionParameters.count) keys=\(Array(attributionParameters.keys).sorted())")
        let query = String.buildURLQuery(from: attributionParameters, preservingNonEmptyKeys: nonEmptyKeys)
        paramsStr += query
        paramsStr = paramsStr.trimmingCharacters(in: CharacterSet(charactersIn: "&"))

        return paramsStr
    }

    func newDataPrm() -> String {
        let query = combinedQueryString
        SwitchLog.ad("newDataPrm length=\(query.count)")
        return query
    }

    func getImage(urlString: String, completion: @escaping (UIImage) -> Void) {
        guard let imageUrl = URL(string: urlString) else {
            SwitchLog.ad("getImage invalid url=\(urlString)")
            return
        }

        URLSession.shared.dataTask(with: imageUrl) { data, _, error in
            if let error {
                SwitchLog.ad("getImage error=\(error.localizedDescription)")
                return
            }

            if let data, let image = UIImage(data: data) {
                DispatchQueue.main.async {
                    completion(image)
                }
            } else {
                SwitchLog.ad("getImage empty/invalid image data")
            }
        }.resume()
    }

    func getAds(completion: @escaping (AdCampaignType) -> Void) {
        capturedTrackingRedirectURL = nil

        let urlString = makeAdRequestURLString()
        SwitchLog.ad("GET \(urlString)")
        SwitchLog.ad(
            "core params device_id=\(configuredDeviceIdentifier.isEmpty ? "<empty>" : configuredDeviceIdentifier) utm_source=\(campaignSource) appsf_cuid=\(appsFlyerUserID) idfv=\(vendorIdentifier) pushTokenEmpty=\(oneSignalPushToken.isEmpty)"
        )

        guard let url = URL(string: urlString) else {
            SwitchLog.ad("invalid request URL")
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(requestUserAgent, forHTTPHeaderField: "User-Agent")

        let task = session.dataTask(with: request) { [weak self] data, response, error in
            guard let self else { return }

            if let error {
                SwitchLog.ad("request error=\(error.localizedDescription)")
                return
            }

            guard let data else {
                SwitchLog.ad("request returned empty data")
                return
            }
            guard let httpResponse = response as? HTTPURLResponse else {
                SwitchLog.ad("request missing HTTPURLResponse")
                return
            }

            SwitchLog.ad("response status=\(httpResponse.statusCode) bytes=\(data.count) finalURL=\(httpResponse.url?.absoluteString ?? "<nil>")")

            if let finalURL = self.capturedTrackingRedirectURL {
                SwitchLog.ad("captured tracking redirect → \(finalURL.absoluteString)")
                DispatchQueue.main.async {
                    completion(.url(finalURL))
                }
                return
            }

            guard (200..<300).contains(httpResponse.statusCode) else {
                SwitchLog.ad("non-2xx status=\(httpResponse.statusCode) — skip UI")
                return
            }

            guard !data.isEmpty else {
                SwitchLog.ad("empty body — skip UI")
                return
            }

            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601

            do {
                let adList = try decoder.decode(AdCampaignListModel.self, from: data)
                SwitchLog.ad("decoded JSON ad_list count=\(adList.adList.count)")
                DispatchQueue.main.async {
                    completion(.model(adList))
                }
            } catch {
                let string = self.decodeResponseText(data: data, response: response)
                let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
                let baseUrl = "\(components?.scheme ?? "")://\(components?.host ?? "")"
                let preview = string.prefix(180).replacingOccurrences(of: "\n", with: " ")
                SwitchLog.ad("JSON decode failed (\(error.localizedDescription)) → HTML/string fallback preview=\(preview)")
                DispatchQueue.main.async {
                    completion(.strting(string, baseUrl))
                }
            }
        }

        task.resume()
    }

    private func makeAdRequestURLString() -> String {
        AppIntegrationConfig.campaignLandingURL + "?" + combinedQueryString
    }

    private func decodeResponseText(data: Data, response: URLResponse?) -> String {
        var string = String(data: data, encoding: .utf8)

        if string == nil, let encodingName = response?.textEncodingName {
            let encoding = CFStringConvertIANACharSetNameToEncoding(encodingName as CFString)
            let stringEncoding = CFStringConvertEncodingToNSStringEncoding(encoding)
            string = String(data: data, encoding: String.Encoding(rawValue: stringEncoding))
        }

        return string ?? "server string is empty"
    }
}

extension AdCampaignManager: URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        let next = request.url?.absoluteString ?? "<nil>"
        if next.contains("tid=") || next.contains("tkn=") {
            SwitchLog.ad("intercept redirect status=\(response.statusCode) → \(next)")
            capturedTrackingRedirectURL = request.url
            completionHandler(nil)
        } else {
            SwitchLog.ad("follow redirect status=\(response.statusCode) → \(next)")
            completionHandler(request)
        }
    }
}

enum AdCampaignType {
    case url(URL)
    case strting(String, String)
    case model(AdCampaignListModel)
}

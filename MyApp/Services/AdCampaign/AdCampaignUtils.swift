import UIKit

extension UIApplication {
    static func getTopVC(_ vc: UIViewController? = {
        var rootViewController: UIViewController?
        let allScenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }

        for scene in allScenes {
            for window in scene.windows where !window.isHidden {
                rootViewController = window.rootViewController
                break
            }
            if rootViewController != nil {
                break
            }
        }
        return rootViewController
    }()) -> UIViewController? {
        if let navController = vc as? UINavigationController {
            return getTopVC(navController.viewControllers.last)
        } else if let tabController = vc as? UITabBarController {
            if let selected = tabController.selectedViewController {
                return getTopVC(selected)
            }
        } else if let presented = vc?.presentedViewController {
            return getTopVC(presented)
        }
        return vc
    }
}

extension String {
    func addParamsToURL(params: String) -> String? {
        guard var urlComponents = URLComponents(string: self) else { return nil }

        let paramPairs = params.split(separator: "&")

        if urlComponents.queryItems == nil {
            urlComponents.queryItems = []
        }

        for param in paramPairs {
            let keyValue = param.split(separator: "=", maxSplits: 1)
            guard keyValue.count == 2 else { continue }

            // Values may arrive percent-encoded; decode once or URLComponents encodes them twice.
            let rawKey = String(keyValue[0])
            let rawValue = String(keyValue[1])
            let key = rawKey.removingPercentEncoding ?? rawKey
            let value = rawValue.removingPercentEncoding ?? rawValue

            if !(urlComponents.queryItems?.contains(where: { $0.name == key }) ?? false) {
                urlComponents.queryItems?.append(URLQueryItem(name: key, value: value))
            }
        }

        return urlComponents.url?.absoluteString
    }

    public static func buildURLQuery(
        from params: [String: Any],
        preservingNonEmptyKeys existingNonEmptyKeys: Set<String> = []
    ) -> String {
        func encode(_ s: String) -> String {
            let generalDelimiters = ":#[]@"
            let subDelimiters = "!$&'()*+,;="
            var allowed = CharacterSet.urlQueryAllowed
            allowed.remove(charactersIn: generalDelimiters + subDelimiters + "?/=+&%")
            return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        }

        func stringify(_ value: Any) -> String {
            switch value {
            case let s as String:
                return s.trimmingCharacters(in: .whitespacesAndNewlines)
            case let n as NSNumber:
                return CFBooleanGetTypeID() == CFGetTypeID(n) ? (n.boolValue ? "true" : "false") : n.stringValue
            case let a as [Any]:
                guard let d = try? JSONSerialization.data(withJSONObject: a, options: []),
                      let json = String(data: d, encoding: .utf8) else { return "" }
                return json
            case let d as [String: Any]:
                guard let data = try? JSONSerialization.data(withJSONObject: d, options: []),
                      let json = String(data: data, encoding: .utf8) else { return "" }
                return json
            default:
                return String(describing: value)
            }
        }

        let pairs: [String] = params.keys.sorted().compactMap { key in
            guard let rawValue = params[key] else { return nil }
            let str = stringify(rawValue).trimmingCharacters(in: .whitespacesAndNewlines)
            if str.isEmpty, existingNonEmptyKeys.contains(key) {
                return nil
            }
            return "\(encode(key))=\(encode(str))"
        }

        return pairs.joined(separator: "&")
    }

    public static func readAllAFParams(indexKey: String = "af_params_index") -> [String: Any] {
        let ud = UserDefaults.standard
        let keys = ud.stringArray(forKey: indexKey) ?? []

        var out: [String: Any] = [:]
        for key in keys {
            guard let obj = ud.object(forKey: key) else { continue }

            if let s = obj as? String,
               let data = s.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) {
                out[key] = json
            } else {
                out[key] = obj
            }
        }
        return out
    }
}

import Foundation

final class AttributionParameterStore {
    static let shared = AttributionParameterStore()

    private let ud = UserDefaults.standard
    private let indexKey = "af_params_index"

    private init() {}

    func saveDeepLinkParamIfNeeded(key: String, from dict: [String: Any]) {
        addKeyToIndexIfNeeded(key)

        guard dict.keys.contains(key) else {
            NSLog("[AFSDK] \(key) not present in clickEvent")
            return
        }

        let newStr = (dict[key] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if hasMeaningfulValue(forKey: key) {
            NSLog("[AFSDK] \(key) already set, keep existing")
            return
        }

        ud.set(newStr, forKey: key)
        NSLog("[AFSDK] \(key) saved (trimmed): '\(newStr)'")
    }

    func saveAllIfMissing(_ dict: [String: Any]) {
        for (rawKey, rawValue) in dict {
            let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { continue }

            addKeyToIndexIfNeeded(key)

            if hasMeaningfulValue(forKey: key) {
                continue
            }

            switch rawValue {
            case let s as String:
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                ud.set(trimmed, forKey: key)
            case let n as NSNumber:
                ud.set(n, forKey: key)
            case let b as Bool:
                ud.set(b, forKey: key)
            case let a as [Any]:
                if let data = try? JSONSerialization.data(withJSONObject: a, options: []),
                   let json = String(data: data, encoding: .utf8) {
                    ud.set(json, forKey: key)
                } else {
                    ud.set(String(describing: a), forKey: key)
                }
            case let d as [String: Any]:
                if let data = try? JSONSerialization.data(withJSONObject: d, options: []),
                   let json = String(data: data, encoding: .utf8) {
                    ud.set(json, forKey: key)
                } else {
                    ud.set(String(describing: d), forKey: key)
                }
            default:
                ud.set(String(describing: rawValue), forKey: key)
            }
        }

        ud.synchronize()
    }

    func addKeyToIndexIfNeeded(_ key: String) {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty else { return }

        var index = ud.stringArray(forKey: indexKey) ?? []
        if !index.contains(k) {
            index.append(k)
            ud.set(index, forKey: indexKey)
        }
    }

    func hasMeaningfulValue(forKey key: String) -> Bool {
        guard let obj = ud.object(forKey: key) else { return false }
        if let s = obj as? String {
            return !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return true
    }
}

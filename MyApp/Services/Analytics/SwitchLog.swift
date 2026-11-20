import Foundation

enum SwitchLog {
    static func att(_ message: String) {
        NSLog("[Switch][ATT] %@", message)
    }

    static func af(_ message: String) {
        NSLog("[Switch][AF] %@", message)
    }

    static func push(_ message: String) {
        NSLog("[Switch][Push] %@", message)
    }

    static func ad(_ message: String) {
        NSLog("[Switch][Ad] %@", message)
    }

    static func flow(_ message: String) {
        NSLog("[Switch][Flow] %@", message)
    }
}

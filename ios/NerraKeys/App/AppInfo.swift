import Foundation

/// Identity values read from the app's Info.plist.
enum AppInfo {
    private static var info: [String: Any] { Bundle.main.infoDictionary ?? [:] }

    static var displayName: String {
        info["CFBundleDisplayName"] as? String ?? info["CFBundleName"] as? String ?? ""
    }

    static var bundleIdentifier: String { Bundle.main.bundleIdentifier ?? "" }

    static var version: String { info["CFBundleShortVersionString"] as? String ?? "" }

    static var localNetworkUsage: String? { info["NSLocalNetworkUsageDescription"] as? String }
}

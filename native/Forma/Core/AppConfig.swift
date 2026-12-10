import Foundation

struct AppConfig: Sendable {
    /// The Forma backend origin. Empty in builds that were not pointed at a server.
    let apiBaseURL: URL?
    let buildChannel: String
    /// False inside the Simulator, where loopback reaches the Mac that hosts it.
    let isPhysicalDevice: Bool
    /// A release-blocking configuration problem found at launch. When set,
    /// `apiBaseURL` is nil so the app never sends credentials to a dev origin.
    let configurationIssue: String?

    init(
        apiBaseURL: URL?,
        buildChannel: String,
        isPhysicalDevice: Bool,
        configurationIssue: String? = nil
    ) {
        self.apiBaseURL = apiBaseURL
        self.buildChannel = buildChannel
        self.isPhysicalDevice = isPhysicalDevice
        self.configurationIssue = configurationIssue
    }

    static let current: AppConfig = {
        let info = Bundle.main.infoDictionary ?? [:]
        // The launch environment wins so a device build can be pointed at a
        // LAN address from the Xcode scheme without rebuilding the target.
        let override = ProcessInfo.processInfo.environment["FORMA_API_URL"]
        let raw = (override ?? info["FORMA_API_URL"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let channel = (info["FormaBuildChannel"] as? String ?? "production")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let url = raw.isEmpty ? nil : URL(string: raw).flatMap {
            $0.scheme?.hasPrefix("http") == true ? $0 : nil
        }
        #if targetEnvironment(simulator)
        let physicalDevice = false
        #else
        let physicalDevice = true
        #endif
        let releaseChannel = channel == "app-store" || channel == "production"
        let issue = releaseChannel ? productionIssue(for: raw) : nil
        return AppConfig(
            apiBaseURL: issue == nil ? url : nil,
            buildChannel: channel,
            isPhysicalDevice: physicalDevice,
            configurationIssue: issue
        )
    }()

    var isBackendConfigured: Bool { apiBaseURL != nil }

    var isDebugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    var usesLoopbackHost: Bool {
        guard let host = apiBaseURL?.host?.lowercased() else { return false }
        return host == "localhost" || host == "127.0.0.1" || host == "::1"
    }

    /// A loopback address points at the phone itself on a real device, so no
    /// request can ever leave it. This is the most common reason a device build
    /// reports that registration cannot reach the backend.
    var backendUnreachableOnThisDevice: Bool {
        isBackendConfigured && isPhysicalDevice && usesLoopbackHost
    }

    /// Copy an in-app screen can show when the build configuration, not the
    /// network, is the problem.
    var configurationHint: String? {
        if let configurationIssue { return configurationIssue }
        guard backendUnreachableOnThisDevice else { return nil }
        let origin = apiBaseURL?.absoluteString ?? "localhost"
        return "This build points at \(origin), which on a physical iPhone means the phone itself, so sign-in and registration can never reach a server. Point FORMA_API_URL at a reachable backend: your Mac's LAN address while developing (for example http://192.168.1.20:8787), or your deployed HTTPS API in production."
    }

    /// Rejects origins that must never ship in a release. Empty means "no
    /// backend configured", which the Account screen explains; it is not a dev
    /// origin. A non-empty origin must be HTTPS and publicly reachable.
    static func productionIssue(for raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        guard let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              !isDevelopmentHost(host),
              url.port != 8787 else {
            return "This release build points at \(trimmed), which is not a production HTTPS endpoint. Set FORMA_API_URL to the deployed API origin (https://…)."
        }
        return nil
    }

    /// Loopback, private LAN, link-local and Bonjour hosts are development
    /// addresses. A release on a phone can never use them.
    static func isDevelopmentHost(_ host: String) -> Bool {
        let value = host.lowercased()
        if value == "localhost" || value == "::1" || value == "[::1]" || value.hasSuffix(".local") {
            return true
        }
        if value.hasPrefix("127.") || value.hasPrefix("10.")
            || value.hasPrefix("192.168.") || value.hasPrefix("169.254.") {
            return true
        }
        if value.hasPrefix("172.") {
            let parts = value.split(separator: ".")
            if parts.count > 1, let second = Int(parts[1]), (16...31).contains(second) {
                return true
            }
        }
        return false
    }
}

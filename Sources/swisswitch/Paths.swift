import Foundation

/// Which build is running. A dev build (`scripts/bundle.sh`, ID io.zunish.Swisswitch.dev)
/// keeps its own defaults, support folder and log subsystem apart from the installed release.
/// Unbundled (`swift run`) counts as the release and shares its data.
enum AppIdentity {
    static let releaseBundleID = "io.zunish.Swisswitch"
    static let bundleID = Bundle.main.bundleIdentifier ?? releaseBundleID
    static let isDev = bundleID.hasSuffix(".dev")
    /// The folder under `~/Library/Application Support/`.
    static let supportFolder = isDev ? "swisswitch-dev" : "swisswitch"
}

extension URL {
    /// A file under `~/Library/Application Support/swisswitch/` (`swisswitch-dev/` for a dev
    /// build), or the path in the environment variable `override` when it's set.
    static func swisswitchSupportFile(_ relativePath: String, override: String) -> URL {
        if let path = ProcessInfo.processInfo.environment[override] {
            return URL(fileURLWithPath: path)
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appending(path: "\(AppIdentity.supportFolder)/\(relativePath)")
    }
}

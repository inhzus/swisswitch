import AppKit
import SwisswitchCore

/// A running app paired with its matcher candidate.
struct SwitchableApp {
    let app: NSRunningApplication
    let candidate: AppCandidate
}

/// Finds the running app for a key and brings it to the front. Never launches apps.
@MainActor
enum AppActivator {
    /// Regular running apps, scored by learned preference, with their key assignments.
    static func switchableApps(usage: UsageStore, keys: KeyAssignmentStore) -> [SwitchableApp] {
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        return RegularApps.all
            .filter { $0.localizedName != nil }
            .map { app in
                SwitchableApp(app: app, candidate: AppCandidate(
                    name: app.localizedName!, id: UsageStore.id(of: app), aliases: aliases(of: app),
                    pid: app.processIdentifier, isFrontmost: app.processIdentifier == frontPID,
                    score: usage.score(of: app),
                    assignment: keys.assignment(for: UsageStore.id(of: app))))
            }
    }

    static func activate(key: Character, usage: UsageStore, keys: KeyAssignmentStore) -> NSRunningApplication? {
        let apps = switchableApps(usage: usage, keys: keys)
        guard let pick = pickApp(for: key, among: apps.map(\.candidate)),
              let app = apps.first(where: { $0.candidate.pid == pick.pid })?.app
        else { return nil }

        usage.noteSwitch(to: app)
        if app.isHidden { app.unhide() }
        if !app.activate(options: .activateAllWindows) {
            // Cooperative activation can refuse a background app's request.
            // Opening an already-running app's bundle just brings it forward.
            let name = app.localizedName ?? "?"
            guard let url = app.bundleURL else {
                Log.warning("activating \(name) was refused and it has no bundle to open")
                return app
            }
            Log.info("activating \(name) was refused; opening its bundle instead")
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
                if let error { Log.error("could not open \(url.path): \(error)") }
            }
        }
        return app
    }

    /// The non-localized name, so "访达" is still reachable as Finder. Only one,
    /// so an app gets a single letter: CFBundleName ("Feishu") wins over the
    /// bundle file name ("Lark.app").
    private static func aliases(of app: NSRunningApplication) -> [String] {
        app.bundleURL.map(aliases(ofBundleAt:)) ?? []
    }

    private static var aliasCache: [URL: [String]] = [:]

    static func aliases(ofBundleAt url: URL) -> [String] {
        if let hit = aliasCache[url] { return hit }
        let bundleName = Bundle(url: url)?.infoDictionary?["CFBundleName"] as? String
        let aliases = [bundleName ?? url.deletingPathExtension().lastPathComponent]
        aliasCache[url] = aliases
        return aliases
    }

    /// Starts tracking which regular apps are running.
    static func start() { RegularApps.start() }
}

/// The running regular (Dock) apps, kept current from workspace notifications.
///
/// Any property read on an `NSRunningApplication`, even its pid, can be a Launch
/// Services round trip, and every activation makes them stale again. Scanning all
/// running processes (agents included, often hundreds) on each key press cost ~10 ms,
/// so only the regular apps are tracked and the full scan runs once.
@MainActor
private enum RegularApps {
    private static var byPID: [pid_t: NSRunningApplication]?
    private static var observers: [NSObjectProtocol] = []

    static var all: [NSRunningApplication] {
        if byPID == nil { rescan() }
        return byPID!.values.filter { !$0.isTerminated && $0.activationPolicy == .regular }
    }

    static func start() {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        // Launches, and activations of apps that turned regular later, add an app;
        // quitting removes it. `all` rechecks the policy of the apps it has.
        observers = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
        ].map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                else { return }
                let terminated = note.name == NSWorkspace.didTerminateApplicationNotification
                MainActor.assumeIsolated { update(app, terminated: terminated) }
            }
        }
    }

    private static func update(_ app: NSRunningApplication, terminated: Bool) {
        guard byPID != nil else { return }
        let pid = app.processIdentifier
        if terminated || app.isTerminated || app.activationPolicy != .regular {
            byPID?[pid] = nil
        } else {
            byPID?[pid] = app
        }
    }

    private static func rescan() {
        byPID = Dictionary(
            NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular }
                .map { ($0.processIdentifier, $0) },
            uniquingKeysWith: { _, new in new })
    }
}

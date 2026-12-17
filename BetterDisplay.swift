import AppKit

// Use the existing connection rule as the saved switch. There is no second
// setting to drift out of sync, and no need to enable CLI or network access.
@MainActor
enum BetterDisplay {
    static let identifier = "pro.betterdisplay.BetterDisplay"
    private static let key = "disconnectBuiltInOnExternal" as CFString

    static var enabled: Bool {
        CFPreferencesAppSynchronize(identifier as CFString)
        return CFPreferencesCopyAppValue(key, identifier as CFString) as? Bool ?? false
    }

    static var running: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: identifier).first
    }

    enum Failure: LocalizedError {
        case missing, busy, save, launch

        var errorDescription: String? {
            switch self {
            case .missing: return "BetterDisplay is missing. Install or reopen it, then retry."
            case .busy: return "BetterDisplay could not quit. Close any open prompts in BetterDisplay and try again."
            case .save: return "Couldn’t save the BetterDisplay connection setting."
            case .launch: return "Couldn’t reopen BetterDisplay. Open it from Applications and retry."
            }
        }
    }

    static func setEnabled(_ target: Bool) async throws {
        let app = running
        let changeRule = enabled != target
        guard changeRule || (target && app == nil) else { return }
        guard let url = app?.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier)
        else { throw Failure.missing }

        // Normal quit restores a disconnected panel. BetterDisplay reads its
        // preferences at launch. Never force-quit it or touch other settings.
        if changeRule, let app {
            guard app.terminate() else { throw Failure.busy }
            for _ in 0..<80 where !app.isTerminated {
                try await Task.sleep(for: .milliseconds(100))
            }
            guard app.isTerminated else { throw Failure.busy }
        }

        var saved = true
        if changeRule {
            CFPreferencesSetAppValue(key, target as CFBoolean, identifier as CFString)
            saved = CFPreferencesAppSynchronize(identifier as CFString) && enabled == target
        }
        // Also reopen after a failed write so the user's display manager
        // doesn't get left closed. A paused app needn't launch it at login.
        if app != nil || target {
            let options = NSWorkspace.OpenConfiguration()
            options.activates = false
            options.addsToRecentItems = false
            do {
                _ = try await NSWorkspace.shared.openApplication(at: url, configuration: options)
            } catch {
                throw Failure.launch
            }
        }
        guard saved else { throw Failure.save }
    }
}

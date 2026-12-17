import AppKit
import CoreGraphics
import IOKit
import Combine

private let dockDomain = "com.apple.dock" as CFString
private let orientation = "orientation" as CFString

// On Apple silicon an unused external port has no DisplayAttributes. When
// both kinds of screen are online, distinguish a monitor from e.g. Sidecar.
private func hasPhysicalMonitor() -> Bool? {
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault,
            IOServiceMatching("IOMobileFramebuffer"), &iterator) == KERN_SUCCESS else {
        return nil
    }
    defer { IOObjectRelease(iterator) }
    var sawExternalPort = false
    while case let port = IOIteratorNext(iterator), port != 0 {
        defer { IOObjectRelease(port) }
        guard IORegistryEntryCreateCFProperty(port, "external" as CFString, nil, 0)?
            .takeRetainedValue() as? Bool == true else { continue }
        sawExternalPort = true
        if IORegistryEntryCreateCFProperty(port, "DisplayAttributes" as CFString, nil, 0)?
            .takeRetainedValue() != nil { return true }
    }
    return sawExternalPort ? false : nil
}

struct Screens {
    let builtIn: Bool
    let external: Bool
    var target: String { external ? "left" : "bottom" }

    static func current() -> Screens? {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return nil }
        let online = ids.prefix(Int(count))
        guard online.contains(where: { CGDisplayIsActive($0) != 0 && CGDisplayIsAsleep($0) == 0 })
            else { return nil }
        let builtIn = online.contains { CGDisplayIsBuiltin($0) != 0 }
        let other = online.contains { CGDisplayIsBuiltin($0) == 0 }
        return Screens(builtIn: builtIn,
                       external: other && (!builtIn || hasPhysicalMonitor() != false))
    }
}

func dockPosition() -> String {
    CFPreferencesAppSynchronize(dockDomain)
    return CFPreferencesCopyAppValue(orientation, dockDomain) as? String ?? "bottom"
}

@MainActor
final class Automation: NSObject, ObservableObject {
    @Published private(set) var enabled = BetterDisplay.enabled
    @Published private(set) var switching = false
    @Published private(set) var screens = Screens.current()
    @Published private(set) var dock = dockPosition()
    @Published private(set) var message: String?
    private var lastPosition: String?
    private var pending: Timer?
    private var recheck: Timer?
    var iconChanged: (() -> Void)?

    func start() {
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        for event in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                      NSWorkspace.sessionDidBecomeActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(screenChanged),
                                                              name: event, object: nil)
        }
        if enabled && BetterDisplay.running == nil {
            setEnabled(true)
        } else {
            beginWatching()
        }
    }

    func refresh() {
        screens = Screens.current()
        dock = dockPosition()
    }

    func setEnabled(_ target: Bool, quit: Bool = false) {
        guard !switching else { return }
        // Block both pending and new Dock changes before BetterDisplay quits.
        switching = true
        enabled = target
        message = nil
        pending?.invalidate()
        pending = nil
        recheck?.invalidate()
        recheck = nil
        lastPosition = nil
        iconChanged?()
        Task {
            do {
                try await BetterDisplay.setEnabled(target)
            } catch {
                message = error.localizedDescription
            }
            enabled = BetterDisplay.enabled
            switching = false
            refresh()
            iconChanged?()
            if quit && !enabled && message == nil {
                NSApp.terminate(nil)
            } else {
                beginWatching()
            }
        }
    }

    private func beginWatching() {
        guard enabled else { return }
        // A soft disconnect can leave no usable screen at the last event.
        recheck = Timer.scheduledTimer(timeInterval: 5, target: self,
                                     selector: #selector(fallback), userInfo: nil, repeats: true)
        recheck?.tolerance = 0.5
        screenChanged()
    }

    @objc private func screenChanged() {
        guard !switching else { return }
        pending?.invalidate()
        // Wait for the panel and monitor to settle before touching the Dock.
        pending = Timer.scheduledTimer(timeInterval: 1.5, target: self,
                                      selector: #selector(settled), userInfo: nil, repeats: false)
    }

    @objc private func settled() {
        pending = nil
        guard !switching else { return }
        refresh()
        if enabled, let target = screens?.target { applyPosition(target) }
    }

    @objc private func fallback() {
        guard enabled, !switching, pending == nil, let current = Screens.current(),
              current.target != lastPosition else { return }
        screens = current
        applyPosition(current.target)
    }

    private func applyPosition(_ target: String) {
        guard enabled, !switching else { return }
        dock = dockPosition()
        guard dock != target else {
            lastPosition = target
            return
        }
        CFPreferencesSetAppValue(orientation, target as CFString, dockDomain)
        guard CFPreferencesAppSynchronize(dockDomain), dockPosition() == target else {
            message = "Couldn’t save the new Dock position."
            return
        }
        dock = target
        lastPosition = target
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock") {
            if app.processIdentifier > 0 && kill(app.processIdentifier, SIGTERM) != 0 {
                message = "macOS couldn’t refresh the Dock."
            }
        }
    }
}

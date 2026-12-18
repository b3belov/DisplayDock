import CoreGraphics
import Foundation
import IOKit

// Only use a monitor that's both online in Quartz and identifiable on a
// physical display port. WindowServer can publish a virtual placeholder
// when the last monitor is unplugged and the built-in panel is disabled.
private struct Monitor: Hashable {
    let vendor: UInt32
    let model: UInt32

    static func connected() -> Set<Monitor> {
        var result = Set<Monitor>()
        var ports: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault,
                IOServiceMatching("IOMobileFramebuffer"), &ports) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(ports) }
        while case let port = IOIteratorNext(ports), port != 0 {
            defer { IOObjectRelease(port) }
            guard property(port, "external") as? Bool == true,
                  let attributes = property(port, "DisplayAttributes") as? [String: Any],
                  let product = attributes["ProductAttributes"] as? [String: Any],
                  let vendor = product["LegacyManufacturerID"] as? UInt32,
                  let model = product["ProductID"] as? UInt32,
                  vendor > 0, vendor != UInt32.max, vendor != 0x756e6b6e else { continue }
            result.insert(Monitor(vendor: vendor, model: model))
        }
        return result
    }
}

private func property(_ service: io_service_t, _ key: String) -> Any? {
    IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0)?.takeRetainedValue()
}

private func lidIsClosed() -> Bool? {
    let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
    guard root != IO_OBJECT_NULL else { return nil }
    defer { IOObjectRelease(root) }
    return property(root, "AppleClamshellState") as? Bool
}

struct Screens: Equatable {
    let panel: CGDirectDisplayID?
    let closed: Bool?
    let activePanel: Bool
    let monitors: [CGDirectDisplayID]
    let usable: [CGDirectDisplayID]
    var builtIn: Bool { panel != nil }
    var target: String? {
        if !monitors.isEmpty { return "left" }
        return activePanel ? "bottom" : nil
    }

    static func current() -> Screens? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 64)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success,
              count < ids.count else { return nil }
        // An empty list is a recovery signal, not a reason to skip this pass.
        let online = ids.prefix(Int(count)).filter { $0 != kCGNullDirectDisplay }
        let panel = online.first { CGDisplayIsBuiltin($0) == 1 }
        let ports = Monitor.connected()
        let monitors = online.filter {
            CGDisplayIsBuiltin($0) == 0 &&
            ports.contains(Monitor(vendor: CGDisplayVendorNumber($0), model: CGDisplayModelNumber($0)))
        }
        func awake(_ id: CGDirectDisplayID) -> Bool {
            CGDisplayIsActive(id) == 1 && CGDisplayIsAsleep(id) == 0
        }
        return Screens(panel: panel, closed: lidIsClosed(), activePanel: panel.map(awake) ?? false,
                       monitors: monitors, usable: monitors.filter { awake($0) && CGDisplayIsInMirrorSet($0) == 0 })
    }
}

// CoreGraphics re-exports these two undocumented functions from SkyLight.
// Resolve them at runtime so the menu still opens if a symbol is removed.
enum DisplayControl {
    private typealias Configure = @convention(c) (CGDisplayConfigRef, CGDirectDisplayID, Bool) -> CGError
    private typealias List = @convention(c) (
        UInt32, UnsafeMutablePointer<CGDirectDisplayID>, UnsafeMutablePointer<UInt32>
    ) -> CGError

    private static let framework = dlopen(
        "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY | RTLD_LOCAL)
    private static let configure = framework.flatMap { dlsym($0, "CGSConfigureDisplayEnabled") }
        .map { unsafeBitCast($0, to: Configure.self) }
    private static let list = framework.flatMap { dlsym($0, "CGSGetDisplayList") }
        .map { unsafeBitCast($0, to: List.self) }

    static let unavailable: String? = {
        guard configure != nil, list != nil else { return "This version of macOS lacks the required display controls." }
        var chip = [CChar](repeating: 0, count: 128)
        var size = chip.count
        guard sysctlbyname("machdep.cpu.brand_string", &chip, &size, nil, 0) == 0,
              String(cString: chip).hasPrefix("Apple M") else { return "An Apple silicon MacBook is required." }
        // Reconnecting the panel on the base M3 can require a system restart.
        if String(cString: chip) == "Apple M3" { return "Automatic screen control is unavailable on the base M3." }
        return nil
    }()

    static func panelID() -> CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 64)
        var count: UInt32 = 0
        guard let list, list(UInt32(ids.count), &ids, &count) == .success, count < ids.count else { return nil }
        let panels = ids.prefix(Int(count)).filter { $0 != 0 && CGDisplayIsBuiltin($0) == 1 }
        return panels.count == 1 ? panels.first : nil
    }

    struct Failure: LocalizedError {
        let detail: String
        var errorDescription: String? { detail }
        init(_ detail: String) { self.detail = detail }
    }

    static func disconnect(_ panel: CGDirectDisplayID) throws {
        if let reason = unavailable { throw Failure(reason) }
        // Re-read after the debounce and recovery setup. Never issue a disable
        // against a cached display ID, a mirrored panel or a sleeping monitor.
        guard let screens = Screens.current(), screens.closed == false, screens.panel == panel,
              screens.activePanel, !screens.usable.isEmpty, CGDisplayIsInMirrorSet(panel) == 0,
              panelID() == panel else { throw Failure("Waiting for an active external monitor and an open lid.") }
        try change(panel, enabled: false)
    }

    static func restore(_ previous: CGDirectDisplayID) throws {
        // WindowServer can temporarily omit even the disabled panel. Only
        // fall back to an ID captured by this process before disconnection.
        if Screens.current()?.builtIn == true { return }
        let id = panelID() ?? previous
        guard id != kCGNullDirectDisplay, CGDisplayIsOnline(id) != 1 || CGDisplayIsBuiltin(id) == 1 else {
            throw Failure("The saved display ID has been reassigned.")
        }
        try change(id, enabled: true)
    }

    private static func change(_ panel: CGDirectDisplayID, enabled: Bool) throws {
        guard let configure else { throw Failure("The macOS display control is unavailable.") }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else {
            throw Failure("macOS could not start a display change.")
        }
        let result = configure(config, panel, enabled)
        guard result == .success else {
            CGCancelDisplayConfiguration(config)
            throw Failure("macOS rejected the display change (\(result.rawValue)).")
        }
        let committed = CGCompleteDisplayConfiguration(config, .forSession)
        guard committed == .success else {
            throw Failure("macOS could not apply the display change (\(committed.rawValue)).")
        }
    }
}

// Keep a second copy of this executable asleep on a pipe only while the
// panel is disconnected. If the menu bar app crashes, EOF wakes the copy
// with the panel's original ID even if the display list is now empty.
final class PanelRecovery {
    let id: CGDirectDisplayID
    private let lifetime = Pipe()
    private let process = Process()
    var running: Bool { process.isRunning }

    init(id: CGDirectDisplayID) throws {
        self.id = id
        guard let url = Bundle.main.executableURL else {
            throw DisplayControl.Failure("Couldn’t locate the screen recovery helper.")
        }
        process.executableURL = url
        process.arguments = ["--recover-on-exit", String(id)]
        process.standardInput = lifetime
        try process.run()
    }

    deinit { try? lifetime.fileHandleForWriting.close() }

    func disarm() {
        // The panel is already back. An old helper must not undo a later
        // disconnect if the user rapidly reconnects a monitor.
        if process.isRunning { process.terminate() }
    }

    static func waitForOwner(_ panel: CGDirectDisplayID) {
        _ = FileHandle.standardInput.readDataToEndOfFile()
        for _ in 0..<3 {
            let state = Screens.current()
            if state?.builtIn == true || state?.closed == true { return }
            try? DisplayControl.restore(panel)
            Thread.sleep(forTimeInterval: 1)
        }
    }
}

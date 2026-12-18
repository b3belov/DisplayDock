import AppKit
import SwiftUI

@main
@MainActor
struct DisplayDockApp {
    static func main() {
        if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--recover-on-exit",
           let id = CGDirectDisplayID(CommandLine.arguments[2]), id != kCGNullDirectDisplay {
            PanelRecovery.waitForOwner(id)
            return
        }
        if CommandLine.arguments.dropFirst().first == "--status" {
            let screens = Screens.current()
            let enabled = UserDefaults.standard.bool(forKey: Automation.preference)
            print("Automation: \(enabled ? "on" : "off")")
            print("Native display controls: \(DisplayControl.unavailable ?? "available")")
            print("Built-in panel ID: \(DisplayControl.panelID().map(String.init) ?? "unknown")")
            print("Lid: \(screens?.closed.map { $0 ? "closed" : "open" } ?? "unknown")")
            print("Physical monitors: \(screens?.monitors.count ?? 0)")
            print("Active, unmirrored monitors: \(screens?.usable.count ?? 0)")
            print("MacBook screen: \(screens.map { $0.builtIn ? "on" : "off" } ?? "waiting")")
            print("Current Dock: \(dockPosition())")
            print("Desired Dock: \(enabled ? screens?.target ?? "waiting for an awake display" : "unchanged")")
            return
        }
        let app = NSApplication.shared
        let delegate = StatusBar()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class StatusBar: NSObject, NSApplicationDelegate {
    private let automation = Automation()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.autosaveName = "DisplayDock"
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        item.button?.setAccessibilityLabel("DisplayDock")
        let panel = NSHostingController(rootView: ControlPanel(automation: automation))
        panel.sizingOptions = [.preferredContentSize]
        popover.contentViewController = panel
        popover.behavior = .transient
        automation.iconChanged = { [weak self] in self?.updateIcon() }
        updateIcon()
        automation.start()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !popover.isShown { togglePopover() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        automation.endSession()
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else if let button = item.button {
            automation.refresh()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func updateIcon() {
        let enabled = automation.enabled
        let label = automation.switching ? "Switching…" : enabled ? "On" : "Off"
        item.button?.toolTip = "DisplayDock · " + label
        item.button?.setAccessibilityValue(label)
        let image = NSImage(size: NSSize(width: 22, height: 18), flipped: false) { _ in
            NSColor.black.set()
            let frame = NSBezierPath(roundedRect: NSRect(x: 1.75, y: 4.75, width: 18.5, height: 12),
                                    xRadius: 2.25, yRadius: 2.25)
            frame.lineWidth = 1.5
            frame.stroke()
            func bar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
                NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h),
                             xRadius: 0.8, yRadius: 0.8).fill()
            }
            bar(10, 1.75, 2, 3)
            bar(6.5, 0.75, 9, 1.5)
            if enabled {
                bar(4.5, 7, 2, 7.5)
            } else {
                bar(8, 7.5, 2, 6.5)
                bar(12, 7.5, 2, 6.5)
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "DisplayDock"
        item.button?.image = image
    }
}

private struct ControlPanel: View {
    @ObservedObject var automation: Automation

    private var subtitle: String {
        if automation.switching { return "Applying changes…" }
        if automation.message != nil { return "Needs attention" }
        return automation.enabled ? "Automation on" : "Automation off"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 38, height: 38)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("DisplayDock").font(.system(size: 15, weight: .semibold))
                    Text(subtitle).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Automation", isOn: Binding(get: { automation.enabled },
                                                  set: { automation.setEnabled($0) }))
                    .labelsHidden().toggleStyle(.switch).disabled(automation.switching)
                    .accessibilityLabel("DisplayDock automation")
                    .help("Turning off restores the MacBook screen and keeps the Dock in place.")
            }
            Divider()
            VStack(spacing: 10) {
                status("laptopcomputer", "MacBook screen",
                       automation.screens.map { $0.builtIn ? "On" : "Off" } ?? "Waiting")
                status(automation.dock == "left" ? "rectangle.leftthird.inset.filled" :
                       automation.dock == "right" ? "rectangle.rightthird.inset.filled" :
                       "rectangle.bottomthird.inset.filled", "Dock position", automation.dock.capitalized)
            }
            if let warning = automation.message {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                if automation.switching {
                    ProgressView().controlSize(.small)
                    Text("Updating displays…").font(.callout).foregroundStyle(.secondary)
                } else {
                    Button {
                        if automation.enabled { automation.setEnabled(false, quit: true) }
                        else { NSApp.terminate(nil) }
                    } label: {
                        Label(automation.enabled ? "Turn Off & Quit" : "Quit DisplayDock", systemImage: "power")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .keyboardShortcut("q")
                }
                Spacer()
            }
        }
        .padding(17)
        .frame(width: 292)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func status(_ symbol: String, _ label: String, _ value: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).frame(width: 19).foregroundStyle(.secondary)
            Text(label)
            Spacer()
            Text(automation.switching ? "…" : value).foregroundStyle(.secondary)
        }
    }
}

import Cocoa
import SwiftUI
import WidgetKit

// MARK: - CLI commands

private func handleCLIArguments() {
    let args = Array(CommandLine.arguments.dropFirst())
    guard let first = args.first else { return }

    switch first {
    case "--kill", "-k":
        let currentPID = ProcessInfo.processInfo.processIdentifier
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: XDRIPC.bundleIdentifier) {
            if app.processIdentifier != currentPID {
                app.terminate()
            }
        }
        exit(0)

    case "--toggle":
        XDRIPC.post(XDRIPC.cmdToggle)
        exit(0)

    case "--cycle":
        XDRIPC.post(XDRIPC.cmdCycle)
        exit(0)

    case "--off":
        XDRIPC.post(XDRIPC.cmdOff)
        exit(0)

    case "--on":
        let requested = args.dropFirst().first.flatMap(Double.init)
        let target = (requested ?? XDRIPC.readState().multiplier) * 100.0
        let nearest = XDRIPC.presetCodes.min { abs(Double($0) - target) < abs(Double($1) - target) } ?? 200
        XDRIPC.post(XDRIPC.cmdOn(levelCode: nearest))
        exit(0)

    case "--status":
        let state = XDRIPC.readState()
        print("\(state.isActive ? "on" : "off") \(state.levelLabel)")
        exit(0)

    case "--settings":
        XDRIPC.post(XDRIPC.cmdOpenSettings)
        exit(0)

    case "--help", "-h":
        print("Usage: XDRBoost [--background | --on [1.5|2.0|3.0|4.0] | --off | --toggle | --cycle | --status | --settings | --kill]")
        exit(0)

    default:
        break
    }
}

// MARK: - App Delegate

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = XDRController()
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let currentPID = ProcessInfo.processInfo.processIdentifier
        if let bundleID = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .filter { $0.processIdentifier != currentPID }
            if !others.isEmpty {
                if !CommandLine.arguments.contains("--background") {
                    XDRIPC.post(XDRIPC.cmdOpenSettings)
                }
                ControlCenter.shared.reloadAllControls()
                WidgetCenter.shared.reloadAllTimelines()
                NSApp.terminate(nil)
                return
            }
        }

        controller.onOpenSettings = { [weak self] in
            self?.showSettingsWindow()
        }
        controller.start()

        if !CommandLine.arguments.contains("--background") {
            showSettingsWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettingsWindow()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutdown()
    }

    func showSettingsWindow() {
        if let window = settingsWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hosting = NSHostingController(rootView: SettingsView(controller: controller))
        let window = NSWindow(contentViewController: hosting)
        window.title = "XDR Boost"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        settingsWindow = window
        NSApp.activate(ignoringOtherApps: true)
    }
}

// MARK: - Entry Point

@main
struct XDRBoostMain {
    static func main() {
        handleCLIArguments()

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

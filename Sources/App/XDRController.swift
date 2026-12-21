// Ported in part from levelsio/xdr-boost (MIT License, Copyright (c) 2026
// Pieter Levels, https://github.com/levelsio/xdr-boost): the Metal overlay
// (multiply compositing / EDR), global hotkey, sleep/wake watchdog, and
// screenshot-suppression logic. The MIT notice is preserved in LICENSE.
// The surrounding controller, IPC, widget, and settings code is original.

import Carbon.HIToolbox
import Cocoa
import MetalKit
import Observation
import ServiceManagement
import WidgetKit
import notify

// MARK: - Metal Renderer

final class XDRRenderer: NSObject, MTKViewDelegate {
    private let commandQueue: MTLCommandQueue

    init?(device: MTLDevice) {
        guard let queue = device.makeCommandQueue() else { return nil }
        self.commandQueue = queue
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let desc = view.currentRenderPassDescriptor,
              let buf = commandQueue.makeCommandBuffer(),
              let enc = buf.makeRenderCommandEncoder(descriptor: desc) else { return }
        enc.endEncoding()
        if let drawable = view.currentDrawable {
            buf.present(drawable)
        }
        buf.commit()
    }
}

// MARK: - Controller

@MainActor
@Observable
final class XDRController: NSObject {
    private enum DefaultsKey {
        static let boostLevel = "boostLevel"
        static let hotkeyEnabled = "hotkeyEnabled"
        static let screenshotSuppression = "screenshotSuppression"
        static let showMenuBarIcon = "showMenuBarIcon"
    }

    private(set) var isActive = false
    private(set) var maxEDR: Double = 1.0
    private(set) var activeDisplayName: String = "No XDR display"

    var boostLevel: Double = 2.0 {
        didSet {
            let clamped = min(max(boostLevel, 1.0), 4.0)
            if clamped != boostLevel {
                boostLevel = clamped
                return
            }
            UserDefaults.standard.set(boostLevel, forKey: DefaultsKey.boostLevel)
            if isActive {
                updateOverlayInPlace()
            } else {
                publishState()
            }
        }
    }

    var hotkeyEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(hotkeyEnabled, forKey: DefaultsKey.hotkeyEnabled)
            if hotkeyEnabled {
                registerGlobalHotkey()
            } else {
                unregisterGlobalHotkey()
            }
        }
    }

    var screenshotSuppressionEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(screenshotSuppressionEnabled, forKey: DefaultsKey.screenshotSuppression)
            if screenshotSuppressionEnabled {
                installScreenshotMonitor()
            } else {
                removeScreenshotMonitor()
            }
        }
    }

    var showMenuBarIcon: Bool = false {
        didSet {
            UserDefaults.standard.set(showMenuBarIcon, forKey: DefaultsKey.showMenuBarIcon)
            updateStatusBarItem()
        }
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                fputs("Failed to update launch at login: \(error)\n", stderr)
            }
        }
    }

    var onOpenSettings: (() -> Void)?

    private var device: MTLDevice?
    private var overlayWindow: NSWindow?
    private var boostView: MTKView?
    private var boostRenderer: XDRRenderer?
    private var shouldBeActive = false

    private var statusItem: NSStatusItem?
    private var hotkeyRef: EventHotKeyRef?
    private var hotkeyHandlerRef: EventHandlerRef?
    private var watchdogTimer: Timer?
    private var screenshotMonitor: Any?
    private var suppressedForScreenshot = false
    private var screenshotRestoreTask: Task<Void, Never>?

    private var stateNotifyToken: Int32 = 0
    private var commandNotifyTokens: [Int32] = []
    private var signalSources: [DispatchSourceSignal] = []

    override init() {
        super.init()
        let defaults = UserDefaults.standard
        defaults.register(defaults: [
            DefaultsKey.boostLevel: 2.0,
            DefaultsKey.hotkeyEnabled: true,
            DefaultsKey.screenshotSuppression: true,
            DefaultsKey.showMenuBarIcon: false,
        ])

        self.boostLevel = min(max(defaults.double(forKey: DefaultsKey.boostLevel), 1.0), 4.0)
        self.hotkeyEnabled = defaults.bool(forKey: DefaultsKey.hotkeyEnabled)
        self.screenshotSuppressionEnabled = defaults.bool(forKey: DefaultsKey.screenshotSuppression)
        self.showMenuBarIcon = defaults.bool(forKey: DefaultsKey.showMenuBarIcon)
    }

    func start() {
        device = MTLCreateSystemDefaultDevice()
        refreshDisplayInfo()
        setupIPC()
        if hotkeyEnabled { registerGlobalHotkey() }
        if screenshotSuppressionEnabled { installScreenshotMonitor() }
        observeSleepWake()
        installSignalHandlers()
        updateStatusBarItem()
        publishState()

        fputs("XDRBoost ready — max EDR: \(String(format: "%.1fx", maxEDR))\n", stderr)
    }

    func shutdown() {
        shouldBeActive = false
        deactivate()
        unregisterGlobalHotkey()
        removeScreenshotMonitor()
        watchdogTimer?.invalidate()
        watchdogTimer = nil
        for token in commandNotifyTokens {
            notify_cancel(token)
        }
        commandNotifyTokens.removeAll()
        if stateNotifyToken != 0 {
            notify_cancel(stateNotifyToken)
            stateNotifyToken = 0
        }
    }

    // MARK: - Public Controls

    func setActive(_ active: Bool) {
        if active {
            shouldBeActive = true
            activate()
        } else {
            shouldBeActive = false
            deactivate()
        }
    }

    func toggle() {
        setActive(!isActive)
    }

    func activate(at level: Double) {
        let clamped = min(max(level, 1.0), 4.0)
        boostLevel = clamped
        shouldBeActive = true
        if isActive {
            updateOverlayInPlace()
        } else {
            activate()
        }
    }

    func cyclePreset() {
        if !isActive {
            activate(at: Double(XDRIPC.presetCodes[0]) / 100.0)
            return
        }
        let currentCode = UInt64((boostLevel * 100.0).rounded())
        if let nextCode = XDRIPC.presetCodes.first(where: { $0 > currentCode }) {
            activate(at: Double(nextCode) / 100.0)
        } else {
            setActive(false)
        }
    }

    // MARK: - Display Discovery

    private func xdrScreen() -> NSScreen? {
        if let main = NSScreen.main, main.maximumPotentialExtendedDynamicRangeColorComponentValue > 1.0 {
            return main
        }
        return NSScreen.screens.first { $0.maximumPotentialExtendedDynamicRangeColorComponentValue > 1.0 }
    }

    private func refreshDisplayInfo() {
        if let screen = xdrScreen() {
            maxEDR = Double(screen.maximumPotentialExtendedDynamicRangeColorComponentValue)
            activeDisplayName = screen.localizedName
        } else {
            maxEDR = 1.0
            activeDisplayName = "No XDR display"
        }
    }

    // MARK: - Metal Overlay

    private func effectiveBoostLevel() -> Double {
        refreshDisplayInfo()
        return min(max(boostLevel, 1.0), max(maxEDR, 1.0))
    }

    private func updateOverlayInPlace() {
        guard let view = boostView else {
            publishState()
            return
        }
        let effective = effectiveBoostLevel()
        view.clearColor = MTLClearColor(red: effective, green: effective, blue: effective, alpha: 1.0)
        view.draw()
        publishState()
        updateStatusBarTitle()
    }

    private func activate() {
        refreshDisplayInfo()
        guard let device, maxEDR > 1.0, let screen = xdrScreen() else {
            isActive = false
            publishState()
            updateStatusBarTitle()
            return
        }

        let effective = min(max(boostLevel, 1.0), maxEDR)
        let frame = screen.frame
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.level = .screenSaver
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]

        let view = MTKView(frame: NSRect(origin: .zero, size: frame.size), device: device)
        view.colorPixelFormat = .rgba16Float
        view.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
        view.layer?.isOpaque = false
        view.preferredFramesPerSecond = 10
        view.clearColor = MTLClearColor(red: effective, green: effective, blue: effective, alpha: 1.0)
        if let layer = view.layer as? CAMetalLayer {
            layer.wantsExtendedDynamicRangeContent = true
        }
        boostRenderer = XDRRenderer(device: device)
        view.delegate = boostRenderer

        view.wantsLayer = true
        window.contentView = view
        window.contentView?.layer?.compositingFilter = "multiply"
        window.orderFrontRegardless()

        overlayWindow = window
        boostView = view
        isActive = true
        publishState()
        updateStatusBarTitle()
    }

    private func deactivate() {
        let wasActive = isActive || overlayWindow != nil
        overlayWindow?.orderOut(nil)
        overlayWindow = nil
        boostView = nil
        boostRenderer = nil
        isActive = false

        if wasActive {
            publishState()
            updateStatusBarTitle()
        }
    }

    // MARK: - Darwin notifyd IPC

    private func setupIPC() {
        notify_register_check(XDRIPC.stateName, &stateNotifyToken)

        registerCommand(XDRIPC.cmdOn) { [weak self] in
            self?.setActive(true)
        }
        registerCommand(XDRIPC.cmdOff) { [weak self] in
            self?.setActive(false)
        }
        registerCommand(XDRIPC.cmdToggle) { [weak self] in
            self?.toggle()
        }
        registerCommand(XDRIPC.cmdCycle) { [weak self] in
            self?.cyclePreset()
        }
        registerCommand(XDRIPC.cmdOpenSettings) { [weak self] in
            self?.onOpenSettings?()
        }
        for code in XDRIPC.presetCodes {
            registerCommand(XDRIPC.cmdOn(levelCode: code)) { [weak self] in
                self?.activate(at: Double(code) / 100.0)
            }
        }
    }

    private func registerCommand(_ name: String, handler: @escaping @MainActor () -> Void) {
        var token: Int32 = 0
        let status = notify_register_dispatch(name, &token, DispatchQueue.main) { _ in
            MainActor.assumeIsolated {
                handler()
            }
        }
        if status == NOTIFY_STATUS_OK {
            commandNotifyTokens.append(token)
        }
    }

    private func publishState() {
        let state = XDRIPC.State(
            isActive: isActive,
            levelCode: UInt64((boostLevel * 100.0).rounded()),
            maxEDRCode: UInt64((maxEDR * 100.0).rounded())
        )
        if stateNotifyToken != 0 {
            notify_set_state(stateNotifyToken, state.packed)
        }
        ControlCenter.shared.reloadAllControls()
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Optional Menu Bar Item

    private func updateStatusBarItem() {
        if showMenuBarIcon {
            guard statusItem == nil else {
                updateStatusBarTitle()
                return
            }
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            let menu = NSMenu()
            let toggleItem = NSMenuItem(title: "Toggle XDR Boost", action: #selector(menuToggle), keyEquivalent: "b")
            toggleItem.target = self
            menu.addItem(toggleItem)

            let settingsItem = NSMenuItem(title: "Settings…", action: #selector(menuOpenSettings), keyEquivalent: ",")
            settingsItem.target = self
            menu.addItem(settingsItem)

            menu.addItem(.separator())

            let quitItem = NSMenuItem(title: "Quit XDR Boost", action: #selector(menuQuit), keyEquivalent: "q")
            quitItem.target = self
            menu.addItem(quitItem)

            item.menu = menu
            statusItem = item
            updateStatusBarTitle()
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    private func updateStatusBarTitle() {
        guard let button = statusItem?.button else { return }
        let symbol = isActive ? "sun.max.fill" : "sun.max"
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "XDR Boost")
    }

    @objc private func menuToggle() { toggle() }
    @objc private func menuOpenSettings() { onOpenSettings?() }
    @objc private func menuQuit() {
        shutdown()
        NSApp.terminate(nil)
    }

    // MARK: - Global Hotkey (Ctrl+Option+Cmd+V)

    private func registerGlobalHotkey() {
        guard hotkeyRef == nil else { return }
        let hotkeyID = EventHotKeyID(signature: OSType(0x58445242), id: 1) // "XDRB"
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(kVK_ANSI_V),
            UInt32(controlKey | optionKey | cmdKey),
            hotkeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        guard status == noErr, let ref else { return }
        hotkeyRef = ref

        if hotkeyHandlerRef == nil {
            var eventType = EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard),
                eventKind: UInt32(kEventHotKeyPressed)
            )
            var handlerRef: EventHandlerRef?
            InstallEventHandler(
                GetApplicationEventTarget(),
                { _, _, userData in
                    guard let userData else { return noErr }
                    let controller = Unmanaged<XDRController>.fromOpaque(userData).takeUnretainedValue()
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            controller.toggle()
                        }
                    }
                    return noErr
                },
                1,
                &eventType,
                Unmanaged.passUnretained(self).toOpaque(),
                &handlerRef
            )
            hotkeyHandlerRef = handlerRef
        }
    }

    private func unregisterGlobalHotkey() {
        if let ref = hotkeyRef {
            UnregisterEventHotKey(ref)
            hotkeyRef = nil
        }
    }

    // MARK: - Sleep/Wake Watchdog & Screen Changes

    private func observeSleepWake() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDisplayChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        watchdogTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.shouldBeActive, !self.suppressedForScreenshot else { return }
                if let window = self.overlayWindow {
                    if !window.isVisible {
                        window.orderFrontRegardless()
                    }
                } else {
                    self.isActive = false
                    self.refreshDisplayInfo()
                    if self.maxEDR > 1.0 {
                        self.activate()
                    }
                }
            }
        }
    }

    @objc private func handleDisplayChange() {
        refreshDisplayInfo()
        if isActive {
            guard let screen = xdrScreen(), let window = overlayWindow else {
                deactivate()
                return
            }
            if window.frame != screen.frame {
                deactivate()
                if maxEDR > 1.0 && shouldBeActive {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                        self?.activate()
                    }
                }
            }
        } else if shouldBeActive && maxEDR > 1.0 {
            activate()
        }
    }

    // MARK: - Screenshot Suppression

    private func installScreenshotMonitor() {
        guard screenshotMonitor == nil else { return }
        let shotKeys: Set<UInt16> = [20, 21, 23, 22] // 3, 4, 5, 6
        screenshotMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if flags == [.command, .shift] && shotKeys.contains(event.keyCode) {
                Task { @MainActor [weak self] in
                    self?.suppressForScreenshot()
                }
            }
        }
    }

    private func removeScreenshotMonitor() {
        if let monitor = screenshotMonitor {
            NSEvent.removeMonitor(monitor)
            screenshotMonitor = nil
        }
        screenshotRestoreTask?.cancel()
        screenshotRestoreTask = nil
        if suppressedForScreenshot {
            restoreAfterScreenshot()
        }
    }

    private func suppressForScreenshot() {
        guard isActive, let window = overlayWindow, !suppressedForScreenshot else { return }
        suppressedForScreenshot = true
        window.orderOut(nil)
        scheduleScreenshotRestore()
    }

    private func captureUIIsRunning() -> Bool {
        NSWorkspace.shared.runningApplications.contains { app in
            if let id = app.bundleIdentifier,
               id == "com.apple.screencaptureui" || id == "com.apple.screenshot" {
                return true
            }
            let path = (app.bundleURL ?? app.executableURL)?.path.lowercased() ?? ""
            return path.contains("screencaptureui") || path.contains("screenshot")
        }
    }

    private func scheduleScreenshotRestore() {
        screenshotRestoreTask?.cancel()
        screenshotRestoreTask = Task { @MainActor [weak self] in
            var ticks = 0
            var sawCaptureUI = false
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 400_000_000)
                guard !Task.isCancelled, let self else { return }
                ticks += 1
                if self.captureUIIsRunning() {
                    sawCaptureUI = true
                    continue
                }
                let interactiveDone = sawCaptureUI
                let instantDone = !sawCaptureUI && ticks >= 3
                if interactiveDone || instantDone || ticks > 75 {
                    self.screenshotRestoreTask = nil
                    self.restoreAfterScreenshot()
                    return
                }
            }
        }
    }

    private func restoreAfterScreenshot() {
        guard suppressedForScreenshot else { return }
        suppressedForScreenshot = false
        guard shouldBeActive else { return }
        if let window = overlayWindow {
            window.orderFrontRegardless()
        } else {
            activate()
        }
    }

    // MARK: - Signal Handlers

    private func installSignalHandlers() {
        for sig in [SIGINT, SIGTERM] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated {
                    self?.shutdown()
                    NSApp.terminate(nil)
                }
            }
            source.resume()
            signalSources.append(source)
        }
    }
}

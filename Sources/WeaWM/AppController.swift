import AppKit
import Carbon
import ServiceManagement
import OSLog
import WeaWMCore

@MainActor
final class AppController: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "com.allcock.WeaWM", category: "application")
    private let keyboard = KeyboardTap(), overlay = OverlayController(), hud = HUDController()
    private var configManager: ConfigurationManager!; private var input: InputSafetyCoordinator!; private var states = WindowStateStore()
    private struct TargetContext {
        let window: AXWindow
        let screen: NSScreen
    }
    private var deferredEffects = DeferredInputEffects<TargetContext>()
    private var statusItem: NSStatusItem!; private var permissionTimer: Timer?
    private var overlayEnabled = true
    private var onboardingShown = false
    #if DEBUG || WEAWM_DIAGNOSTICS
    private let diagnostics = GestureDiagnostics()
    private var diagnosticGesture: UInt32?
    #endif
    private var lastSecureInputNotice = -Double.infinity
    #if DEBUG || WEAWM_DIAGNOSTICS
    private var lastObservedTapHealth: Bool?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        do { configManager = try ConfigurationManager(url: Self.configURL); apply(configManager.active) }
        catch { hud.show("Invalid configuration: \(error)"); configManager = ConfigurationManager(url: Self.configURL, fallback: .default); apply(.default) }
        AccessibilityProvider.windowIdentities.onRetire = { [weak self] ids, reason in
            guard let self else { return }
            for id in ids {
                self.states.remove(id)
                #if DEBUG || WEAWM_DIAGNOSTICS
                self.diagnostics?.record(nil, "identity-retired pid=\(id.pid) identity=\(id.token) reason=\(reason)")
                #endif
            }
        }
        buildMenu()
        #if DEBUG || WEAWM_DIAGNOSTICS
        keyboard.traceHandler = { [weak self] message in
            MainActor.assumeIsolated {
                guard let self else { return }
                // Native lifecycle callbacks can run inside a mutating input
                // coordinator operation. Reading input here overlaps that access.
                self.diagnostics?.record(nil, message)
            }
        }
        #endif
        keyboard.handler = { [weak self] event, diagnosticID in MainActor.assumeIsolated { self?.handle(event, diagnosticID: diagnosticID) ?? .passThrough } }
        #if DEBUG || WEAWM_DIAGNOSTICS
        keyboard.callbackTimingHandler = { [weak self] diagnosticID, elapsed in
            guard let diagnosticID else { return }
            MainActor.assumeIsolated { self?.diagnostics?.record(diagnosticID, "tap-callback-end elapsed=\(elapsed)") }
        }
        #endif
        keyboard.canReenable = { AccessibilityProvider.trusted }
        keyboard.resetHandler = { [weak self] reason in
            MainActor.assumeIsolated {
                #if DEBUG || WEAWM_DIAGNOSTICS
                self?.diagnostics?.record(nil, "tap-disabled reason=\(reason)")
                #endif
                self?.handleTapDisabled()
            }
        }
        keyboard.recoveryHandler = { [weak self] succeeded in MainActor.assumeIsolated { self?.handleTapRecovery(succeeded) } }
        if AccessibilityProvider.trusted { startKeyboardMonitoring() } else { showOnboarding() }
        #if DEBUG || WEAWM_DIAGNOSTICS
        let session = ProcessInfo.processInfo.environment["WEAWM_DIAGNOSTIC_SESSION"] ?? "manual"
        let readiness = "ready session=\(session) authorized=\(AccessibilityProvider.trusted) tap=\(keyboard.isHealthy) overlay=\(overlayEnabled)"
        diagnostics?.record(nil, readiness)
        // One startup handshake permits comparisons with all detailed tracing off.
        if let path = ProcessInfo.processInfo.environment["WEAWM_DIAGNOSTIC_READY_FILE"], !path.isEmpty {
            do { try Self.writeReadiness(readiness, to: URL(fileURLWithPath: path)) }
            catch { logger.error("Could not write diagnostic readiness file.") }
        }
        #endif
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in Task { @MainActor in self?.refreshPermission() } }
    }
    #if DEBUG || WEAWM_DIAGNOSTICS
    nonisolated static func writeReadiness(_ message: String, to url: URL) throws {
        try PrivateFile.create(at: url, contents: Data((message + "\n").utf8)).close()
    }
    #endif
    private static var configURL: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/WeaWM/config.toml") }
    private func apply(_ config: AppConfiguration) {
        if input != nil { apply(input.shutdown()) }
        overlayEnabled = config.overlayEnabled; hud.enabled = config.hudEnabled
        #if DEBUG || WEAWM_DIAGNOSTICS
        // Diagnostic comparisons change only this process, never the user's file.
        let environment = ProcessInfo.processInfo.environment
        if environment["WEAWM_DIAGNOSTIC_SESSION"]?.isEmpty == false {
            if environment["WEAWM_TEST_OVERLAY"] == "on" { overlayEnabled = true }
            if environment["WEAWM_TEST_OVERLAY"] == "off" { overlayEnabled = false }
        }
        #endif
        input = InputSafetyCoordinator(machine: GestureMachine(quartersChord: config.quartersModifiers, thirdsChord: config.thirdsModifiers, cancel: config.cancelKey, keypad: config.keypad, compact: config.compact))
    }
    private func refreshPermission() {
        #if DEBUG || WEAWM_DIAGNOSTICS
        observeTapHealth(source: "permission-poll")
        diagnostics?.record(nil, "health secure=\(IsSecureEventInputEnabled()) authorized=\(AccessibilityProvider.trusted) tap=\(keyboard.isHealthy) active=\(input.machine.active != nil)")
        #endif
        if IsSecureEventInputEnabled(), input.machine.active != nil { apply(input.secureInputBlocked()) }
        if AccessibilityProvider.trusted {
            if !keyboard.isHealthy {
                #if DEBUG || WEAWM_DIAGNOSTICS
                diagnostics?.record(nil, "tap-restart-request source=permission-poll")
                #endif
                startKeyboardMonitoring()
                #if DEBUG || WEAWM_DIAGNOSTICS
                observeTapHealth(source: "permission-poll-restart")
                #endif
            }
        } else {
            if keyboard.isHealthy || input.machine.active != nil { apply(input.tapDisabled()); hud.show("Accessibility permission is required; keyboard input is passing through.") }
            keyboard.stop()
        }
        rebuildMenu()
    }

    nonisolated static func eventKind(_ event: GestureEvent) -> String {
        switch event {
        case .flags: return "modifiers"
        case .keyDown, .unmappedKeyDown: return "key-down"
        case .keyUp, .unmappedKeyUp: return "key-up"
        }
    }

    private func handle(_ event: GestureEvent, diagnosticID: UInt32?) -> InputDecision {
        #if DEBUG || WEAWM_DIAGNOSTICS
        observeTapHealth(source: "event", diagnosticID: diagnosticID)
        // Preserve counts around cancellation/rearming, including untagged input,
        // without recording physical key identities or text.
        let trackingBefore = diagnostics != nil ? input.machine.trackingSummary : nil
        let wasBypassed = input.machine.bypassed
        diagnosticGesture = diagnosticID
        defer { diagnosticGesture = nil }
        if let diagnosticID {
            diagnostics?.record(diagnosticID, "received kind=\(Self.eventKind(event)) active=\(input.machine.active != nil) selections=\(input.machine.active?.selected.count ?? 0) secure=\(IsSecureEventInputEnabled()) tap=\(keyboard.isHealthy)")
        }
        #endif
        let started = CFAbsoluteTimeGetCurrent()
        var next = input!
        let result = next.handle(event, authorized: AccessibilityProvider.trusted, tapIsHealthy: keyboard.isHealthy, secureInputEnabled: IsSecureEventInputEnabled(), captureTarget: { [weak self] _ in self?.captureTarget() == true }, targetIsValid: { [weak self] in guard let self else { return false }; return self.measured("input.validate-target") { self.deferredEffects.target?.window.isValid() == true } })
        let elapsed = CFAbsoluteTimeGetCurrent() - started
        if elapsed >= 0.05 {
            logger.error("Slow event handling kind=\(Self.eventKind(event), privacy: .public) elapsed=\(elapsed, privacy: .public)s")
        }
        input = next
        #if DEBUG || WEAWM_DIAGNOSTICS
        if let trackingBefore, diagnosticID != nil || wasBypassed || next.machine.bypassed {
            diagnostics?.record(diagnosticID, "input-tracking tagged=\(diagnosticID != nil) before={\(trackingBefore)} after={\(next.machine.trackingSummary)}")
        }
        if let diagnosticID {
            let stages = result.effects.map { effect -> String in
                switch effect {
                case .showOverlay: return "activate"
                case .updateSelection: return "selection"
                case .cancelOverlay: return "cancel"
                case .commit: return "commit"
                case .dismissOverlay: return "dismiss"
                case .releaseTarget: return "release"
                case .notice(let notice): return "notice:\(notice)"
                }
            }.joined(separator: ",")
            diagnostics?.record(diagnosticID, "handled decision=\(result.decision) active=\(next.machine.active != nil) selections=\(next.machine.active?.selected.count ?? 0) effects=\(stages) elapsed=\(elapsed)")
        }
        #endif
        // A CGEvent tap must return promptly or macOS disables it and delivers
        // subsequent keys to the foreground application. Keep the state change
        // and consume/pass decision synchronous, but perform UI and AX effects
        // on the next main-run-loop turn.
        let batch = deferredEffects.prepare(result)
        if !result.effects.isEmpty {
            #if DEBUG || WEAWM_DIAGNOSTICS
            let enqueued = ProcessInfo.processInfo.systemUptime
            #endif
            DispatchQueue.main.async { [weak self] in
                #if DEBUG || WEAWM_DIAGNOSTICS
                if let diagnosticID { self?.diagnostics?.record(diagnosticID, "batch-queue-delay elapsed=\(ProcessInfo.processInfo.systemUptime - enqueued)") }
                #endif
                self?.apply(batch, diagnosticID: diagnosticID)
            }
        }
        return result.decision
    }
    private func measured<T>(_ name: String, _ operation: () throws -> T) rethrows -> T {
        #if DEBUG || WEAWM_DIAGNOSTICS
        guard let diagnostics, let diagnosticGesture else { return try operation() }
        return try diagnostics.measure(diagnosticGesture, name, operation)
        #else
        return try operation()
        #endif
    }
    #if DEBUG || WEAWM_DIAGNOSTICS
    private func observeTapHealth(source: String, diagnosticID: UInt32? = nil) {
        let healthy = keyboard.isHealthy
        if lastObservedTapHealth != healthy {
            diagnostics?.record(diagnosticID, "tap-observed-change source=\(source) previous=\(lastObservedTapHealth.map(String.init) ?? "unknown") current=\(healthy)")
            lastObservedTapHealth = healthy
        }
    }
    #endif

    private func captureTarget() -> Bool {
        do {
            let window = try measured("capture.focused-window") { try AccessibilityProvider.focusedWindow() }
            #if DEBUG || WEAWM_DIAGNOSTICS
            if let diagnosticGesture, let diagnostics {
                window.diagnosticHandler = { [weak diagnostics] stage in diagnostics?.record(diagnosticGesture, stage) }
            }
            #endif
            guard let screen = screen(for: try measured("capture.frame") { try window.frame() }) else { deferredEffects.target = nil; return false }
            #if DEBUG || WEAWM_DIAGNOSTICS
            if let diagnosticGesture { diagnostics?.record(diagnosticGesture, "capture-target pid=\(window.id.pid) identity=\(window.id.token)") }
            #endif
            deferredEffects.target = TargetContext(window: window, screen: screen)
            return true
        }
        catch { logger.error("Focused-window capture failed: \(String(describing: error), privacy: .public)"); deferredEffects.target = nil; return false }
    }
    private func apply(_ result: InputResult) {
        deferredEffects.invalidate()
        apply(deferredEffects.prepare(result))
    }
    private func apply(_ batch: DeferredInputEffects<TargetContext>.Batch, diagnosticID: UInt32? = nil) {
        #if DEBUG || WEAWM_DIAGNOSTICS
        let previous = diagnosticGesture
        diagnosticGesture = diagnosticID
        defer { diagnosticGesture = previous }
        #endif
        guard deferredEffects.isCurrent(batch) else {
            #if DEBUG || WEAWM_DIAGNOSTICS
            if let diagnosticID { diagnostics?.record(diagnosticID, "batch-discarded stale") }
            #endif
            return
        }
        #if DEBUG || WEAWM_DIAGNOSTICS
        if let diagnosticID { diagnostics?.record(diagnosticID, "batch-apply") }
        #endif
        if IsSecureEventInputEnabled(), batch.result.effects.contains(where: {
            if case .showOverlay = $0 { return true }
            if case .commit = $0 { return true }
            return false
        }) { apply(input.secureInputBlocked()); return }
        for effect in batch.result.effects {
            switch effect {
            case .showOverlay(let mode):
                #if DEBUG || WEAWM_DIAGNOSTICS
                if let diagnosticID, let diagnostics {
                    overlay.diagnosticHandler = { [weak diagnostics] stage in diagnostics?.record(diagnosticID, stage) }
                } else { overlay.diagnosticHandler = nil }
                #endif
                guard let target = batch.target else { abandonInput(); return }
                if overlayEnabled { measured("overlay.show") { overlay.show(on: target.screen, mode: mode, keypad: configManager.active.keypad, compact: configManager.active.compact, cancelLabel: configManager.active.cancelKey.rawValue) } }
            case .updateSelection(let cells, let status): measured("overlay.update") { overlay.update(cells, status: status) }
            case .cancelOverlay: measured("overlay.cancel") { overlay.cancel() }
            case .commit(let mode, let selected):
                guard AccessibilityProvider.trusted, let target = batch.target, measured("commit.validate-target", { target.window.isValid() }) else {
                    #if DEBUG || WEAWM_DIAGNOSTICS
                    if let diagnosticID { diagnostics?.record(diagnosticID, "commit-skipped target-or-permission-invalid") }
                    #endif
                    abandonInput(); return
                }
                #if DEBUG || WEAWM_DIAGNOSTICS
                if let diagnosticID { diagnostics?.record(diagnosticID, "commit-start pid=\(target.window.id.pid) identity=\(target.window.id.token) selections=\(selected.count)") }
                #endif
                measured("commit.apply") { commit(mode: mode, selected: selected, window: target.window, screen: target.screen) }
                #if DEBUG || WEAWM_DIAGNOSTICS
                if let diagnosticID { diagnostics?.record(diagnosticID, "commit-end") }
                #endif
            case .dismissOverlay: measured("overlay.dismiss") { overlay.dismiss() }
            case .releaseTarget: break // Released synchronously when the batch was prepared.
            case .notice(.secureInputEnabled):
                let now = ProcessInfo.processInfo.systemUptime
                if now - lastSecureInputNotice >= 8 {
                    lastSecureInputNotice = now
                    hud.show("Selection blocked by macOS Secure Input. Open the WeaWM menu for help.")
                }
            case .notice(.accessibilityRequired): hud.show("Accessibility permission is required; keyboard input is passing through.")
            case .notice(.focusedWindowUnavailable): hud.show("No movable window is focused. Select a window and try again.")
            case .notice(.inputTapUnavailable): hud.show("Keyboard monitoring is unavailable; input will pass through.")
            }
        }
    }
    @discardableResult private func startKeyboardMonitoring() -> Bool {
        apply(input.startTap(using: keyboard.start))
        #if DEBUG || WEAWM_DIAGNOSTICS
        diagnostics?.record(nil, "tap-start succeeded=\(input.tapHealthy)")
        #endif
        return input.tapHealthy
    }
    private func handleTapDisabled() { apply(input.tapDisabled()) }
    private func handleTapRecovery(_ succeeded: Bool) {
        #if DEBUG || WEAWM_DIAGNOSTICS
        diagnostics?.record(nil, "tap-recovery succeeded=\(succeeded)")
        #endif
        apply(input.tapRecovery(succeeded: succeeded))
    }
    private func abandonInput() { apply(input.unexpectedInput()) }
    private func commit(mode: LayoutMode, selected: Set<LayoutOperation>, window: AXWindow, screen: NSScreen) {
        if selected == [.focusSize] { toggleFocus(window, screen: screen); return }
        if selected.contains(.focusSize) { hud.show("Focus / Restore cannot be combined with grid cells."); return }
        if mode == .quarters {
            switch QuartersMode.resolve(selected) {
            case .placement(let cells): place(cells: cells, divisions: 2, window: window, screen: screen)
            case .focusSize: break // Handled above for both layout modes.
            case .invalid(let message): hud.show(message)
            case .empty: break
            }
            return
        }
        let digits = Set(selected.compactMap { if case .cell(let d) = $0 { return d }; return nil })
        guard selected.count == digits.count, GridGeometry.isFilledRectangle(Set(digits.compactMap(GridCell.keypad)), columns: 3, rows: 3) else { hud.show("Selection must form one filled rectangle."); return }
        place(cells: Set(digits.compactMap(GridCell.keypad)), divisions: 3, window: window, screen: screen)
    }
    private func place(cells: Set<GridCell>, divisions: Int, window: AXWindow, screen: NSScreen) {
        do {
            let axCells = GridGeometry.flippedRows(cells, rows: divisions)
            let desired = try GridGeometry.region(
                in: axVisibleFrame(screen),
                columns: divisions,
                rows: divisions,
                cells: axCells,
                padding: configManager.active.padding
            )
            try applyPlacementFrame(desired, to: window, anchor: anchor(for: axCells, divisions: divisions))
            states.clearFocus(for: window.id)
        }
        catch GeometryError.paddingTooLarge { hud.show("Padding is too large for the selected region.") }
        catch { report(error) }
    }
    private func applyPlacementFrame(_ frame: WMRect, to window: AXWindow, anchor: CGPoint) throws {
        // Moving before resizing lets a window settle onto a new display. If that
        // intermediate move would put its old size off-screen, retry by resizing
        // first now that the window belongs to the destination display.
        for (index, order) in PlacementFramePolicy.mutationOrders.enumerated() {
            let isFinalAttempt = index == PlacementFramePolicy.mutationOrders.count - 1
            if try applyChecked(frame, to: window, anchor: anchor, reportConstraint: isFinalAttempt, order: order) { return }
        }
    }
    private func toggleFocus(_ window: AXWindow, screen: NSScreen) {
        let displayID = UInt32(screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 ?? 0)
        let current: WMRect
        do { current = try window.frame() } catch { report(error); return }
        let action = states.preparedFocusAction(for: window.id, currentFrame: current, displayID: displayID)
        switch action {
        case .restore(let saved):
            do {
                let displays = NSScreen.screens.map { axVisibleFrame($0) }
                if displays.contains(where: { $0.cgRect.contains(saved.restoreFrame.cgRect) }) { try restoreFocusFrame(saved.restoreFrame, to: window) }
                else { try applyChecked(GridGeometry.constrained(saved.restoreFrame, to: axVisibleFrame(screen)), to: window); hud.show("Original display geometry is unavailable; the restored frame was constrained to the current display.") }
                states.commitFocusAction(action, for: window.id)
            } catch { report(error) }
        case .expand:
            do { try applyChecked(axVisibleFrame(screen).inset(configManager.active.padding), to: window, order: FocusFramePolicy.mutationOrder(for: action)); states.commitFocusAction(action, for: window.id) }
            catch { report(error) }
        }
    }
    private func restoreFocusFrame(_ frame: WMRect, to window: AXWindow) throws {
        // Some applications constrain the intermediate resize while the window is
        // still at its focused position. Reapplying the known-good saved frame
        // after the first reposition lets AX settle before reporting a failure.
        if try !applyChecked(frame, to: window, reportConstraint: false) { _ = try applyChecked(frame, to: window) }
    }
    private func apply(_ frame: WMRect, to window: AXWindow) { do { try applyChecked(frame, to: window) } catch { report(error) } }
    @discardableResult private func applyChecked(_ desired: WMRect, to window: AXWindow, anchor: CGPoint = .zero, reportConstraint: Bool = true, order: FrameMutationOrder = .sizeThenPosition) throws -> Bool {
        #if DEBUG || WEAWM_DIAGNOSTICS
        if let diagnosticGesture { diagnostics?.record(diagnosticGesture, "frame-request pid=\(window.id.pid) order=\(order) desired=\(desired)") }
        #endif
        let actual: WMRect
        do { actual = try window.setFrame(desired, anchor: anchor, order: order) }
        catch {
            #if DEBUG || WEAWM_DIAGNOSTICS
            if let diagnosticGesture { diagnostics?.record(diagnosticGesture, "frame-error error=\(error)") }
            #endif
            throw error
        }
        #if DEBUG || WEAWM_DIAGNOSTICS
        if let diagnosticGesture { diagnostics?.record(diagnosticGesture, "frame-result actual=\(actual)") }
        #endif
        let matches = abs(actual.minX - desired.minX) <= 1.5
            && abs(actual.minY - desired.minY) <= 1.5
            && abs(actual.size.width - desired.size.width) <= 1.5
            && abs(actual.size.height - desired.size.height) <= 1.5
        if !matches, reportConstraint {
            logger.info("Window frame constrained; desired=(\(desired.minX),\(desired.minY),\(desired.size.width),\(desired.size.height)) actual=(\(actual.minX),\(actual.minY),\(actual.size.width),\(actual.size.height))")
            if FrameFeedbackPolicy.shouldWarn(desired: desired, actual: actual) {
                hud.show("Window placement adjusted by the application’s constraints.")
            }
        }
        return matches
    }
    private func anchor(for cells: Set<GridCell>, divisions: Int) -> CGPoint {
        guard let minColumn = cells.map(\.column).min(), let maxColumn = cells.map(\.column).max(),
              let minRow = cells.map(\.row).min(), let maxRow = cells.map(\.row).max() else { return .zero }
        func value(minimum: Int, maximum: Int) -> Double {
            if minimum == 0, maximum < divisions - 1 { return 0 }
            if minimum > 0, maximum == divisions - 1 { return 1 }
            return 0.5
        }
        return CGPoint(x: value(minimum: minColumn, maximum: maxColumn), y: value(minimum: minRow, maximum: maxRow))
    }
    private func report(_ error: Error) { switch error { case WindowError.notResizable: hud.show("This window cannot be resized."); case WindowError.notMovable: hud.show("This window cannot be moved."); default: hud.show("Window reference is no longer available.") } }
    private func screen(for axFrame: WMRect) -> NSScreen? { NSScreen.screens.first { axVisibleFrame($0).cgRect.intersects(axFrame.cgRect) } ?? NSScreen.main }
    private func axVisibleFrame(_ screen: NSScreen) -> WMRect { GridGeometry.appKitToAccessibility(WMRect(screen.visibleFrame), primaryScreenTop: Double(NSScreen.screens.first?.frame.maxY ?? 0)) }

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button,
           let symbol = NSImage(systemSymbolName: "square.grid.3x3", accessibilityDescription: "WeaWM") {
            button.image = symbol.withSymbolConfiguration(.init(pointSize: 16, weight: .medium))
            button.imagePosition = .imageOnly
            button.toolTip = "WeaWM"
        } else {
            statusItem.button?.title = "⌗"
        }
        rebuildMenu()
    }
    private func rebuildMenu() {
        guard statusItem != nil else { return }; let menu = NSMenu()
        let status = NSMenuItem(title: "Accessibility: \(AccessibilityProvider.trusted ? "Granted" : "Required")", action: #selector(recheck), keyEquivalent: ""); status.target = self; menu.addItem(status); menu.addItem(.separator())
        add(IsSecureEventInputEnabled() ? "Secure Input: Blocking Selection — Help…" : "Secure Input Help…", #selector(secureInputHelp), to: menu)
        add("Open Configuration", #selector(openConfig), to: menu); add("Reload Configuration", #selector(reloadConfig), to: menu)
        let overlayItem = NSMenuItem(title: "Show Overlay", action: #selector(toggleOverlay), keyEquivalent: ""); overlayItem.state = overlayEnabled ? .on : .off; overlayItem.target = self; menu.addItem(overlayItem)
        let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: ""); login.state = SMAppService.mainApp.status == .enabled ? .on : .off; login.target = self; menu.addItem(login)
        add("Open Documentation", #selector(openDocs), to: menu); menu.addItem(.separator()); add("Quit WeaWM", #selector(quit), to: menu); statusItem.menu = menu
    }
    private func add(_ title: String, _ action: Selector, to menu: NSMenu) { let item = NSMenuItem(title: title, action: action, keyEquivalent: ""); item.target = self; menu.addItem(item) }
    @objc private func recheck() { if AccessibilityProvider.trusted { if startKeyboardMonitoring() { hud.show("Accessibility permission is available.") } } else { showOnboarding(force: true) }; rebuildMenu() }
    @objc private func secureInputHelp() {
        let alert = NSAlert()
        alert.messageText = IsSecureEventInputEnabled() ? "macOS Secure Input is blocking selection" : "Secure Input is currently off"
        alert.informativeText = "Secure Input protects typing in password fields and can prevent WeaWM from receiving selection keys. WeaWM resumes automatically when it clears; start a fresh gesture.\n\nFinish or dismiss authentication prompts and focus an ordinary document. If Terminal’s Secure Keyboard Entry is enabled, turn it off when no longer needed. If an app keeps Secure Input enabled, quit and reopen that app. Try locking and unlocking; if it persists, save work and log out and back in. Restart only as a last resort."
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
    @objc private func openConfig() { NSWorkspace.shared.open(Self.configURL) }
    @objc private func reloadConfig() { do { apply(try configManager.reload()); hud.show("Configuration reloaded.") } catch { hud.show("Configuration reload failed: \(error)") }; rebuildMenu() }
    @objc private func toggleOverlay() { overlayEnabled.toggle(); rebuildMenu() }
    @objc private func toggleLogin() { do { if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() } } catch { hud.show("Launch at Login could not be changed: \(error.localizedDescription)") }; rebuildMenu() }
    @objc private func openDocs() { let url = Bundle.main.resourceURL?.appendingPathComponent("Documentation/README.md") ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("README.md"); NSWorkspace.shared.open(url) }
    @objc private func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) { AccessibilityProvider.windowIdentities.shutdown(); permissionTimer?.invalidate(); if input != nil { apply(input.shutdown()) }; keyboard.stop() }
    private func showOnboarding(force: Bool = false) {
        guard force || !onboardingShown else { return }; onboardingShown = true
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert(); alert.messageText = "WeaWM needs Accessibility permission"
        alert.informativeText = "WeaWM uses Accessibility only to read, move, and resize the focused window. Enable it in System Settings → Privacy & Security → Accessibility, then use the menu status to recheck."
        alert.addButton(withTitle: "Open System Settings"); alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn {
            AccessibilityProvider.prompt()
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
        }
    }
}

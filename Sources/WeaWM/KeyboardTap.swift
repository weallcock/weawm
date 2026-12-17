import AppKit
import OSLog
import WeaWMCore

final class KeyboardTap {
    enum DisableReason { case timeout, userInput, unexpectedEvent }
    var handler: ((GestureEvent, UInt32?) -> InputDecision)?
    #if DEBUG || WEAWM_DIAGNOSTICS
    var callbackTimingHandler: ((UInt32?, Double) -> Void)?
    #endif
    var resetHandler: ((DisableReason) -> Void)?
    var recoveryHandler: ((Bool) -> Void)?
    var canReenable: (() -> Bool)?
    #if DEBUG || WEAWM_DIAGNOSTICS
    var traceHandler: (@Sendable (String) -> Void)?
    #endif
    private let logger = Logger(subsystem: "com.allcock.WeaWM", category: "keyboard")
    private var tap: CFMachPort?; private var source: CFRunLoopSource?
    var isHealthy: Bool { guard let tap else { return false }; return CGEvent.tapIsEnabled(tap: tap) }
    func start() -> Bool {
        #if DEBUG || WEAWM_DIAGNOSTICS
        traceHandler?("tap-native-start already_healthy=\(isHealthy)")
        #endif
        if isHealthy { return true }
        stop()
        let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: CGEventMask(mask), callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }; let owner = Unmanaged<KeyboardTap>.fromOpaque(context).takeUnretainedValue()
            #if DEBUG || WEAWM_DIAGNOSTICS
            let trace = owner.traceHandler
            if type == .flagsChanged, let token = HarnessCompletion.decode(event.getIntegerValueField(.eventSourceUserData)) {
                trace?("sync-marker-received token=\(token) tap=\(owner.isHealthy)")
            }
            if KeyboardTap.consumeCompletionMarker(type: type, tag: event.getIntegerValueField(.eventSourceUserData), acknowledge: { token in
                trace?("sync-ack-post-begin token=\(token)")
                DistributedNotificationCenter.default().postNotificationName(
                    Notification.Name(HarnessCompletion.notification), object: String(token),
                    userInfo: nil, deliverImmediately: true)
                trace?("sync-ack-post-end token=\(token)")
            }) { return nil }
            let started = ProcessInfo.processInfo.systemUptime
            let diagnosticID = DiagnosticEventTag.decode(event.getIntegerValueField(.eventSourceUserData))
            defer { owner.callbackTimingHandler?(diagnosticID, ProcessInfo.processInfo.systemUptime - started) }
            #else
            let diagnosticID: UInt32? = nil
            #endif
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                let reason: DisableReason = type == .tapDisabledByTimeout ? .timeout : .userInput
                owner.logger.error("Event tap disabled: \(String(describing: reason), privacy: .public)")
                owner.recover(from: reason)
                return Unmanaged.passUnretained(event)
            }
            guard let translated = owner.translate(type, event) else { owner.resetHandler?(.unexpectedEvent); return Unmanaged.passUnretained(event) }
            let decision = owner.handler?(translated, diagnosticID) ?? .passThrough
            return decision == .consume ? nil : Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else {
            #if DEBUG || WEAWM_DIAGNOSTICS
            traceHandler?("tap-native-start failed=create")
            #endif
            return false
        }
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0); CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes); CGEvent.tapEnable(tap: tap, enable: true)
        guard CGEvent.tapIsEnabled(tap: tap) else { stop(); return false }
        return true
    }
    func stop() {
        #if DEBUG || WEAWM_DIAGNOSTICS
        traceHandler?("tap-native-stop was_healthy=\(isHealthy)")
        #endif
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }; if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }; if let tap { CFMachPortInvalidate(tap) }; tap = nil; source = nil
    }
    deinit { stop() }
    #if DEBUG || WEAWM_DIAGNOSTICS
    static func consumeCompletionMarker(type: CGEventType, tag: Int64,
                                        acknowledge: @escaping @Sendable (UInt32) -> Void) -> Bool {
        guard type == .flagsChanged, let token = HarnessCompletion.decode(tag) else { return false }
        // handle() queues AX/UI effects on this same serial main queue.
        // Acknowledge only after earlier batches have returned, even if their
        // intermediate frame already matched the harness target.
        DispatchQueue.main.async { acknowledge(token) }
        return true
    }
    #endif
    private func recover(from reason: DisableReason) {
        #if DEBUG || WEAWM_DIAGNOSTICS
        traceHandler?("tap-native-recovery reason=\(reason) tap=\(isHealthy)")
        #endif
        resetHandler?(reason)
        guard canReenable?() == true, let tap else { recoveryHandler?(false); return }
        CGEvent.tapEnable(tap: tap, enable: true)
        let succeeded = CGEvent.tapIsEnabled(tap: tap)
        logger.info("Event tap recovery succeeded=\(succeeded, privacy: .public)")
        recoveryHandler?(succeeded)
    }
    private func translate(_ type: CGEventType, _ event: CGEvent) -> GestureEvent? {
        if type == .flagsChanged { return .flags(Self.physicalModifiers(event)) }
        let code = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        guard let key = Self.key(code: code) else { return type == .keyDown ? .unmappedKeyDown(Int(code)) : .unmappedKeyUp(Int(code)) }
        return type == .keyDown ? .keyDown(key) : .keyUp(key)
    }
    private static func physicalModifiers(_ event: CGEvent) -> Set<PhysicalModifier> {
        var result: Set<PhysicalModifier> = []
        let code = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        let down = event.flags
        let pairs: [(CGKeyCode, PhysicalModifier, CGEventFlags)] = [
            (55, .leftCommand, .maskCommand), (54, .rightCommand, .maskCommand),
            (58, .leftOption, .maskAlternate), (61, .rightOption, .maskAlternate),
            (59, .leftControl, .maskControl), (62, .rightControl, .maskControl),
            (56, .leftShift, .maskShift), (60, .rightShift, .maskShift)
        ]
        // Public CGEventFlags expose aggregate modifiers, while their raw value
        // also carries the legacy device-side bits emitted by flagsChanged. The
        // keycode pairs below retain the side of the modifier currently changing.
        let sideFlags = down.rawValue
        let sideMasks: [(UInt64, PhysicalModifier)] = [
            (1 << 3, .leftCommand), (1 << 4, .rightCommand),
            (1 << 1, .leftShift), (1 << 2, .rightShift),
            (1 << 0, .leftControl), (1 << 13, .rightControl),
            (1 << 5, .leftOption), (1 << 6, .rightOption)
        ]
        for (mask, modifier) in sideMasks where sideFlags & mask != 0 { result.insert(modifier) }
        for (keyCode, modifier, flag) in pairs where code == keyCode && down.contains(flag) { result.insert(modifier) }
        if down.contains(.maskCommand) { result.insert(.command) }
        if down.contains(.maskAlternate) { result.insert(.option) }
        if down.contains(.maskControl) { result.insert(.control) }
        if down.contains(.maskShift) { result.insert(.shift) }
        return result
    }
    private static func key(code: CGKeyCode) -> PhysicalKey? {
        let map: [CGKeyCode: PhysicalKey] = [82:.keypad0,83:.keypad1,84:.keypad2,85:.keypad3,86:.keypad4,87:.keypad5,88:.keypad6,89:.keypad7,91:.keypad8,92:.keypad9,76:.keypadEnter,29:.digit0,18:.digit1,19:.digit2,20:.digit3,21:.digit4,23:.digit5,22:.digit6,26:.digit7,28:.digit8,25:.digit9,36:.return,54:.rightCommand,53:.escape]
        return map[code]
    }
}

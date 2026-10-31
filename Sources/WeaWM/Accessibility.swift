import AppKit
import ApplicationServices
import OSLog
import WeaWMCore

enum WindowError: Error { case noWindow, notMovable, notResizable, invalid, timeout }

final class AXWindow {
    let element: AXUIElement
    let id: WindowID
    var diagnosticHandler: ((String) -> Void)?
    private func timed<T>(_ stage: String, _ operation: () -> T) -> T {
        guard let diagnosticHandler else { return operation() }
        let started = ProcessInfo.processInfo.systemUptime
        diagnosticHandler("ax-begin name=\(stage)")
        defer { diagnosticHandler("ax-end name=\(stage) elapsed=\(ProcessInfo.processInfo.systemUptime - started)") }
        return operation()
    }
    init(element: AXUIElement, pid: pid_t) {
        self.element = element
        self.id = WindowID(pid: pid, token: Self.windowToken(element: element, pid: pid))
    }
    private func value<T>(_ attribute: String, as: T.Type) throws -> T {
        var result: CFTypeRef?; let error = timed("read.\(attribute)") { AXUIElementCopyAttributeValue(element, attribute as CFString, &result) }
        guard error == .success, let typed = result as? T else { throw WindowError.invalid }; return typed
    }
    func bool(_ attribute: String) -> Bool { (try? value(attribute, as: NSNumber.self).boolValue) ?? false }
    func isValid() -> Bool { !bool(kAXMinimizedAttribute) && isSettable(kAXPositionAttribute) && (try? frame()) != nil }
    func isSettable(_ attribute: String) -> Bool {
        var result = DarwinBoolean(false)
        return timed("settable.\(attribute)") { AXUIElementIsAttributeSettable(element, attribute as CFString, &result) } == .success && result.boolValue
    }
    func frame() throws -> WMRect {
        let p: AXValue = try value(kAXPositionAttribute, as: AXValue.self), s: AXValue = try value(kAXSizeAttribute, as: AXValue.self)
        var point = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p, .cgPoint, &point), AXValueGetValue(s, .cgSize, &size) else { throw WindowError.invalid }
        return WMRect(x: point.x, y: point.y, width: size.width, height: size.height)
    }
    func setFrame(_ frame: WMRect, anchor: CGPoint = .zero, order: FrameMutationOrder = .sizeThenPosition) throws -> WMRect {
        let old = try self.frame(); var size = CGSize(width: frame.size.width, height: frame.size.height)
        guard isSettable(kAXSizeAttribute) else { throw WindowError.notResizable }
        guard isSettable(kAXPositionAttribute) else { throw WindowError.notMovable }
        if order == .positionThenSize {
            let intermediate = PlacementFramePolicy.sizeBeforeMove(current: old.size, desired: frame.size)
            if intermediate != old.size {
                var shrinking = CGSize(width: intermediate.width, height: intermediate.height)
                guard let value = AXValueCreate(.cgSize, &shrinking),
                      timed("set.pre-shrink", { AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value) }) == .success
                else { try? restore(old); throw WindowError.notResizable }
            }
            var initialPoint = CGPoint(x: frame.minX, y: frame.minY)
            guard let pv = AXValueCreate(.cgPoint, &initialPoint), timed("set.position", { AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, pv) }) == .success else { try? restore(old); throw WindowError.notMovable }
        }
        guard let sv = AXValueCreate(.cgSize, &size), timed("set.size", { AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, sv) }) == .success else { try? restore(old); throw WindowError.notResizable }
        let constrained = try self.frame()
        // Preserve the selected region's anchored edge when an application
        // accepts a different size (for example, a terminal's cell increments).
        var point = CGPoint(
            x: frame.minX + (frame.size.width - constrained.size.width) * anchor.x,
            y: frame.minY + (frame.size.height - constrained.size.height) * anchor.y
        )
        guard let pv = AXValueCreate(.cgPoint, &point), timed("set.position", { AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, pv) }) == .success else { try? restore(old); throw WindowError.notMovable }
        return try self.frame()
    }
    private func restore(_ frame: WMRect) throws {
        var size = CGSize(width: frame.size.width, height: frame.size.height), point = CGPoint(x: frame.minX, y: frame.minY)
        if let sv = AXValueCreate(.cgSize, &size) { AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, sv) }
        if let pv = AXValueCreate(.cgPoint, &point) { AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, pv) }
    }
    private static func windowToken(element: AXUIElement, pid: pid_t) -> UInt {
        // AXUIElement identity is not stable across fresh lookups. Match its frame
        // to the owning process's Core Graphics window so focus state remains
        // attached to the same window; fall back to CFHash when no close match exists.
        var positionValue: CFTypeRef?, sizeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionValue) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeValue) == .success,
              let positionValue, let sizeValue,
              CFGetTypeID(positionValue) == AXValueGetTypeID(), CFGetTypeID(sizeValue) == AXValueGetTypeID() else { return CFHash(element) }
        let positionAX = unsafeDowncast(positionValue, to: AXValue.self), sizeAX = unsafeDowncast(sizeValue, to: AXValue.self)
        var position = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(positionAX, .cgPoint, &position), AXValueGetValue(sizeAX, .cgSize, &size),
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return CFHash(element) }
        let frame = CGRect(origin: position, size: size)
        let matches = windows.compactMap { info -> (UInt, CGFloat)? in
            guard (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
                  (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let number = info[kCGWindowNumber as String] as? NSNumber,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let candidate = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return nil }
            let difference = abs(candidate.minX-frame.minX) + abs(candidate.minY-frame.minY) + abs(candidate.width-frame.width) + abs(candidate.height-frame.height)
            return (number.uintValue, difference)
        }
        guard let match = matches.min(by: { $0.1 < $1.1 }), match.1 <= 8 else { return CFHash(element) }
        return match.0
    }
}

@MainActor enum AccessibilityProvider {
    private static let logger = Logger(subsystem: "com.allcock.WeaWM", category: "accessibility")
    static var trusted: Bool { AXIsProcessTrusted() }
    static func prompt() { AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
    static func focusedWindow() throws -> AXWindow {
        let started = CFAbsoluteTimeGetCurrent()
        defer {
            let elapsed = CFAbsoluteTimeGetCurrent() - started
            if elapsed >= 0.05 {
                logger.error("Slow focused-window capture elapsed=\(elapsed, privacy: .public)s")
            }
        }
        let system = AXUIElementCreateSystemWide()
        let focusedApp = element(kAXFocusedApplicationAttribute, from: system)
        let workspaceApp = NSWorkspace.shared.frontmostApplication.map { AXUIElementCreateApplication($0.processIdentifier) }
        let apps = [focusedApp, workspaceApp].compactMap { $0 }

        for app in apps {
            var pid: pid_t = 0
            guard AXUIElementGetPid(app, &pid) == .success else { continue }
            AXUIElementSetMessagingTimeout(app, 1.0)

            var candidates = [element(kAXFocusedWindowAttribute, from: app), element(kAXMainWindowAttribute, from: app)].compactMap { $0 }
            if let focusedElement = element(kAXFocusedUIElementAttribute, from: app),
               let containingWindow = element(kAXWindowAttribute, from: focusedElement) {
                candidates.insert(containingWindow, at: 0)
            }

            for candidate in candidates {
                let window = AXWindow(element: candidate, pid: pid)
                AXUIElementSetMessagingTimeout(candidate, 1.0)
                guard !window.bool(kAXMinimizedAttribute), window.isSettable(kAXPositionAttribute) else { continue }
                if (try? window.frame()) != nil { return window }
            }
            logger.error("No usable AX window for focused application pid=\(pid, privacy: .public)")
        }
        throw WindowError.noWindow
    }

    private static func element(_ attribute: String, from owner: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(owner, attribute as CFString, &value)
        guard result == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else {
            logger.debug("AX attribute \(attribute, privacy: .public) unavailable: \(result.rawValue, privacy: .public)")
            return nil
        }
        return unsafeDowncast(value, to: AXUIElement.self)
    }
}

extension WMRect {
    init(_ rect: CGRect) { self.init(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height) }
    var cgRect: CGRect { CGRect(x: minX, y: minY, width: size.width, height: size.height) }
}

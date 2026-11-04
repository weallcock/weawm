import AppKit
import ApplicationServices
import Darwin
import OSLog
import WeaWMCore

@MainActor
final class AccessibilityWindowIdentities {
    private final class Registration: @unchecked Sendable {
        weak var owner: AccessibilityWindowIdentities?
        let id: WindowID
        let element: AXUIElement
        let process: WindowProcessIdentity
        var observer: AXObserver? // Main actor only, after worker result handoff.
        init(owner: AccessibilityWindowIdentities, id: WindowID, element: AXUIElement, process: WindowProcessIdentity) {
            self.owner = owner; self.id = id; self.element = element; self.process = process
        }
    }
    private struct RegistrationResult: @unchecked Sendable {
        let registration: Registration
        let observer: AXObserver?
        let error: AXError
    }
    private var store = NativeWindowIdentityStore<AXUIElement>()
    private var registrations: [WindowID: Registration] = [:]
    private let registrationQueue = DispatchQueue(label: "com.allcock.WeaWM.identity-observers", qos: .utility)
    private var terminationObserver: NSObjectProtocol?
    private let logger = Logger(subsystem: "com.allcock.WeaWM", category: "identity")
    var onRetire: (([WindowID], String) -> Void)?

    init() {
        terminationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let pid = app.processIdentifier
            MainActor.assumeIsolated { self?.processTerminated(pid) }
        }
    }

    func resolve(_ element: AXUIElement, pid: pid_t) throws -> WindowID {
        guard let process = Self.processIdentity(pid) else { throw WindowError.identityUnavailable }
        retire(store.retireOtherGenerations(than: process), reason: "process-replaced")
        let result = try store.resolve(element, process: process, areEqual: { CFEqual($0, $1) })
        if result.isNew { observeDestruction(element, id: result.id, process: process) }
        return result.id
    }

    private static func processIdentity(_ pid: pid_t) -> WindowProcessIdentity? {
        var info = proc_bsdinfo()
        let size = MemoryLayout<proc_bsdinfo>.size
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(size)) == size else { return nil }
        return .init(pid: pid, startedSeconds: info.pbi_start_tvsec, startedMicroseconds: info.pbi_start_tvusec)
    }
    private func observeDestruction(_ element: AXUIElement, id: WindowID, process: WindowProcessIdentity) {
        let registration = Registration(owner: self, id: id, element: element, process: process)
        registrations[id] = registration
        // Registration may involve IPC. Never do that extra work in the tap callback.
        registrationQueue.async {
            var observer: AXObserver?
            var error = AXObserverCreate(process.pid, { _, _, _, context in
                guard let context else { return }
                let registration = Unmanaged<Registration>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { registration.owner?.windowDestroyed(registration.id) }
            }, &observer)
            if error == .success, let observer {
                error = AXObserverAddNotification(observer, registration.element,
                    kAXUIElementDestroyedNotification as CFString, Unmanaged.passUnretained(registration).toOpaque())
            }
            let result = RegistrationResult(registration: registration, observer: observer, error: error)
            DispatchQueue.main.async { result.registration.owner?.install(result) }
        }
    }
    private func install(_ result: RegistrationResult) {
        let registration = result.registration
        guard registrations[registration.id] === registration, store.contains(registration.id) else { return }
        guard result.error == .success, let observer = result.observer else {
            registrations[registration.id] = nil
            logger.debug("Window-destruction notification unavailable; identity retained until process termination.")
            return
        }
        registration.observer = observer
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }
    private func windowDestroyed(_ id: WindowID) {
        guard store.remove(id) else { return }
        retire([id], reason: "window-destroyed")
    }
    private func processTerminated(_ pid: pid_t) {
        let current = Self.processIdentity(pid)
        for process in store.processes where process.pid == pid && process != current { retire(store.retire(process), reason: "process-terminated") }
    }
    private func retire(_ ids: [WindowID], reason: String) {
        for id in ids {
            if let registration = registrations.removeValue(forKey: id), let observer = registration.observer {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            }
        }
        if !ids.isEmpty { onRetire?(ids, reason) }
    }
    func shutdown() {
        if let terminationObserver { NSWorkspace.shared.notificationCenter.removeObserver(terminationObserver) }
        terminationObserver = nil
        for process in store.processes { retire(store.retire(process), reason: "shutdown") }
    }
}

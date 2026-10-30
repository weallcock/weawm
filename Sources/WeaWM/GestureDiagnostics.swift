import Foundation
import OSLog
import WeaWMCore

/// File writes run off the event-tap/main thread. Both pending work and disk
/// usage are bounded. Only marked harness events and lifecycle state are traced.
final class GestureDiagnostics: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.allcock.WeaWM.gesture-diagnostics", qos: .utility)
    private let lock = NSLock()
    private var pending = 0
    private var dropped = 0
    private var report: BoundedReport? // Accessed only by queue.
    private var failed = false // Accessed only by queue.
    private let url: URL
    private let run = UUID().uuidString

    init?(environment: [String: String] = ProcessInfo.processInfo.environment) {
        guard let path = environment["WEAWM_GESTURE_DIAGNOSTICS"], !path.isEmpty else { return nil }
        url = URL(fileURLWithPath: path)
        record(nil, "launch pid=\(ProcessInfo.processInfo.processIdentifier)")
    }

    func record(_ gesture: UInt32?, _ stage: String) {
        let time = Date().timeIntervalSince1970
        let uptime = ProcessInfo.processInfo.systemUptime
        lock.lock()
        guard pending < 2048 else { dropped += 1; lock.unlock(); return }
        pending += 1
        lock.unlock()
        queue.async { [self] in
            defer { lock.lock(); pending -= 1; lock.unlock() }
            guard !failed else { return }
            do {
                if report == nil { report = BoundedReport(url: url) }
                lock.lock(); let lost = dropped; dropped = 0; lock.unlock()
                let stamp = String(format: "time=%.6f uptime=%.6f", time, uptime)
                let header = "CONTINUE run=\(run) \(stamp)"
                if lost > 0 { try report?.append("TRACE_DROPPED count=\(lost) \(stamp)", continuation: header) }
                try report?.append("\(stamp) run=\(run) gesture=\(gesture.map(String.init) ?? "none") \(stage)", continuation: header)
            } catch {
                failed = true
                report?.close()
                Logger(subsystem: "com.allcock.WeaWM", category: "diagnostics").error("Gesture diagnostic write failed; tracing stopped.")
            }
        }
    }
}
